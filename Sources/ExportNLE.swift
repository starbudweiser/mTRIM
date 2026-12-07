// mTRIM — export de timelines non destructives : FCPXML 1.11 (Final Cut Pro & DaVinci Resolve) et XMEML v4 (Premiere Pro).
import Foundation

enum ExportTarget: String, CaseIterable, Identifiable {
    case fcp
    case resolve
    case premiere
    case video

    var id: String { rawValue }

    var shortLabel: String {
        switch self {
        case .fcp: return "FCP"
        case .resolve: return "Resolve"
        case .premiere: return "Premiere"
        case .video: return L.t("exp.target.video")
        }
    }

    var fileExtension: String {
        switch self {
        case .fcp, .resolve: return "fcpxml"
        case .premiere: return "xml"
        case .video: return "mp4"
        }
    }

    var buttonTitle: String {
        switch self {
        case .fcp: return L.t("exp.btn.fcp")
        case .resolve: return L.t("exp.btn.resolve")
        case .premiere: return L.t("exp.btn.premiere")
        case .video: return L.t("exp.btn.video")
        }
    }
}

struct ExportTrackItem {
    var info: MediaInfo
    var offsetSeconds: Double // décalage multicam par rapport à la piste maître
    var isMasterAudio: Bool
}

enum ExportNLE {
    private static func xmlEscape(_ s: String) -> String {
        s.replacingOccurrences(of: "&", with: "&amp;")
            .replacingOccurrences(of: "<", with: "&lt;")
            .replacingOccurrences(of: ">", with: "&gt;")
            .replacingOccurrences(of: "\"", with: "&quot;")
            .replacingOccurrences(of: "'", with: "&apos;")
    }

    /// Cadence en fraction exacte : 29,97 = 30000/1001.
    static func rate(_ fps: Double) -> (num: Int, den: Int, ntsc: Bool) {
        let n = Int(fps.rounded())
        if abs(fps - Double(n)) < 0.001 { return (n, 1, false) }
        if abs(fps - Double(n) * 1000 / 1001) < 0.005 { return (n * 1000, 1001, true) }
        return (Int((fps * 100).rounded()), 100, false)
    }

    /// Temps rationnel FCPXML calé sur l'image.
    private static func fcpxTime(_ seconds: Double, fps: Double) -> String {
        let r = rate(fps)
        let frames = Int((max(0, seconds) * Double(r.num) / Double(r.den)).rounded())
        if frames == 0 { return "0s" }
        return "\(frames * r.den)/\(r.num)s"
    }

    /// Ne garde que les portions (en temps maître) présentes dans toutes les pistes.
    static func covered(_ segments: [KeptSegment], by tracks: [ExportTrackItem]) -> [KeptSegment] {
        let lo = tracks.map { -$0.offsetSeconds }.max() ?? 0
        let hi = tracks.map { $0.info.duration - $0.offsetSeconds }.min() ?? 0
        return segments.compactMap {
            let a = max($0.start, lo), b = min($0.end, hi)
            return b - a >= 0.05 ? KeptSegment(start: a, end: b) : nil
        }
    }

