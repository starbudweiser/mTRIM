// mTRIM — modèle réactif (rushes, coupes, transcription, multicam, options d'export, pile d'annulation).
import AppKit
import Combine
import Foundation
import UniformTypeIdentifiers

enum RightTab: Int, CaseIterable {
    case cuts = 0
    case text = 1
    case multicam = 2
}

struct TrimOptions: Equatable {
    var enableSilences: Bool = true
    var thresholdDB: Double = -38.0       // -52 … -24 dB
    var minSilenceDuration: Double = 0.35 // 0.15 … 1.20 s
    var padding: Double = 0.12            // 0.00 … 0.40 s

    var enableFillers: Bool = true
    var enableUniversalHesitations: Bool = true
    var speechLang: SpeechLang = .auto
    var activeFillers: Set<String> = Detectors.defaultActiveFillers

    var enableRepetitions: Bool = true

    var skipCutsOnPlayback: Bool = true
    var exportTarget: ExportTarget = .fcp
    var videoCodec: ExportVideo.VideoCodec = .h264
    var includeMarkers: Bool = true
}

@MainActor
final class RushDoc: ObservableObject, Identifiable {
    let id = UUID()
    let info: MediaInfo
    let filmstrip = Filmstrip()

    @Published var loudness: LoudnessProfile?
    @Published var loudnessProgress: Double = 0
    @Published var isMeasuring: Bool = false

    @Published var words: [TranscriptWord] = []
    @Published var isTranscribing: Bool = false
    @Published var transcribeProgress: Double = 0
    @Published var transcribeError: String?

    @Published var fillerCuts: [CutRegion] = []
    @Published var repetitionCuts: [CutRegion] = []
    @Published var manualCuts: [CutRegion] = []
    @Published var keptOverrides: Set<UUID> = []

    @Published var regions: [CutRegion] = []
    @Published var keptSegments: [KeptSegment] = []

    // Vue timeline (zoom & scroll)
    @Published var viewStart: Double = 0
    @Published var viewSpan: Double

    // Multicam
    @Published var camRole: String = ""
    @Published var syncOffset: Double = 0
    @Published var syncConfidence: Double = 0
    @Published var isMasterAudio: Bool = false

    private struct Snapshot {
        var manualCuts: [CutRegion]
        var keptOverrides: Set<UUID>
    }
    private var undoStack: [Snapshot] = []
    private let cancelToken = CancelToken()

    var name: String { info.url.lastPathComponent }
    var baseName: String { info.url.deletingPathExtension().lastPathComponent }
    var duration: Double { info.duration }
    var hasVideo: Bool { !info.isAudioOnly }

    var keptDuration: Double { keptSegments.reduce(0) { $0 + $1.duration } }
    var removedDuration: Double { max(0, duration - keptDuration) }
    var removedPercent: Int { duration > 0 ? Int((removedDuration / duration * 100).rounded()) : 0 }

    init(info: MediaInfo, index: Int) {
        self.info = info
        self.viewSpan = info.duration
        self.keptSegments = [KeptSegment(start: 0, end: info.duration)] // rien de coupé avant l'analyse
        self.camRole = info.isAudioOnly ? "Audio" : "Cam \(UnicodeScalar(65 + (index % 26))!)"
        if hasVideo {
            filmstrip.load(url: info.url, duration: info.duration)
        }
    }

    func cancelTasks() { cancelToken.cancel() }

    func snapshotUndo() {
        undoStack.append(Snapshot(manualCuts: manualCuts, keptOverrides: keptOverrides))
        if undoStack.count > 40 { undoStack.removeFirst() }
    }

    func undo(opts: TrimOptions) -> Bool {
        guard let last = undoStack.popLast() else { return false }
        manualCuts = last.manualCuts
        keptOverrides = last.keptOverrides
        recompute(opts: opts)
        return true
    }

    func analyzeLoudness(opts: TrimOptions, autoThreshold: Bool = false) async {
        isMeasuring = true
        loudnessProgress = 0
        let profile = await LoudnessProfile.measure(info, cancel: cancelToken) { p in
            Task { @MainActor in self.loudnessProgress = p }
        }
        isMeasuring = false
        loudness = profile
        recompute(opts: opts)
    }

