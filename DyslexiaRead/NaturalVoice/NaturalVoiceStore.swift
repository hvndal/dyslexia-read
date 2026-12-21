import CryptoKit
import Foundation
import Observation
import DRCore

/// Downloads, checks and removes the natural voice. Nothing is fetched until the person taps Download.
@MainActor
@Observable
final class NaturalVoiceStore {
    static let shared = NaturalVoiceStore()

    enum State: Equatable {
        case notInstalled
        case downloading(percent: Int)
        case installed
        case failed
    }

    private(set) var state: State
    @ObservationIgnored private var download: Task<Void, Never>?

    /// Application Support, so it is never shown in Files; left out of backups because it can be fetched again.
    nonisolated static var directory: URL {
        let base = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask)[0]
        return base.appendingPathComponent("DyslexiaRead/Voice/\(NaturalVoice.revision)", isDirectory: true)
    }

    nonisolated private static var marker: URL { directory.appendingPathComponent("complete") }

    /// The model is large in memory, so phones with little of it keep the system voice.
    nonisolated static var deviceCanRunIt: Bool {
        ProcessInfo.processInfo.physicalMemory > 3_500_000_000
    }

    private init() {
        state = FileManager.default.fileExists(atPath: Self.marker.path) ? .installed : .notInstalled
    }

    var isInstalled: Bool { state == .installed }

    func start() {
        guard download == nil, state != .installed else { return }
        state = .downloading(percent: 0)
        download = Task { [weak self] in
            do {
                try await Self.fetchAll { [weak self] percent in
                    Task { @MainActor [weak self] in self?.report(percent) }
                }
                self?.state = .installed
            } catch {
                // Finished files stay, so a second try carries on from here.
                self?.state = Task.isCancelled ? .notInstalled : .failed
            }
            self?.download = nil
        }
    }

    /// Progress can arrive after the download ended or was cancelled; it is ignored then.
    private func report(_ percent: Int) {
        if case .downloading = state { state = .downloading(percent: percent) }
    }

    func cancel() {
        download?.cancel()
    }

    func remove() {
        download?.cancel()
        NaturalVoiceEngine.unload()
        try? FileManager.default.removeItem(at: Self.directory)
        state = .notInstalled
    }

    // MARK: Downloading (off the main actor)

    nonisolated private static func fetchAll(progress: @escaping @Sendable (Int) -> Void) async throws {
        let fm = FileManager.default
        var folder = directory
        try fm.createDirectory(at: folder, withIntermediateDirectories: true)
        var values = URLResourceValues()
        values.isExcludedFromBackup = true
        try folder.setResourceValues(values)

        let total = NaturalVoice.totalBytes
        var done = 0
        for file in NaturalVoice.files {
            try Task.checkCancellation()
            let target = folder.appendingPathComponent(file.path)
            if !matches(target, file) {
                try fm.createDirectory(at: target.deletingLastPathComponent(), withIntermediateDirectories: true)
                let before = done
                let temporary = try await fetch(file.url) { received in
                    progress(min(99, Int(Double(before + received) * 100 / Double(total))))
                }
                try? fm.removeItem(at: target)
                try fm.moveItem(at: temporary, to: target)
                guard matches(target, file) else {
                    try? fm.removeItem(at: target)
                    throw URLError(.cannotDecodeContentData)
                }
            }
            done += file.bytes
        }
        try Data().write(to: marker)
    }

    /// One file, reporting the bytes received so far a few times a second.
    nonisolated private static func fetch(_ url: URL, received: @escaping @Sendable (Int) -> Void) async throws -> URL {
        let holder = TaskHolder()
        let poll = Task {
            while !Task.isCancelled {
                if let bytes = holder.task?.countOfBytesReceived { received(Int(bytes)) }
                try? await Task.sleep(nanoseconds: 300_000_000)
            }
        }
        defer { poll.cancel() }
        return try await withTaskCancellationHandler {
            try await withCheckedThrowingContinuation { continuation in
                let task = URLSession.shared.downloadTask(with: url) { location, response, error in
                    guard let location, (response as? HTTPURLResponse)?.statusCode == 200 else {
                        continuation.resume(throwing: error ?? URLError(.badServerResponse))
                        return
                    }
                    // The system deletes `location` when this block returns, so move it first.
                    let kept = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
                    do {
                        try FileManager.default.moveItem(at: location, to: kept)
                        continuation.resume(returning: kept)
                    } catch {
                        continuation.resume(throwing: error)
                    }
                }
                holder.task = task
                task.resume()
            }
        } onCancel: {
            holder.task?.cancel()
        }
    }

    nonisolated private static func matches(_ url: URL, _ file: NaturalVoiceFile) -> Bool {
        guard let handle = try? FileHandle(forReadingFrom: url) else { return false }
        defer { try? handle.close() }
        var hash = SHA256()
        var count = 0
        while let chunk = try? handle.read(upToCount: 1 << 20), !chunk.isEmpty {
            hash.update(data: chunk)
            count += chunk.count
        }
        return count == file.bytes && hash.finalize().map { String(format: "%02x", $0) }.joined() == file.sha256
    }
}

private final class TaskHolder: @unchecked Sendable {
    private let lock = NSLock()
    private var stored: URLSessionDownloadTask?
    var task: URLSessionDownloadTask? {
        get { lock.lock(); defer { lock.unlock() }; return stored }
        set { lock.lock(); defer { lock.unlock() }; stored = newValue }
    }
}
