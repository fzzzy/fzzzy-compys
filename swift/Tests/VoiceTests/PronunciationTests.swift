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

    // MARK: - Which one the button says

    func testItNeverSaysTheSameOneTwice() {
        var last: VoiceListView.Pronunciation?
        for _ in 0..<200 {
            let next = VoiceListView.pronunciation(after: last)
            XCTAssertNotEqual(next, last)
            last = next
        }
    }

    func testEveryPhraseComesUpEventually() {
        // Not a distribution test -- just that nothing is unreachable.
        var seen = Set<VoiceListView.Pronunciation>()
        var last: VoiceListView.Pronunciation?
        for _ in 0..<5_000 {
            last = VoiceListView.pronunciation(after: last)
            seen.insert(last!)
        }
        XCTAssertEqual(seen.count, VoiceListView.secretPronunciations.count)
    }

    func testOnePhraseWouldStillAnswer() {
        // The filter can empty the list; it must not then return nothing.
        let only = VoiceListView.secretPronunciations[0]
        XCTAssertEqual(VoiceListView.pronunciation(after: only).text.isEmpty, false)
    }

    // MARK: - Packing

    func testAnyOnePhraseFitsInOnePass() throws {
        let engine = try XCTUnwrap(KokoroNative())
        for phrase in VoiceListView.secretPronunciations {
            XCTAssertEqual(engine.phonemeChunkPlan(phrase.ipa), [phrase.ipa],
                           "\(phrase.text) would be split")
        }
    }

    func testPhonemesStillStopAtTheModelsLimit() throws {
        let engine = try XCTUnwrap(KokoroNative())
        let whole = VoiceListView.secretPronunciations.map(\.ipa).joined(separator: " ")
        let long = Array(repeating: whole, count: 4).joined(separator: " ")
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
        let whole = VoiceListView.secretPronunciations.map(\.ipa).joined(separator: " ")
        let audio = try XCTUnwrap(engine.synthesize(phonemes: whole), "nothing came back")
        XCTAssertEqual(audio.prefix(4), Data("RIFF".utf8))
        // Over the model's limit, so this is the chunked path as well.
        XCTAssertGreaterThan(whole.count, KokoroNative.maxPhonemeLength)
        XCTAssertGreaterThan(audio.count, 44 + 24000 * 30)
    }

    func testEmptyPhonemesAreNotAudio() throws {
        let engine = try loadedEngine()
        XCTAssertNil(engine.synthesize(phonemes: ""))
    }
}
