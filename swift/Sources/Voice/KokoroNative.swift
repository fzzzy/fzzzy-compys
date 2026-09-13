//
//  KokoroNative.swift
//  Voice
//
//  Native Kokoro TTS inference via ONNX Runtime + espeak-ng.
//  Eliminates the Python subprocess dependency.
//

import Foundation
import VoiceSupport
import AVFoundation

class KokoroNative {
    private var env: OpaquePointer?
    private var session: OpaquePointer?
    private let api: UnsafePointer<OrtApi>
    private var voices: [String: [Float]] = [:]
    private var espeakReady = false

    static let sampleRate: Int = 24000

    // MARK: - Vocab (from kokoro-onnx config.json)

    static let vocab: [Character: Int] = [
        ";": 1, ":": 2, ",": 3, ".": 4, "!": 5, "?": 6,
        "\u{2014}": 9,  // —
        "\u{2026}": 10, // …
        "\"": 11,
        "(": 12, ")": 13,
        "\u{201C}": 14, // "
        "\u{201D}": 15, // "
        " ": 16,
        "\u{0303}": 17, // combining tilde
        "\u{02A3}": 18, // ʣ
        "\u{02A5}": 19, // ʥ
        "\u{02A6}": 20, // ʦ
        "\u{02A8}": 21, // ʨ
        "\u{1D5D}": 22, // ᵝ
        "\u{AB67}": 23, // ꭧ
        "A": 24, "I": 25, "O": 31, "Q": 33, "S": 35, "T": 36, "W": 39, "Y": 41,
        "\u{1D4A}": 42, // ᵊ
        "a": 43, "b": 44, "c": 45, "d": 46, "e": 47, "f": 48,
        "h": 50, "i": 51, "j": 52, "k": 53, "l": 54, "m": 55,
        "n": 56, "o": 57, "p": 58, "q": 59, "r": 60, "s": 61,
        "t": 62, "u": 63, "v": 64, "w": 65, "x": 66, "y": 67, "z": 68,
        "\u{0251}": 69,  // ɑ
        "\u{0250}": 70,  // ɐ
        "\u{0252}": 71,  // ɒ
        "\u{00E6}": 72,  // æ
        "\u{03B2}": 75,  // β
        "\u{0254}": 76,  // ɔ
        "\u{0255}": 77,  // ɕ
        "\u{00E7}": 78,  // ç
        "\u{0256}": 80,  // ɖ
        "\u{00F0}": 81,  // ð
        "\u{02A4}": 82,  // ʤ
        "\u{0259}": 83,  // ə
        "\u{025A}": 85,  // ɚ
        "\u{025B}": 86,  // ɛ
        "\u{025C}": 87,  // ɜ
        "\u{025F}": 90,  // ɟ
        "\u{0261}": 92,  // ɡ
        "\u{0265}": 99,  // ɥ
        "\u{0268}": 101, // ɨ
        "\u{026A}": 102, // ɪ
        "\u{029D}": 103, // ʝ
        "\u{026F}": 110, // ɯ
        "\u{0270}": 111, // ɰ
        "\u{014B}": 112, // ŋ
        "\u{0273}": 113, // ɳ
        "\u{0272}": 114, // ɲ
        "\u{0274}": 115, // ɴ
        "\u{00F8}": 116, // ø
        "\u{0278}": 118, // ɸ
        "\u{03B8}": 119, // θ
        "\u{0153}": 120, // œ
        "\u{0279}": 123, // ɹ
        "\u{027E}": 125, // ɾ
        "\u{027B}": 126, // ɻ
        "\u{0281}": 128, // ʁ
        "\u{027D}": 129, // ɽ
        "\u{0282}": 130, // ʂ
        "\u{0283}": 131, // ʃ
        "\u{0288}": 132, // ʈ
        "\u{02A7}": 133, // ʧ
        "\u{028A}": 135, // ʊ
        "\u{028B}": 136, // ʋ
        "\u{028C}": 138, // ʌ
        "\u{0263}": 139, // ɣ
        "\u{0264}": 140, // ɤ
        "\u{03C7}": 142, // χ
        "\u{028E}": 143, // ʎ
        "\u{0292}": 147, // ʒ
        "\u{0294}": 148, // ʔ
        "\u{02C8}": 156, // ˈ primary stress
        "\u{02CC}": 157, // ˌ secondary stress
        "\u{02D0}": 158, // ː length
        "\u{02B0}": 162, // ʰ aspiration
        "\u{02B2}": 164, // ʲ palatalization
        "\u{2193}": 169, // ↓
        "\u{2192}": 171, // →
        "\u{2197}": 172, // ↗
        "\u{2198}": 173, // ↘
        "\u{1D7B}": 177, // ᵻ
    ]

