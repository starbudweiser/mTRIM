// mTRIM — transcription 100 % locale : moteur Apple sur l'appareil (défaut) + Whisper local (détection auto + téléchargement auto).
import AppKit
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

// MARK: - Gestionnaire automatique des modèles Whisper locaux

@MainActor
final class WhisperModelManager: NSObject, ObservableObject {
    static let shared = WhisperModelManager()
    static let recommendedFileName = "ggml-large-v3-turbo-q5_0.bin"
    static let downloadURL = URL(string: "https://huggingface.co/ggerganov/whisper.cpp/resolve/main/ggml-large-v3-turbo-q5_0.bin")!

    @Published var customFolderPath: String {
        didSet {
            UserDefaults.standard.set(customFolderPath, forKey: "mtrim.whisperFolder")
            rescan()
        }
    }
    @Published var detectedModels: [URL] = []
    @Published var selectedModelURL: URL?
    @Published var hasCLI: Bool = false

    @Published var isDownloading: Bool = false
    @Published var downloadProgress: Double = 0
    @Published var downloadStatus: String?
    @Published var isInstallingCLI: Bool = false

    private var downloadTask: URLSessionDownloadTask?
    private var downloadSession: URLSession?
    private var targetDestinationURL: URL?

    private override init() {
        self.customFolderPath = UserDefaults.standard.string(forKey: "mtrim.whisperFolder") ?? ""
        super.init()
        rescan()
    }

    /// Dossier cible où installer le modèle téléchargé : dossier personnalisé > ~/Modèles IA (si présent) > Application Support/mTRIM/Models.
    var installDirectory: URL {
        let fm = FileManager.default
        if !customFolderPath.isEmpty {
            return URL(fileURLWithPath: customFolderPath, isDirectory: true)
        }
        let home = URL(fileURLWithPath: NSHomeDirectory(), isDirectory: true)
        for name in ["Modèles IA", "Mode\u{0300}les IA", "Models", "AI Models"] {
            let candidate = home.appendingPathComponent(name, isDirectory: true)
            var isDir: ObjCBool = false
            if fm.fileExists(atPath: candidate.path, isDirectory: &isDir), isDir.boolValue {
                return candidate
            }
        }
        return LocalTranscriber.whisperModelsDir
    }

    /// Liste des dossiers scannés automatiquement pour détecter un modèle GGML déjà présent sur le Mac.
    private func searchRoots() -> [URL] {
        let fm = FileManager.default
        let home = URL(fileURLWithPath: NSHomeDirectory(), isDirectory: true)
        var roots: [URL] = []
        if !customFolderPath.isEmpty {
            roots.append(URL(fileURLWithPath: customFolderPath, isDirectory: true))
        }
        roots.append(LocalTranscriber.whisperModelsDir)
        for rel in ["Modèles IA", "Mode\u{0300}les IA", "Models", "AI Models", ".cache/whisper", "Library/Application Support/whisper"] {
            roots.append(home.appendingPathComponent(rel, isDirectory: true))
        }
        roots.append(URL(fileURLWithPath: "/opt/homebrew/share/whisper-cpp", isDirectory: true))

        var seen = Set<String>()
        var unique: [URL] = []
        for r in roots {
            let std = r.standardizedFileURL.path
            var isDir: ObjCBool = false
            if !seen.contains(std), fm.fileExists(atPath: std, isDirectory: &isDir), isDir.boolValue {
                seen.insert(std)
                unique.append(r)
            }
        }
        return unique
    }

    func rescan() {
        hasCLI = Tools.whisperCLI != nil
        let fm = FileManager.default
        var found: [URL] = []
        var seenPaths = Set<String>()

        for root in searchRoots() {
            scanDir(root, depth: 0, maxDepth: 3, fm: fm, seen: &seenPaths, out: &found)
        }

        found.sort { Self.rank($0) > Self.rank($1) }
        detectedModels = found

        if let saved = UserDefaults.standard.string(forKey: "mtrim.whisperModelPath"),
           let match = found.first(where: { $0.path == saved }) {
            selectedModelURL = match
        } else {
            selectedModelURL = found.first
        }
    }

