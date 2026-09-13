//
//  VoiceManager.swift
//  Voice
//
//  Created by Claude on 1/10/26.
//

import Foundation
import VoiceSupport
import AVFoundation
import Combine

public struct KokoroVoice: Identifiable, Sendable {
    public let id: String
    public let name: String
    public let description: String

    /// Language/gender prefix → display group
    static let prefixLabels: [(String, String)] = [
        ("af_", "American Female"),
        ("am_", "American Male"),
        ("bf_", "British Female"),
        ("bm_", "British Male"),
        ("ef_", "European Female"),
        ("em_", "European Male"),
        ("ff_", "French Female"),
        ("hf_", "Hindi Female"),
        ("hm_", "Hindi Male"),
        ("if_", "Italian Female"),
        ("im_", "Italian Male"),
        ("jf_", "Japanese Female"),
        ("jm_", "Japanese Male"),
        ("pf_", "Portuguese Female"),
        ("pm_", "Portuguese Male"),
        ("zf_", "Chinese Female"),
        ("zm_", "Chinese Male"),
    ]

    public static let all: [KokoroVoice] = [
        // American Female
        KokoroVoice(id: "af_alloy", name: "Alloy", description: "American Female"),
        KokoroVoice(id: "af_aoede", name: "Aoede", description: "American Female"),
        KokoroVoice(id: "af_bella", name: "Bella", description: "American Female"),
        KokoroVoice(id: "af_heart", name: "Heart", description: "American Female"),
        KokoroVoice(id: "af_jessica", name: "Jessica", description: "American Female"),
        KokoroVoice(id: "af_kore", name: "Kore", description: "American Female"),
        KokoroVoice(id: "af_nicole", name: "Nicole", description: "American Female"),
        KokoroVoice(id: "af_nova", name: "Nova", description: "American Female"),
        KokoroVoice(id: "af_river", name: "River", description: "American Female"),
        KokoroVoice(id: "af_sarah", name: "Sarah", description: "American Female"),
        KokoroVoice(id: "af_sky", name: "Sky", description: "American Female"),
        // American Male
        KokoroVoice(id: "am_adam", name: "Adam", description: "American Male"),
        KokoroVoice(id: "am_echo", name: "Echo", description: "American Male"),
        KokoroVoice(id: "am_eric", name: "Eric", description: "American Male"),
        KokoroVoice(id: "am_fenrir", name: "Fenrir", description: "American Male"),
        KokoroVoice(id: "am_liam", name: "Liam", description: "American Male"),
        KokoroVoice(id: "am_michael", name: "Michael", description: "American Male"),
        KokoroVoice(id: "am_onyx", name: "Onyx", description: "American Male"),
        KokoroVoice(id: "am_puck", name: "Puck", description: "American Male"),
        KokoroVoice(id: "am_santa", name: "Santa", description: "American Male"),
        // British Female
        KokoroVoice(id: "bf_alice", name: "Alice", description: "British Female"),
        KokoroVoice(id: "bf_emma", name: "Emma", description: "British Female"),
        KokoroVoice(id: "bf_isabella", name: "Isabella", description: "British Female"),
        KokoroVoice(id: "bf_lily", name: "Lily", description: "British Female"),
        // British Male
        KokoroVoice(id: "bm_daniel", name: "Daniel", description: "British Male"),
        KokoroVoice(id: "bm_fable", name: "Fable", description: "British Male"),
        KokoroVoice(id: "bm_george", name: "George", description: "British Male"),
        KokoroVoice(id: "bm_lewis", name: "Lewis", description: "British Male"),
        // European
        KokoroVoice(id: "ef_dora", name: "Dora", description: "European Female"),
        KokoroVoice(id: "em_alex", name: "Alex", description: "European Male"),
        KokoroVoice(id: "em_santa", name: "Santa", description: "European Male"),
        // French
        KokoroVoice(id: "ff_siwis", name: "Siwis", description: "French Female"),
        // Hindi
        KokoroVoice(id: "hf_alpha", name: "Alpha", description: "Hindi Female"),
        KokoroVoice(id: "hf_beta", name: "Beta", description: "Hindi Female"),
        KokoroVoice(id: "hm_omega", name: "Omega", description: "Hindi Male"),
        KokoroVoice(id: "hm_psi", name: "Psi", description: "Hindi Male"),
        // Italian
        KokoroVoice(id: "if_sara", name: "Sara", description: "Italian Female"),
        KokoroVoice(id: "im_nicola", name: "Nicola", description: "Italian Male"),
        // Japanese
        KokoroVoice(id: "jf_alpha", name: "Alpha", description: "Japanese Female"),
        KokoroVoice(id: "jf_gongitsune", name: "Gongitsune", description: "Japanese Female"),
        KokoroVoice(id: "jf_nezumi", name: "Nezumi", description: "Japanese Female"),
        KokoroVoice(id: "jf_tebukuro", name: "Tebukuro", description: "Japanese Female"),
        KokoroVoice(id: "jm_kumo", name: "Kumo", description: "Japanese Male"),
        // Portuguese
        KokoroVoice(id: "pf_dora", name: "Dora", description: "Portuguese Female"),
        KokoroVoice(id: "pm_alex", name: "Alex", description: "Portuguese Male"),
        KokoroVoice(id: "pm_santa", name: "Santa", description: "Portuguese Male"),
        // Chinese
        KokoroVoice(id: "zf_xiaobei", name: "Xiaobei", description: "Chinese Female"),
        KokoroVoice(id: "zf_xiaoni", name: "Xiaoni", description: "Chinese Female"),
        KokoroVoice(id: "zf_xiaoxiao", name: "Xiaoxiao", description: "Chinese Female"),
        KokoroVoice(id: "zf_xiaoyi", name: "Xiaoyi", description: "Chinese Female"),
        KokoroVoice(id: "zm_yunjian", name: "Yunjian", description: "Chinese Male"),
        KokoroVoice(id: "zm_yunxi", name: "Yunxi", description: "Chinese Male"),
        KokoroVoice(id: "zm_yunxia", name: "Yunxia", description: "Chinese Male"),
        KokoroVoice(id: "zm_yunyang", name: "Yunyang", description: "Chinese Male"),
    ]