    static let maxPhonemeLength = 510

    // MARK: - Init

    init?() {
        guard let apiBase = OrtGetApiBase() else {
            print("[KokoroNative] Failed to get ORT API base")
            return nil
        }
        guard let apiPtr = apiBase.pointee.GetApi(UInt32(ORT_API_VERSION)) else {
            print("[KokoroNative] Failed to get ORT API")
            return nil
        }
        self.api = apiPtr

        var envPtr: OpaquePointer?
        let status = api.pointee.CreateEnv(ORT_LOGGING_LEVEL_WARNING, "kokoro", &envPtr)
        if let status = status {
            let msg = api.pointee.GetErrorMessage(status).map { String(cString: $0) } ?? "unknown"
            print("[KokoroNative] CreateEnv failed: \(msg)")
            api.pointee.ReleaseStatus(status)
            return nil
        }
        self.env = envPtr
    }

    // MARK: - Load Model

    func loadModel(path: String) -> Bool {
        var sessionOpts: OpaquePointer?
        let optsStatus = api.pointee.CreateSessionOptions(&sessionOpts)
        if let optsStatus = optsStatus {
            let msg = api.pointee.GetErrorMessage(optsStatus).map { String(cString: $0) } ?? "unknown"
            print("[KokoroNative] CreateSessionOptions failed: \(msg)")
            api.pointee.ReleaseStatus(optsStatus)
            return false
        }
        _ = api.pointee.SetIntraOpNumThreads(sessionOpts, 4)

        let startTime = CFAbsoluteTimeGetCurrent()
        var sess: OpaquePointer?
        let sessStatus = api.pointee.CreateSession(env, path, sessionOpts, &sess)
        api.pointee.ReleaseSessionOptions(sessionOpts)

        if let sessStatus = sessStatus {
            let msg = api.pointee.GetErrorMessage(sessStatus).map { String(cString: $0) } ?? "unknown"
            print("[KokoroNative] CreateSession failed: \(msg)")
            api.pointee.ReleaseStatus(sessStatus)
            return false
        }
        self.session = sess
        let elapsed = CFAbsoluteTimeGetCurrent() - startTime
        print("[KokoroNative] Model loaded in \(String(format: "%.2f", elapsed))s")
        return true
    }

    // MARK: - espeak-ng Init

    func initEspeak(dataPath: String) -> Bool {
        let result = espeak_Initialize(AUDIO_OUTPUT_RETRIEVAL, 0, dataPath, 0)
        if result <= 0 {
            print("[KokoroNative] espeak_Initialize failed: \(result)")
            return false
        }
        let voiceErr = espeak_SetVoiceByName("en-us")
        if voiceErr.rawValue != 0 {
            print("[KokoroNative] espeak_SetVoiceByName failed: \(voiceErr.rawValue)")
            return false
        }
        espeakReady = true
        print("[KokoroNative] espeak-ng initialized (sample rate: \(result))")
        return true
    }

    // MARK: - Phonemize

