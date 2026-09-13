import XCTest
@testable import Voice

/// The whole thing, end to end, when the weights are there: espeak turns
/// text into phonemes, onnxruntime runs Kokoro over them, and what comes
/// back is audio.
///
/// Skipped without the weights, because `make bootstrap` deliberately does
/// not fetch 310MB. `make models` does.
final class SynthesisTests: XCTestCase {
    private static let cache = NSHomeDirectory() + "/.cache/kokoro-onnx"

    private func loadedEngine() throws -> KokoroNative {
        let model = Self.cache + "/kokoro-v1.0.onnx"
        try XCTSkipUnless(
            FileManager.default.fileExists(atPath: model),
            "no weights here; run `make models`")

        let engine = try XCTUnwrap(KokoroNative(), "onnxruntime did not start")
        let rules = try XCTUnwrap(EspeakData.directory())
        XCTAssertTrue(engine.initEspeak(dataPath: rules))
        XCTAssertTrue(engine.loadModel(path: model))
        XCTAssertTrue(engine.loadVoices(path: Self.cache + "/voices-v1.0.bin"))
        return engine
    }

    func testTextBecomesPhonemes() throws {
        let engine = try loadedEngine()
        let phonemes = engine.phonemize("It must be the warlock Krill.")
        XCTAssertFalse(phonemes.isEmpty)
        // Phonemes, not the letters that went in.
        XCTAssertNotEqual(phonemes, "It must be the warlock Krill.")
    }

    func testPhonemesBecomeAudio() throws {
        let engine = try loadedEngine()
        let audio = try XCTUnwrap(
            engine.synthesize(text: "It must be the warlock Krill."),
            "nothing came back")

        // A WAV of a sentence at 24kHz is tens of thousands of samples; a
        // header on its own would be 44 bytes, which is the failure this is
        // really watching for.
        XCTAssertGreaterThan(audio.count, 20_000)
        XCTAssertEqual(audio.prefix(4).map { Character(UnicodeScalar($0)) }, ["R", "I", "F", "F"])
    }
}
