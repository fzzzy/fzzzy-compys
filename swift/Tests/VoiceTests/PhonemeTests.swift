import XCTest
@testable import Voice

/// Where the punctuation lands, which is where the intonation goes: Kokoro
/// reads these marks, so a full stop a word late is a sentence that ends in
/// the wrong place and a lost question mark is a question that does not rise.
final class PhonemeTests: XCTestCase {
    private static let marks = Set<Character>(";:,.!?")

    private func engine() throws -> KokoroNative {
        let engine = try XCTUnwrap(KokoroNative())
        XCTAssertTrue(engine.initEspeak(dataPath: try XCTUnwrap(EspeakData.directory())))
        return engine
    }

    private func punctuation(of text: String) -> [Character] {
        text.filter { Self.marks.contains($0) }
    }

    func testEveryMarkSurvivesInOrder() throws {
        let spoken = "Hello! This is a test of the selected voice. How does it sound?"
        let phonemes = try engine().phonemize(spoken)
        XCTAssertEqual(punctuation(of: phonemes), punctuation(of: spoken))
    }

    /// The shape of the bug: espeak returns "of the" as one word, so
    /// anything that lines its output up against the input's words by index
    /// drifts from there on.
    func testAMergedPairDoesNotShiftWhatFollows() throws {
        let phonemes = try engine().phonemize("A test of the voice. It works?")
        let clauses = phonemes.split(whereSeparator: { Self.marks.contains($0) })
        XCTAssertEqual(clauses.count, 2)
        // "It works" is two words on its own side of the full stop, not
        // three with "voice" dragged across.
        XCTAssertEqual(clauses[1].split(separator: " ").count, 2)
    }

    func testAQuestionKeepsItsMark() throws {
        XCTAssertTrue(try engine().phonemize("How does it sound?").hasSuffix("?"))
    }

    func testNoMarkFloatsOffItsWord() throws {
        let phonemes = try engine().phonemize("Well, it works. Does it?")
        XCTAssertFalse(phonemes.contains(" ,"))
        XCTAssertFalse(phonemes.contains(" ."))
        XCTAssertFalse(phonemes.contains(" ?"))
    }
}