    /// Text to phonemes, with the punctuation still where it was.
    ///
    /// Kokoro reads punctuation for intonation, so where a mark lands is
    /// where a sentence ends, a question rises or a clause pauses. This used
    /// to phonemise the whole text and then zip espeak's output words against
    /// the input's by index -- which drifts, because espeak merges words:
    /// "of the" comes back as one. Every mark after a merge landed a word
    /// late and the last one fell off the end, so "This is a test of the
    /// selected voice. How does it sound?" was spoken as "... selected voice
    /// how. does it sound" -- with no question at all.
    ///
    /// So the text between marks is phonemised a piece at a time and the
    /// marks are put back between the pieces. espeak still sees whole
    /// clauses, and nothing has to be realigned afterwards because nothing
    /// was taken apart.
    func phonemize(_ text: String) -> String {
        guard espeakReady else { return "" }

        let punctuation = Set<Character>([";", ":", ",", ".", "!", "?",
                                          "\u{2014}", "\u{2026}", "\"",
                                          "(", ")", "\u{201C}", "\u{201D}"])

        var result = ""
        var pending = ""

        func flushPending() {
            let clause = pending.trimmingCharacters(in: .whitespaces)
            pending = ""
            guard !clause.isEmpty else { return }
            let spoken = espeakPhonemes(clause).trimmingCharacters(in: .whitespaces)
            guard !spoken.isEmpty else { return }
            if !result.isEmpty && !result.hasSuffix(" ") { result += " " }
            result += spoken
        }

        for character in text {
            if punctuation.contains(character) {
                flushPending()
                result.append(character)
            } else {
                pending.append(character)
            }
        }
        flushPending()

        // Anything the model has no token for cannot be sent to it.
        result = String(result.filter { Self.vocab[$0] != nil })
        return result.trimmingCharacters(in: .whitespaces)
    }

    private func espeakPhonemes(_ text: String) -> String {
        var phonemes = ""
        text.withCString { cStr in
            var ptr: UnsafeRawPointer? = UnsafeRawPointer(cStr)
            // phonememode 0x03 = IPA (bit1) + stress marks (bit0)
            while ptr != nil {
                guard let result = espeak_TextToPhonemes(&ptr, 0, 0x03) else { break }
                let word = String(cString: result)
                if word.isEmpty { break }
                if !phonemes.isEmpty { phonemes += " " }
                phonemes += word
            }
        }
        return phonemes
    }

    // MARK: - Tokenize

    func tokenize(_ phonemes: String) -> [Int64] {
        var tokens: [Int64] = [0] // pad token at start
        for ch in phonemes {
            if let id = Self.vocab[ch] {
                tokens.append(Int64(id))
            }
        }
        tokens.append(0) // pad token at end
        return tokens
    }

    // MARK: - Load Voices

    func loadVoices(path: String) -> Bool {
        // voices-v1.0.bin is a numpy .npz file
        // Format: { "voice_name": ndarray of shape [511, 256] float32 }
        guard let data = try? Data(contentsOf: URL(fileURLWithPath: path)) else {
            print("[KokoroNative] Failed to read voices file")
            return false
        }

        voices = parseNpzFile(data)
        print("[KokoroNative] Loaded \(voices.count) voices: \(voices.keys.sorted().joined(separator: ", "))")
        return !voices.isEmpty
    }

    /// Get the style vector for a voice at a given token length
    func getStyleVector(voice: String, tokenCount: Int) -> [Float]? {
        guard let voiceData = voices[voice] else {
            print("[KokoroNative] Voice '\(voice)' not found")
            return nil
        }
        // Voice data is [511][256], flattened. Index by token count.
        let styleDim = 256
        let idx = min(tokenCount, 510) // clamp to max
        let start = idx * styleDim
        let end = start + styleDim
        guard end <= voiceData.count else {
            print("[KokoroNative] Style index out of range: \(end) > \(voiceData.count)")
            return nil
        }
        return Array(voiceData[start..<end])
    }

    // MARK: - NPZ Parser

