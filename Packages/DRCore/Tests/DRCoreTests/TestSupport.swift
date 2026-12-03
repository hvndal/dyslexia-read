import Foundation

/// UTF-16 slice of a string, the way NSString, TextKit and AVSpeechSynthesizer address text.
func utf16Slice(_ s: String, _ r: Range<Int>) -> String {
    let units = Array(s.utf16)
    return String(decoding: units[r], as: UTF16.self)
}

/// A fresh empty temp directory. The caller removes it.
func makeTempDirectory(_ name: String = "DRCoreTests") throws -> URL {
    let url = FileManager.default.temporaryDirectory
        .appendingPathComponent("\(name)-\(UUID().uuidString)", isDirectory: true)
    try FileManager.default.createDirectory(at: url, withIntermediateDirectories: true)
    return url
}