    func runTranscription(engine: TranscriptionEngine, speechLang: SpeechLang, opts: TrimOptions) async {
        isTranscribing = true
        transcribeProgress = 0
        transcribeError = nil
        do {
            let result = try await LocalTranscriber.transcribe(info: info, engine: engine, speechLang: speechLang, cancel: cancelToken) { p in
                Task { @MainActor in self.transcribeProgress = p }
            }
            words = result
            fillerCuts = Detectors.detectFillers(words: result, activeFillers: opts.activeFillers, includeUniversalHesitations: opts.enableUniversalHesitations)
            repetitionCuts = Detectors.detectRepetitions(words: result)
            recompute(opts: opts)
        } catch {
            transcribeError = error.localizedDescription
        }
        isTranscribing = false
    }

    func recomputeFillers(opts: TrimOptions) {
        fillerCuts = Detectors.detectFillers(words: words, activeFillers: opts.activeFillers, includeUniversalHesitations: opts.enableUniversalHesitations)
        recompute(opts: opts)
    }

    func recompute(opts: TrimOptions) {
        let silences = loudness?.silences(thresholdDB: opts.thresholdDB, minDuration: opts.minSilenceDuration) ?? []
        let resolved = CutPlanner.resolve(
            duration: duration,
            silences: silences,
            padding: opts.padding,
            enableSilences: opts.enableSilences,
            fillers: fillerCuts,
            enableFillers: opts.enableFillers,
            repetitions: repetitionCuts,
            enableRepetitions: opts.enableRepetitions,
            manualCuts: manualCuts,
            keptOverrides: keptOverrides
        )
        regions = resolved.regions
        keptSegments = resolved.kept
    }

    func toggleRegion(_ region: CutRegion, opts: TrimOptions) {
        snapshotUndo()
        if keptOverrides.contains(region.id) { keptOverrides.remove(region.id) }
        else { keptOverrides.insert(region.id) }
        recompute(opts: opts)
    }

    func markKeepAt(_ time: Double, opts: TrimOptions) {
        let hits = regions.filter { !$0.keptOverride && time >= $0.start && time <= $0.end }
        guard !hits.isEmpty else { return }
        snapshotUndo()
        for r in hits {
            if r.kind == .manual { manualCuts.removeAll { $0.id == r.id } }
            else { keptOverrides.insert(r.id) }
        }
        recompute(opts: opts)
    }

    func markCutAt(_ time: Double, opts: TrimOptions) {
        snapshotUndo()
        let a = max(0, time - 0.5)
        let b = min(duration, time + 0.5)
        manualCuts.append(CutRegion(start: a, end: b, kind: .manual, label: L.t("cut.manual")))
        recompute(opts: opts)
    }

    func zoom(by factor: Double, around anchor: Double) {
        let newSpan = min(max(viewSpan / factor, min(2.0, duration)), duration)
        let ratio = viewSpan > 0 ? (anchor - viewStart) / viewSpan : 0.5
        viewSpan = newSpan
        viewStart = min(max(anchor - ratio * newSpan, 0), max(0, duration - newSpan))
    }

    func ensureVisible(_ t: Double) {
        if t < viewStart || t > viewStart + viewSpan {
            viewStart = min(max(t - viewSpan * 0.25, 0), max(0, duration - viewSpan))
        }
    }

    func cutCount(_ kind: CutKind) -> Int {
        regions.filter { $0.kind == kind && !$0.keptOverride }.count
    }

    func cutDuration(_ kind: CutKind) -> Double {
        regions.filter { $0.kind == kind && !$0.keptOverride }.reduce(0) { $0 + $1.duration }
    }
}

@MainActor
final class AppModel: ObservableObject {
    static let shared = AppModel()

    @Published var docs: [RushDoc] = []
    @Published var current: RushDoc?
    @Published var opts = TrimOptions() {
        didSet { optionsChanged(from: oldValue) }
    }
    /// Vrai après « Synchroniser les pistes » : les rushes forment un groupe multicam.
    @Published var multicamSynced = false
    @Published var rightTab: RightTab = .cuts
    @Published var showExportSheet = false
    @Published var showShortcuts = false
    @Published var isExporting = false
    @Published var exportProgress: Double = 0
    @Published var isSyncingMulticam = false
    @Published var toast: String?

