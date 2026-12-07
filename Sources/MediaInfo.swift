// mTRIM — analyse des métadonnées audio/vidéo (ffprobe) et mise en forme des durées/tailles.
import Foundation

struct StreamInfo: Sendable {
    var index: Int
    var kind: String
    var codec: String
    var width = 0
    var height = 0
    var fps = 0.0
    var channels = 0
    var sampleRate = 0
    var bitrate = 0.0
    var cover = false
    var lang = ""
    var title = ""
}

struct MediaInfo: Sendable {
    var url: URL
    var duration: Double
    var size: Int64
    var bitrate: Double
    var format: String
    var streams: [StreamInfo]
    var timecode = ""   // timecode de départ du fichier (« HH:MM:SS:II », « ; » en drop-frame)

    var video: StreamInfo? { streams.first { $0.kind == "video" && !$0.cover } }
    var audio: StreamInfo? { streams.first { $0.kind == "audio" } }
    var isAudioOnly: Bool { video == nil }
    var ext: String { url.pathExtension.lowercased() }
    var fps: Double {
        let f = video?.fps ?? 25.0
        return f > 1 ? f : 25.0
    }

    /// Timecode de départ converti en secondes réelles.
    var startTimecode: Double { MediaInfo.seconds(timecode: timecode, fps: fps) }

    static func seconds(timecode: String, fps: Double) -> Double {
        let p = timecode.split(whereSeparator: { ":;.".contains($0) }).compactMap { Int($0) }
        guard p.count == 4, fps > 1 else { return 0 }
        let nominal = Int(fps.rounded())
        var frames = (p[0] * 3600 + p[1] * 60 + p[2]) * nominal + p[3]
        if timecode.contains(";") {
            let minutes = p[0] * 60 + p[1]
            frames -= (nominal / 15) * (minutes - minutes / 10)
        }
        return Double(frames) / fps
    }

    static func codecName(_ c: String) -> String {
        switch c.lowercased() {
        case "h264": return "H.264"
        case "hevc": return "H.265"
        case "prores": return "ProRes"
        case "mpeg4": return "MPEG-4"
        case "vp9": return "VP9"
        case "av1": return "AV1"
        case "aac": return "AAC"
        case "mp3": return "MP3"
        case "flac": return "FLAC"
        case "opus": return "Opus"
        case "alac": return "ALAC"
        case "dnxhd": return "DNxHD"
        default: return c.hasPrefix("pcm") ? "PCM" : c.uppercased()
        }
    }

    var summary: String {
        var parts: [String] = []
        if let v = video {
            parts.append("\(v.width)×\(v.height)")
            parts.append(MediaInfo.codecName(v.codec))
            if v.fps > 0 { parts.append("\(Fmt.fps(v.fps)) \(L.t("unit.fps"))") }
        }
        if let a = audio {
            parts.append("\(MediaInfo.codecName(a.codec)) \(Fmt.khz(a.sampleRate))")
        }
        parts.append(Fmt.time(duration, decimals: false))
        return parts.joined(separator: " · ")
    }
}

