// mTRIM — détection des tics de langage (multilangue + onomatopées d'hésitation), répétitions/prises ratées et fusion en segments finaux.
import Foundation

enum CutKind: String, Sendable, CaseIterable {
    case silence
    case filler
    case repetition
    case manual
}

struct CutRegion: Identifiable, Sendable, Equatable {
    let id: UUID
    var start: Double
    var end: Double
    var kind: CutKind
    var label: String
    var keptOverride: Bool = false

    init(id: UUID = UUID(), start: Double, end: Double, kind: CutKind, label: String = "", keptOverride: Bool = false) {
        self.id = id
        self.start = start
        self.end = end
        self.kind = kind
        self.label = label
        self.keptOverride = keptOverride
    }

    var duration: Double { max(0, end - start) }

    /// Identifiant reproductible (nature + début) : un passage restauré le reste quand on recalcule.
    static func stableID(_ kind: CutKind, _ start: Double) -> UUID {
        let k = UInt8(CutKind.allCases.firstIndex(of: kind) ?? 0)
        let v = UInt64(max(0, (start * 1000).rounded()))
        let b = (0 ..< 8).map { UInt8(truncatingIfNeeded: v >> (8 * $0)) }
        return UUID(uuid: (0x6D, 0x54, k, 0, 0, 0, 0x40, 0, b[7], b[6], b[5], b[4], b[3], b[2], b[1], b[0]))
    }
}

struct KeptSegment: Identifiable, Sendable, Equatable {
    let id: UUID
    var start: Double
    var end: Double

    init(id: UUID = UUID(), start: Double, end: Double) {
        self.id = id; self.start = start; self.end = end
    }

    var duration: Double { max(0, end - start) }
}

enum SpeechLang: String, CaseIterable, Identifiable {
    case auto
    case fr
    case en
    case es
    case it

    var id: String { rawValue }
    var shortLabel: String {
        switch self {
        case .auto: return "Auto"
        case .fr: return "FR"
        case .en: return "EN"
        case .es: return "ES"
        case .it: return "IT"
        }
    }

    var appleLocale: String {
        switch self {
        case .auto:
            switch L.lang {
            case .fr: return "fr-FR"
            case .en: return "en-US"
            case .es: return "es-ES"
            case .it: return "it-IT"
            }
        case .fr: return "fr-FR"
        case .en: return "en-US"
        case .es: return "es-ES"
        case .it: return "it-IT"
        }
    }

    var whisperCode: String {
        self == .auto ? "auto" : rawValue
    }
}

enum Detectors {
    /// Sons d'hésitation et onomatopées universels (FR, EN, ES, IT, DE…) : captés automatiquement avec variantes allongées (euhhh, ummm, uhhh, hmmm…).
    static let universalHesitations: Set<String> = [
        "euh", "eu", "uh", "um", "erm", "er", "hm", "hmm", "hum", "mm", "mmh", "mhm",
        "ah", "eh", "oh", "uhh", "umm", "uh-huh", "uhhuh", "ahem", "ehm", "bah", "ben",
        "äh", "ähm", "pff", "tsk", "hm-hm"
    ]

    private static let stretchedHesitationRegex = try! NSRegularExpression(
        pattern: #"^(e+u+h+|u+h+|u+m+|e+r+m*|h+u*m+|m+h+m*|a+h+|e+h+m*|o+h+|ä+h+m*|u+h-?h+u+h+|p+f+)$"#,
        options: [.caseInsensitive]
    )

    static let fillersByLang: [SpeechLang: [String]] = [
        .fr: ["euh", "hum", "ben", "bah", "du coup", "en fait", "voilà", "genre", "quoi", "tu vois"],
        .en: ["um", "uh", "erm", "er", "like", "you know", "i mean", "actually", "basically", "kind of", "sort of", "literally"],
        .es: ["eh", "este", "o sea", "pues", "bueno", "vale", "entonces"],
        .it: ["ehm", "allora", "cioè", "tipo", "diciamo", "praticamente", "ecco"],
        .auto: ["euh", "hum", "du coup", "en fait", "um", "uh", "erm", "like", "you know", "i mean", "actually", "o sea", "allora", "cioè"]
    ]

    static func chips(for lang: SpeechLang) -> [String] {
        fillersByLang[lang] ?? fillersByLang[.auto]!
    }

    static let defaultActiveFillers: Set<String> = [
        "euh", "hum", "du coup", "en fait",
        "um", "uh", "erm", "er", "like", "you know", "i mean",
        "eh", "o sea", "ehm", "cioè"
    ]

    static func normalize(_ text: String) -> String {
        text.folding(options: [.diacriticInsensitive, .caseInsensitive], locale: .current)
            .trimmingCharacters(in: .punctuationCharacters.union(.whitespacesAndNewlines))
    }

    static func isUniversalHesitation(_ normalized: String) -> Bool {
        guard !normalized.isEmpty else { return false }
        if universalHesitations.contains(normalized) { return true }
        let range = NSRange(normalized.startIndex ..< normalized.endIndex, in: normalized)
        return stretchedHesitationRegex.firstMatch(in: normalized, range: range) != nil
    }