    @Published var appearance: Appearance = Appearance(rawValue: UserDefaults.standard.string(forKey: "mtrim.appearance") ?? "dark") ?? .dark {
        didSet { UserDefaults.standard.set(appearance.rawValue, forKey: "mtrim.appearance"); appearance.apply() }
    }
    @Published var readableFont: Bool = UserDefaults.standard.bool(forKey: "mtrim.readableFont") {
        didSet { UserDefaults.standard.set(readableFont, forKey: "mtrim.readableFont"); Theme.readableFont = readableFont }
    }
    @Published var textScale: Double = max(1, UserDefaults.standard.double(forKey: "mtrim.textScale")) {
        willSet { Theme.textScale = CGFloat(newValue) }
        didSet { UserDefaults.standard.set(textScale, forKey: "mtrim.textScale") }
    }
    @Published var interfaceZoom: Double = {
        let v = UserDefaults.standard.double(forKey: "mtrim.zoom")
        return v >= 0.8 ? v : 1.0
    }() {
        didSet { UserDefaults.standard.set(interfaceZoom, forKey: "mtrim.zoom") }
    }
    @Published var transcriptionEngine: TranscriptionEngine = TranscriptionEngine(rawValue: UserDefaults.standard.string(forKey: "mtrim.sttEngine") ?? "apple") ?? .apple {
        didSet { UserDefaults.standard.set(transcriptionEngine.rawValue, forKey: "mtrim.sttEngine") }
    }

    let player = PlayerModel()
    private var exportCancel: CancelToken?
    private var toastTask: Task<Void, Never>?

    private init() {
        Theme.readableFont = readableFont
        Theme.textScale = CGFloat(textScale)
    }

    /// Un réglage de coupe vaut pour tous les rushes, pas seulement celui affiché.
    private func optionsChanged(from old: TrimOptions) {
        var o = old
        o.skipCutsOnPlayback = opts.skipCutsOnPlayback
        o.exportTarget = opts.exportTarget
        o.videoCodec = opts.videoCodec
        o.includeMarkers = opts.includeMarkers
        o.speechLang = opts.speechLang
        guard o != opts else { return }
        let fillersChanged = old.activeFillers != opts.activeFillers || old.enableUniversalHesitations != opts.enableUniversalHesitations
        for d in docs {
            if fillersChanged { d.recomputeFillers(opts: opts) } else { d.recompute(opts: opts) }
        }
    }

    /// Rien ne doit remplacer l'appli pendant un de ces travaux (mise à jour automatique).
    var isBusy: Bool {
        isExporting || isSyncingMulticam || docs.contains { $0.isTranscribing }
            || WhisperModelManager.shared.isDownloading || WhisperModelManager.shared.isInstallingCLI
    }

    func flash(_ message: String) {
        toast = message
        toastTask?.cancel()
        toastTask = Task {
            try? await Task.sleep(nanoseconds: 2_400_000_000)
            if !Task.isCancelled { toast = nil }
        }
    }

    func chooseFiles() {
        let panel = NSOpenPanel()
        panel.allowsMultipleSelection = true
        panel.canChooseDirectories = false
        panel.allowedContentTypes = [.movie, .audio, .audiovisualContent]
        if panel.runModal() == .OK {
            open(panel.urls)
        }
    }

    func open(_ urls: [URL]) {
        for url in urls {
            if let existing = docs.first(where: { $0.info.url == url }) {
                select(existing)
                continue
            }
            guard let info = Probe.read(url) else {
                flash(L.t("err.probe", url.lastPathComponent))
                continue
            }
            let doc = RushDoc(info: info, index: docs.count)
            if docs.isEmpty || (info.isAudioOnly && !docs.contains(where: \.isMasterAudio)) {
                docs.forEach { $0.isMasterAudio = false }
                doc.isMasterAudio = true
            }
            docs.append(doc)
            multicamSynced = false
            if current == nil { select(doc) }
            Task {
                await doc.analyzeLoudness(opts: self.opts)
            }
        }
    }

    func select(_ doc: RushDoc) {
        current = doc
        player.load(doc: doc, skipProvider: { [weak self, weak doc] in
            guard let self, let doc else { return (false, []) }
            return (self.opts.skipCutsOnPlayback, doc.regions.filter { !$0.keptOverride })
        })
    }

    func close(_ doc: RushDoc) {
        doc.cancelTasks()
        docs.removeAll { $0.id == doc.id }
        multicamSynced = false
        if current?.id == doc.id {
            if let next = docs.first { select(next) } else { current = nil; player.clear() }
        }
    }

    func recomputeCurrent() {
        current?.recompute(opts: opts)
    }

    func recomputeFillersCurrent() {
        current?.recomputeFillers(opts: opts)
    }

