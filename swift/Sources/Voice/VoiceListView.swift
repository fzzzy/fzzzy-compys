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
    /// What Test Voice says.
    ///
    /// Five strings lifted out of VMCO 1.5c, the Visual/Vocal MAUG
    /// Conferencing Utility -- a 1986 CompuServe program by Bob Perez that
    /// spoke what people typed through MacinTalk and drew their faces in
    /// nine expressions. It is the oldest ancestor either of these apps has,
    /// and it is on neither the Garden nor the Archive; these came out of a
    /// Mac SE disk image.
    ///
    /// The first four are its hidden replies -- it had a secret word, a
    /// Goodies window and a prize you claimed by EasyPlexing the author at
    /// 76003,102 -- and the last is what it says on the way out.
    ///
    /// They also happen to exercise everything that was wrong with the
    /// phonemiser: full stops that have to stay on their own words, and a
    /// question mark that used to fall off the end.
    public static let testPhrase =
        "Show your face. Only one. Barred from flight. Huh? "
        + "Click your heels to return."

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
