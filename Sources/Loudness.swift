// mTRIM — profil sonore (25 ms RMS), détection instantanée des silences, pics de forme d'onde et vignettes vidéo.
import AVFoundation
import CoreGraphics
import Foundation

struct LoudnessProfile: Sendable {
    static let hop = 0.025 // 25 ms
    let frameDB: [Float]
    let peaks: [Float]     // amplitude linéaire 0…1 par fenêtre de 25 ms
    let duration: Double
    let floorDB: Float
    let peakDB: Float

    init(frameDB: [Float], peaks: [Float], duration: Double) {
        self.frameDB = frameDB
        self.peaks = peaks
        self.duration = duration
        let live = frameDB.filter { $0 > -85 }.sorted()
        func q(_ p: Double) -> Float {
            guard !live.isEmpty else { return -70 }
            return live[min(Int(Double(live.count - 1) * p), live.count - 1)]
        }
        floorDB = q(0.15)
        peakDB = q(0.95)
    }

    /// Seuil suggéré automatiquement par rapport au bruit de fond.
    var suggestedThresholdDB: Double {
        let raw = Double(min(floorDB + 10, peakDB - 15))
        return min(max(raw.rounded(), -52), -24)
    }

    /// Intervalles de silence brut (avant marge de respiration) calculés instantanément.
    func silences(thresholdDB: Double, minDuration: Double) -> [(start: Double, end: Double)] {
        let thr = Float(thresholdDB)
        let minFrames = max(1, Int((minDuration / Self.hop).rounded(.up)))
        var out: [(start: Double, end: Double)] = []
        var runStart: Int?
        var lastQuiet = 0
        var loud = 0

        func close(_ end: Int) {
            if let a = runStart, end - a >= minFrames {
                out.append((Double(a) * Self.hop, min(Double(end) * Self.hop, duration)))
            }
            runStart = nil
        }

        for (i, v) in frameDB.enumerated() {
            if v < thr {
                if runStart == nil { runStart = i }
                lastQuiet = i + 1
                loud = 0
            } else if runStart != nil {
                loud += 1
                if loud >= 3 { // 75 ms de parole ferment un silence ; un clic isolé ne le coupe pas
                    close(lastQuiet)
                    loud = 0
                }
            }
        }
        close(runStart != nil && loud < 3 ? lastQuiet : frameDB.count)
        return out
    }

    /// Pic linéaire maximal sur l'intervalle [t0, t1] pour le dessin de la forme d'onde.
    func peak(from t0: Double, to t1: Double) -> Float {
        guard !peaks.isEmpty else { return 0 }
        let i0 = max(0, min(peaks.count - 1, Int(t0 / Self.hop)))
        let i1 = max(i0, min(peaks.count - 1, Int(t1 / Self.hop)))
        var m: Float = 0
        for i in i0 ... i1 { if peaks[i] > m { m = peaks[i] } }
        return m
    }

    /// Enveloppe 100 Hz (40 ms ou 25 ms) normalisée pour la synchronisation multicam.
    var envelope: [Float] { peaks }

    /// Décode la piste audio en mono 8 kHz f32le via ffmpeg en flux continu (zéro fichier temporaire).
    static func measure(_ info: MediaInfo, cancel: CancelToken? = nil, progress: @escaping @Sendable (Double) -> Void = { _ in }) async -> LoudnessProfile? {
        guard let ffmpeg = Tools.ffmpeg, info.audio != nil else { return nil }
        return await Task.detached(priority: .utility) { () -> LoudnessProfile? in
            let p = Process()
            p.executableURL = ffmpeg
            p.arguments = [
                "-nostdin", "-hide_banner", "-loglevel", "error",
                "-i", info.url.path, "-vn", "-map", "0:a:0",
                "-ac", "1", "-ar", "8000", "-f", "f32le", "-"
            ]
            let out = Pipe()
            p.standardOutput = out
            p.standardError = FileHandle.nullDevice
            p.standardInput = FileHandle.nullDevice
            do { try p.run(); cancel?.attach(p) } catch { return nil }

            let win = 200 // 25 ms à 8 kHz
            var frames: [Float] = []
            var peaks: [Float] = []
            var acc: Double = 0
            var peak: Float = 0
            var n = 0
            var carry = Data()
            let expected = max(info.duration * 8000 * 4, 1)
            let step = expected / 80
            var read = 0.0
            var nextReport = step
            let h = out.fileHandleForReading

            while true {
                if cancel?.cancelled == true { break }
                let chunk = h.readData(ofLength: 1 << 16)
                if chunk.isEmpty { break }
                carry.append(chunk)
                read += Double(chunk.count)
                if read >= nextReport {
                    progress(min(read / expected, 1))
                    nextReport = read + step
                }
                let usable = (carry.count / 4) * 4
                carry.withUnsafeBytes { raw in
                    let f = raw.bindMemory(to: Float.self)
                    for i in 0 ..< usable / 4 {
                        let s = f[i]
                        let a = abs(s)
                        if a > peak { peak = a }
                        acc += Double(s) * Double(s)
                        n += 1
                        if n == win {
                            frames.append(Float(10 * log10(acc / Double(win) + 1e-10)))
                            peaks.append(min(peak, 1))
                            acc = 0; peak = 0; n = 0
                        }
                    }
                }
                carry = Data(carry.suffix(carry.count - usable))
            }
            p.waitUntilExit()
            guard !frames.isEmpty, cancel?.cancelled != true else { return nil }
            progress(1)
            return LoudnessProfile(frameDB: frames, peaks: peaks, duration: info.duration)
        }.value
    }
}

/// Vignettes vidéo asynchrones pour la piste filmstrip de la timeline.
final class Filmstrip: @unchecked Sendable {
    static let count = 24
    static let thumbSize = CGSize(width: 120, height: 68)
    private let lock = NSLock()
    private var images: [Int: CGImage] = [:]
    var onChange: (@MainActor () -> Void)?

    func image(_ idx: Int) -> CGImage? {
        lock.lock(); defer { lock.unlock() }
        return images[idx]
    }

    func load(url: URL, duration: Double) {
        Task.detached(priority: .utility) { [weak self] in
            let asset = AVURLAsset(url: url)
            let gen = AVAssetImageGenerator(asset: asset)
            gen.appliesPreferredTrackTransform = true
            gen.maximumSize = Filmstrip.thumbSize
            gen.requestedTimeToleranceBefore = CMTime(seconds: 0.5, preferredTimescale: 600)
            gen.requestedTimeToleranceAfter = CMTime(seconds: 0.5, preferredTimescale: 600)

            for i in 0 ..< Filmstrip.count {
                if Task.isCancelled { return }
                let t = (Double(i) + 0.5) / Double(Filmstrip.count) * duration
                let cm = CMTime(seconds: t, preferredTimescale: 600)
                if let cg = try? gen.copyCGImage(at: cm, actualTime: nil) {
                    self?.set(i, cg)
                    if let cb = self?.onChange {
                        await MainActor.run { cb() }
                    }
                }
            }
        }
    }

    private func set(_ i: Int, _ img: CGImage) {
        lock.lock(); defer { lock.unlock() }
        images[i] = img
    }
}
