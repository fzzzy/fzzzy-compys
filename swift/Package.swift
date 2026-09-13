// swift-tools-version: 6.0
import Foundation
import PackageDescription

// The binary targets point at what `make bootstrap` assembles. Xcode cannot
// run make before it resolves a package, so this is a prerequisite rather
// than a build step -- and a missing xcframework should say which command to
// run rather than fail somewhere further down with a linker error.
let frameworks = URL(fileURLWithPath: #filePath)
    .deletingLastPathComponent()
    .appendingPathComponent("Frameworks")

for name in ["onnxruntime", "espeak_ng"] {
    let at = frameworks.appendingPathComponent("\(name).xcframework")
    guard FileManager.default.fileExists(atPath: at.path) else {
        fatalError("""

            \(name).xcframework is missing.

            Run `make bootstrap` in \(frameworks.deletingLastPathComponent().path)
            and open this again. It downloads onnxruntime and espeak-ng,
            checks them, and assembles the xcframeworks this package links
            against; see the README there.

            """)
    }
}

let package = Package(
    name: "Voice",
    platforms: [.macOS(.v14)],
    products: [
        .library(name: "Voice", targets: ["Voice"])
    ],
    targets: [
        // Assembled by make, not committed: 35MB of somebody else's build.
        .binaryTarget(name: "onnxruntime", path: "Frameworks/onnxruntime.xcframework"),
        .binaryTarget(name: "espeak_ng", path: "Frameworks/espeak_ng.xcframework"),

        // The C surface of both libraries. A module rather than a bridging
        // header, so an app that already has one of its own can still have
        // the voice.
        .target(name: "VoiceSupport", dependencies: ["onnxruntime", "espeak_ng"]),

        // The phoneme rules are a resource of this target and not of the C
        // one, because Bundle.module is synthesised per target and this is
        // the target that reads them.
        .target(
            name: "Voice",
            dependencies: ["VoiceSupport"],
            resources: [.copy("espeak-ng-data")],
            // Ported as it was. Swift 6 rejects `static let shared` on a
            // class that is not Sendable, and the honest fixes -- making
            // VoiceManager @MainActor, or an actor -- change when its work
            // happens, which is not something to do blind to a thing that
            // decodes audio on a background queue. Its own job.
            swiftSettings: [.swiftLanguageMode(.v5)]
        ),
        .testTarget(name: "VoiceTests", dependencies: ["Voice"]),
    ]
)