    private func parseNpzFile(_ data: Data) -> [String: [Float]] {
        // NPZ is a ZIP archive of .npy files
        // Use central directory (at end of file) since local headers may use data descriptors
        var result: [String: [Float]] = [:]

        // Find end-of-central-directory record (PK\x05\x06)
        var eocdOffset = -1
        for i in stride(from: data.count - 22, through: max(0, data.count - 65557), by: -1) {
            if data[i] == 0x50 && data[i+1] == 0x4B && data[i+2] == 0x05 && data[i+3] == 0x06 {
                eocdOffset = i
                break
            }
        }
        guard eocdOffset >= 0 else {
            print("[KokoroNative] No EOCD record found in NPZ")
            return result
        }

        let cdOffset = Int(data.loadLE(UInt32.self, at: eocdOffset + 16))
        let entryCount = Int(data.loadLE(UInt16.self, at: eocdOffset + 10))

        // Parse central directory entries
        var offset = cdOffset
        for _ in 0..<entryCount {
            guard offset + 46 <= data.count else { break }
            // Central directory signature: PK\x01\x02
            guard data[offset] == 0x50 && data[offset+1] == 0x4B &&
                  data[offset+2] == 0x01 && data[offset+3] == 0x02 else { break }

            let compMethod = data.loadLE(UInt16.self, at: offset + 10)
            let uncompSize = Int(data.loadLE(UInt32.self, at: offset + 24))
            let nameLen = Int(data.loadLE(UInt16.self, at: offset + 28))
            let extraLen = Int(data.loadLE(UInt16.self, at: offset + 30))
            let commentLen = Int(data.loadLE(UInt16.self, at: offset + 32))
            let localHeaderOffset = Int(data.loadLE(UInt32.self, at: offset + 42))

            let nameStart = offset + 46
            let fileName = String(data: data[nameStart..<nameStart+nameLen], encoding: .utf8) ?? ""

            offset = nameStart + nameLen + extraLen + commentLen

            guard compMethod == 0, fileName.hasSuffix(".npy") else { continue }

            // Find actual data start from local file header
            let localNameLen = Int(data.loadLE(UInt16.self, at: localHeaderOffset + 26))
            let localExtraLen = Int(data.loadLE(UInt16.self, at: localHeaderOffset + 28))
            let dataStart = localHeaderOffset + 30 + localNameLen + localExtraLen

            let voiceName = String(fileName.dropLast(4))
            let fileData = Data(data[dataStart..<dataStart+uncompSize])
            if let floats = parseNpyData(fileData) {
                result[voiceName] = floats
            }
        }

        return result
    }

    private func parseNpyData(_ data: Data) -> [Float]? {
        // NPY format: magic \x93NUMPY + version + header_len + header + data
        guard data.count >= 10 else { return nil }
        guard data[0] == 0x93, data[1] == 0x4E else { return nil } // \x93N

        let majorVersion = data[6]
        let headerLen: Int
        if majorVersion == 1 {
            headerLen = Int(data.loadLE(UInt16.self, at: 8))
        } else {
            headerLen = Int(data.loadLE(UInt32.self, at: 8))
        }

        let headerStart = majorVersion == 1 ? 10 : 12
        let dataStart = headerStart + headerLen

        // Read float32 values
        let floatCount = (data.count - dataStart) / 4
        var floats = [Float](repeating: 0, count: floatCount)
        for i in 0..<floatCount {
            floats[i] = data.loadLE(Float.self, at: dataStart + i * 4)
        }
        return floats
    }

    // MARK: - Inference

    func synthesize(text: String, voice: String = "af_heart", speed: Float = 1.0) -> Data? {
        guard session != nil else {
            print("[KokoroNative] No model loaded")
            return nil
        }

        let startTime = CFAbsoluteTimeGetCurrent()

        // Check if text fits in a single chunk
        let phonemes = phonemize(text)
        guard !phonemes.isEmpty else {
            print("[KokoroNative] Phonemization produced empty result")
            return nil
        }

        if phonemes.count <= Self.maxPhonemeLength {
            // Single chunk — use fast path
            return synthesizeChunk(phonemes: phonemes, voice: voice, speed: speed, startTime: startTime)
        }

        // Long text — as few chunks as the model will take
        print("[KokoroNative] Text too long (\(phonemes.count) phonemes), splitting into chunks")
        return render(chunkPlan(text), voice: voice, speed: speed, startTime: startTime)
    }

    /// Speak a pronunciation rather than a spelling.
    ///
    /// The model never sees text: espeak turns words into IPA and the IPA is
    /// what is tokenised. So anything that can produce IPA can reach the
    /// voice directly, and this is the door -- for a language espeak does
    /// not have, a name it says wrongly, or a 1985 MacinTalk phoneme string
    /// decoded back into IPA, which is what put it here. Characters outside
    /// `vocab` are dropped by `tokenize`, the same as they are on the espeak
    /// path; nothing needs validating first.
    func synthesize(phonemes: String, voice: String = "af_heart", speed: Float = 1.0) -> Data? {
        guard session != nil else {
            print("[KokoroNative] No model loaded")
            return nil
        }
        guard !phonemes.isEmpty else {
            print("[KokoroNative] Empty phonemes")
            return nil
        }

        let startTime = CFAbsoluteTimeGetCurrent()

        if phonemes.count <= Self.maxPhonemeLength {
            return synthesizeChunk(phonemes: phonemes, voice: voice, speed: speed, startTime: startTime)
        }

        print("[KokoroNative] Phonemes too long (\(phonemes.count)), splitting into chunks")
        return render(phonemeChunkPlan(phonemes), voice: voice, speed: speed, startTime: startTime)
    }

