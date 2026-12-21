import Foundation
import OnnxRuntimeBindings
import DRCore

/// Runs the four Supertonic models in order: how long the text takes, what it sounds like, refine, make the wave.
/// A port of the official pipeline (supertonic 1.3.1, `core.py`).
actor NaturalVoiceEngine {
    struct Audio: Sendable {
        let wav: Data
        let seconds: Double
    }

    private struct Config: Decodable {
        struct AE: Decodable { let sample_rate: Int; let base_chunk_size: Int }
        struct TTL: Decodable { let chunk_compress_factor: Int; let latent_dim: Int }
        let ae: AE
        let ttl: TTL
    }

    private struct Style {
        let ttl: ORTValue
        let dp: ORTValue
    }

    private static let lock = NSLock()
    nonisolated(unsafe) private static var current: NaturalVoiceEngine?

    /// One engine, loaded the first time it is needed: the models take a few hundred MB of memory.
    static func shared() throws -> NaturalVoiceEngine {
        lock.lock(); defer { lock.unlock() }
        if let current { return current }
        let engine = try NaturalVoiceEngine(directory: NaturalVoiceStore.directory)
        current = engine
        return engine
    }

    static func unload() {
        lock.lock(); defer { lock.unlock() }
        current = nil
    }

    private let directory: URL
    private let config: Config
    private let indexer: [Int]
    private let environment: ORTEnv
    private let duration: ORTSession
    private let encoder: ORTSession
    private let estimator: ORTSession
    private let vocoder: ORTSession
    private var styles: [String: Style] = [:]
    /// Refinement steps: the model's recommended setting. Fewer is faster and rougher.
    private let steps = 8

    private init(directory: URL) throws {
        self.directory = directory
        let onnx = directory.appendingPathComponent("onnx")
        config = try JSONDecoder().decode(Config.self, from: Data(contentsOf: onnx.appendingPathComponent("tts.json")))
        indexer = try JSONDecoder().decode([Int].self, from: Data(contentsOf: onnx.appendingPathComponent("unicode_indexer.json")))
        let env = try ORTEnv(loggingLevel: .warning)
        let options = try ORTSessionOptions()
        func session(_ name: String) throws -> ORTSession {
            try ORTSession(env: env, modelPath: onnx.appendingPathComponent(name).path, sessionOptions: options)
        }
        environment = env
        duration = try session("duration_predictor.onnx")
        encoder = try session("text_encoder.onnx")
        estimator = try session("vector_estimator.onnx")
        vocoder = try session("vocoder.onnx")
    }

    /// Speech for one piece of text. `speed` is 0.7...2.0, the same scale as the Settings speed.
    func synthesize(_ text: String, language: String, style name: String, speed: Double) throws -> Audio {
        let style = try loadStyle(name)
        let ids = NaturalVoiceText.ids(for: NaturalVoiceText.prepare(text, language: language), indexer: indexer)
        let length = ids.count
        let textIds = try tensor(ids, type: .int64, shape: [1, length])
        let textMask = try tensor([Float](repeating: 1, count: length), type: .float, shape: [1, 1, length])

        let predicted = try floats(run(duration, ["text_ids": textIds, "style_dp": style.dp, "text_mask": textMask]))
        let seconds = Double(predicted.first ?? 0) / min(max(speed, 0.7), 2.0)
        guard seconds > 0, seconds < 120 else { throw CocoaError(.featureUnsupported) }
        let embedding = try run(encoder, ["text_ids": textIds, "style_ttl": style.ttl, "text_mask": textMask])

        let chunk = config.ae.base_chunk_size * config.ttl.chunk_compress_factor
        let samples = Int(seconds * Double(config.ae.sample_rate))
        let frames = (samples + chunk - 1) / chunk
        let channels = config.ttl.latent_dim * config.ttl.chunk_compress_factor
        var latent = try tensor(Self.noise(count: channels * frames), type: .float, shape: [1, channels, frames])
        let latentMask = try tensor([Float](repeating: 1, count: frames), type: .float, shape: [1, 1, frames])
        let total = try tensor([Float(steps)], type: .float, shape: [1])

        for step in 0..<steps {
            try Task.checkCancellation()
            latent = try run(estimator, [
                "noisy_latent": latent, "text_emb": embedding, "style_ttl": style.ttl,
                "text_mask": textMask, "latent_mask": latentMask,
                "current_step": try tensor([Float(step)], type: .float, shape: [1]), "total_step": total,
            ])
        }
        let wave = try floats(run(vocoder, ["latent": latent]))
        let used = Array(wave.prefix(samples))
        return Audio(wav: Self.wav(used, sampleRate: config.ae.sample_rate),
                     seconds: Double(used.count) / Double(config.ae.sample_rate))
    }

    // MARK: Tensors

    private func run(_ session: ORTSession, _ inputs: [String: ORTValue]) throws -> ORTValue {
        let name = try session.outputNames()[0]
        let outputs = try session.run(withInputs: inputs, outputNames: [name], runOptions: nil)
        guard let value = outputs[name] else { throw CocoaError(.featureUnsupported) }
        return value
    }

    private func tensor<T>(_ values: [T], type: ORTTensorElementDataType, shape: [Int]) throws -> ORTValue {
        let data = values.withUnsafeBytes { NSMutableData(bytes: $0.baseAddress, length: $0.count) }
        return try ORTValue(tensorData: data, elementType: type, shape: shape.map { NSNumber(value: $0) })
    }

    private func floats(_ value: ORTValue) throws -> [Float] {
        let data = try value.tensorData() as Data
        return data.withUnsafeBytes { Array($0.bindMemory(to: Float.self)) }
    }

    private func loadStyle(_ name: String) throws -> Style {
        if let style = styles[name] { return style }
        let url = directory.appendingPathComponent("voice_styles/\(name).json")
        let json = try JSONSerialization.jsonObject(with: Data(contentsOf: url)) as? [String: Any]
        func value(_ key: String) throws -> ORTValue {
            guard let entry = json?[key] as? [String: Any], let dims = entry["dims"] as? [Int],
                  let nested = entry["data"] else { throw CocoaError(.fileReadCorruptFile) }
            var flat: [Float] = []
            func flatten(_ node: Any) {
                if let list = node as? [Any] { list.forEach(flatten) }
                else if let number = node as? NSNumber { flat.append(number.floatValue) }
            }
            flatten(nested)
            guard flat.count == dims.reduce(1, *) else { throw CocoaError(.fileReadCorruptFile) }
            return try tensor(flat, type: .float, shape: dims)
        }
        let style = Style(ttl: try value("style_ttl"), dp: try value("style_dp"))
        styles[name] = style
        return style
    }

    /// Standard normal noise (Box–Muller), the starting point the model refines.
    private static func noise(count: Int) -> [Float] {
        (0..<count).map { _ in
            let a = Float.random(in: Float.ulpOfOne..<1)
            let b = Float.random(in: 0..<1)
            return (-2 * log(a)).squareRoot() * cos(2 * .pi * b)
        }
    }

    /// 16-bit mono WAV, which `AVAudioPlayer` reads from memory.
    private static func wav(_ samples: [Float], sampleRate: Int) -> Data {
        var data = Data(capacity: 44 + samples.count * 2)
        func text(_ s: String) { data.append(contentsOf: s.utf8) }
        func u32(_ v: Int) { withUnsafeBytes(of: UInt32(v).littleEndian) { data.append(contentsOf: $0) } }
        func u16(_ v: Int) { withUnsafeBytes(of: UInt16(v).littleEndian) { data.append(contentsOf: $0) } }
        text("RIFF"); u32(36 + samples.count * 2); text("WAVE")
        text("fmt "); u32(16); u16(1); u16(1); u32(sampleRate); u32(sampleRate * 2); u16(2); u16(16)
        text("data"); u32(samples.count * 2)
        for s in samples {
            let v = Int16(max(-1, min(1, s.isFinite ? s : 0)) * 32767)
            withUnsafeBytes(of: v.littleEndian) { data.append(contentsOf: $0) }
        }
        return data
    }
}