    func selectModel(_ url: URL) {
        selectedModelURL = url
        UserDefaults.standard.set(url.path, forKey: "mtrim.whisperModelPath")
    }

    private func scanDir(_ dir: URL, depth: Int, maxDepth: Int, fm: FileManager, seen: inout Set<String>, out: inout [URL]) {
        guard depth <= maxDepth,
              let items = try? fm.contentsOfDirectory(at: dir, includingPropertiesForKeys: [.isDirectoryKey, .fileSizeKey], options: [.skipsHiddenFiles]) else { return }
        for item in items {
            let values = try? item.resourceValues(forKeys: [.isDirectoryKey, .fileSizeKey])
            if values?.isDirectory == true {
                if depth < maxDepth {
                    scanDir(item, depth: depth + 1, maxDepth: maxDepth, fm: fm, seen: &seen, out: &out)
                }
            } else {
                let name = item.lastPathComponent.lowercased()
                let size = values?.fileSize ?? 0
                if name.hasPrefix("ggml-") && name.hasSuffix(".bin") && size > 20_000_000 {
                    let std = item.standardizedFileURL.path
                    if !seen.contains(std) {
                        seen.insert(std)
                        out.append(item)
                    }
                }
            }
        }
    }

    private static func rank(_ url: URL) -> Int {
        let n = url.lastPathComponent.lowercased()
        if n.contains("large-v3-turbo") { return 100 }
        if n.contains("large-v3") { return 90 }
        if n.contains("large") { return 80 }
        if n.contains("medium") { return 60 }
        if n.contains("small") { return 40 }
        if n.contains("base") { return 20 }
        return 10
    }

    func chooseFolder() {
        let panel = NSOpenPanel()
        panel.canChooseDirectories = true
        panel.canChooseFiles = false
        panel.allowsMultipleSelection = false
        panel.directoryURL = installDirectory
        if panel.runModal() == .OK, let url = panel.url {
            customFolderPath = url.path
        }
    }

    func startDownload() {
        guard !isDownloading else { return }
        let dir = installDirectory
        do {
            try FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        } catch {
            downloadStatus = error.localizedDescription
            return
        }
        let dest = dir.appendingPathComponent(Self.recommendedFileName)
        targetDestinationURL = dest
        isDownloading = true
        downloadProgress = 0
        downloadStatus = L.t("stt.downloading", 0)

        let config = URLSessionConfiguration.default
        let session = URLSession(configuration: config, delegate: self, delegateQueue: .main)
        downloadSession = session
        let task = session.downloadTask(with: Self.downloadURL)
        downloadTask = task
        task.resume()
    }

    func cancelDownload() {
        downloadTask?.cancel()
        downloadTask = nil
        downloadSession?.invalidateAndCancel()
        downloadSession = nil
        isDownloading = false
        downloadProgress = 0
        downloadStatus = nil
    }

    func installWhisperCLI() {
        guard !isInstallingCLI else { return }
        let brew = ["/opt/homebrew/bin/brew", "/usr/local/bin/brew"].first { FileManager.default.isExecutableFile(atPath: $0) }
        guard let brewPath = brew else {
            downloadStatus = L.t("stt.brewMissing")
            return
        }
        isInstallingCLI = true
        downloadStatus = L.t("stt.installingCLI")
        Task {
            let res = await Run.exec(URL(fileURLWithPath: brewPath), ["install", "whisper-cpp"])
            self.isInstallingCLI = false
            self.rescan()
            self.downloadStatus = res.status == 0 ? L.t("stt.cliInstalled") : res.err.trimmingCharacters(in: .whitespacesAndNewlines)
        }
    }
}

extension WhisperModelManager: URLSessionDownloadDelegate {
    nonisolated func urlSession(_ session: URLSession, downloadTask: URLSessionDownloadTask, didWriteData bytesWritten: Int64, totalBytesWritten: Int64, totalBytesExpectedToWrite: Int64) {
        let p = totalBytesExpectedToWrite > 0 ? Double(totalBytesWritten) / Double(totalBytesExpectedToWrite) : 0
        Task { @MainActor in
            self.downloadProgress = min(max(p, 0), 1)
            self.downloadStatus = L.t("stt.downloading", Int((self.downloadProgress * 100).rounded()))
        }
    }

