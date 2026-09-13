//
//  VoiceListView.swift
//  Voice
//
//  Created by Claude on 1/10/26.
//

import SwiftUI
import AVFoundation

public struct VoiceListView: View {
    @ObservedObject var voiceManager: VoiceManager
    @State private var searchText = ""

    /// The shared manager unless told otherwise, so that the common case is
    /// `VoiceListView()` and a test or a preview can still hand it one.
    /// Everything VMCO 1.5c says when you go looking.
    ///
    /// VMCO was the Visual/Vocal MAUG Conferencing Utility, Bob Perez, 1986:
    /// a CompuServe program that spoke what people typed through MacinTalk
    /// and drew their faces in nine expressions. It is the oldest ancestor
    /// either of these apps has, and it is on neither the Garden nor the
    /// Archive -- these came off a Mac SE disk image, read as MacRoman.
    ///
    /// Buried in it is a secret word, a Goodies window, and a prize you
    /// claimed by EasyPlexing the author at 76003,102. These are its
    /// replies, in the order you would meet them, verbatim but for the full
    /// stops added where a button label had none.
    public static let secretPhrases = [
        "Enter the secret word.",
        "Try this.",
        "Give it up.",
        "You win!",
        "Show your face.",
        "Only one.",
        "Buffalo Hotel.",
        "Barred from flight.",
        "Huh?",
        "Click your heels to exit.",
        "Click your heels to return.",
        "Dedicated to Scott Watson, who eats with the Buffalo "
            + "and sleeps with the Fishes.",
    ]

    /// A phrase VMCO stored as sound rather than as words.
    ///
    /// MacinTalk took either English or phonemes, and a program that wanted
    /// to be sure of a pronunciation stored the phonemes -- which is why a
    /// program full of talk contains no English at all. `macinTalk` is the
    /// string as it sits in the resource fork; `ipa` is that string read
    /// back by `~/srcnew/macintalk-decode --ipa`; `text` is what it means,
    /// for the system voice, which has no way to be told.
    public struct Pronunciation: Hashable, Sendable {
        public let text: String
        public let macinTalk: String
        public let ipa: String

        public init(text: String, macinTalk: String, ipa: String) {
            self.text = text
            self.macinTalk = macinTalk
            self.ipa = ipa
        }
    }