    /// Group voices by their description (language + gender)
    public static var grouped: [(String, [KokoroVoice])] {
        let groups = Dictionary(grouping: all) { $0.description }
        // Sort by the order defined in prefixLabels
        let order = prefixLabels.map { $0.1 }
        return groups.sorted { a, b in
            let ai = order.firstIndex(of: a.key) ?? 999
            let bi = order.firstIndex(of: b.key) ?? 999
            return ai < bi
        }
    }
}

public final class VoiceManager: ObservableObject {
    /// The one a whole app shares. A second would load a second copy of a
    /// 310MB model.
    public static let shared = VoiceManager()

    private let synthesizer = AVSpeechSynthesizer()
    private let selectedVoiceKey = "selectedVoiceIdentifier"
    private let kokoroVoiceKey = "kokoroVoice"
    private var cancellables = Set<AnyCancellable>()

    private var audioPlayer: AVAudioPlayer?
    private var kokoroSpeaking = false

    /// Native Kokoro TTS engine (nil if not available)
    private var kokoroEngine: KokoroNative?

    /// Whether Kokoro TTS is available
    public var kokoroAvailable: Bool { kokoroEngine != nil }

    @Published public var kokoroVoiceId: String = "af_heart" {
        didSet { UserDefaults.standard.set(kokoroVoiceId, forKey: kokoroVoiceKey) }
    }

    @Published public var selectedVoiceIdentifier: String = ""
    @Published public var availableVoices: [AVSpeechSynthesisVoice] = []

    public init() {
        // Load saved preferences
        kokoroVoiceId = UserDefaults.standard.string(forKey: kokoroVoiceKey) ?? "af_heart"
        selectedVoiceIdentifier = UserDefaults.standard.string(forKey: selectedVoiceKey) ?? ""
        loadVoices()

        if selectedVoiceIdentifier.isEmpty, let defaultVoice = availableVoices.first(where: { $0.language.starts(with: "en") }) {
            selectedVoiceIdentifier = defaultVoice.identifier
        }

        $selectedVoiceIdentifier
            .dropFirst()
            .sink { [weak self] newValue in
                UserDefaults.standard.set(newValue, forKey: self?.selectedVoiceKey ?? "")
            }
            .store(in: &cancellables)

        // Initialize native Kokoro TTS
        initKokoroNative()
    }

    private func initKokoroNative() {
        let fm = FileManager.default
        let home = NSHomeDirectory()
        let cacheDir = home + "/.cache/kokoro-onnx"
        let resourceDir = Bundle.main.resourcePath ?? ""

        // Look for model files: bundled in app first, then ~/.cache fallback
        let modelCandidates = [
            resourceDir + "/kokoro-v1.0.onnx",
            cacheDir + "/kokoro-v1.0.onnx",
        ]
        let voicesCandidates = [
            resourceDir + "/voices-v1.0.bin",
            cacheDir + "/voices-v1.0.bin",
        ]

        guard let modelPath = modelCandidates.first(where: { fm.fileExists(atPath: $0) }),
              let voicesPath = voicesCandidates.first(where: { fm.fileExists(atPath: $0) }) else {
            print("[VoiceManager] Kokoro model files not found (checked \(resourceDir) and \(cacheDir))")
            return
        }
        print("[VoiceManager] Model: \(modelPath)")
        print("[VoiceManager] Voices: \(voicesPath)")

        // The rules come with the package, and EspeakData deals with the one
        // piece of the old guesswork worth keeping: espeak-ng cannot open a
        // path with a space in it, and an app is quite likely to have one in
        // its name.
        guard let espeakPath = EspeakData.directory() else {
            print("[VoiceManager] espeak-ng-data is missing from the package")
            return
        }
        print("[VoiceManager] espeak-ng-data: \(espeakPath)")

        guard let engine = KokoroNative() else {
            print("[VoiceManager] Failed to initialize ONNX Runtime")
            return
        }

        guard engine.initEspeak(dataPath: espeakPath) else { return }
        guard engine.loadModel(path: modelPath) else { return }
        guard engine.loadVoices(path: voicesPath) else { return }

        self.kokoroEngine = engine
        print("[VoiceManager] Native Kokoro TTS ready")
    }

