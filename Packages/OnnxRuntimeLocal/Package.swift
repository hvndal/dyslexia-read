// swift-tools-version: 5.9
// Local wrapper for official Microsoft ONNX Runtime sources (microsoft/onnxruntime v1.24.2 objectivec/)
// and official NuGet iOS binary (Microsoft.ML.OnnxRuntime 1.24.2 runtimes/ios/native/onnxruntime.xcframework.zip).
// Workaround for github.com/microsoft/onnxruntime-swift-package-manager returning 404 since 2026-11-17.
import PackageDescription

let package = Package(
    name: "onnxruntime",
    platforms: [.iOS(.v15), .macOS(.v14)],
    products: [
        .library(name: "onnxruntime", type: .static, targets: ["OnnxRuntimeBindings"]),
    ],
    dependencies: [],
    targets: [
        .target(
            name: "OnnxRuntimeBindings",
            dependencies: ["onnxruntime"],
            path: "objectivec",
            exclude: [
                "ReadMe.md",
                "format_objc.sh",
                "test",
                "docs",
                "ort_checkpoint.mm",
                "ort_checkpoint_internal.h",
                "ort_training_session_internal.h",
                "ort_training_session.mm",
                "include/ort_checkpoint.h",
                "include/ort_training_session.h",
                "include/onnxruntime_training.h",
            ],
            cxxSettings: [
                .define("SPM_BUILD"),
            ]
        ),
        .binaryTarget(
            name: "onnxruntime",
            path: "onnxruntime.xcframework"
        ),
    ],
    cxxLanguageStandard: .cxx17
)