    /// The phrases VMCO wrote itself, spoken the way it spelled them.
    ///
    /// Half of the table is songs and is not here. These are the program's
    /// own lines, plus the two traditional ones, and they are the useful
    /// half anyway: they are what a 1986 author typed when he wanted a
    /// particular sound out of a synthesiser, so they carry stress marks
    /// ("dˈeɪ"), a deliberate mispronunciation of Macintosh,
    /// and in "tʌnzz" a doubled consonant no phonemiser would ever
    /// produce. Text could not ask for any of it.
    ///
    /// Kept beside `secretPhrases` rather than folded into it: these say
    /// the same kind of thing, but they go down a different road to the
    /// voice, and the point of having them is to exercise that road.
    public static let secretPronunciations: [Pronunciation] = [
        Pronunciation(
            text: "This is V M C.",
            macinTalk: "DHIHS IHZ VIY EHM SIY",
            ipa: "ðɪs ɪz viː ɛm siː."),
        Pronunciation(
            text: "Version one point two.",
            macinTalk: "VERZHAXN WAXN POYNT TUW",
            ipa: "vɜːʒən wən pɔɪnt tuː."),
        Pronunciation(
            text: "V M C O.",
            macinTalk: "VIY4 EHM SIY2 OW1",
            ipa: "vˈiː ɛm sˌiː ˈoʊ."),
        Pronunciation(
            text: "Welcome to Macintosh.",
            macinTalk: "WEH1LKAH1M TUX MAE4K INTAA1SH",
            ipa: "wˈɛlkˈʌm tʊ mˈæk Intˈɑːʃ."),
        Pronunciation(
            text: "Hope you've got everything backed up.",
            macinTalk: "/HOWP YUWV GAAT EHVRIY THIHNX BAEKD AXP",
            ipa: "hoʊp juːv ɡɑːt ɛvɹiː θɪŋ bækd əp."),
        Pronunciation(
            text: "There's an Al Davis who wants to speak to you.",
            macinTalk: "THEHRZ EHN AELX DEYVIHS /HUW WAANTS TUW SPIYK TUW YUW",
            ipa: "θɛɹz ɛn æl deɪvɪs huː wɑːnts tuː spiːk tuː juː."),
        Pronunciation(
            text: "I'll take mine without anchovies.",
            macinTalk: "AYL TEYK MAYN WIHDHAWT AE4NCHOWVIYZ",
            ipa: "aɪl teɪk maɪn wɪðaʊt ˈænʧoʊviːz."),
        Pronunciation(
            text: "And happy Flag Day.",
            macinTalk: "EHND /HAE1PIY FLAE4G DEY1",
            ipa: "ɛnd hˈæpiː flˈæɡ dˈeɪ."),
        Pronunciation(
            text: "And happy Groundhog Day.",
            macinTalk: "AEND /HAE1PIY GRAW5ND/HAA1G DEY1",
            ipa: "ænd hˈæpiː ɡɹˈaʊndhˈɑːɡ dˈeɪ."),
        Pronunciation(
            text: "And happy Labor Day.",
            macinTalk: "EHND /HAE4PIY LEY1BER DEY2",
            ipa: "ɛnd hˈæpiː lˈeɪbɜː dˌeɪ."),
        Pronunciation(
            text: "And happy Mother's Day.",
            macinTalk: "AEND /HAE1PIY MAH9DHERZ DEY1",
            ipa: "ænd hˈæpiː mˈʌðɜːz dˈeɪ."),
        Pronunciation(
            text: "Washington's real birthday.",
            macinTalk: "WAA2SHIHNX TAHNZZ RIY4AXL BER2THDEY",
            ipa: "wˌɑːʃɪŋ tʌnzz ɹˈiːəl bˌɜːθdeɪ."),
        Pronunciation(
            text: "But you should be in bed.",
            macinTalk: "BAHT YUW1 SHUHD BIY IHN BEH3D",
            ipa: "bʌt jˈuː ʃʊd biː ɪn bˈɛd."),
        Pronunciation(
            text: "Happy birthday to you.",
            macinTalk: "/HAEPIY BERTHDEY TUW4 YUW",
            ipa: "hæpiː bɜːθdeɪ tˈuː juː."),
        Pronunciation(
            text: "Fee fie foe fum.",
            macinTalk: "FIY FAY FOW FAXM",
            ipa: "fiː faɪ foʊ fəm."),
        Pronunciation(
            text: "He he ha ha ho ho ha ha.",
            macinTalk: "/HIY /HIY /HAA /HAA /HOW /HOW /HAA /HAA",
            ipa: "hiː hiː hɑː hɑː hoʊ hoʊ hɑː hɑː."),
    ]

    /// What Test Pronunciation says.
    public static let testPronunciation = Pronunciation(
        text: secretPronunciations.map(\.text).joined(separator: " "),
        macinTalk: secretPronunciations.map(\.macinTalk).joined(separator: " "),
        ipa: secretPronunciations.map(\.ipa).joined(separator: " "))

    /// What Test Voice says: the lot.
    ///
    /// Long enough to be worth listening to, and it exercises everything
    /// that was wrong with the phonemiser -- full stops that have to stay on
    /// their own words, an exclamation, and a question mark that used to
    /// fall off the end.
    public static let testPhrase = secretPhrases.joined(separator: " ")

    public init(voiceManager: VoiceManager = .shared) {
        self.voiceManager = voiceManager
    }

    var filteredVoices: [AVSpeechSynthesisVoice] {
        if searchText.isEmpty {
            return voiceManager.availableVoices
        }
        return voiceManager.availableVoices.filter { voice in
            voice.name.localizedCaseInsensitiveContains(searchText) ||
            voice.language.localizedCaseInsensitiveContains(searchText)
        }
    }

    var voicesByLanguage: [(String, [AVSpeechSynthesisVoice])] {
        let grouped = Dictionary(grouping: filteredVoices) { voice in
            Locale.current.localizedString(forIdentifier: voice.language) ?? voice.language
        }
        return grouped.sorted { $0.key < $1.key }
    }