    /// Génère un projet FCPXML 1.11 valide (Final Cut Pro & DaVinci Resolve), timeline unique + pistes multicam synchronisées.
    static func makeFCPXML(
        projectName: String,
        tracks: [ExportTrackItem],
        segments: [KeptSegment],
        includeMarkers: Bool
    ) -> String {
        guard let primary = tracks.first else { return "" }
        let fps = primary.info.fps
        let r = rate(fps)
        let width = primary.info.video?.width ?? 1920
        let height = primary.info.video?.height ?? 1080
        let audioRate = primary.info.audio?.sampleRate ?? 48000
        let totalDur = segments.reduce(0.0) { $0 + $1.duration }

        var xml = """
        <?xml version="1.0" encoding="UTF-8"?>
        <!DOCTYPE fcpxml>
        <fcpxml version="1.11">
          <resources>
            <format id="r1" name="FFVideoFormat\(height)p\(Int(fps.rounded()))" frameDuration="\(r.den)/\(r.num)s" width="\(width)" height="\(height)" colorSpace="1-1-1 (Rec. 709)"/>

        """

        for (i, t) in tracks.enumerated() {
            let rid = "r\(i + 2)"
            let src = xmlEscape(t.info.url.absoluteString)
            let name = xmlEscape(t.info.url.deletingPathExtension().lastPathComponent)
            let hasV = t.info.video != nil ? "1" : "0"
            let hasA = t.info.audio != nil ? "1" : "0"
            let ch = t.info.audio?.channels ?? 2
            let sr = t.info.audio?.sampleRate ?? 48000
            xml += """
                <asset id="\(rid)" name="\(name)" start="\(fcpxTime(t.info.startTimecode, fps: fps))" duration="\(fcpxTime(t.info.duration, fps: fps))" hasVideo="\(hasV)" format="r1" hasAudio="\(hasA)" audioSources="\(hasA)" audioChannels="\(ch)" audioRate="\(sr)">
                  <media-rep kind="original-media" src="\(src)"/>
                </asset>

            """
        }

        let safeProj = xmlEscape(projectName)
        xml += """
          </resources>
          <library>
            <event name="mTRIM">
              <project name="\(safeProj)">
                <sequence format="r1" duration="\(fcpxTime(totalDur, fps: fps))" tcStart="0s" tcFormat="NDF" audioLayout="stereo" audioRate="\(audioRate == 44100 ? "44.1k" : "48k")">
                  <spine>

        """

        var timelineCursor = 0.0
        for (segIdx, seg) in segments.enumerated() {
            let pName = xmlEscape(primary.info.url.deletingPathExtension().lastPathComponent)
            let start = primary.info.startTimecode + max(0, seg.start + primary.offsetSeconds)
            let dur = seg.duration
            let offsetStr = fcpxTime(timelineCursor, fps: fps)
            let startStr = fcpxTime(start, fps: fps)
            let durStr = fcpxTime(dur, fps: fps)

            if tracks.count == 1 {
                xml += "            <asset-clip ref=\"r2\" offset=\"\(offsetStr)\" name=\"\(pName)\" start=\"\(startStr)\" duration=\"\(durStr)\""
                if includeMarkers && segIdx > 0 {
                    xml += ">\n              <marker start=\"\(startStr)\" duration=\"\(r.den)/\(r.num)s\" value=\"mTRIM cut\"/>\n            </asset-clip>\n"
                } else {
                    xml += "/>\n"
                }
            } else {
                xml += "            <asset-clip ref=\"r2\" offset=\"\(offsetStr)\" name=\"\(pName)\" start=\"\(startStr)\" duration=\"\(durStr)\">\n"
                for (tIdx, t) in tracks.dropFirst().enumerated() {
                    let lane = t.info.isAudioOnly ? -(tIdx + 1) : (tIdx + 1)
                    let tName = xmlEscape(t.info.url.deletingPathExtension().lastPathComponent)
                    let tStart = t.info.startTimecode + max(0, seg.start + t.offsetSeconds)
                    xml += "              <asset-clip ref=\"r\(tIdx + 3)\" lane=\"\(lane)\" offset=\"\(startStr)\" name=\"\(tName)\" start=\"\(fcpxTime(tStart, fps: fps))\" duration=\"\(durStr)\"/>\n"
                }
                if includeMarkers && segIdx > 0 {
                    xml += "              <marker start=\"\(startStr)\" duration=\"\(r.den)/\(r.num)s\" value=\"mTRIM cut\"/>\n"
                }
                xml += "            </asset-clip>\n"
            }
            timelineCursor += dur
        }

        xml += """
                  </spine>
                </sequence>
              </project>
            </event>
          </library>
        </fcpxml>
        """
        return xml
    }

    private static func timecodeXML(_ info: MediaInfo, tb: Int, ntsc: String, fps: Double) -> String {
        guard !info.timecode.isEmpty else { return "" }
        let frame = Int((info.startTimecode * fps).rounded())
        let format = info.timecode.contains(";") ? "DF" : "NDF"
        return "<timecode><rate><timebase>\(tb)</timebase><ntsc>\(ntsc)</ntsc></rate><string>\(xmlEscape(info.timecode))</string><frame>\(frame)</frame><displayformat>\(format)</displayformat></timecode>"
    }

