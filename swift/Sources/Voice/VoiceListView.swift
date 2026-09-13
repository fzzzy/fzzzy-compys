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

                Button("Test Voice") {
                    voiceManager.speak(Self.testPhrase)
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
