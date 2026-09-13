import XCTest
@testable import Voice

/// How long text is divided, which is what the delivery depends on: each
/// chunk is synthesised in isolation and ends as if it were the end.
final class ChunkPlanTests: XCTestCase {
    private func engine() throws -> KokoroNative {
        let engine = try XCTUnwrap(KokoroNative())
        let rules = try XCTUnwrap(EspeakData.directory())
        XCTAssertTrue(engine.initEspeak(dataPath: rules))
        return engine
    }

    func testShortSentencesTravelTogether() throws {
        let kokoro = try engine()
        let text = String(
            repeating: "The sun is rising over the lands to the east. ", count: 6)

        let chunks = kokoro.chunkPlan(text)
        // Six sentences, comfortably inside one pass. One chunk, one
        // stretch of intonation -- six was what made it sound like a list.
        XCTAssertEqual(chunks.count, 1)
    }

    func testItStillStopsAtTheModelsLimit() throws {
        let kokoro = try engine()
        let text = String(
            repeating: "It must be the warlock Krill, and the odd disappearances "
                + "were surely his handiwork. ", count: 40)

        let chunks = kokoro.chunkPlan(text)
        XCTAssertGreaterThan(chunks.count, 1)
        for chunk in chunks {
            XCTAssertLessThanOrEqual(chunk.count, KokoroNative.maxPhonemeLength)
        }
        // And packed rather than one per sentence: 80 sentences would be 80.
        XCTAssertLessThan(chunks.count, 20)
    }

    func testNothingInNothingOut() throws {
        XCTAssertTrue(try engine().chunkPlan("").isEmpty)
    }
}
