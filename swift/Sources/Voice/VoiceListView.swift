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
    /// The last phrase Test Voice said, to show and to not say twice.
    @State private var spoken: Pronunciation?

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
    /// back by `~/srclab/vmco-macintalk/macintalk-decode --ipa`; `text` is what it means,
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

    /// VMCO's table, spoken the way it spelled it.
    ///
    /// Forty-one of the sixty-two it holds. What is missing is other
    /// people's songs -- Madonna, Dr. Seuss, the Beatles, Mister Rogers --
    /// and the handful of duplicates; the carols that remain are older than
    /// copyright. The addresses are where each sits in the disk image, so
    /// any of them can be looked up again.
    ///
    /// They are the best test material there is for this path, because a
    /// phonemiser could not be asked for any of it: stress marks where
    /// English would not put them ("dˈeɪ"), a deliberately mispronounced
    /// Macintosh, a doubled consonant in "tʌnzz" that is simply what the
    /// author typed, and ten or so that are not words at all -- gurgles,
    /// laughter, a scream with "chop chop" after it. Half of this cannot be
    /// spelled, which is the whole reason the phonemes were stored instead.
    ///
    /// Kept beside `secretPhrases` rather than folded into it: these say
    /// the same kind of thing, but they go down a different road to the
    /// voice, and the point of having them is to exercise that road.
    public static let secretPronunciations: [Pronunciation] = [
        // 0x363745d
        Pronunciation(
            text: "Forty niners.",
            macinTalk: "FOHR TIY NAY4N ERZ",
            ipa: "fɔːɹ tiː nˈaɪn ɜːz."),
        // 0x363772c
        Pronunciation(
            text: "eyeeeeeeeeeeeeeeeeeee chahp chahp dgdgdgdg eyeeeeeeeeeeeeeeeeeee sleyes sleyes dgdgdgdg eyeeeeeeeeeeeeeeeeeee maym maym dgdgdgdg",
            macinTalk: "AYIYIYIYIYIYIYIYIYIY CHAAP CHAAP DGDGDGDG AYIYIYIYIYIYIYIYIYIY SLAYS SLAYS DGDGDGDG AYIYIYIYIYIYIYIYIYIY MEYM MEYM DGDGDGDG",
            ipa: "aɪiːiːiːiːiːiːiːiːiː ʧɑːp ʧɑːp dɡdɡdɡdɡ aɪiːiːiːiːiːiːiːiːiː slaɪs slaɪs dɡdɡdɡdɡ aɪiːiːiːiːiːiːiːiːiː meɪm meɪm dɡdɡdɡdɡ"),
        // 0x36377ca
        Pronunciation(
            text: "There's an Al Davis who wants to speak to you.",
            macinTalk: "THEHRZ EHN AELX DEYVIHS /HUW WAANTS TUW SPIYK TUW YUW",
            ipa: "θɛɹz ɛn æl deɪvɪs huː wɑːnts tuː spiːk tuː juː."),
        // 0x3637898
        Pronunciation(
            text: "tisk tisk tisk dgdgdgdg",
            macinTalk: "TIHSK TIHSK TIHSK DGDGDGDG",
            ipa: "tɪsk tɪsk tɪsk dɡdɡdɡdɡ"),
        // 0x3637903
        Pronunciation(
            text: "I'll take mine without anchovies.",
            macinTalk: "AYL TEYK MAYN WIHDHAWT AE4NCHOWVIYZ",
            ipa: "aɪl teɪk maɪn wɪðaʊt ˈænʧoʊviːz."),
        // 0x3637a8e
        Pronunciation(
            text: "hee hee hah hah hoh hoh hah hah",
            macinTalk: "/HIY /HIY /HAA /HAA /HOW /HOW /HAA /HAA",
            ipa: "hiː hiː hɑː hɑː hoʊ hoʊ hɑː hɑː"),
        // 0x3637b89
        Pronunciation(
            text: "Melts in your mouth,",
            macinTalk: "MEHLTZ IHN YOHRX MAWTH",
            ipa: "mɛltz ɪn jɔːɹ maʊθ,"),
        // 0x3637ba1
        Pronunciation(
            text: "not in your hand.",
            macinTalk: "NAAT IHN YOHRX /HAEND",
            ipa: "nɑːt ɪn jɔːɹ hænd."),
        // 0x3637c2c
        Pronunciation(
            text: "jch jch jch jch",
            macinTalk: "JCH JCH JCH JCH",
            ipa: "ʤʧ ʤʧ ʤʧ ʤʧ"),
        // 0x3637c7d
        Pronunciation(
            text: "heech hch heyech hch heech hch heyech hch",
            macinTalk: "/HIYCH /HCH /HAYCH /HCH /HIYCH /HCH /HAYCH /HCH",
            ipa: "hiːʧ hʧ haɪʧ hʧ hiːʧ hʧ haɪʧ hʧ"),
        // 0x3637d05
        Pronunciation(
            text: "poop bzeyebzeye kichee kooch",
            macinTalk: "PUWP BZAYBZAY KIHCHIY KUWCH",
            ipa: "puːp bzaɪbzaɪ kɪʧiː kuːʧ"),
        // 0x3637da0
        Pronunciation(
            text: "eegool dreegul drazool droom",
            macinTalk: "IYGUHL DRIYGUL DRAEZUHL DRUHM",
            ipa: "iːɡʊl dɹiːɡəl dɹæzʊl dɹʊm"),
        // 0x3637dbf
        Pronunciation(
            text: "Time for this one to come home.",
            macinTalk: "TAYM FOHRX THIHS WUHN TUW KUHM /HOWM",
            ipa: "taɪm fɔːɹ θɪs wʊn tuː kʊm hoʊm."),
        // 0x3637e2f
        Pronunciation(
            text: "Deck the halls with boughs of",
            macinTalk: "THAX4 /HAALXZ WIHTH BAW3Z AX5V",
            ipa: "θˈə hɑːlz wɪθ bˈaʊz ˈəv"),
        // 0x3637e5a
        Pronunciation(
            text: "fa la la la la.",
            macinTalk: "FAA LAA LAA LAALAA",
            ipa: "fɑː lɑː lɑː lɑːlɑː."),
        // 0x3637e88
        Pronunciation(
            text: "Happy birthday to you.",
            macinTalk: "/HAEPIY BERTHDEY TUW4 YUW",
            ipa: "hæpiː bɜːθdeɪ tˈuː juː."),
        // 0x3637ebe
        Pronunciation(
            text: "Happy birthday dear Bozo.",
            macinTalk: "/HAEPIY BER5THDEY DIYR BOWZOW",
            ipa: "hæpiː bˈɜːθdeɪ diːɹ boʊzoʊ."),
        // 0x3637f26
        Pronunciation(
            text: "Jingle all the way,",
            macinTalk: "JIHNXGUL5 AOLX THAX WEY",
            ipa: "ʤɪŋɡˈəl ɔːl θə weɪ,"),
        // 0x3637f3f
        Pronunciation(
            text: "oh what fun it is to ride in.",
            macinTalk: "OW5 WAXT FAHN IHT IHZ TUW RAYD IHN",
            ipa: "ˈoʊ wət fʌn ɪt ɪz tuː ɹaɪd ɪn."),
        // 0x3637f8c
        Pronunciation(
            text: "This is V M C.",
            macinTalk: "DHIHS IHZ VIY EHM SIY",
            ipa: "ðɪs ɪz viː ɛm siː."),
        // 0x3637fb0
        Pronunciation(
            text: "Version one point two.",
            macinTalk: "VERZHAXN WAXN POYNT TUW",
            ipa: "vɜːʒən wən pɔɪnt tuː."),
        // 0x3638037
        Pronunciation(
            text: "huh huh huh huh hee hee hee hee hor hor hor hor hah hah hah hah",
            macinTalk: "/HAH /HAH /HAH /HAH /HIY /HIY /HIY /HIY /HOH /HOH /HOH /HOH /HAA /HAA /HAA /HAA",
            ipa: "hʌ hʌ hʌ hʌ hiː hiː hiː hiː hɔː hɔː hɔː hɔː hɑː hɑː hɑː hɑː"),
        // 0x363816b
        Pronunciation(
            text: "Hope you've got everything backed up.",
            macinTalk: "/HOWP YUWV GAAT EHVRIY THIHNX BAEKD AXP",
            ipa: "hoʊp juːv ɡɑːt ɛvɹiː θɪŋ bækd əp."),
        // 0x363845b
        Pronunciation(
            text: "whr whr whr whr whrohbbbbbbbnnnnzzz",
            macinTalk: "W/HR W/HR W/HR W/HR W/HROWBBBBBBBNNNNZZZ",
            ipa: "whɹ whɹ whɹ whɹ whɹoʊbbbbbbbnnnnzzz"),
        // 0x3638498
        Pronunciation(
            text: "tltltltltl dgdgdgdgdg tltltltl dgdgdgdgdg",
            macinTalk: "TLTLTLTLTL DGDGDGDGDG TLTLTLTL DGDGDGDGDG",
            ipa: "tltltltltl dɡdɡdɡdɡdɡ tltltltl dɡdɡdɡdɡdɡ"),
        // 0x36384cc
        Pronunciation(
            text: "khthkhthkhthkhthkhth dgdgdgdgdg khthkhthkhthkhthkhth dgdgdgdgdg spspsp chp chp chp chp",
            macinTalk: "/CDH/CDH/CDH/CDH/CDH DGDGDGDGDG /CDH/CDH/CDH/CDH/CDH DGDGDGDGDG SPSPSP CHP CHP CHP CHP",
            ipa: "xðxðxðxðxð dɡdɡdɡdɡdɡ xðxðxðxðxð dɡdɡdɡdɡdɡ spspsp ʧp ʧp ʧp ʧp"),
        // 0x363865e
        Pronunciation(
            text: "Version one point one.",
            macinTalk: "VERZHAXN WAXN POYNT WAXN",
            ipa: "vɜːʒən wən pɔɪnt wən."),
        // 0x36386b7
        Pronunciation(
            text: "hump hump hump hump eyeeeeeeeeeeeeeeeee eyeeeeeeeeeeeeeeeeeee",
            macinTalk: "/HAXMP /HAXMP /HAXMP /HAXMP AYIYIYIYIYIYIYIYIY AYIYIYIYIYIYIYIYIYIY",
            ipa: "həmp həmp həmp həmp aɪiːiːiːiːiːiːiːiː aɪiːiːiːiːiːiːiːiːiː"),
        // 0x3638772
        Pronunciation(
            text: "Money money more, money money more, money money.",
            macinTalk: "MAXNIY MAXNIY MOHRX MAXNIY MAXNIY MOHRX MAXNIY MAXNIY",
            ipa: "məniː məniː mɔːɹ məniː məniː mɔːɹ məniː məniː."),
        // 0x36387b0
        Pronunciation(
            text: "grgl khkh dgdgdg ngtl ngtl dgdgdg khkhkhkh hshhshhsh bzbzbzbzbzbz tltltltl",
            macinTalk: "GRGL /C/C DGDGDG NXTL NXTL DGDGDG /C/C/C/C /HSH/HSH/HSH BZBZBZBZBZBZ TLTLTLTL",
            ipa: "ɡɹɡl xx dɡdɡdɡ ŋtl ŋtl dɡdɡdɡ xxxx hʃhʃhʃ bzbzbzbzbzbz tltltltl"),
        // 0x363881a
        Pronunciation(
            text: "Fee fie foe fum.",
            macinTalk: "FIY FAY FOW FAXM",
            ipa: "fiː faɪ foʊ fəm."),
        // 0x36388b3
        Pronunciation(
            text: "ngngng rrg rrg tzhtzh",
            macinTalk: "NXNXNX RRG RRG TZHTZH",
            ipa: "ŋŋŋ ɹɹɡ ɹɹɡ tʒtʒ"),
        // 0x3638903
        Pronunciation(
            text: "kyzhkyzh rrg brrr mmmmmmmmm khkhkhkhkhgdgdgdgdgd",
            macinTalk: "KYZHKYZH RRG BRRR MMMMMMMMM /C/C/C/C/CGDGDGDGDGD",
            ipa: "kjʒkjʒ ɹɹɡ bɹɹɹ mmmmmmmmm xxxxxɡdɡdɡdɡdɡd"),
        // 0x3638cc8
        Pronunciation(
            text: "V M C O.",
            macinTalk: "VIY4 EHM SIY2 OW1",
            ipa: "vˈiː ɛm sˌiː ˈoʊ."),
        // 0x363afaf
        Pronunciation(
            text: "And happy Flag Day.",
            macinTalk: "EHND /HAE1PIY FLAE4G DEY1",
            ipa: "ɛnd hˈæpiː flˈæɡ dˈeɪ."),
        // 0x363b052
        Pronunciation(
            text: "Washington's real birthday.",
            macinTalk: "WAA2SHIHNX TAHNZZ RIY4AXL BER2THDEY",
            ipa: "wˌɑːʃɪŋ tʌnzz ɹˈiːəl bˌɜːθdeɪ."),
        // 0x363b0dc
        Pronunciation(
            text: "And happy Groundhog Day.",
            macinTalk: "AEND /HAE1PIY GRAW5ND/HAA1G DEY1",
            ipa: "ænd hˈæpiː ɡɹˈaʊndhˈɑːɡ dˈeɪ."),
        // 0x363b14a
        Pronunciation(
            text: "And happy Labor Day.",
            macinTalk: "EHND /HAE4PIY LEY1BER DEY2",
            ipa: "ɛnd hˈæpiː lˈeɪbɜː dˌeɪ."),
        // 0x363b18d
        Pronunciation(
            text: "And happy Mother's Day.",
            macinTalk: "AEND /HAE1PIY MAH9DHERZ DEY1",
            ipa: "ænd hˈæpiː mˈʌðɜːz dˈeɪ."),
        // 0x363b27c
        Pronunciation(
            text: "But you should be in bed.",
            macinTalk: "BAHT YUW1 SHUHD BIY IHN BEH3D",
            ipa: "bʌt jˈuː ʃʊd biː ɪn bˈɛd."),
        // 0x363b29e
        Pronunciation(
            text: "Welcome to Macintosh.",
            macinTalk: "WEH1LKAH1M TUX MAE4K INTAA1SH",
            ipa: "wˈɛlkˈʌm tʊ mˈæk Intˈɑːʃ."),
    ]

    /// The next one to say, which is never the one just said.
    ///
    /// Forty-one phrases and one button: picking at random is the only way
    /// to hear the table without a list to work down, and hearing the same
    /// one twice reads as a button that did not work.
    public static func pronunciation(after last: Pronunciation?) -> Pronunciation {
        let choices = secretPronunciations.filter { $0 != last }
        return choices.randomElement() ?? secretPronunciations[0]
    }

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

                // Straight to the model in IPA, with no phonemiser in
                // between -- which is the only way to hear what VMCO
                // actually sounded like, and the only way to say anything
                // espeak would get wrong. A different one every press; the
                // caption is there because half of them are noises, and a
                // noise with nothing beside it is indistinguishable from a
                // fault.
                Button("Test Voice") {
                    let next = Self.pronunciation(after: spoken)
                    spoken = next
                    voiceManager.speak(phonemes: next.ipa, text: next.text)
                }
                .buttonStyle(.bordered)

                if let spoken {
                    Text(spoken.text)
                        .font(.caption)
                        .foregroundColor(.secondary)
                        .lineLimit(1)
                        .truncationMode(.tail)
                        .help(spoken.macinTalk)
                }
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