    /// Synthesise a plan and join it, whichever plan made it.
    private func render(_ chunks: [String], voice: String, speed: Float, startTime: CFAbsoluteTime) -> Data? {
        var allPCM = [Int16]()

        for chunk in chunks {
            guard let pcm = synthesizeChunkPCM(phonemes: chunk, voice: voice, speed: speed) else {
                continue
            }
            allPCM.append(contentsOf: pcm)
        }

        guard !allPCM.isEmpty else {
            print("[KokoroNative] All chunks failed")
            return nil
        }

        let totalTime = CFAbsoluteTimeGetCurrent() - startTime
        let audioDuration = Double(allPCM.count) / Double(Self.sampleRate)
        print("[KokoroNative] Long synthesis done: \(chunks.count) chunks, total=\(String(format: "%.3f", totalTime))s audio=\(String(format: "%.1f", audioDuration))s")

        return pcmToWAV(allPCM, sampleRate: Self.sampleRate)
    }

    /// How long text is divided for the model, as phonemes.
    ///
    /// Sentences are packed until the next one would not fit, rather than
    /// each being a chunk of its own. That is where the stilted delivery came
    /// from: a chunk is synthesised in isolation, so it gets the falling
    /// intonation of something that has finished, and six short sentences in
    /// a row came out as six separate pronouncements when all six fit in one
    /// pass. The limit itself is the model's -- 510 tokens of input -- and is
    /// not negotiable; how much is wasted under it was.
    ///
    /// Internal rather than private so it can be tested: what this returns
    /// can be asserted about, where the audio it leads to cannot.
    func chunkPlan(_ text: String) -> [String] {
        var chunks: [String] = []
        var current = ""

        for sentence in splitIntoSentences(text) {
            let phonemes = phonemize(sentence)
            if phonemes.isEmpty { continue }
            if phonemes.count > Self.maxPhonemeLength {
                // One sentence over the limit on its own. Still skipped, as
                // before -- splitting mid-sentence would sound worse than
                // the gap, and a sentence this long is a paragraph without
                // full stops.
                print("[KokoroNative] Skipping oversized sentence (\(phonemes.count) phonemes)")
                continue
            }
            if !current.isEmpty && current.count + 1 + phonemes.count > Self.maxPhonemeLength {
                chunks.append(current)
                current = ""
            }
            current += current.isEmpty ? phonemes : " " + phonemes
        }
        if !current.isEmpty { chunks.append(current) }
        return chunks
    }

    /// The same packing for phonemes that arrived already phonemised.
    ///
    /// There are no sentences to pack here -- punctuation may not even be
    /// present -- so the unit is a word, and a word is what lies between
    /// spaces. A single word over the limit is dropped rather than cut, for
    /// the reason `chunkPlan` drops a sentence: a seam inside one would be
    /// heard, and nothing that long is a word.
    ///
    /// Internal so it can be tested; see `chunkPlan`.
    func phonemeChunkPlan(_ phonemes: String) -> [String] {
        var chunks: [String] = []
        var current = ""

        for word in phonemes.split(separator: " ") {
            if word.count > Self.maxPhonemeLength {
                print("[KokoroNative] Skipping oversized phoneme run (\(word.count))")
                continue
            }
            if !current.isEmpty && current.count + 1 + word.count > Self.maxPhonemeLength {
                chunks.append(current)
                current = ""
            }
            current += current.isEmpty ? String(word) : " " + word
        }
        if !current.isEmpty { chunks.append(current) }
        return chunks
    }

