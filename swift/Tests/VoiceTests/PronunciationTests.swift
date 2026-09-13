import XCTest
@testable import Voice

/// The road that skips the phonemiser.
///
/// `speak(phonemes:text:)` exists so that something espeak would get wrong
/// can still be said, and the test material is VMCO's own: MacinTalk phoneme
/// strings from 1986, decoded back into IPA. They are useful precisely
/// because no phonemiser would produce them -- if any of this came out of
/// espeak, the test would be testing nothing.
final class PronunciationTests: XCTestCase {
    private static let cache = NSHomeDirectory() + "/.cache/kokoro-onnx"

    private func loadedEngine() throws -> KokoroNative {
        let model = Self.cache + "/kokoro-v1.0.onnx"
        try XCTSkipUnless(
            FileManager.default.fileExists(atPath: model),
            "no weights here; run `make models`")

        let engine = try XCTUnwrap(KokoroNative(), "onnxruntime did not start")
        XCTAssertTrue(engine.loadModel(path: model))
        XCTAssertTrue(engine.loadVoices(path: Self.cache + "/voices-v1.0.bin"))
        // No initEspeak: that is the point of this path.
        return engine
    }

    // MARK: - The fixtures themselves

    func testEveryPronunciationIsSayable() {
        // `tokenize` drops what it does not know, so a stray character is
        // silence rather than an error. Catch it here instead.
        for phrase in VoiceListView.secretPronunciations {
            let unknown = phrase.ipa.filter { KokoroNative.vocab[$0] == nil }
            XCTAssertTrue(
                unknown.isEmpty,
                "\(phrase.text): \(unknown) is not in Kokoro's vocabulary")
        }
    }

    func testPronunciationsAreNotSpellings() {
        for phrase in VoiceListView.secretPronunciations {
            XCTAssertNotEqual(phrase.ipa, phrase.text)
            XCTAssertFalse(phrase.macinTalk.isEmpty)
            // Every one carries something a phonemiser could not be asked
            // for: a stress mark, a length mark, or a letter that is not
            // on a keyboard.
            XCTAssertTrue(
                phrase.ipa.contains(where: { $0.unicodeScalars.first!.value > 127 }),
                "\(phrase.text) has no IPA in it")
        }
    }

    func testTheTestPhraseIsTheWholeList() {
        let all = VoiceListView.testPronunciation
        XCTAssertEqual(
            all.ipa.split(separator: " ").isEmpty, false)
        for phrase in VoiceListView.secretPronunciations {
            XCTAssertTrue(all.ipa.contains(phrase.ipa), "\(phrase.text) missing")
            XCTAssertTrue(all.text.contains(phrase.text), "\(phrase.text) missing")
        }
    }

    // MARK: - Packing

    func testPhonemesPackIntoAsFewChunksAsFit() throws {
        let engine = try XCTUnwrap(KokoroNative())
        let chunks = engine.phonemeChunkPlan(VoiceListView.testPronunciation.ipa)
        // The whole table is well inside one pass; splitting it would put a
        // seam in the middle for nothing.
        XCTAssertEqual(chunks.count, 1)
    }

    func testPhonemesStillStopAtTheModelsLimit() throws {
        let engine = try XCTUnwrap(KokoroNative())
        let long = Array(repeating: VoiceListView.testPronunciation.ipa, count: 8)
            .joined(separator: " ")
        let chunks = engine.phonemeChunkPlan(long)

        XCTAssertGreaterThan(chunks.count, 1)
        for chunk in chunks {
            XCTAssertLessThanOrEqual(chunk.count, KokoroNative.maxPhonemeLength)
        }
        // Nothing is lost at a seam: the words come out in the order they
        // went in.
        XCTAssertEqual(
            chunks.joined(separator: " ").split(separator: " "),
            long.split(separator: " "))
    }

    func testAWordTooLongToSayIsDropped() throws {
        let engine = try XCTUnwrap(KokoroNative())
        let wall = String(repeating: "\u{0251}", count: KokoroNative.maxPhonemeLength + 1)
        XCTAssertEqual(engine.phonemeChunkPlan("h\u{02D0} \(wall) h\u{02D0}"),
                       ["h\u{02D0} h\u{02D0}"])
    }

    // MARK: - End to end

    func testPronunciationBecomesAudioWithoutEspeak() throws {
        let engine = try loadedEngine()
        let phrase = try XCTUnwrap(
            VoiceListView.secretPronunciations.first { $0.text.hasPrefix("Welcome") })

        let audio = try XCTUnwrap(
            engine.synthesize(phonemes: phrase.ipa),
            "nothing came back")

        XCTAssertEqual(audio.prefix(4), Data("RIFF".utf8))
        // Five syllables at 24kHz is a good fraction of a second; the
        // failure this guards against is a WAV header with no samples.
        XCTAssertGreaterThan(audio.count, 44 + 24000 / 2)
    }

    func testTheWholeTableSpeaks() throws {
        let engine = try loadedEngine()
        let audio = try XCTUnwrap(
            engine.synthesize(phonemes: VoiceListView.testPronunciation.ipa),
            "nothing came back")
        XCTAssertEqual(audio.prefix(4), Data("RIFF".utf8))
        XCTAssertGreaterThan(audio.count, 44 + 24000 * 8)
    }

    func testEmptyPhonemesAreNotAudio() throws {
        let engine = try loadedEngine()
        XCTAssertNil(engine.synthesize(phonemes: ""))
    }
}
