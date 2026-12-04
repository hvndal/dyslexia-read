import SwiftUI
import UIKit
import DRCore

/// Static fine grain drawn over a screen. A lab feature, off by default.
///
/// - The texture is built once and tiled. It never moves, fades or flickers.
/// - Strength is `settings.grainOpacity`, clamped to 0.02...0.05.
/// - It draws nothing unless `settings.grain` is true.
/// - It ignores touches and is hidden from VoiceOver.
///
/// Use any of the three forms:
/// `GrainOverlay(settings: ...)`, `GrainOverlay(model: model)`, or `GrainOverlay()` (reads the AppModel
/// that RootView puts in the environment).
///
/// With the Comfort filter on, the grain is the filter's grain, not the lab setting. `model:` and the
/// environment form read `model.settings.effective()` themselves. The `settings:` form draws exactly the
/// settings it is given, so pass `model.settings.effective()` (RootView does).
@MainActor
struct GrainOverlay: View {
    private let fixedSettings: ReaderSettings?
    private let modelRef: AppModel?

    @Environment(AppModel.self) private var environmentModel: AppModel?
    @Environment(\.displayScale) private var displayScale

    init() {
        fixedSettings = nil
        modelRef = nil
    }

    init(settings: ReaderSettings) {
        fixedSettings = settings
        modelRef = nil
    }

    init(model: AppModel) {
        fixedSettings = nil
        modelRef = model
    }

    private var current: ReaderSettings? {
        if let fixedSettings { return fixedSettings }
        if let modelRef { return modelRef.settings.effective() }
        return environmentModel?.settings.effective()
    }

    var body: some View {
        if let s = current, s.grain {
            Image(uiImage: GrainTexture.image(scale: displayScale))
                .interpolation(.none)
                .resizable(resizingMode: .tile)
                .opacity(GrainNoise.clampedOpacity(s.grainOpacity))
                .ignoresSafeArea()
                .allowsHitTesting(false)
                .accessibilityHidden(true)
        }
    }
}

/// Builds the tile once per screen scale and keeps it.
@MainActor
enum GrainTexture {
    private static var cache: [Int: UIImage] = [:]

    static func image(scale: CGFloat) -> UIImage {
        let key = max(1, Int(scale.rounded()))
        if let hit = cache[key] { return hit }
        let made = make(scale: CGFloat(key))
        cache[key] = made
        return made
    }

    private static func make(scale: CGFloat) -> UIImage {
        let side = GrainNoise.side
        let pixels = GrainNoise.bytes(count: side * side)
        guard
            let provider = CGDataProvider(data: Data(pixels) as CFData),
            let cg = CGImage(
                width: side,
                height: side,
                bitsPerComponent: 8,
                bitsPerPixel: 8,
                bytesPerRow: side,
                space: CGColorSpaceCreateDeviceGray(),
                bitmapInfo: CGBitmapInfo(rawValue: CGImageAlphaInfo.none.rawValue),
                provider: provider,
                decode: nil,
                shouldInterpolate: false,
                intent: .defaultIntent
            )
        else { return UIImage() }
        return UIImage(cgImage: cg, scale: scale, orientation: .up)
    }
}