    /// Génère un projet Premiere Pro XMEML v4 (`.xml`) compatible Premiere Pro et DaVinci Resolve.
    static func makePremiereXML(
        projectName: String,
        tracks: [ExportTrackItem],
        segments: [KeptSegment]
    ) -> String {
        guard let primary = tracks.first else { return "" }
        let fps = primary.info.fps
        let tb = Int(fps.rounded())
        let ntsc = rate(fps).ntsc ? "TRUE" : "FALSE"
        let width = primary.info.video?.width ?? 1920
        let height = primary.info.video?.height ?? 1080
        let sr = primary.info.audio?.sampleRate ?? 48000
        let totalFrames = segments.reduce(0) { $0 + max(1, Int(($1.duration * fps).rounded())) }
        let safeProj = xmlEscape(projectName)

        var xml = """
        <?xml version="1.0" encoding="UTF-8"?>
        <!DOCTYPE xmeml>
        <xmeml version="4">
          <sequence id="seq-1">
            <name>\(safeProj)</name>
            <duration>\(totalFrames)</duration>
            <rate><timebase>\(tb)</timebase><ntsc>\(ntsc)</ntsc></rate>
            <media>
              <video>
                <format>
                  <samplecharacteristics>
                    <width>\(width)</width>
                    <height>\(height)</height>
                    <rate><timebase>\(tb)</timebase><ntsc>\(ntsc)</ntsc></rate>
                  </samplecharacteristics>
                </format>

        """

        // Pistes vidéo
        for (tIdx, t) in tracks.enumerated() where t.info.video != nil {
            xml += "        <track>\n"
            var cursor = 0
            let fileId = "file-\(tIdx + 1)"
            let fName = xmlEscape(t.info.url.lastPathComponent)
            let fURL = xmlEscape(t.info.url.absoluteString)
            let fDur = max(1, Int((t.info.duration * fps).rounded()))
            for (sIdx, seg) in segments.enumerated() {
                let inF = max(0, Int(((seg.start + t.offsetSeconds) * fps).rounded()))
                let lenF = max(1, Int((seg.duration * fps).rounded()))
                let outF = min(fDur, inF + lenF)
                xml += """
                          <clipitem id="vclip-\(tIdx)-\(sIdx)">
                            <name>\(fName)</name>
                            <duration>\(fDur)</duration>
                            <rate><timebase>\(tb)</timebase><ntsc>\(ntsc)</ntsc></rate>
                            <start>\(cursor)</start>
                            <end>\(cursor + lenF)</end>
                            <in>\(inF)</in>
                            <out>\(outF)</out>
                            <file id="\(fileId)">
                              <name>\(fName)</name>
                              <pathurl>\(fURL)</pathurl>
                              <duration>\(fDur)</duration>
                              <rate><timebase>\(tb)</timebase><ntsc>\(ntsc)</ntsc></rate>
                              \(timecodeXML(t.info, tb: tb, ntsc: ntsc, fps: fps))
                            </file>
                          </clipitem>

                """
                cursor += lenF
            }
            xml += "        </track>\n"
        }

        xml += """
              </video>
              <audio>
                <format><samplecharacteristics><depth>16</depth><samplerate>\(sr)</samplerate></samplecharacteristics></format>

        """

        // Pistes audio
        for (tIdx, t) in tracks.enumerated() where t.info.audio != nil {
            xml += "        <track>\n"
            var cursor = 0
            let fileId = "file-\(tIdx + 1)"
            let fName = xmlEscape(t.info.url.lastPathComponent)
            let fURL = xmlEscape(t.info.url.absoluteString)
            let fDur = max(1, Int((t.info.duration * fps).rounded()))
            for (sIdx, seg) in segments.enumerated() {
                let inF = max(0, Int(((seg.start + t.offsetSeconds) * fps).rounded()))
                let lenF = max(1, Int((seg.duration * fps).rounded()))
                let outF = min(fDur, inF + lenF)
                xml += """
                          <clipitem id="aclip-\(tIdx)-\(sIdx)">
                            <name>\(fName)</name>
                            <duration>\(fDur)</duration>
                            <rate><timebase>\(tb)</timebase><ntsc>\(ntsc)</ntsc></rate>
                            <start>\(cursor)</start>
                            <end>\(cursor + lenF)</end>
                            <in>\(inF)</in>
                            <out>\(outF)</out>
                            <file id="\(fileId)">
                              <name>\(fName)</name>
                              <pathurl>\(fURL)</pathurl>
                              <duration>\(fDur)</duration>
                              <rate><timebase>\(tb)</timebase><ntsc>\(ntsc)</ntsc></rate>
                              \(timecodeXML(t.info, tb: tb, ntsc: ntsc, fps: fps))
                            </file>
                          </clipitem>

                """
                cursor += lenF
            }
            xml += "        </track>\n"
        }

        xml += """
              </audio>
            </media>
          </sequence>
        </xmeml>
        """
        return xml
    }
}
