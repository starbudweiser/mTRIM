// mTRIM — export vidéo / audio direct assemblé via FFmpeg (encodage matériel VideoToolbox, jamais destructif).
import Foundation

enum ExportVideo {
    enum VideoCodec: String, CaseIterable, Identifiable {
        case h264
        case hevc
        case prores
        case audioOnly

        var id: String { rawValue }
        var label: String {
            switch self {
            case .h264: return "H.264 (MP4)"
            case .hevc: return "H.265 / HEVC (MP4)"
            case .prores: return "ProRes 422 (MOV)"
            case .audioOnly: return "Audio WAV (PCM)"
            }
        }
        var ext: String {
            switch self {
            case .h264, .hevc: return "mp4"
            case .prores: return "mov"
            case .audioOnly: return "wav"
            }
        }
    }

    static func export(
        info: MediaInfo,
        segments: [KeptSegment],
        outputURL: URL,
        codec: VideoCodec,
        cancel: CancelToken,
        progress: @escaping @Sendable (Double) -> Void
    ) async -> Run.Result {
        guard let ffmpeg = Tools.ffmpeg else {
            return Run.Result(status: -1, err: L.t("err.ffmpegMissing"))
        }
        guard !segments.isEmpty else {
            return Run.Result(status: -1, err: L.t("err.noSegments"))
        }

        let hasVideo = !info.isAudioOnly && codec != .audioOnly
        let totalDur = max(segments.reduce(0.0) { $0 + $1.duration }, 0.1)

        var filterParts: [String] = []
        var concatInputs = ""
        for (i, seg) in segments.enumerated() {
            let s = String(format: "%.4f", seg.start)
            let e = String(format: "%.4f", seg.end)
            if hasVideo {
                filterParts.append("[0:v]trim=start=\(s):end=\(e),setpts=PTS-STARTPTS[v\(i)]")
                filterParts.append("[0:a]atrim=start=\(s):end=\(e),asetpts=PTS-STARTPTS[a\(i)]")
                concatInputs += "[v\(i)][a\(i)]"
            } else {
                filterParts.append("[0:a]atrim=start=\(s):end=\(e),asetpts=PTS-STARTPTS[a\(i)]")
                concatInputs += "[a\(i)]"
            }
        }
        if hasVideo {
            filterParts.append("\(concatInputs)concat=n=\(segments.count):v=1:a=1[outv][outa]")
        } else {
            filterParts.append("\(concatInputs)concat=n=\(segments.count):v=0:a=1[outa]")
        }

        let filterGraph = filterParts.joined(separator: ";")
        var filterFile: URL?
        defer { if let f = filterFile { try? FileManager.default.removeItem(at: f) } }

        var args = [
            "-nostdin", "-hide_banner", "-loglevel", "error", "-y",
            "-i", info.url.path
        ]

        // FFmpeg 8 a retiré -filter_complex_script (remplacé par -/filter_complex).
        // On passe -filter_complex directement (< 200 Ko couvre plusieurs milliers de segments), compatible FFmpeg 4…8+.
        if filterGraph.utf8.count < 200_000 {
            args += ["-filter_complex", filterGraph]
        } else {
            let f = FileManager.default.temporaryDirectory.appendingPathComponent("mTRIM-filter-\(UUID().uuidString).txt")
            do {
                try filterGraph.write(to: f, atomically: true, encoding: .utf8)
                filterFile = f
                args += ["-/filter_complex", f.path]
            } catch {
                return Run.Result(status: -1, err: error.localizedDescription)
            }
        }
        args += ["-progress", "pipe:1"]

        if hasVideo {
            args += ["-map", "[outv]", "-map", "[outa]"]
            switch codec {
            case .h264:
                args += ["-c:v", "h264_videotoolbox", "-q:v", "65", "-pix_fmt", "yuv420p", "-c:a", "aac", "-b:a", "192k", "-movflags", "+faststart"]
            case .hevc:
                args += ["-c:v", "hevc_videotoolbox", "-q:v", "65", "-tag:v", "hvc1", "-c:a", "aac", "-b:a", "192k", "-movflags", "+faststart"]
            case .prores:
                args += ["-c:v", "prores_videotoolbox", "-profile:v", "2", "-c:a", "pcm_s16le"]
            case .audioOnly:
                break
            }
        } else {
            args += ["-map", "[outa]", "-c:a", "pcm_s16le"]
        }
        args.append(outputURL.path)

        return await Run.exec(ffmpeg, args, cancel: cancel) { line in
            if line.hasPrefix("out_time_us="), let us = Double(line.dropFirst(12)) {
                progress(min(max(us / 1_000_000.0 / totalDur, 0), 1))
            }
        }
    }
}
