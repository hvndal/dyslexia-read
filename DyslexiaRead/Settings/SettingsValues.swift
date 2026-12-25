import Foundation
import DRCore

// Small pure rules the newer controls need. Foundation and DRCore only.

/// The background sound's volume, moved in five steps: one for each word the Study screen uses for it.
enum SettingsVolume {
    static let levels: [Double] = [0.1, 0.3, 0.5, 0.7, 1.0]

    /// The next step from any stored volume, nil at the end.
    static func next(after volume: Double, louder: Bool) -> Double? {
        louder ? levels.first { $0 > volume + 0.01 } : levels.last { $0 < volume - 0.01 }
    }
}

extension SettingsAnchor {
    /// Where a search result really leads. Some controls only show up beside another one; while they are not on the
    /// page, the result leads to the control that brings them.
    func onPage(_ settings: ReaderSettings) -> SettingsAnchor {
        switch self {
        case .tintStrength: return settings.comfort.tint == .none ? .tint : self
        case .fineGrainStrength: return settings.comfort.grain ? self : .fineGrain
        case .grainStrength: return settings.grain ? self : .paperGrain
        case .guideDim: return settings.effective().ruler == .lightbox ? self : .guide
        case .pace: return settings.labOneWord && SettingsLabs.available(comfortOn: settings.comfortOn) ? self : .oneWord
        default: return self
        }
    }
}

/// One step back after a tap that changes many settings at once (a start point, "Reset the comfort filter").
struct SettingsUndo: Equatable {
    /// What "Put it back" brings back.
    let before: ReaderSettings
    private let after: ReaderSettings

    /// nil when there is nothing to bring back. `open` is the offer that was on the page: after two such taps in a row
    /// the way back still leads to the look before the first one.
    init?(from old: ReaderSettings, to new: ReaderSettings, open: SettingsUndo?) {
        let start = open.flatMap { $0.fits(old) ? $0.before : nil } ?? old
        guard start != new else { return nil }
        before = start
        after = new
    }

    /// Only offered until something else is changed, so it never takes back a later choice.
    func fits(_ settings: ReaderSettings) -> Bool { settings == after }
}
