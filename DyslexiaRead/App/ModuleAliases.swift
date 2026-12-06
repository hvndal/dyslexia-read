import DRCore

// The iOS 27 SDK adds a SwiftUI `Document` type. Types declared in this module win over
// imported ones, so this keeps `Document` meaning the library's document everywhere in the app.
typealias Document = DRCore.Document