    func transcribeCurrent() {
        guard let doc = current else { return }
        Task {
            await doc.runTranscription(engine: transcriptionEngine, speechLang: opts.speechLang, opts: opts)
            if let err = doc.transcribeError { flash(err) }
        }
    }

    func syncMulticam() {
        guard docs.count >= 2 else { return }
        let master = docs.first(where: \.isMasterAudio) ?? docs[0]
        guard let masterProfile = master.loudness else {
            flash(L.t("mc.waitAudio"))
            return
        }
        isSyncingMulticam = true
        Task {
            for doc in docs {
                if doc.id == master.id {
                    doc.syncOffset = 0
                    doc.syncConfidence = 1
                } else if let prof = doc.loudness {
                    let res = await Task.detached(priority: .userInitiated) {
                        MulticamSync.align(master: masterProfile, track: prof)
                    }.value
                    doc.syncOffset = res.offsetSeconds
                    doc.syncConfidence = res.confidence
                }
            }
            isSyncingMulticam = false
            multicamSynced = true
            select(master)
            flash(L.t("mc.synced", docs.count))
        }
    }

    func setMaster(_ doc: RushDoc) {
        docs.forEach { $0.isMasterAudio = ($0.id == doc.id) }
        if docs.count >= 2 { syncMulticam() }
    }

    func exportCurrent() {
        guard let doc = current, !isExporting else { return }
        let target = opts.exportTarget
        // Multicam : les coupes viennent de la piste maître et sont reportées sur chaque piste.
        let group = multicamSynced && docs.count > 1
        let source = group ? (docs.first(where: \.isMasterAudio) ?? doc) : doc
        let members: [RushDoc] = group ? docs : [doc]
        var tracks = members.map { ExportTrackItem(info: $0.info, offsetSeconds: group ? $0.syncOffset : 0, isMasterAudio: group ? $0.isMasterAudio : true) }
        // La première piste porte la timeline : une caméra plutôt qu'un micro.
        if let v = tracks.firstIndex(where: { $0.info.video != nil }), v > 0 { tracks.swapAt(0, v) }

        let segments: [KeptSegment]
        if target == .video {
            let own = ExportTrackItem(info: doc.info, offsetSeconds: group ? doc.syncOffset : 0, isMasterAudio: true)
            segments = ExportNLE.covered(source.keptSegments, by: [own]).map {
                KeptSegment(start: $0.start + own.offsetSeconds, end: $0.end + own.offsetSeconds)
            }
        } else {
            segments = ExportNLE.covered(source.keptSegments, by: tracks)
        }
        guard !segments.isEmpty else { flash(L.t("err.noSegments")); return }

        let panel = NSSavePanel()
        let ext = target == .video ? (doc.hasVideo ? opts.videoCodec.ext : "wav") : target.fileExtension
        panel.nameFieldStringValue = "\(doc.baseName)_mTRIM.\(ext)"
        panel.directoryURL = doc.info.url.deletingLastPathComponent()
        guard panel.runModal() == .OK, let dest = panel.url else { return }

        switch target {
        case .fcp, .resolve, .premiere:
            let name = source.baseName + " (mTRIM)"
            let xml = target == .premiere
                ? ExportNLE.makePremiereXML(projectName: name, tracks: tracks, segments: segments)
                : ExportNLE.makeFCPXML(projectName: name, tracks: tracks, segments: segments, includeMarkers: opts.includeMarkers)
            do {
                try xml.write(to: dest, atomically: true, encoding: .utf8)
                flash(L.t("exp.done", dest.lastPathComponent))
                NSWorkspace.shared.activateFileViewerSelecting([dest])
            } catch {
                flash(error.localizedDescription)
            }

        case .video:
            isExporting = true
            exportProgress = 0
            let token = CancelToken()
            exportCancel = token
            Task {
                let res = await ExportVideo.export(info: doc.info, segments: segments, outputURL: dest, codec: doc.hasVideo ? opts.videoCodec : .audioOnly, cancel: token) { p in
                    Task { @MainActor in self.exportProgress = p }
                }
                self.isExporting = false
                if res.status == 0 {
                    self.flash(L.t("exp.done", dest.lastPathComponent))
                    NSWorkspace.shared.activateFileViewerSelecting([dest])
                } else if !token.cancelled {
                    self.flash(L.t("exp.failed", res.err))
                }
            }
        }
    }

    func cancelExport() {
        exportCancel?.cancel()
        isExporting = false
    }
}