    /// Repère les tics de langage (1 ou 2 mots consécutifs) et les onomatopées d'hésitation multilangues dans la transcription.
    static func detectFillers(
        words: [TranscriptWord],
        activeFillers: Set<String>,
        includeUniversalHesitations: Bool = true
    ) -> [CutRegion] {
        guard !words.isEmpty else { return [] }
        let normalizedSet = Set(activeFillers.map(normalize).filter { !$0.isEmpty })
        let singles = normalizedSet.filter { !$0.contains(" ") }
        let doubles = normalizedSet.filter { $0.contains(" ") }

        var cuts: [CutRegion] = []
        var i = 0
        while i < words.count {
            let w0 = normalize(words[i].text)
            if i + 1 < words.count {
                let w1 = normalize(words[i + 1].text)
                let pair = "\(w0) \(w1)"
                if doubles.contains(pair), words[i + 1].start - words[i].end < 0.45 {
                    cuts.append(CutRegion(id: CutRegion.stableID(.filler, words[i].start), start: words[i].start, end: words[i + 1].end, kind: .filler, label: "\(words[i].text) \(words[i + 1].text)"))
                    i += 2
                    continue
                }
            }
            if singles.contains(w0) || (includeUniversalHesitations && isUniversalHesitation(w0)) {
                cuts.append(CutRegion(id: CutRegion.stableID(.filler, words[i].start), start: words[i].start, end: words[i].end, kind: .filler, label: words[i].text))
            }
            i += 1
        }
        return cuts
    }

    /// Repère les phrases recommencées (prises ratées) : regroupe les mots en phrases séparées par une pause ≥ 0,45 s
    /// et coupe la prise antérieure lorsque la prise suivante reprend les mêmes 2+ premiers mots dans une fenêtre de 18 s.
    static func detectRepetitions(words: [TranscriptWord]) -> [CutRegion] {
        guard words.count >= 4 else { return [] }

        struct Utterance {
            var words: [TranscriptWord]
            var norm: [String]
            var start: Double { words.first?.start ?? 0 }
            var end: Double { words.last?.end ?? 0 }
        }

        var utterances: [Utterance] = []
        var current: [TranscriptWord] = []
        for w in words {
            if let prev = current.last, w.start - prev.end >= 0.45 {
                let norm = current.map { normalize($0.text) }.filter { !$0.isEmpty }
                if !norm.isEmpty { utterances.append(Utterance(words: current, norm: norm)) }
                current = [w]
            } else {
                current.append(w)
            }
        }
        if !current.isEmpty {
            let norm = current.map { normalize($0.text) }.filter { !$0.isEmpty }
            if !norm.isEmpty { utterances.append(Utterance(words: current, norm: norm)) }
        }

        var cuts: [CutRegion] = []
        for i in 0 ..< max(0, utterances.count - 1) {
            let a = utterances[i]
            let b = utterances[i + 1]
            guard b.start - a.end <= 18.0 else { continue }
            guard a.norm.count >= 2, b.norm.count >= 2 else { continue }

            let prefixLen = min(4, min(a.norm.count, b.norm.count))
            var matches = 0
            for k in 0 ..< prefixLen where a.norm[k] == b.norm[k] { matches += 1 }
            let isRestart = (prefixLen >= 2 && a.norm[0] == b.norm[0] && a.norm[1] == b.norm[1]) ||
                            (prefixLen >= 3 && matches >= 2)
            if isRestart {
                let snippet = a.words.prefix(5).map(\.text).joined(separator: " ") + "…"
                cuts.append(CutRegion(id: CutRegion.stableID(.repetition, a.start), start: a.start, end: a.end, kind: .repetition, label: snippet))
            }
        }
        return cuts
    }
}

enum CutPlanner {
    /// Fusionne toutes les coupes actives (silences avec respiration, tics, répétitions, manuelles) et renvoie les segments gardés.
    static func resolve(
        duration: Double,
        silences: [(start: Double, end: Double)],
        padding: Double,
        enableSilences: Bool,
        fillers: [CutRegion],
        enableFillers: Bool,
        repetitions: [CutRegion],
        enableRepetitions: Bool,
        manualCuts: [CutRegion],
        keptOverrides: Set<UUID>
    ) -> (regions: [CutRegion], kept: [KeptSegment]) {
        guard duration > 0 else { return ([], []) }

        var allRegions: [CutRegion] = []

        if enableSilences {
            for s in silences {
                let a = s.start <= 0.05 ? 0 : s.start + padding
                let b = s.end >= duration - 0.05 ? duration : s.end - padding
                if b - a >= 0.06 {
                    let id = CutRegion.stableID(.silence, s.start)
                    allRegions.append(CutRegion(id: id, start: max(0, a), end: min(duration, b), kind: .silence, label: Fmt.sec(b - a), keptOverride: keptOverrides.contains(id)))
                }
            }
        }
        if enableFillers {
            for var r in fillers {
                r.keptOverride = keptOverrides.contains(r.id)
                allRegions.append(r)
            }
        }
        if enableRepetitions {
            for var r in repetitions {
                r.keptOverride = keptOverrides.contains(r.id)
                allRegions.append(r)
            }
        }
        for var r in manualCuts {
            r.keptOverride = keptOverrides.contains(r.id)
            allRegions.append(r)
        }

        let activeIntervals = allRegions
            .filter { !$0.keptOverride && $0.end > $0.start }
            .sorted { $0.start < $1.start }

        var merged: [(Double, Double)] = []
        for r in activeIntervals {
            if let last = merged.last, r.start <= last.1 + 0.02 {
                merged[merged.count - 1].1 = max(last.1, r.end)
            } else {
                merged.append((r.start, r.end))
            }
        }

        var kept: [KeptSegment] = []
        var cursor = 0.0
        for (a, b) in merged {
            if a - cursor >= 0.05 {
                kept.append(KeptSegment(start: cursor, end: a))
            }
            cursor = max(cursor, b)
        }
        if duration - cursor >= 0.05 {
            kept.append(KeptSegment(start: cursor, end: duration))
        }
        return (allRegions.sorted { $0.start < $1.start }, kept)
    }
}
