// mTRIM — timeline CoreGraphics : règle temporelle, vignettes, forme d'onde colorée, zones coupées, tête de lecture.
import AppKit
import Combine
import SwiftUI

final class TimelineNSView: NSView {
    static let rulerH: CGFloat = 22
    static let filmH: CGFloat = 34
    static let waveH: CGFloat = 70
    static let gap: CGFloat = 4
    static let totalH: CGFloat = rulerH + gap + filmH + gap + waveH

    // Polices gardées en vie pendant toute la session. Recréées à chaque mouvement de la tête de lecture puis
    // libérées, elles restaient dans le cache d'attributs de texte d'AppKit avec une valeur vide : plantage
    // « attempt to insert nil object » dans sizeWithAttributes (synchronisation multicam).
    private static let bubbleFont = NSFont.monospacedSystemFont(ofSize: 10, weight: .bold)
    private static let bubbleMeasureFont = NSFont.monospacedSystemFont(ofSize: 10, weight: .semibold)
    private static let rulerFont = NSFont.monospacedDigitSystemFont(ofSize: 10, weight: .regular)

    var doc: RushDoc? { didSet { bind() } }
    var player: PlayerModel? { didSet { bind() } }
    var onToggleCut: ((CutRegion) -> Void)?

    private var cancellables = Set<AnyCancellable>()
    private let playLayer = CALayer()
    private let bubble = CATextLayer()

    override var isFlipped: Bool { true }
    override var acceptsFirstResponder: Bool { true }
    override func acceptsFirstMouse(for event: NSEvent?) -> Bool { true }

    override init(frame: NSRect) {
        super.init(frame: frame)
        wantsLayer = true
        layerContentsRedrawPolicy = .duringViewResize
        clipsToBounds = true
        playLayer.backgroundColor = Theme.textNS.cgColor
        playLayer.zPosition = 10
        bubble.fontSize = 10
        bubble.font = Self.bubbleFont
        bubble.alignmentMode = .center
        bubble.foregroundColor = Theme.bgNS.cgColor
        bubble.backgroundColor = Theme.textNS.cgColor
        bubble.cornerRadius = 4
        bubble.zPosition = 11
        bubble.contentsScale = NSScreen.main?.backingScaleFactor ?? 2
        layer?.addSublayer(playLayer)
        layer?.addSublayer(bubble)
    }
    required init?(coder: NSCoder) { fatalError() }

    private func bind() {
        cancellables.removeAll()
        guard let doc, let player else { return }
        doc.objectWillChange.receive(on: RunLoop.main).sink { [weak self] _ in
            self?.needsDisplay = true
        }.store(in: &cancellables)
        player.$time.receive(on: RunLoop.main).sink { [weak self] t in
            self?.setPlayhead(t)
        }.store(in: &cancellables)
        doc.filmstrip.onChange = { [weak self] in self?.needsDisplay = true }
        needsDisplay = true
        setPlayhead(player.time)
    }

    private func x(_ t: Double) -> CGFloat {
        guard let d = doc, d.viewSpan > 0 else { return 0 }
        return CGFloat((t - d.viewStart) / d.viewSpan) * bounds.width
    }

    private func time(_ x: CGFloat) -> Double {
        guard let d = doc, bounds.width > 0 else { return 0 }
        return min(max(d.viewStart + Double(x / bounds.width) * d.viewSpan, 0), d.duration)
    }

    func setPlayhead(_ t: Double) {
        guard let d = doc else { return }
        if player?.isPlaying == true, (t > d.viewStart + d.viewSpan * 0.96 || t < d.viewStart) {
            d.ensureVisible(t)
        }
        let px = x(t)
        CATransaction.begin()
        CATransaction.setDisableActions(true)
        playLayer.frame = CGRect(x: px - 1, y: Self.rulerH, width: 2, height: max(bounds.height - Self.rulerH, 0))
        let label = Fmt.time(t) as NSString
        bubble.string = label
        let w = label.size(withAttributes: [.font: Self.bubbleMeasureFont]).width + 10
        bubble.frame = CGRect(x: min(max(px - w / 2, 0), max(0, bounds.width - w)), y: 3, width: w, height: 15)
        let visible = px >= -1 && px <= bounds.width + 1
        playLayer.isHidden = !visible
        bubble.isHidden = !visible
        CATransaction.commit()
    }

