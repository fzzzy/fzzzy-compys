import AVFoundation
import XCTest
@testable import Voice

/// That a consumer can build one and it works without the weights.
///
/// Which is the interesting case: the model is 310MB and is not fetched by
/// `make bootstrap`, so most machines that build this package will not have
/// it. Falling back rather than failing is the behaviour that makes the
/// package safe to depend on.
final class VoiceManagerTests: XCTestCase {
    func testItStandsUpWithoutTheWeights() throws {
        try XCTSkipIf(
            FileManager.default.fileExists(
                atPath: NSHomeDirectory() + "/.cache/kokoro-onnx/kokoro-v1.0.onnx"),
            "the weights are here, so this machine cannot show the fallback")

        let voice = VoiceManager()
        XCTAssertFalse(voice.kokoroAvailable, "no weights, so no Kokoro")
        XCTAssertFalse(voice.availableVoices.isEmpty, "but the system's voices")
        XCTAssertFalse(voice.isSpeaking)
    }

    func testTheVoiceListIsOffered() {
        XCTAssertFalse(KokoroVoice.all.isEmpty)
        XCTAssertTrue(KokoroVoice.all.contains { $0.id == "af_heart" })
    }
}
