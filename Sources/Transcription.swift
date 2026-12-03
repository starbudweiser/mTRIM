// mTRIM — transcription 100 % locale : moteur Apple sur l'appareil (défaut) + Whisper local optionnel.
import Foundation
import Speech

struct TranscriptWord: Identifiable, Sendable, Equatable {
    let id: UUID
    var text: String
    var start: Double
    var end: Double

    init(id: UUID = UUID(), text: String, start: Double, end: Double) {
        self.id = id; self.text = text; self.start = start; self.end = end
    }
}

enum TranscriptionEngine: String, CaseIterable, Identifiable {
    case apple
    case whisper
    var id: String { rawValue }
}

enum TranscriptionError: LocalizedError {
    case noAudio
    case ffmpegMissing
    case speechDenied
    case onDeviceUnavailable
    case whisperMissing
    case whisperModelMissing
    case failed(String)

    var errorDescription: String? {
        switch self {
        case .noAudio: return L.t("err.noAudio")
        case .ffmpegMissing: return L.t("err.ffmpegMissing")
        case .speechDenied: return L.t("err.speechDenied")
        case .onDeviceUnavailable: return L.t("err.onDeviceUnavailable")
        case .whisperMissing: return L.t("err.whisperMissing")
        case .whisperModelMissing: return L.t("err.whisperModelMissing")
        case .failed(let s): return s
        }
    }
}