    override func layout() {
        super.layout()
        if let p = player { setPlayhead(p.time) }
    }

    private func niceStep(_ pxPerSec: Double) -> Double {
        for s in [0.2, 0.5, 1, 2, 5, 10, 15, 30, 60, 120, 300, 600, 1800] where s * pxPerSec >= 76 { return s }
        return 1800
    }

    override func draw(_ dirty: NSRect) {
        guard let d = doc, let ctx = NSGraphicsContext.current?.cgContext, bounds.width > 2 else { return }
        let w = bounds.width
        let filmY = Self.rulerH + Self.gap
        let waveY = filmY + Self.filmH + Self.gap
        let t0 = d.viewStart
        let t1 = d.viewStart + d.viewSpan
        let pps = Double(w) / max(d.viewSpan, 0.1)

        // 1. Règle temporelle
        let step = niceStep(pps)
        let attrs: [NSAttributedString.Key: Any] = [
            .font: Self.rulerFont,
            .foregroundColor: Theme.text2NS
        ]
        ctx.setFillColor(Theme.lineNS.cgColor)
        ctx.fill(CGRect(x: 0, y: Self.rulerH - 1, width: w, height: 1))
        var tick = (t0 / step).rounded(.down) * step
        while tick <= t1 + step {
            let px = x(tick)
            if px >= -30 && px <= w + 30 {
                ctx.setFillColor(Theme.text2NS.withAlphaComponent(0.6).cgColor)
                ctx.fill(CGRect(x: px, y: Self.rulerH - 7, width: 1, height: 7))
                let s = Fmt.time(tick, decimals: step < 1) as NSString
                s.draw(at: NSPoint(x: px + 3, y: 3), withAttributes: attrs)
            }
            tick += step
        }

        // 2. Piste vignettes (filmstrip)
        let filmRect = CGRect(x: 0, y: filmY, width: w, height: Self.filmH)
        ctx.saveGState()
        ctx.addPath(CGPath(roundedRect: filmRect, cornerWidth: 4, cornerHeight: 4, transform: nil))
        ctx.clip()
        ctx.setFillColor(Theme.ctlNS.cgColor)
        ctx.fill(filmRect)
        if d.hasVideo {
            let n = Filmstrip.count
            for i in 0 ..< n {
                let a = Double(i) / Double(n) * d.duration
                let b = Double(i + 1) / Double(n) * d.duration
                guard b >= t0, a <= t1, let img = d.filmstrip.image(i) else { continue }
                let rx = x(a)
                let rw = max(x(b) - rx, 1)
                ctx.saveGState()
                ctx.clip(to: CGRect(x: rx, y: filmY, width: rw, height: Self.filmH))
                let ih = Self.filmH
                let iw = ih * Filmstrip.thumbSize.width / Filmstrip.thumbSize.height
                let ox = rx + (rw - iw) / 2
                ctx.translateBy(x: ox, y: filmY + ih)
                ctx.scaleBy(x: 1, y: -1)
                ctx.draw(img, in: CGRect(x: 0, y: 0, width: iw, height: ih))
                ctx.restoreGState()
            }
        }
        // Voile rouge sur les coupes dans le filmstrip
        for r in d.regions where !r.keptOverride && r.end >= t0 && r.start <= t1 {
            let rx = x(r.start)
            let rw = max(x(r.end) - rx, 1.5)
            ctx.setFillColor(cutColor(r.kind).withAlphaComponent(0.38).cgColor)
            ctx.fill(CGRect(x: rx, y: filmY, width: rw, height: Self.filmH))
        }
        ctx.restoreGState()

        // 3. Forme d'onde et bandes de coupes
        let waveRect = CGRect(x: 0, y: waveY, width: w, height: Self.waveH)
        ctx.saveGState()
        ctx.addPath(CGPath(roundedRect: waveRect, cornerWidth: 4, cornerHeight: 4, transform: nil))
        ctx.clip()
        ctx.setFillColor(Theme.textNS.withAlphaComponent(0.05).cgColor)
        ctx.fill(waveRect)

        // Mise à jour dynamique des couleurs de la tête de lecture selon le thème (contraste fort, zéro ton sur ton)
        effectiveAppearance.performAsCurrentDrawingAppearance {
            playLayer.backgroundColor = Theme.textNS.cgColor
            bubble.backgroundColor = Theme.textNS.cgColor
            bubble.foregroundColor = Theme.bgNS.cgColor
        }

        // Bandes colorées de coupes actives
        let activeCuts = d.regions.filter { !$0.keptOverride && $0.end >= t0 && $0.start <= t1 }
        for r in activeCuts {
            let rx = x(r.start)
            let rw = max(x(r.end) - rx, 1.5)
            let c = cutColor(r.kind)
            ctx.setFillColor(c.withAlphaComponent(0.24).cgColor)
            ctx.fill(CGRect(x: rx, y: waveY, width: rw, height: Self.waveH))
            ctx.setFillColor(c.withAlphaComponent(0.85).cgColor)
            ctx.fill(CGRect(x: rx, y: waveY, width: 1, height: Self.waveH))
            ctx.fill(CGRect(x: rx + rw - 1, y: waveY, width: 1, height: Self.waveH))
        }

        // Bâtons de forme d'onde : bleu pastel pour la parole gardée (contraste net face aux coupes rose/abricot/lavande)
        if let prof = d.loudness {
            let mid = waveY + Self.waveH / 2
            let half = Self.waveH / 2 - 4
            let barW: CGFloat = 2.5
            let strideX: CGFloat = 4.5
            var px: CGFloat = 0
            while px < w {
                let ta = time(px)
                let tb = time(px + strideX)
                let amp = CGFloat(pow(Double(min(prof.peak(from: ta, to: tb) * 1.4, 1)), 0.65)) * half
                let h = max(amp * 2, 2)
                let rect = CGRect(x: px, y: mid - h / 2, width: barW, height: h)
                let midT = (ta + tb) * 0.5
                if let hit = activeCuts.first(where: { midT >= $0.start && midT <= $0.end }) {
                    if hit.kind == .silence {
                        ctx.setFillColor(Theme.text2NS.withAlphaComponent(0.35).cgColor)
                    } else {
                        ctx.setFillColor(cutColor(hit.kind).withAlphaComponent(0.95).cgColor)
                    }
                } else {
                    ctx.setFillColor(Theme.accentNS.cgColor)
                }
                ctx.addPath(CGPath(roundedRect: rect, cornerWidth: 1, cornerHeight: 1, transform: nil))
                ctx.fillPath()
                px += strideX
            }
        }
        ctx.restoreGState()
    }

