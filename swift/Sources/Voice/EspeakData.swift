import Foundation
import VoiceSupport

/// Where espeak-ng's phoneme rules are, in a directory it can actually open.
///
/// espeak-ng copies what it is given into a 160-byte buffer and truncates
/// without saying so. It then looks for `phontab` in whatever that leaves,
/// which is a directory that does not exist, and the error names a path that
/// is a prefix of the real one -- the sort of message that sends you looking
/// for a missing file rather than a full buffer.
///
/// That is not an edge case. An app bundle in DerivedData is 140 characters
/// before the resource bundle starts, and a package's own resource bundle
/// adds `Contents/Resources` on top of its name. Claude Browse came to 158
/// and failed. It also cannot cope with a space anywhere in the path, and
/// both apps that want this have one in their name.
///
/// So the rules are linked into a short directory and espeak is pointed at
/// the link. That answers both complaints at once, and the link is remade
/// every time because the last run may have pointed at a build that is gone.
public enum EspeakData {
    /// What espeak-ng appends to whatever it is given.
    private static let appended = "/espeak-ng-data"
    /// espeak-ng's `N_PATH_HOME`.
    private static let limit = 160

    /// A path espeak-ng will accept, or nil if the rules are not there.
    public static func directory() -> String? {
        guard let data = Bundle.module.url(forResource: "espeak-ng-data", withExtension: nil)
        else { return nil }

        let fm = FileManager.default
        let short = NSTemporaryDirectory() + "espeak-ng-rules"
        let link = short + appended
        try? fm.createDirectory(atPath: short, withIntermediateDirectories: true)
        try? fm.removeItem(atPath: link)
        try? fm.createSymbolicLink(atPath: link, withDestinationPath: data.path)

        // fileExists follows the link, so this is also "the rules are still
        // where the link says".
        guard fm.fileExists(atPath: link) else { return nil }
        guard (short + appended).count < limit, !short.contains(" ") else { return nil }
        return short
    }

    /// Starts espeak-ng for phonemes only, and answers with its sample rate.
    ///
    /// Retrieval rather than playback: espeak is here to turn text into
    /// phonemes for Kokoro, and never to make a sound of its own.
    @discardableResult
    public static func start(voice: String = "en-us") -> Int32 {
        guard let path = directory() else { return -1 }
        let rate = espeak_Initialize(AUDIO_OUTPUT_RETRIEVAL, 0, path, 0)
        guard rate > 0 else { return rate }
        espeak_SetVoiceByName(voice)
        return rate
    }
}