enum LocalTranscriber {
    /// Emplacement standard du modèle Whisper local (téléchargé à la demande dans Réglages).
    static var whisperModelsDir: URL {
        let appSup = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask).first!
        return appSup.appendingPathComponent("mTRIM/Models", isDirectory: true)
    }

    static var defaultWhisperModelURL: URL {
        whisperModelsDir.appendingPathComponent("ggml-large-v3-turbo-q5_0.bin")
    }

    static var hasWhisperModel: Bool {
        FileManager.default.fileExists(atPath: defaultWhisperModelURL.path)
    }

    static func transcribe(
        info: MediaInfo,
        engine: TranscriptionEngine,
        localeIdentifier: String,
        cancel: CancelToken? = nil,
        progress: @escaping @Sendable (Double) -> Void
    ) async throws -> [TranscriptWord] {
        guard info.audio != nil else { throw TranscriptionError.noAudio }
        switch engine {
        case .apple:
            return try await transcribeAppleOnDevice(info: info, localeIdentifier: localeIdentifier, cancel: cancel, progress: progress)
        case .whisper:
            return try await transcribeWhisperLocal(info: info, localeIdentifier: localeIdentifier, cancel: cancel, progress: progress)
        }
    }

    /// Extrait un WAV 16 kHz mono par tranches de 50 s pour la reconnaissance locale Apple (sans limite de durée, 100 % sur l'appareil).
    private static func transcribeAppleOnDevice(
        info: MediaInfo,
        localeIdentifier: String,
        cancel: CancelToken?,
        progress: @escaping @Sendable (Double) -> Void
    ) async throws -> [TranscriptWord] {
        guard let ffmpeg = Tools.ffmpeg else { throw TranscriptionError.ffmpegMissing }
        let auth = await requestSpeechAuthorization()
        guard auth == .authorized else { throw TranscriptionError.speechDenied }

        let locale = Locale(identifier: localeIdentifier)
        guard let recognizer = SFSpeechRecognizer(locale: locale), recognizer.isAvailable else {
            throw TranscriptionError.onDeviceUnavailable
        }
        guard recognizer.supportsOnDeviceRecognition else {
            throw TranscriptionError.onDeviceUnavailable
        }

        let chunkLen = 50.0
        let totalChunks = max(1, Int(ceil(info.duration / chunkLen)))
        let tmpDir = FileManager.default.temporaryDirectory.appendingPathComponent("mTRIM-stt-\(UUID().uuidString)", isDirectory: true)
        try FileManager.default.createDirectory(at: tmpDir, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: tmpDir) }

        var allWords: [TranscriptWord] = []
        for idx in 0 ..< totalChunks {
            if cancel?.cancelled == true { break }
            let offset = Double(idx) * chunkLen
            let dur = min(chunkLen, info.duration - offset)
            if dur < 0.2 { break }

            let wav = tmpDir.appendingPathComponent("chunk_\(idx).wav")
            let r = await Run.exec(ffmpeg, [
                "-nostdin", "-hide_banner", "-loglevel", "error", "-y",
                "-ss", String(format: "%.3f", offset), "-t", String(format: "%.3f", dur),
                "-i", info.url.path, "-vn", "-ac", "1", "-ar", "16000", "-c:a", "pcm_s16le", wav.path
            ], cancel: cancel)
            guard r.status == 0 else { continue }

            let chunkWords = try await recognizeChunk(recognizer: recognizer, wavURL: wav, offset: offset)
            allWords.append(contentsOf: chunkWords)
            progress(Double(idx + 1) / Double(totalChunks))
        }
        return allWords.sorted { $0.start < $1.start }
    }

    private static func requestSpeechAuthorization() async -> SFSpeechRecognizerAuthorizationStatus {
        let current = SFSpeechRecognizer.authorizationStatus()
        if current != .notDetermined { return current }
        return await withCheckedContinuation { cont in
            SFSpeechRecognizer.requestAuthorization { status in
                cont.resume(returning: status)
            }
        }
    }

    private static func recognizeChunk(recognizer: SFSpeechRecognizer, wavURL: URL, offset: Double) async throws -> [TranscriptWord] {
        try await withCheckedThrowingContinuation { cont in
            let req = SFSpeechURLRecognitionRequest(url: wavURL)
            req.requiresOnDeviceRecognition = true
            req.shouldReportPartialResults = false
            var resumed = false
            recognizer.recognitionTask(with: req) { result, error in
                if resumed { return }
                if let error {
                    resumed = true
                    // Un segment purement silencieux renvoie parfois une erreur "No speech detected" : on renvoie []
                    let msg = error.localizedDescription.lowercased()
                    if msg.contains("no speech") || msg.contains("aucune parole") {
                        cont.resume(returning: [])
                    } else {
                        cont.resume(throwing: TranscriptionError.failed(error.localizedDescription))
                    }
                    return
                }
                guard let result, result.isFinal else { return }
                resumed = true
                let words = result.bestTranscription.segments.map { seg in
                    TranscriptWord(
                        text: seg.substring,
                        start: offset + seg.timestamp,
                        end: offset + seg.timestamp + max(seg.duration, 0.08)
                    )
                }
                cont.resume(returning: words)
            }
        }
    }

    /// Exécute whisper-cli en local sur un WAV 16 kHz mono et lit les horodatages par mot (JSON).
    private static func transcribeWhisperLocal(
        info: MediaInfo,
        localeIdentifier: String,
        cancel: CancelToken?,
        progress: @escaping @Sendable (Double) -> Void
    ) async throws -> [TranscriptWord] {
        guard let ffmpeg = Tools.ffmpeg else { throw TranscriptionError.ffmpegMissing }
        guard let whisper = Tools.whisperCLI else { throw TranscriptionError.whisperMissing }
        guard hasWhisperModel else { throw TranscriptionError.whisperModelMissing }

        let tmpDir = FileManager.default.temporaryDirectory.appendingPathComponent("mTRIM-whisper-\(UUID().uuidString)", isDirectory: true)
        try FileManager.default.createDirectory(at: tmpDir, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: tmpDir) }

        let wav = tmpDir.appendingPathComponent("audio.wav")
        let outBase = tmpDir.appendingPathComponent("out")
        progress(0.1)
        let conv = await Run.exec(ffmpeg, [
            "-nostdin", "-hide_banner", "-loglevel", "error", "-y",
            "-i", info.url.path, "-vn", "-ac", "1", "-ar", "16000", "-c:a", "pcm_s16le", wav.path
        ], cancel: cancel)
        guard conv.status == 0 else { throw TranscriptionError.failed(conv.err) }
        progress(0.25)

        let langCode = String(localeIdentifier.prefix(2))
        let res = await Run.exec(whisper, [
            "-m", defaultWhisperModelURL.path,
            "-f", wav.path,
            "-l", langCode,
            "-ml", "1",
            "-oj",
            "-of", outBase.path
        ], cancel: cancel)
        guard res.status == 0 else { throw TranscriptionError.failed(res.err) }
        progress(0.95)

        let jsonURL = URL(fileURLWithPath: outBase.path + ".json")
        guard let data = try? Data(contentsOf: jsonURL),
              let root = try? JSONSerialization.jsonObject(with: data) as? [String: Any],
              let segments = root["transcription"] as? [[String: Any]] else {
            return []
        }

        var words: [TranscriptWord] = []
        for seg in segments {
            let text = (seg["text"] as? String ?? "").trimmingCharacters(in: .whitespacesAndNewlines)
            guard !text.isEmpty, let offsets = seg["offsets"] as? [String: Any],
                  let fromMs = (offsets["from"] as? NSNumber)?.doubleValue,
                  let toMs = (offsets["to"] as? NSNumber)?.doubleValue else { continue }
            words.append(TranscriptWord(text: text, start: fromMs / 1000.0, end: max(toMs / 1000.0, fromMs / 1000.0 + 0.06)))
        }
        progress(1)
        return words
    }
}