    private func cutColor(_ kind: CutKind) -> NSColor {
        switch kind {
        case .silence, .manual: return Theme.dangerNS
        case .filler: return Theme.warnNS
        case .repetition: return Theme.violetNS
        }
    }

    override func mouseDown(with event: NSEvent) {
        let pt = convert(event.locationInWindow, from: nil)
        let t = time(pt.x)
        if event.clickCount == 2, let d = doc, let hit = d.regions.first(where: { t >= $0.start && t <= $0.end }) {
            onToggleCut?(hit)
            return
        }
        player?.seek(t)
    }

    override func mouseDragged(with event: NSEvent) {
        let pt = convert(event.locationInWindow, from: nil)
        player?.seek(time(pt.x))
    }

    override func scrollWheel(with event: NSEvent) {
        guard let d = doc else { return }
        if event.modifierFlags.contains(.command) {
            let pt = convert(event.locationInWindow, from: nil)
            let factor = event.scrollingDeltaY > 0 ? 1.25 : 0.8
            d.zoom(by: factor, around: time(pt.x))
        } else {
            let delta = Double(-event.scrollingDeltaX - event.scrollingDeltaY) / Double(max(bounds.width, 1)) * d.viewSpan * 0.5
            d.viewStart = min(max(d.viewStart + delta, 0), max(0, d.duration - d.viewSpan))
        }
    }
}

struct TimelineRepresentable: NSViewRepresentable {
    @ObservedObject var doc: RushDoc
    let player: PlayerModel
    let onToggleCut: (CutRegion) -> Void

    func makeNSView(context: Context) -> TimelineNSView {
        let v = TimelineNSView()
        v.doc = doc
        v.player = player
        v.onToggleCut = onToggleCut
        return v
    }

    func updateNSView(_ nsView: TimelineNSView, context: Context) {
        if nsView.doc !== doc { nsView.doc = doc }
        if nsView.player !== player { nsView.player = player }
        nsView.onToggleCut = onToggleCut
        nsView.needsDisplay = true
    }
}