    public var body: some View {
        VStack(spacing: 0) {
            // Header
            HStack {
                Text("Voice")
                    .font(.headline)
                Spacer()
                if voiceManager.isSpeaking {
                    Button("Stop") {
                        voiceManager.stopSpeaking()
                    }
                    .buttonStyle(.bordered)
                    .controlSize(.small)
                }
            }
            .padding(.horizontal, 12)
            .padding(.vertical, 8)
            .background(Color(nsColor: .windowBackgroundColor))

            Divider()

            if voiceManager.kokoroAvailable {
                kokoroVoiceList
            } else {
                systemVoiceList
            }

            Divider()

            // Test area
            VStack(spacing: 8) {
                if voiceManager.kokoroAvailable {
                    if let voice = KokoroVoice.all.first(where: { $0.id == voiceManager.kokoroVoiceId }) {
                        Text("\(voice.name) (\(voice.description))")
                            .font(.caption)
                            .foregroundColor(.secondary)
                    }
                } else if let voice = voiceManager.selectedVoice {
                    Text(voice.name)
                        .font(.caption)
                        .foregroundColor(.secondary)
                }

                HStack(spacing: 8) {
                    Button("Test Voice") {
                        voiceManager.speak(Self.testPhrase)
                    }
                    // Straight to the model in IPA, with no phonemiser in
                    // between -- which is the only way to hear what VMCO
                    // actually sounded like, and the only way to say
                    // anything espeak would get wrong.
                    Button("Test Pronunciation") {
                        voiceManager.speak(phonemes: Self.testPronunciation.ipa,
                                           text: Self.testPronunciation.text)
                    }
                    .disabled(!voiceManager.kokoroAvailable)
                    .help("Speaks VMCO's own phonemes as IPA. Kokoro only; "
                          + "the system voice cannot be told a pronunciation.")
                }
                .buttonStyle(.bordered)
            }
            .padding(12)
            .frame(maxWidth: .infinity)
            .background(Color(nsColor: .windowBackgroundColor))
        }
    }

    // MARK: - Kokoro Voice List

    var kokoroVoiceList: some View {
        List(selection: $voiceManager.kokoroVoiceId) {
            ForEach(KokoroVoice.grouped, id: \.0) { group, voices in
                Section(group) {
                    ForEach(voices) { voice in
                        KokoroVoiceRow(voice: voice, isSelected: voice.id == voiceManager.kokoroVoiceId)
                            .tag(voice.id)
                    }
                }
            }
        }
        .listStyle(.sidebar)
    }

    // MARK: - System Voice List

    var systemVoiceList: some View {
        VStack(spacing: 0) {
            TextField("Search voices...", text: $searchText)
                .textFieldStyle(.roundedBorder)
                .padding(.horizontal, 12)
                .padding(.vertical, 8)

            List(selection: $voiceManager.selectedVoiceIdentifier) {
                ForEach(voicesByLanguage, id: \.0) { language, voices in
                    Section(header: Text(language)) {
                        ForEach(voices, id: \.identifier) { voice in
                            VoiceRow(voice: voice, isSelected: voice.identifier == voiceManager.selectedVoiceIdentifier)
                                .tag(voice.identifier)
                        }
                    }
                }
            }
            .listStyle(.sidebar)
        }
    }
}

struct KokoroVoiceRow: View {
    let voice: KokoroVoice
    let isSelected: Bool

    var body: some View {
        HStack {
            VStack(alignment: .leading, spacing: 2) {
                Text(voice.name)
                    .fontWeight(isSelected ? .semibold : .regular)
                Text(voice.description)
                    .font(.caption2)
                    .foregroundColor(.secondary)
            }
            Spacer()
            if isSelected {
                Image(systemName: "checkmark")
                    .foregroundColor(.accentColor)
            }
        }
        .contentShape(Rectangle())
    }
}

struct VoiceRow: View {
    let voice: AVSpeechSynthesisVoice
    let isSelected: Bool

    var qualityLabel: String {
        switch voice.quality {
        case .enhanced:
            return "Enhanced"
        case .premium:
            return "Premium"
        default:
            return ""
        }
    }

    var body: some View {
        HStack {
            VStack(alignment: .leading, spacing: 2) {
                Text(voice.name)
                    .fontWeight(isSelected ? .semibold : .regular)

                if !qualityLabel.isEmpty {
                    Text(qualityLabel)
                        .font(.caption2)
                        .foregroundColor(.secondary)
                }
            }

            Spacer()

            if isSelected {
                Image(systemName: "checkmark")
                    .foregroundColor(.accentColor)
            }
        }
        .contentShape(Rectangle())
    }
}

#Preview {
    VoiceListView()
        .frame(width: 250, height: 500)
}