    nonisolated func urlSession(_ session: URLSession, downloadTask: URLSessionDownloadTask, didFinishDownloadingTo location: URL) {
        // Déplace immédiatement le fichier temporaire avant que URLSession ne le supprime
        let tempCopy = FileManager.default.temporaryDirectory.appendingPathComponent("mTRIM-whisper-\(UUID().uuidString).bin")
        do {
            try FileManager.default.moveItem(at: location, to: tempCopy)
        } catch {
            Task { @MainActor in
                self.isDownloading = false
                self.downloadStatus = error.localizedDescription
            }
            return
        }

        Task { @MainActor in
            defer {
                self.isDownloading = false
                self.downloadTask = nil
                self.downloadSession?.finishTasksAndInvalidate()
                self.downloadSession = nil
            }
            guard let dest = self.targetDestinationURL else {
                try? FileManager.default.removeItem(at: tempCopy)
                return
            }
            do {
                if FileManager.default.fileExists(atPath: dest.path) {
                    try FileManager.default.removeItem(at: dest)
                }
                try FileManager.default.moveItem(at: tempCopy, to: dest)
                self.downloadProgress = 1
                self.downloadStatus = L.t("stt.downloadDone", dest.lastPathComponent)
                self.rescan()
                self.selectModel(dest)
            } catch {
                try? FileManager.default.removeItem(at: tempCopy)
                self.downloadStatus = error.localizedDescription
            }
        }
    }

    nonisolated func urlSession(_ session: URLSession, task: URLSessionTask, didCompleteWithError error: Error?) {
        guard let error else { return }
        let ns = error as NSError
        if ns.code == NSURLErrorCancelled { return }
        Task { @MainActor in
            self.isDownloading = false
            self.downloadStatus = error.localizedDescription
            self.downloadTask = nil
            self.downloadSession?.invalidateAndCancel()
            self.downloadSession = nil
        }
    }
}

// MARK: - Moteurs de transcription

enum LocalTranscriber {
    static var whisperModelsDir: URL {
        let appSup = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask).first!
        return appSup.appendingPathComponent("mTRIM/Models", isDirectory: true)
    }

    static func transcribe(
        info: MediaInfo,
        engine: TranscriptionEngine,
        speechLang: SpeechLang,
        cancel: CancelToken? = nil,
        progress: @escaping @Sendable (Double) -> Void
    ) async throws -> [TranscriptWord] {
        guard info.audio != nil else { throw TranscriptionError.noAudio }
        switch engine {
        case .apple:
            return try await transcribeAppleOnDevice(info: info, localeIdentifier: speechLang.appleLocale, cancel: cancel, progress: progress)
        case .whisper:
            let modelURL = await MainActor.run { WhisperModelManager.shared.selectedModelURL }
            return try await transcribeWhisperLocal(info: info, modelURL: modelURL, whisperLang: speechLang.whisperCode, cancel: cancel, progress: progress)
        }
    }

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

    private static func transcribeWhisperLocal(
        info: MediaInfo,
        modelURL: URL?,
        whisperLang: String,
        cancel: CancelToken?,
        progress: @escaping @Sendable (Double) -> Void
    ) async throws -> [TranscriptWord] {
        guard let ffmpeg = Tools.ffmpeg else { throw TranscriptionError.ffmpegMissing }
        guard let whisper = Tools.whisperCLI else { throw TranscriptionError.whisperMissing }
        guard let modelURL, FileManager.default.fileExists(atPath: modelURL.path) else {
            throw TranscriptionError.whisperModelMissing
        }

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

        let res = await Run.exec(whisper, [
            "-m", modelURL.path,
            "-f", wav.path,
            "-l", whisperLang,
            "-ml", "1", "-sow",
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