    private func splitIntoSentences(_ text: String) -> [String] {
        // Split on sentence-ending punctuation, keeping the punctuation with the sentence
        var sentences = [String]()
        var current = ""
        for char in text {
            current.append(char)
            if char == "." || char == "!" || char == "?" {
                let trimmed = current.trimmingCharacters(in: .whitespaces)
                if !trimmed.isEmpty { sentences.append(trimmed) }
                current = ""
            }
        }
        let trimmed = current.trimmingCharacters(in: .whitespaces)
        if !trimmed.isEmpty { sentences.append(trimmed) }
        return sentences
    }

    /// Synthesize a single chunk and return WAV data
    private func synthesizeChunk(phonemes: String, voice: String, speed: Float, startTime: CFAbsoluteTime) -> Data? {
        guard let pcm = synthesizeChunkPCM(phonemes: phonemes, voice: voice, speed: speed) else {
            return nil
        }
        let totalTime = CFAbsoluteTimeGetCurrent() - startTime
        let audioDuration = Double(pcm.count) / Double(Self.sampleRate)
        print("[KokoroNative] Done: total=\(String(format: "%.3f", totalTime))s audio=\(String(format: "%.1f", audioDuration))s")
        return pcmToWAV(pcm, sampleRate: Self.sampleRate)
    }

    /// Synthesize a single chunk and return raw PCM Int16 samples
    private func synthesizeChunkPCM(phonemes: String, voice: String, speed: Float) -> [Int16]? {
        print("[KokoroNative] Phonemes (\(phonemes.count)): \(phonemes.prefix(80))")

        // Step 2: Tokenize
        var tokens = tokenize(phonemes)
        let tokenCount = tokens.count - 2 // exclude pad tokens

        // Step 3: Get voice style
        guard var style = getStyleVector(voice: voice, tokenCount: tokenCount) else {
            return nil
        }

        // Step 4: Run inference

        // Create input tensors
        // tokens: shape [1, seq_len], type int64
        let seqLen = tokens.count
        var tokenShape: [Int64] = [1, Int64(seqLen)]
        var tokenTensor: OpaquePointer?
        let memInfo = getMemoryInfo()
        defer { api.pointee.ReleaseMemoryInfo(memInfo) }

        var tokenStatus = api.pointee.CreateTensorWithDataAsOrtValue(
            memInfo,
            &tokens, tokens.count * MemoryLayout<Int64>.size,
            &tokenShape, 2,
            ONNX_TENSOR_ELEMENT_DATA_TYPE_INT64,
            &tokenTensor
        )
        if let tokenStatus = tokenStatus {
            let msg = api.pointee.GetErrorMessage(tokenStatus).map { String(cString: $0) } ?? "unknown"
            print("[KokoroNative] CreateTensor(tokens) failed: \(msg)")
            api.pointee.ReleaseStatus(tokenStatus)
            return nil
        }

        // style: shape [1, 256], type float32
        var styleShape: [Int64] = [1, 256]
        var styleTensor: OpaquePointer?
        tokenStatus = api.pointee.CreateTensorWithDataAsOrtValue(
            memInfo,
            &style, style.count * MemoryLayout<Float>.size,
            &styleShape, 2,
            ONNX_TENSOR_ELEMENT_DATA_TYPE_FLOAT,
            &styleTensor
        )
        if let tokenStatus = tokenStatus {
            let msg = api.pointee.GetErrorMessage(tokenStatus).map { String(cString: $0) } ?? "unknown"
            print("[KokoroNative] CreateTensor(style) failed: \(msg)")
            api.pointee.ReleaseStatus(tokenStatus)
            return nil
        }

        // speed: shape [1], type float32
        var speedVal: [Float] = [speed]
        var speedShape: [Int64] = [1]
        var speedTensor: OpaquePointer?
        tokenStatus = api.pointee.CreateTensorWithDataAsOrtValue(
            memInfo,
            &speedVal, MemoryLayout<Float>.size,
            &speedShape, 1,
            ONNX_TENSOR_ELEMENT_DATA_TYPE_FLOAT,
            &speedTensor
        )
        if let tokenStatus = tokenStatus {
            let msg = api.pointee.GetErrorMessage(tokenStatus).map { String(cString: $0) } ?? "unknown"
            print("[KokoroNative] CreateTensor(speed) failed: \(msg)")
            api.pointee.ReleaseStatus(tokenStatus)
            return nil
        }

        // Run session
        let inputNames = ["tokens", "style", "speed"]
        let outputNames = ["audio"]
        var inputs = [tokenTensor, styleTensor, speedTensor]
        var outputs: [OpaquePointer?] = [nil]

        let inferenceStart = CFAbsoluteTimeGetCurrent()

        let runStatus = inputNames.withCStringArray { inputPtrs in
            outputNames.withCStringArray { outputPtrs in
                api.pointee.Run(
                    session, nil,
                    inputPtrs, &inputs, 3,
                    outputPtrs, 1, &outputs
                )
            }
        }

        // Release input tensors
        if let t = tokenTensor { api.pointee.ReleaseValue(t) }
        if let t = styleTensor { api.pointee.ReleaseValue(t) }
        if let t = speedTensor { api.pointee.ReleaseValue(t) }

        if let runStatus = runStatus {
            let msg = api.pointee.GetErrorMessage(runStatus).map { String(cString: $0) } ?? "unknown"
            print("[KokoroNative] Run failed: \(msg)")
            api.pointee.ReleaseStatus(runStatus)
            return nil
        }

        // Extract audio output
        guard let outputTensor = outputs[0] else {
            print("[KokoroNative] No output tensor")
            return nil
        }
        defer { api.pointee.ReleaseValue(outputTensor) }

        var outputData: UnsafeMutableRawPointer?
        _ = api.pointee.GetTensorMutableData(outputTensor, &outputData)

        // Get output shape to know the audio length
        var typeInfo: OpaquePointer?
        _ = api.pointee.GetTensorTypeAndShape(outputTensor, &typeInfo)
        var dimCount: Int = 0
        _ = api.pointee.GetDimensionsCount(typeInfo, &dimCount)
        var dims = [Int64](repeating: 0, count: dimCount)
        _ = api.pointee.GetDimensions(typeInfo, &dims, dimCount)
        api.pointee.ReleaseTensorTypeAndShapeInfo(typeInfo)

        let sampleCount = dims.reduce(1, *) // total samples
        print("[KokoroNative] Output shape: \(dims), samples: \(sampleCount)")

        guard let audioPtr = outputData?.assumingMemoryBound(to: Float.self) else {
            print("[KokoroNative] Failed to get audio data pointer")
            return nil
        }

        // Convert float32 [-1, 1] to int16 PCM
        let count = Int(sampleCount)
        var pcm = [Int16](repeating: 0, count: count)
        for i in 0..<count {
            let sample = max(-1.0, min(1.0, audioPtr[i]))
            pcm[i] = Int16(sample * 32767.0)
        }

        let inferenceTime2 = CFAbsoluteTimeGetCurrent() - inferenceStart
        print("[KokoroNative] Chunk: \(phonemes.count) phonemes, \(count) samples, inference=\(String(format: "%.3f", inferenceTime2))s")

        return pcm
    }