    private func loadVoices() {
        availableVoices = AVSpeechSynthesisVoice.speechVoices()
            .sorted { v1, v2 in
                if v1.language == v2.language {
                    return v1.name < v2.name
                }
                return v1.language < v2.language
            }
    }

    public var selectedVoice: AVSpeechSynthesisVoice? {
        availableVoices.first { $0.identifier == selectedVoiceIdentifier }
    }

    // MARK: - Speak

    public func speak(_ text: String) {
        print("[VoiceManager] speak() called, kokoroAvailable=\(kokoroAvailable), text=\(text.prefix(50))")
        stopSpeaking()

        if kokoroAvailable {
            speakWithKokoro(text)
        } else {
            print("[VoiceManager] Kokoro not available, using system voice")
            speakWithSystem(text)
        }
    }

    /// Speak a pronunciation, with a spelling to fall back on.
    ///
    /// `phonemes` is IPA and goes straight to Kokoro with no espeak in the
    /// way, which is the only way to say something espeak would get wrong --
    /// another language, an unusual name, or a MacinTalk phoneme string from
    /// 1986 read back into IPA. `text` is what the system voice says if
    /// Kokoro is not loaded, since `AVSpeechSynthesizer` has no comparable
    /// door; pass what the phonemes mean.
    public func speak(phonemes: String, text: String) {
        print("[VoiceManager] speak(phonemes:) called, kokoroAvailable=\(kokoroAvailable), phonemes=\(phonemes.prefix(50))")
        stopSpeaking()

        if kokoroAvailable {
            speakWithKokoro(phonemes: phonemes, text: text)
        } else {
            print("[VoiceManager] Kokoro not available, system voice cannot take phonemes")
            speakWithSystem(text)
        }
    }

    private func speakWithSystem(_ text: String) {
        let utterance = AVSpeechUtterance(string: text)
        if let voice = selectedVoice {
            utterance.voice = voice
        }
        utterance.rate = AVSpeechUtteranceDefaultSpeechRate
        utterance.pitchMultiplier = 1.0
        utterance.volume = 1.0
        synthesizer.speak(utterance)
    }

    private func speakWithKokoro(_ text: String) {
        guard let engine = kokoroEngine else { return }
        play(text, { engine.synthesize(text: text, voice: $0) })
    }

    private func speakWithKokoro(phonemes: String, text: String) {
        guard let engine = kokoroEngine else { return }
        play(text, { engine.synthesize(phonemes: phonemes, voice: $0) })
    }

    /// Run one synthesis off the main thread and play what comes back,
    /// falling back to the system voice speaking `text` if it does not.
    private func play(_ text: String, _ synthesize: @escaping (String) -> Data?) {
        kokoroSpeaking = true
        let voice = kokoroVoiceId

        DispatchQueue.global(qos: .userInitiated).async { [weak self] in
            guard let wavData = synthesize(voice) else {
                print("[VoiceManager] Native Kokoro synthesis failed, falling back to system")
                DispatchQueue.main.async {
                    self?.kokoroSpeaking = false
                    self?.speakWithSystem(text)
                }
                return
            }

            do {
                let player = try AVAudioPlayer(data: wavData)
                print("[VoiceManager] Playing native Kokoro audio: duration=\(player.duration)s")
                DispatchQueue.main.async {
                    self?.audioPlayer = player
                    player.play()
                    self?.pollPlaybackCompletion()
                }
            } catch {
                print("[VoiceManager] Failed to create audio player: \(error)")
                DispatchQueue.main.async {
                    self?.kokoroSpeaking = false
                    self?.speakWithSystem(text)
                }
            }
        }
    }

    private func pollPlaybackCompletion() {
        DispatchQueue.global(qos: .utility).async { [weak self] in
            while self?.audioPlayer?.isPlaying == true {
                Thread.sleep(forTimeInterval: 0.2)
            }
            DispatchQueue.main.async {
                self?.kokoroSpeaking = false
            }
        }
    }

    // MARK: - Stop

    public func stopSpeaking() {
        synthesizer.stopSpeaking(at: .immediate)
        audioPlayer?.stop()
        audioPlayer = nil
        kokoroSpeaking = false
    }

    public var isSpeaking: Bool {
        synthesizer.isSpeaking || kokoroSpeaking
    }
}
