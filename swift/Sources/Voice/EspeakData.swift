import Foundation
import VoiceSupport

/// Where espeak-ng's phoneme rules are, in a directory it can actually open.
///
/// Two awkward facts meet here. espeak-ng wants the directory *containing*
/// `espeak-ng-data`, not the data directory itself; and it cannot cope with a
/// space anywhere in that path, while an app is quite likely to have one in
/// its name -- "Velox Incantor.app" does, and so does "Claude Browse.app".
/// When the bundle's path has one, the data is linked somewhere that does
/// not and espeak is pointed at the link.
public enum EspeakData {
    /// A path espeak-ng will accept, or nil if the resource is missing.
    public static func directory() -> String? {
        guard let data = Bundle.module.url(forResource: "espeak-ng-data", withExtension: nil)
        else { return nil }
        let containing = data.deletingLastPathComponent().path
        guard containing.contains(" ") else { return containing }

        let safe = NSTemporaryDirectory() + "espeak-ng-container"
        let link = safe + "/espeak-ng-data"
        let fm = FileManager.default
        if !fm.fileExists(atPath: link) {
            try? fm.createDirectory(atPath: safe, withIntermediateDirectories: true)
            try? fm.createSymbolicLink(atPath: link, withDestinationPath: data.path)
        }
        return fm.fileExists(atPath: link) ? safe : nil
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