    // MARK: - WAV Encoding

    private func pcmToWAV(_ pcm: [Int16], sampleRate: Int) -> Data {
        var data = Data()
        let dataSize = pcm.count * 2 // 16-bit samples
        let fileSize = 36 + dataSize

        // RIFF header
        data.append(contentsOf: [0x52, 0x49, 0x46, 0x46]) // "RIFF"
        data.appendLE(UInt32(fileSize))
        data.append(contentsOf: [0x57, 0x41, 0x56, 0x45]) // "WAVE"

        // fmt chunk
        data.append(contentsOf: [0x66, 0x6D, 0x74, 0x20]) // "fmt "
        data.appendLE(UInt32(16))        // chunk size
        data.appendLE(UInt16(1))         // PCM format
        data.appendLE(UInt16(1))         // mono
        data.appendLE(UInt32(sampleRate))
        data.appendLE(UInt32(sampleRate * 2)) // byte rate
        data.appendLE(UInt16(2))         // block align
        data.appendLE(UInt16(16))        // bits per sample

        // data chunk
        data.append(contentsOf: [0x64, 0x61, 0x74, 0x61]) // "data"
        data.appendLE(UInt32(dataSize))
        pcm.withUnsafeBufferPointer { buf in
            data.append(UnsafeBufferPointer(
                start: UnsafeRawPointer(buf.baseAddress!).assumingMemoryBound(to: UInt8.self),
                count: dataSize
            ))
        }

        return data
    }

