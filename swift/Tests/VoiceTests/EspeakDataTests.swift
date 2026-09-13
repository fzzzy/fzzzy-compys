import XCTest
import VoiceSupport
@testable import Voice

/// That the libraries load and the resource is found, which is the part the
/// old arrangement had no way to check: it was a shell script copying dylibs
/// and a list of directories to guess at.
final class EspeakDataTests: XCTestCase {
    func testTheRulesAreInTheBundle() throws {
        let directory = try XCTUnwrap(EspeakData.directory())
        XCTAssertTrue(
            FileManager.default.fileExists(atPath: directory + "/espeak-ng-data")
        )
        XCTAssertFalse(directory.contains(" "), "espeak-ng cannot open it")
    }

    func testEspeakStartsAndSaysItsSampleRate() {
        let rate = EspeakData.start()
        XCTAssertGreaterThan(rate, 0, "espeak-ng did not initialise")
        espeak_Terminate()
    }
}