enum Probe {
    static func read(_ url: URL) -> MediaInfo? {
        guard let ffprobe = Tools.ffprobe,
              let data = Run.data(ffprobe, ["-v", "error", "-print_format", "json", "-show_format", "-show_streams", url.path]),
              let root = try? JSONSerialization.jsonObject(with: data) as? [String: Any] else { return nil }
        let fmt = root["format"] as? [String: Any] ?? [:]
        func num(_ v: Any?) -> Double {
            if let s = v as? String { return Double(s) ?? 0 }
            return (v as? NSNumber)?.doubleValue ?? 0
        }
        var streams: [StreamInfo] = []
        for s in (root["streams"] as? [[String: Any]] ?? []) {
            var st = StreamInfo(index: Int(num(s["index"])), kind: s["codec_type"] as? String ?? "data", codec: s["codec_name"] as? String ?? "?")
            st.width = Int(num(s["width"]))
            st.height = Int(num(s["height"]))
            let rate = (s["avg_frame_rate"] as? String) ?? (s["r_frame_rate"] as? String) ?? "0/1"
            let rp = rate.split(separator: "/").compactMap { Double($0) }
            if rp.count == 2, rp[1] > 0 { st.fps = rp[0] / rp[1] }
            st.channels = Int(num(s["channels"]))
            st.sampleRate = Int(num(s["sample_rate"]))
            st.bitrate = num(s["bit_rate"])
            if let d = s["disposition"] as? [String: Any], num(d["attached_pic"]) == 1 { st.cover = true }
            if let tags = s["tags"] as? [String: Any] {
                st.lang = (tags["language"] as? String) ?? ""
                st.title = (tags["title"] as? String) ?? ""
            }
            streams.append(st)
        }
        var duration = num(fmt["duration"])
        if duration <= 0 {
            duration = (root["streams"] as? [[String: Any]] ?? []).map { num($0["duration"]) }.max() ?? 0
        }
        guard duration > 0 else { return nil }
        let tagSets = [fmt["tags"]] + (root["streams"] as? [[String: Any]] ?? []).map { $0["tags"] }
        let timecode = tagSets.compactMap { ($0 as? [String: Any])?["timecode"] as? String }.first ?? ""
        let fileSize = Int64(num(fmt["size"]))
        return MediaInfo(
            url: url,
            duration: duration,
            size: fileSize > 0 ? fileSize : ((try? FileManager.default.attributesOfItem(atPath: url.path)[.size] as? Int64) ?? 0),
            bitrate: num(fmt["bit_rate"]),
            format: fmt["format_name"] as? String ?? "",
            streams: streams,
            timecode: timecode
        )
    }
}

enum Fmt {
    static func time(_ t: Double, decimals: Bool = true) -> String {
        let clamped = max(0, t)
        let tenths = Int((clamped * 10).rounded(.down))
        let h = tenths / 36000
        let m = (tenths / 600) % 60
        let s = (tenths / 10) % 60
        let d = tenths % 10
        let sec = String(format: "%02d", s)
        let base = h > 0 ? "\(h):\(String(format: "%02d", m)):\(sec)" : String(format: "%02d:%@", m, sec)
        if !decimals { return base }
        let sep = L.lang == .en ? "." : ","
        return base + sep + "\(d)"
    }

    static func size(_ bytes: Int64) -> String {
        let b = Double(bytes)
        let comma = L.lang != .en
        func f(_ v: Double, _ unit: String) -> String {
            let s = String(format: v < 10 ? "%.2f" : v < 100 ? "%.1f" : "%.0f", v)
            return (comma ? s.replacingOccurrences(of: ".", with: ",") : s) + " " + unit
        }
        if b >= 1e9 { return f(b / 1e9, L.t("unit.gb")) }
        if b >= 1e6 { return f(b / 1e6, L.t("unit.mb")) }
        return f(max(b / 1e3, 0), L.t("unit.kb"))
    }

    static func sec(_ v: Double) -> String {
        let s = String(format: "%.2f", v)
        return (L.lang == .en ? s : s.replacingOccurrences(of: ".", with: ",")) + " s"
    }

    static func signedSec(_ v: Double) -> String {
        let sign = v >= 0 ? "+" : "−"
        let s = String(format: "%.3f", abs(v))
        return sign + (L.lang == .en ? s : s.replacingOccurrences(of: ".", with: ",")) + " s"
    }

    static func fps(_ v: Double) -> String {
        if abs(v - v.rounded()) < 0.01 { return String(Int(v.rounded())) }
        let s = String(format: "%.2f", v)
        return L.lang == .en ? s : s.replacingOccurrences(of: ".", with: ",")
    }

    static func khz(_ hz: Int) -> String {
        guard hz > 0 else { return "" }
        return hz % 1000 == 0 ? "\(hz / 1000) kHz" : String(format: "%.1f kHz", Double(hz) / 1000)
    }
}