    // MARK: - ORT Helpers

    private func getDefaultAllocator() -> UnsafeMutablePointer<OrtAllocator>? {
        var allocator: UnsafeMutablePointer<OrtAllocator>?
        _ = api.pointee.GetAllocatorWithDefaultOptions(&allocator)
        return allocator
    }

    private func getMemoryInfo() -> OpaquePointer? {
        var memInfo: OpaquePointer?
        _ = api.pointee.CreateCpuMemoryInfo(OrtArenaAllocator, OrtMemTypeDefault, &memInfo)
        return memInfo
    }

    deinit {
        if let session = session { api.pointee.ReleaseSession(session) }
        if let env = env { api.pointee.ReleaseEnv(env) }
        if espeakReady { espeak_Terminate() }
    }

    // MARK: - Test

    static func test() {
        print("[KokoroNative] === Full Pipeline Test ===")
        guard let kokoro = KokoroNative() else {
            print("[KokoroNative] Failed to initialize ORT")
            return
        }

        let cacheDir = NSHomeDirectory() + "/.cache/kokoro-onnx"
        let modelPath = cacheDir + "/kokoro-v1.0.onnx"
        let voicesPath = cacheDir + "/voices-v1.0.bin"

        // The rules come with the package now, rather than from the app
        // bundle or from whichever Python happened to be installed.
        guard let espeakBase = EspeakData.directory() else {
            print("[KokoroNative] espeak-ng-data not found")
            return
        }

        guard kokoro.initEspeak(dataPath: espeakBase) else { return }
        guard kokoro.loadModel(path: modelPath) else { return }
        guard kokoro.loadVoices(path: voicesPath) else { return }

        // Test phonemization
        let phonemes = kokoro.phonemize("Hello! This is a test of native speech.")
        print("[KokoroNative] Phonemes: \(phonemes)")
        let tokens = kokoro.tokenize(phonemes)
        print("[KokoroNative] Tokens (\(tokens.count)): \(tokens)")

        // Test synthesis
        if let wavData = kokoro.synthesize(text: "Hello! This is native Kokoro running entirely in Swift.") {
            let tmpPath = "/tmp/kokoro_native_test.wav"
            try? wavData.write(to: URL(fileURLWithPath: tmpPath))
            print("[KokoroNative] WAV written to \(tmpPath) (\(wavData.count) bytes)")
            print("[KokoroNative] Play with: afplay \(tmpPath)")
        }

        print("[KokoroNative] === Test Complete ===")
    }
}

// MARK: - Data Extensions

private extension Data {
    func loadLE<T: FixedWidthInteger>(_ type: T.Type, at offset: Int) -> T {
        var value: T = 0
        let size = MemoryLayout<T>.size
        guard offset + size <= self.count else { return 0 }
        _ = Swift.withUnsafeMutableBytes(of: &value) { ptr in
            self.copyBytes(to: ptr, from: offset..<offset+size)
        }
        return T(littleEndian: value)
    }

    func loadLE(_ type: Float.Type, at offset: Int) -> Float {
        var value: Float = 0
        let size = MemoryLayout<Float>.size
        guard offset + size <= self.count else { return 0 }
        _ = Swift.withUnsafeMutableBytes(of: &value) { ptr in
            self.copyBytes(to: ptr, from: offset..<offset+size)
        }
        return value
    }

    mutating func appendLE<T: FixedWidthInteger>(_ value: T) {
        var le = value.littleEndian
        Swift.withUnsafeBytes(of: &le) { self.append(contentsOf: $0) }
    }
}

// MARK: - String Array Helper

private extension Array where Element == String {
    func withCStringArray<R>(_ body: (UnsafePointer<UnsafePointer<CChar>?>) -> R) -> R {
        let cStrings = self.map { strdup($0) }
        defer { cStrings.forEach { free($0) } }
        return cStrings.withUnsafeBufferPointer { buf in
            buf.baseAddress!.withMemoryRebound(to: UnsafePointer<CChar>?.self, capacity: cStrings.count) { ptr in
                body(ptr)
            }
        }
    }
}
