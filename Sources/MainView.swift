// mTRIM — fenêtre principale Flat Mat (3 colonnes : Rushes, Lecteur+Transport+Timeline, Coupes/Texte/Multicam + Export).
import AppKit
import SwiftUI

struct FlowChipsLayout: Layout {
    var spacing: CGFloat = 5
    func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) -> CGSize {
        arrange(proposal.width ?? 280, subviews).size
    }
    func placeSubviews(in b: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) {
        let r = arrange(b.width, subviews)
        for (i, f) in r.frames.enumerated() {
            subviews[i].place(at: CGPoint(x: b.minX + f.minX, y: b.minY + f.minY), proposal: .unspecified)
        }
    }
    private func arrange(_ width: CGFloat, _ subviews: Subviews) -> (size: CGSize, frames: [CGRect]) {
        var x: CGFloat = 0, y: CGFloat = 0, rowH: CGFloat = 0, maxW: CGFloat = 0
        var frames: [CGRect] = []
        for s in subviews {
            let sz = s.sizeThatFits(.unspecified)
            if x > 0, x + sz.width > width { x = 0; y += rowH + spacing; rowH = 0 }
            frames.append(CGRect(origin: CGPoint(x: x, y: y), size: sz))
            x += sz.width + spacing
            rowH = max(rowH, sz.height)
            maxW = max(maxW, x - spacing)
        }
        return (CGSize(width: maxW, height: y + rowH), frames)
    }
}

struct RootZoomView: View {
    @ObservedObject var model: AppModel
    var body: some View {
        ZoomedContent(zoom: CGFloat(model.interfaceZoom)) {
            MainView(model: model)
        }
        .id("\(model.readableFont)-\(model.textScale)") // réactualise police et taille du texte
    }
}

struct MainView: View {
    @ObservedObject var model: AppModel

    var body: some View {
        ZStack {
            VStack(spacing: 0) {
                TopBar(model: model)
                Rectangle().fill(Theme.line).frame(height: 0.5)
                HStack(spacing: 0) {
                    SidebarView(model: model).frame(width: Theme.sidebarWidth)
                    Rectangle().fill(Theme.line).frame(width: 0.5)
                    if let doc = model.current {
                        CenterEditorView(model: model, doc: doc, player: model.player).id(doc.id)
                        RightPanelView(model: model, doc: doc).frame(width: Theme.rightWidth).id(doc.id)
                    } else {
                        EmptyStateView(model: model)
                    }
                }
            }

            if model.showExportSheet, let doc = model.current {
                ExportSheetOverlay(model: model, doc: doc)
            }
            if model.showShortcuts {
                ShortcutsOverlay(model: model)
            }
            if let toast = model.toast {
                VStack {
                    Spacer()
                    Text(toast)
                        .font(Theme.font(size: 12.5, weight: .semibold))
                        .foregroundStyle(Theme.onAccent)
                        .padding(.horizontal, 14)
                        .frame(minHeight: Theme.s(32))
                        .background(Theme.accent, in: Capsule())
                        .padding(.bottom, 18)
                }
                .transition(.opacity)
            }
        }
        .background(Theme.bg)
        .onDrop(of: [.fileURL], isTargeted: nil) { providers in
            for p in providers {
                _ = p.loadObject(ofClass: URL.self) { url, _ in
                    if let url { DispatchQueue.main.async { AppModel.shared.open([url]) } }
                }
            }
            return true
        }
        .animation(.easeOut(duration: 0.15), value: model.toast)
    }
}

// MARK: - Barre de titre (52 px, alignée sur WindowChrome)

struct TopBar: View {
    @ObservedObject var model: AppModel

    var body: some View {
        HStack(spacing: 12) {
            Spacer().frame(width: WindowChrome.nameX - 16)
            HStack(alignment: .firstTextBaseline, spacing: 12) {
                (Text("m").foregroundColor(Theme.brand) + Text("TRIM").foregroundColor(Theme.text))
                    .font(Theme.font(size: 15, weight: .bold))
                if let d = model.current {
                    HStack(spacing: 0) {
                        Text(d.name).fontWeight(.semibold).foregroundStyle(Theme.text)
                        Text(" · " + d.info.summary).foregroundStyle(Theme.text2)
                    }
                    .font(Theme.font(size: 12))
                    .lineLimit(1)
                    .truncationMode(.middle)
                    .help(d.name)
                }
            }
            .allowsHitTesting(false)

            Spacer(minLength: 12).allowsHitTesting(false)

            HStack(spacing: 8) {
                if let d = model.current {
                    RemovedTag(doc: d).id(d.id)
                }
                Button { model.showShortcuts.toggle() } label: {
                    HStack(spacing: 6) { Text(L.t("bar.shortcuts")); KeyCap("⌘/") }
                }
                .buttonStyle(FlatButton(height: WindowChrome.buttonHeight))

                Button { AppDelegate.shared?.openSettings() } label: {
                    Image(systemName: "gearshape").font(.system(size: 13, weight: .medium))
                }
                .buttonStyle(FlatButton(height: WindowChrome.buttonHeight))
                .help(L.t("bar.settings"))
            }
            .fixedSize()
        }
        .padding(.horizontal, 16)
        .frame(height: Theme.barHeight)
        .background(WindowDragArea())
        .background(Theme.win)
    }
}

private struct RemovedTag: View {
    @ObservedObject var doc: RushDoc
    var body: some View {
        if doc.removedDuration > 0.1 {
            Tag(text: L.t("bar.removed", Fmt.time(doc.removedDuration, decimals: false), doc.removedPercent), kind: .ok)
        }
    }
}

// MARK: - Colonne gauche : Rushes

struct SidebarView: View {
    @ObservedObject var model: AppModel

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            SectionTitle(L.t("side.title", model.docs.count))
                .padding(.horizontal, 4)
                .padding(.bottom, 4)

            if model.docs.isEmpty {
                Text(L.t("side.empty"))
                    .font(Theme.font(size: 11.5))
                    .foregroundStyle(Theme.text2)
                    .padding(4)
            } else {
                ScrollView(showsIndicators: false) {
                    VStack(spacing: 4) {
                        ForEach(model.docs) { doc in
                            RushRow(model: model, doc: doc, selected: model.current?.id == doc.id)
                        }
                    }
                }
            }

            Spacer(minLength: 0)

            VStack(spacing: 5) {
                Text(L.t("side.drop")).font(Theme.font(size: 12, weight: .semibold)).foregroundStyle(Theme.text)
                Text(L.t("side.dropHint")).font(Theme.font(size: 11)).foregroundStyle(Theme.text2)
                Text("MOV · MP4 · MKV · MXF · WAV · MP3").font(Theme.font(size: 10)).foregroundStyle(Theme.text2)
            }
            .padding(.vertical, 13)
            .padding(.horizontal, 10)
            .frame(maxWidth: .infinity)
            .overlay(RoundedRectangle(cornerRadius: Theme.rCard, style: .continuous).strokeBorder(Theme.line, style: StrokeStyle(lineWidth: 1.5, dash: [5, 4])))
            .contentShape(Rectangle())
            .onTapGesture { model.chooseFiles() }
        }
        .padding(.horizontal, 12)
        .padding(.vertical, 14)
        .background(Theme.win)
    }
}

struct RushRow: View {
    @ObservedObject var model: AppModel
    @ObservedObject var doc: RushDoc
    let selected: Bool

    var body: some View {
        HStack(spacing: 10) {
            Text(doc.info.ext.uppercased())
                .font(Theme.font(size: 9.5, weight: .bold))
                .foregroundStyle(Theme.text)
                .frame(width: Theme.s(34), height: Theme.s(34))
                .background(Theme.ctl, in: RoundedRectangle(cornerRadius: Theme.rControl, style: .continuous))

            VStack(alignment: .leading, spacing: 2) {
                Text(doc.name)
                    .font(Theme.font(size: 12.5, weight: .semibold))
                    .foregroundStyle(Theme.text)
                    .lineLimit(1)
                    .truncationMode(.middle)
                    .help(doc.name)
                Text("\(Fmt.time(doc.duration, decimals: false)) · \(Fmt.size(doc.info.size))")
                    .font(Theme.font(size: 11))
                    .monospacedDigit()
                    .foregroundStyle(Theme.text2)
                    .lineLimit(1)
                HStack(spacing: 4) {
                    Spacer(minLength: 0)
                    if doc.removedPercent > 0 {
                        Tag(text: "−\(doc.removedPercent) %", kind: .ok)
                    }
                    if doc.isMasterAudio && model.docs.count > 1 {
                        Tag(text: L.t("side.master"), kind: .ok)
                    } else if model.docs.count > 1 {
                        Tag(text: doc.camRole, kind: selected ? .accent : .plain)
                    }
                }
                .padding(.top, 2)
            }
        }
        .padding(8)
        .frame(maxWidth: .infinity, alignment: .leading)
        .selectableSurface(selected: selected)
        .contentShape(Rectangle())
        .onTapGesture { model.select(doc) }
        .contextMenu {
            if model.docs.count > 1 {
                Button(L.t("mc.setMaster")) { model.setMaster(doc) }
            }
            Button(L.t("side.close")) { model.close(doc) }
        }
    }
}

// MARK: - État vide

struct EmptyStateView: View {
    @ObservedObject var model: AppModel

    var body: some View {
        VStack(spacing: 12) {
            Image(systemName: "scissors")
                .font(.system(size: 26, weight: .medium))
                .foregroundStyle(Theme.brand)
                .frame(width: 64, height: 64)
                .background(Theme.ctl, in: RoundedRectangle(cornerRadius: 16, style: .continuous))
            Text(L.t("empty.title"))
                .font(Theme.font(size: 19, weight: .bold))
                .foregroundStyle(Theme.text)
            Text(L.t("empty.sub"))
                .font(Theme.font(size: 12.5))
                .foregroundStyle(Theme.text2)
                .multilineTextAlignment(.center)
                .frame(maxWidth: 460)
            Button { model.chooseFiles() } label: {
                HStack(spacing: 8) { Text(L.t("empty.choose")); KeyCap("⌘O") }
            }
            .buttonStyle(FlatButton(kind: .primary, height: 36))
            Text(L.t("empty.local"))
                .font(Theme.font(size: 11))
                .foregroundStyle(Theme.text2)
        }
        .padding(40)
        .frame(maxWidth: 540)
        .overlay(RoundedRectangle(cornerRadius: 16, style: .continuous).strokeBorder(Theme.line, style: StrokeStyle(lineWidth: 1.5, dash: [6, 5])))
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }
}

// MARK: - Colonne centre : Lecteur + Transport + Timeline

struct CenterEditorView: View {
    @ObservedObject var model: AppModel
    @ObservedObject var doc: RushDoc
    @ObservedObject var player: PlayerModel

    var body: some View {
        VStack(spacing: 10) {
            PlayerCardView(doc: doc, player: player)
            TransportBarView(model: model, doc: doc, player: player)
            TimelineCardView(model: model, doc: doc, player: player)
        }
        .padding(14)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }
}

struct PlayerCardView: View {
    @ObservedObject var doc: RushDoc
    @ObservedObject var player: PlayerModel

    private var activeCut: CutRegion? {
        doc.regions.first { !$0.keptOverride && player.time >= $0.start && player.time <= $0.end }
    }

    private var segmentIndex: Int? {
        doc.keptSegments.firstIndex { player.time >= $0.start - 0.01 && player.time <= $0.end + 0.01 }
    }

    var body: some View {
        ZStack {
            Theme.media
            if doc.hasVideo {
                PlayerSurface(player: player.player)
            } else {
                VStack(spacing: 8) {
                    Image(systemName: "waveform").font(.system(size: 40, weight: .light))
                    Text(doc.name).font(Theme.font(size: 13)).lineLimit(1).truncationMode(.middle)
                }
                .foregroundStyle(.white.opacity(0.75))
                .padding(.horizontal, 24)
            }

            VStack {
                HStack {
                    overlayPill(doc.name, fill: .black.opacity(0.62))
                    Spacer()
                    if let cut = activeCut {
                        overlayPill(cutStatusText(cut.kind), fill: cutStatusColor(cut.kind), fg: Theme.onAccent, bold: true)
                    } else if let idx = segmentIndex {
                        overlayPill(L.t("player.speech", idx + 1, doc.keptSegments.count), fill: Theme.ok, fg: Theme.onAccent, bold: true)
                    }
                }
                Spacer()
                HStack {
                    overlayPill(Fmt.time(player.time), fill: .black.opacity(0.68), mono: true)
                    Spacer()
                    if doc.hasVideo {
                        overlayPill(L.t("player.frame", Int(player.time * doc.info.fps + 0.5), Fmt.fps(doc.info.fps)), fill: .black.opacity(0.68))
                    }
                }
            }
            .padding(12)
        }
        .clipShape(RoundedRectangle(cornerRadius: Theme.rCard, style: .continuous))
        .overlay(RoundedRectangle(cornerRadius: Theme.rCard, style: .continuous).strokeBorder(Theme.line, lineWidth: 0.5))
        .frame(maxHeight: .infinity)
    }

    private func overlayPill(_ text: String, fill: Color, fg: Color = .white, bold: Bool = false, mono: Bool = false) -> some View {
        Text(text)
            .font(Theme.font(size: mono ? 12.5 : 11.5, weight: (bold || mono) ? .semibold : .regular, mono: mono))
            .monospacedDigit()
            .foregroundStyle(fg)
            .lineLimit(1)
            .padding(.horizontal, 10)
            .frame(minHeight: Theme.s(22))
            .background(fill, in: Capsule())
    }

    private func cutStatusText(_ k: CutKind) -> String {
        switch k {
        case .silence: return L.t("player.cut.silence")
        case .filler: return L.t("player.cut.filler")
        case .repetition: return L.t("player.cut.repetition")
        case .manual: return L.t("player.cut.manual")
        }
    }

    private func cutStatusColor(_ k: CutKind) -> Color {
        switch k {
        case .silence, .manual: return Theme.danger.opacity(0.88)
        case .filler: return Theme.warn.opacity(0.9)
        case .repetition: return Theme.violet.opacity(0.88)
        }
    }
}

struct TransportBarView: View {
    @ObservedObject var model: AppModel
    @ObservedObject var doc: RushDoc
    @ObservedObject var player: PlayerModel

    var body: some View {
        ViewThatFits(in: .horizontal) {
            HStack(spacing: 8) { transport; Spacer(minLength: 8); actions }
            VStack(spacing: 6) {
                HStack(spacing: 8) { transport; Spacer(minLength: 0) }
                HStack(spacing: 8) { Spacer(minLength: 0); actions }
            }
        }
    }

    private var transport: some View {
        HStack(spacing: 8) {
            HStack(alignment: .firstTextBaseline, spacing: 4) {
                Text(Fmt.time(player.time))
                    .font(Theme.font(size: 18, weight: .semibold))
                    .monospacedDigit()
                Text("/ " + Fmt.time(doc.duration, decimals: false))
                    .font(Theme.font(size: 11.5))
                    .monospacedDigit()
                    .foregroundStyle(Theme.text2)
            }
            .fixedSize()

            iconBtn("backward.end.fill") {
                if let prev = doc.regions.last(where: { !$0.keptOverride && $0.start < player.time - 0.08 }) {
                    player.seek(prev.start)
                } else {
                    player.seek(0)
                }
            }
            Button { player.togglePlay() } label: {
                Image(systemName: player.isPlaying ? "pause.fill" : "play.fill")
                    .font(.system(size: 13, weight: .semibold))
                    .frame(width: 40, height: 32)
                    .foregroundStyle(Theme.onAccent)
                    .background(Theme.accent, in: RoundedRectangle(cornerRadius: Theme.rControl, style: .continuous))
            }
            .buttonStyle(.plain)

            iconBtn("forward.end.fill") {
                if let next = doc.regions.first(where: { !$0.keptOverride && $0.start > player.time + 0.08 }) {
                    player.seek(next.start)
                } else {
                    player.seek(doc.duration)
                }
            }
        }
        .fixedSize()
    }

    private var actions: some View {
        HStack(spacing: 8) {
            Button { model.opts.skipCutsOnPlayback.toggle() } label: {
                Chip(text: L.t("tr.skip"), on: model.opts.skipCutsOnPlayback)
            }
            .buttonStyle(.plain)

            Button { doc.markKeepAt(player.time, opts: model.opts) } label: {
                HStack(spacing: 6) { Text(L.t("tr.keep")); KeyCap("K") }
            }
            .buttonStyle(FlatButton(height: 32))

            Button { doc.markCutAt(player.time, opts: model.opts) } label: {
                HStack(spacing: 6) { Text(L.t("tr.cut")); KeyCap("X") }
            }
            .buttonStyle(FlatButton(height: 32))
        }
        .fixedSize()
    }

    private func iconBtn(_ sym: String, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Image(systemName: sym)
                .font(.system(size: 12, weight: .semibold))
                .frame(width: 32, height: 32)
                .foregroundStyle(Theme.text)
                .background(Theme.ctl, in: RoundedRectangle(cornerRadius: Theme.rControl, style: .continuous))
        }
        .buttonStyle(.plain)
    }
}

struct TimelineCardView: View {
    @ObservedObject var model: AppModel
    @ObservedObject var doc: RushDoc
    let player: PlayerModel

    private var zoomBinding: Binding<Double> {
        Binding(
            get: {
                let maxZ = log(max(doc.duration / 2.0, 1.0001))
                return maxZ > 0 ? min(max(log(max(doc.duration / max(doc.viewSpan, 0.1), 1)) / maxZ, 0), 1) : 0
            },
            set: { v in
                let target = doc.duration / exp(v * log(max(doc.duration / 2.0, 1.0001)))
                doc.zoom(by: doc.viewSpan / max(target, 0.1), around: player.time)
            }
        )
    }

    var body: some View {
        VStack(spacing: 0) {
            ViewThatFits(in: .horizontal) {
                HStack(spacing: 8) {
                    zoomControls
                    Spacer(minLength: 8)
                    HStack(spacing: 6) { cutFilters }.fixedSize()
                }
                VStack(alignment: .leading, spacing: 6) {
                    zoomControls
                    FlowChipsLayout(spacing: 6) { cutFilters }
                        .frame(maxWidth: .infinity, alignment: .leading)
                }
            }
            .padding(.bottom, 6)

            TimelineRepresentable(doc: doc, player: player) { region in
                doc.toggleRegion(region, opts: model.opts)
            }
            .frame(height: TimelineNSView.totalH)

            FlowChipsLayout(spacing: 12) {
                legendItem(L.t("key.space"), L.t("key.play"))
                legendItem("S", L.t("key.skip"))
                legendItem("K", L.t("key.keep"))
                legendItem("X", L.t("key.cut"))
                legendItem("←→", L.t("key.frame"))
                legendItem("⌘Z", L.t("key.undo"))
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(.top, 8)
            .overlay(alignment: .top) { Rectangle().fill(Theme.line).frame(height: 0.5) }
            .padding(.top, 8)
        }
        .padding(.horizontal, 12)
        .padding(.top, 10)
        .padding(.bottom, 8)
        .background(Theme.solid, in: RoundedRectangle(cornerRadius: Theme.rCard, style: .continuous))
        .overlay(RoundedRectangle(cornerRadius: Theme.rCard, style: .continuous).strokeBorder(Theme.line, lineWidth: 0.5))
    }

    private var zoomControls: some View {
        HStack(spacing: 8) {
                Text(L.t("tl.zoom")).font(Theme.font(size: 11)).foregroundStyle(Theme.text2)
                FlatSlider(value: zoomBinding).frame(width: 84)
                Text(String(format: "%.0f×", max(doc.duration / max(doc.viewSpan, 0.1), 1)))
                    .font(Theme.font(size: 11))
                    .monospacedDigit()
                    .foregroundStyle(Theme.text2)
                    .frame(minWidth: 26, alignment: .leading)
        }
    }

    @ViewBuilder private var cutFilters: some View {
                Button {
                    model.opts.enableSilences.toggle()
                    model.recomputeCurrent()
                } label: {
                    Chip(text: L.t("tl.silences", doc.cutCount(.silence)), on: false, dotColor: Theme.danger)
                        .opacity(model.opts.enableSilences ? 1 : 0.45)
                }.buttonStyle(.plain)

                Button {
                    model.opts.enableFillers.toggle()
                    model.recomputeCurrent()
                } label: {
                    Chip(text: L.t("tl.fillers", doc.cutCount(.filler)), on: false, dotColor: Theme.warn)
                        .opacity(model.opts.enableFillers ? 1 : 0.45)
                }.buttonStyle(.plain)

                Button {
                    model.opts.enableRepetitions.toggle()
                    model.recomputeCurrent()
                } label: {
                    Chip(text: L.t("tl.repetitions", doc.cutCount(.repetition)), on: false, dotColor: Theme.violet)
                        .opacity(model.opts.enableRepetitions ? 1 : 0.45)
                }.buttonStyle(.plain)
    }

    private func legendItem(_ key: String, _ label: String) -> some View {
        HStack(spacing: 5) {
            KeyCap(key)
            Text(label).font(Theme.font(size: 10.5)).foregroundStyle(Theme.text2).lineLimit(1)
        }
        .fixedSize()
    }
}

// MARK: - Colonne droite : Coupes / Texte / Multicam + Export

struct RightPanelView: View {
    @ObservedObject var model: AppModel
    @ObservedObject var doc: RushDoc

    var body: some View {
        VStack(spacing: 10) {
            Segmented(
                options: [(.cuts, L.t("tab.cuts")), (.text, L.t("tab.text")), (.multicam, L.t("tab.multicam"))],
                selection: $model.rightTab,
                cardStyle: true
            )

            ScrollView(showsIndicators: false) {
                VStack(spacing: 9) {
                    switch model.rightTab {
                    case .cuts: CutsTabView(model: model, doc: doc)
                    case .text: TextTabView(model: model, doc: doc)
                    case .multicam: MulticamTabView(model: model)
                    }
                }
            }

            ExportBarView(model: model, doc: doc)
        }
        .padding(.top, 14)
        .padding(.bottom, 14)
        .padding(.trailing, 14)
    }
}

struct CutsTabView: View {
    @ObservedObject var model: AppModel
    @ObservedObject var doc: RushDoc

    var body: some View {
        // Carte Silences
        Card {
            HStack {
                Text(L.t("cuts.silences")).font(Theme.font(size: 13, weight: .semibold)).foregroundStyle(Theme.text)
                Spacer()
                Tag(
                    text: model.opts.enableSilences ? "−\(Fmt.time(doc.cutDuration(.silence), decimals: false)) · \(doc.cutCount(.silence))" : L.t("cuts.disabled"),
                    kind: model.opts.enableSilences ? .ok : .plain
                )
                FlatSwitch(isOn: Binding(
                    get: { model.opts.enableSilences },
                    set: { model.opts.enableSilences = $0; model.recomputeCurrent() }
                ))
            }

            if doc.isMeasuring {
                ProgressView(value: doc.loudnessProgress).tint(Theme.accent)
                Text(L.t("cuts.measuring", Int((doc.loudnessProgress * 100).rounded())))
                    .font(Theme.font(size: 11.5)).foregroundStyle(Theme.text2)
            } else {
                paramRow(L.t("cuts.threshold"), "\(Int(model.opts.thresholdDB.rounded())) dB") {
                    FlatSlider(value: Binding(
                        get: { model.opts.thresholdDB },
                        set: { model.opts.thresholdDB = $0.rounded(); model.recomputeCurrent() }
                    ), range: -52 ... -24)
                }
                paramRow(L.t("cuts.minDur"), Fmt.sec(model.opts.minSilenceDuration)) {
                    FlatSlider(value: Binding(
                        get: { model.opts.minSilenceDuration },
                        set: { model.opts.minSilenceDuration = ($0 * 20).rounded() / 20; model.recomputeCurrent() }
                    ), range: 0.15 ... 1.20)
                }
                paramRow(L.t("cuts.padding"), Fmt.sec(model.opts.padding)) {
                    FlatSlider(value: Binding(
                        get: { model.opts.padding },
                        set: { model.opts.padding = ($0 * 50).rounded() / 50; model.recomputeCurrent() }
                    ), range: 0.0 ... 0.40)
                }
                if let prof = doc.loudness {
                    Text(L.t("cuts.floor", Int(prof.floorDB.rounded())))
                        .font(Theme.font(size: 11)).foregroundStyle(Theme.text2)
                }
            }
        }

        // Carte Tics de langage
        Card {
            HStack {
                Text(L.t("cuts.fillers")).font(Theme.font(size: 13, weight: .semibold)).foregroundStyle(Theme.text)
                Spacer()
                Tag(
                    text: model.opts.enableFillers ? "−\(Fmt.time(doc.cutDuration(.filler), decimals: false)) · \(doc.cutCount(.filler))" : L.t("cuts.disabled"),
                    kind: model.opts.enableFillers ? .warn : .plain
                )
                FlatSwitch(isOn: Binding(
                    get: { model.opts.enableFillers },
                    set: { model.opts.enableFillers = $0; model.recomputeCurrent() }
                ))
            }

            // Sélecteur de langue de parole / tics (Auto, FR, EN, ES, IT)
            HStack(spacing: 3) {
                ForEach(SpeechLang.allCases) { sl in
                    Button {
                        model.opts.speechLang = sl
                    } label: {
                        Text(sl.shortLabel)
                            .font(Theme.font(size: 10.5, weight: .semibold))
                            .frame(maxWidth: .infinity)
                            .frame(minHeight: Theme.s(22))
                            .foregroundStyle(model.opts.speechLang == sl ? Theme.onAccent : Theme.text2)
                            .background(model.opts.speechLang == sl ? Theme.accent : .clear, in: Capsule())
                    }
                    .buttonStyle(.plain)
                }
            }
            .padding(2)
            .background(Theme.ctl, in: Capsule())

            if model.opts.speechLang == .auto && model.transcriptionEngine == .apple {
                Text(L.t("cuts.autoLangHint")).font(Theme.font(size: 11)).foregroundStyle(Theme.text2).fixedSize(horizontal: false, vertical: true)
            }

            // Interrupteur onomatopées / hésitations multilangues
            HStack(spacing: 8) {
                VStack(alignment: .leading, spacing: 1) {
                    Text(L.t("cuts.hesitations")).font(Theme.font(size: 11.5, weight: .medium)).foregroundStyle(Theme.text)
                    Text("euh · uh · um · erm · hmm · ah · eh · ähm…").font(Theme.font(size: 10.5)).foregroundStyle(Theme.text2)
                }
                Spacer(minLength: 4)
                FlatSwitch(isOn: Binding(
                    get: { model.opts.enableUniversalHesitations },
                    set: { model.opts.enableUniversalHesitations = $0; model.recomputeFillersCurrent() }
                ))
            }

            FlowChipsLayout(spacing: 5) {
                ForEach(Detectors.chips(for: model.opts.speechLang), id: \.self) { word in
                    let active = model.opts.activeFillers.contains(word)
                    Button {
                        if active { model.opts.activeFillers.remove(word) }
                        else { model.opts.activeFillers.insert(word) }
                        model.recomputeFillersCurrent()
                    } label: {
                        Chip(text: word, on: active)
                    }
                    .buttonStyle(.plain)
                }
            }

            if doc.isTranscribing {
                ProgressView(value: doc.transcribeProgress).tint(Theme.accent)
                Text(L.t("cuts.transcribing", Int((doc.transcribeProgress * 100).rounded())))
                    .font(Theme.font(size: 11.5)).foregroundStyle(Theme.text2)
            } else {
                Button { model.transcribeCurrent() } label: {
                    Text(doc.words.isEmpty ? L.t("cuts.runSTT") : L.t("cuts.rerunSTT")).frame(maxWidth: .infinity)
                }
                .buttonStyle(FlatButton())
            }
            Text(L.t("cuts.fillersHint")).font(Theme.font(size: 11)).foregroundStyle(Theme.text2)
        }

        // Carte Répétitions / Prises ratées
        Card {
            HStack {
                Text(L.t("cuts.repetitions")).font(Theme.font(size: 13, weight: .semibold)).foregroundStyle(Theme.text)
                Spacer()
                Tag(
                    text: model.opts.enableRepetitions ? "−\(Fmt.time(doc.cutDuration(.repetition), decimals: false)) · \(doc.cutCount(.repetition))" : L.t("cuts.disabled"),
                    kind: model.opts.enableRepetitions ? .violet : .plain
                )
                FlatSwitch(isOn: Binding(
                    get: { model.opts.enableRepetitions },
                    set: { model.opts.enableRepetitions = $0; model.recomputeCurrent() }
                ))
            }
            Text(L.t("cuts.repetitionsHint")).font(Theme.font(size: 11.5)).foregroundStyle(Theme.text2)
        }
    }

    private func paramRow<SliderView: View>(_ label: String, _ value: String, @ViewBuilder slider: () -> SliderView) -> some View {
        HStack(spacing: 8) {
            Text(label).font(Theme.font(size: 11.5)).foregroundStyle(Theme.text2).frame(width: Theme.s(74), alignment: .leading).fixedSize(horizontal: false, vertical: true)
            slider()
            Text(value).font(Theme.font(size: 11.5, weight: .semibold)).monospacedDigit().foregroundStyle(Theme.text).frame(width: Theme.s(50), alignment: .trailing)
        }
    }
}

struct TextTabView: View {
    @ObservedObject var model: AppModel
    @ObservedObject var doc: RushDoc
    @State private var query = ""

    var body: some View {
        Card {
            HStack {
                Text(L.t("text.title")).font(Theme.font(size: 13, weight: .semibold))
                Spacer()
                Tag(text: model.transcriptionEngine == .apple ? "Apple" : "Whisper")
            }
            if doc.words.isEmpty && !doc.isTranscribing {
                Text(L.t("text.empty")).font(Theme.font(size: 11.5)).foregroundStyle(Theme.text2)
                Button { model.transcribeCurrent() } label: {
                    Text(L.t("cuts.runSTT")).frame(maxWidth: .infinity)
                }.buttonStyle(FlatButton(kind: .primary))
            } else if doc.isTranscribing {
                ProgressView(value: doc.transcribeProgress).tint(Theme.accent)
                Text(L.t("cuts.transcribing", Int((doc.transcribeProgress * 100).rounded())))
                    .font(Theme.font(size: 11.5)).foregroundStyle(Theme.text2)
            } else {
                TextField(L.t("text.search"), text: $query)
                    .textFieldStyle(.plain)
                    .font(Theme.font(size: 12))
                    .padding(.horizontal, 10)
                    .frame(minHeight: Theme.s(28))
                    .background(Theme.ctl, in: Capsule())
                Text(L.t("text.hint")).font(Theme.font(size: 11)).foregroundStyle(Theme.text2)
            }
        }

        if !doc.words.isEmpty {
            let cutItems = doc.regions.filter { $0.kind == .filler || $0.kind == .repetition }
            let filtered = query.isEmpty ? cutItems : cutItems.filter { $0.label.localizedCaseInsensitiveContains(query) }
            ForEach(filtered) { region in
                HStack(spacing: 8) {
                    Text(Fmt.time(region.start, decimals: false))
                        .font(Theme.font(size: 10.5, weight: .semibold, mono: true))
                        .foregroundStyle(Theme.text2)
                    Text(region.label)
                        .font(Theme.font(size: 12, weight: .medium))
                        .strikethrough(!region.keptOverride)
                        .foregroundStyle(region.keptOverride ? Theme.ok : (region.kind == .filler ? Theme.warn : Theme.violet))
                        .lineLimit(2)
                    Spacer()
                    Tag(text: Fmt.sec(region.duration), kind: region.keptOverride ? .ok : (region.kind == .filler ? .warn : .violet))
                }
                .padding(8)
                .background(Theme.solid, in: RoundedRectangle(cornerRadius: Theme.rControl, style: .continuous))
                .overlay(RoundedRectangle(cornerRadius: Theme.rControl, style: .continuous).strokeBorder(Theme.line, lineWidth: 0.5))
                .contentShape(Rectangle())
                .onTapGesture {
                    doc.toggleRegion(region, opts: model.opts)
                    model.player.seek(region.start)
                }
            }
        }
    }
}

struct MulticamTabView: View {
    @ObservedObject var model: AppModel

    var body: some View {
        Card {
            HStack {
                Text(L.t("mc.title")).font(Theme.font(size: 13, weight: .semibold))
                Spacer()
                if model.docs.count >= 2 {
                    Tag(text: "\(model.docs.count)", kind: .ok)
                }
            }
            Text(model.docs.count < 2 ? L.t("mc.needTwo") : L.t("mc.desc"))
                .font(Theme.font(size: 11.5))
                .foregroundStyle(Theme.text2)
        }

        ForEach(model.docs) { doc in
            HStack(spacing: 8) {
                Text(doc.isMasterAudio ? "M" : String(doc.camRole.suffix(1)))
                    .font(Theme.font(size: 11, weight: .bold))
                    .foregroundStyle(doc.isMasterAudio ? .white : Theme.onAccent)
                    .frame(width: 26, height: 26)
                    .background(doc.isMasterAudio ? Theme.ok : Theme.accent, in: RoundedRectangle(cornerRadius: 7, style: .continuous))

                VStack(alignment: .leading, spacing: 2) {
                    Text(doc.name).font(Theme.font(size: 12, weight: .semibold)).lineLimit(1).truncationMode(.middle)
                    Text(L.t("mc.offset", Fmt.signedSec(doc.syncOffset)))
                        .font(Theme.font(size: 11)).monospacedDigit().foregroundStyle(Theme.text2)
                }
                Spacer()
                if doc.isMasterAudio {
                    Tag(text: L.t("side.master"), kind: .ok)
                }
            }
            .padding(8)
            .background(Theme.solid, in: RoundedRectangle(cornerRadius: Theme.rControl, style: .continuous))
            .overlay(RoundedRectangle(cornerRadius: Theme.rControl, style: .continuous).strokeBorder(Theme.line, lineWidth: 0.5))
            .contentShape(Rectangle())
            .onTapGesture { model.setMaster(doc) }
        }

        if model.docs.count >= 2 {
            Button { model.syncMulticam() } label: {
                Text(model.isSyncingMulticam ? L.t("mc.syncing") : L.t("mc.syncBtn"))
                    .frame(maxWidth: .infinity)
            }
            .buttonStyle(FlatButton())
            .disabled(model.isSyncingMulticam)
        }
    }
}

// MARK: - Barre d'export unique

struct ExportBarView: View {
    @ObservedObject var model: AppModel
    @ObservedObject var doc: RushDoc

    var body: some View {
        VStack(spacing: 8) {
            Rectangle().fill(Theme.line).frame(height: 0.5)

            HStack(spacing: 3) {
                ForEach(ExportTarget.allCases) { target in
                    Button { model.opts.exportTarget = target } label: {
                        Text(target.shortLabel)
                            .font(Theme.font(size: 11, weight: .semibold))
                            .frame(maxWidth: .infinity)
                            .frame(minHeight: Theme.s(24))
                            .foregroundStyle(model.opts.exportTarget == target ? Theme.onAccent : Theme.text2)
                            .background(model.opts.exportTarget == target ? Theme.accent : .clear, in: RoundedRectangle(cornerRadius: 6, style: .continuous))
                    }
                    .buttonStyle(.plain)
                }
            }
            .padding(3)
            .background(Theme.ctl, in: RoundedRectangle(cornerRadius: Theme.rControl, style: .continuous))

            HStack {
                Text(L.t("exp.summary", doc.keptSegments.count))
                    .font(Theme.font(size: 11.5, weight: .semibold))
                    .foregroundStyle(Theme.text)
                Spacer()
                Text("\(Fmt.time(doc.keptDuration, decimals: false)) (−\(Fmt.time(doc.removedDuration, decimals: false)))")
                    .font(Theme.font(size: 11.5))
                    .monospacedDigit()
                    .foregroundStyle(Theme.text2)
            }

            if model.isExporting {
                ProgressView(value: model.exportProgress).tint(Theme.accent)
                HStack {
                    Text(L.t("exp.running", Int((model.exportProgress * 100).rounded())))
                        .font(Theme.font(size: 11.5)).foregroundStyle(Theme.text2)
                    Spacer()
                    Button(L.t("exp.cancel")) { model.cancelExport() }.buttonStyle(FlatButton(height: 26))
                }
            } else {
                HStack(spacing: 7) {
                    Button { model.exportCurrent() } label: {
                        Text(model.opts.exportTarget.buttonTitle).frame(maxWidth: .infinity)
                    }
                    .buttonStyle(FlatButton(kind: .primary, height: 36))

                    Button { model.showExportSheet = true } label: {
                        Image(systemName: "slider.horizontal.3").font(.system(size: 13, weight: .medium))
                    }
                    .buttonStyle(FlatButton(height: 36))
                }
            }
        }
    }
}

// MARK: - Feuille d'options d'export & Raccourcis

struct ExportSheetOverlay: View {
    @ObservedObject var model: AppModel
    @ObservedObject var doc: RushDoc

    var body: some View {
        ZStack {
            Color.black.opacity(0.38).ignoresSafeArea().onTapGesture { model.showExportSheet = false }
            VStack(alignment: .leading, spacing: 14) {
                Text(L.t("exp.sheetTitle")).font(Theme.font(size: 17, weight: .bold))

                HStack {
                    Text(L.t("exp.markers")).font(Theme.font(size: 12.5))
                    Spacer()
                    FlatSwitch(isOn: $model.opts.includeMarkers)
                }

                VStack(alignment: .leading, spacing: 6) {
                    SectionTitle(L.t("exp.codec"))
                    ForEach(ExportVideo.VideoCodec.allCases) { codec in
                        HStack {
                            Image(systemName: model.opts.videoCodec == codec ? "largecircle.fill.circle" : "circle")
                                .foregroundStyle(model.opts.videoCodec == codec ? Theme.accent : Theme.text2)
                            Text(codec.label).font(Theme.font(size: 12.5))
                            Spacer()
                        }
                        .padding(9)
                        .background(model.opts.videoCodec == codec ? Theme.sel : Theme.ctl, in: RoundedRectangle(cornerRadius: 8, style: .continuous))
                        .contentShape(Rectangle())
                        .onTapGesture { model.opts.videoCodec = codec }
                    }
                }

                HStack {
                    Spacer()
                    Button(L.t("exp.cancel")) { model.showExportSheet = false }.buttonStyle(FlatButton())
                    Button(L.t("exp.go")) {
                        model.showExportSheet = false
                        model.exportCurrent()
                    }.buttonStyle(FlatButton(kind: .primary))
                }
            }
            .padding(20)
            .frame(width: Theme.s(440))
            .background(Theme.solid2, in: RoundedRectangle(cornerRadius: Theme.rSheet, style: .continuous))
            .overlay(RoundedRectangle(cornerRadius: Theme.rSheet, style: .continuous).strokeBorder(Theme.line, lineWidth: 0.5))
            .shadow(color: .black.opacity(0.32), radius: 22, y: 12)
        }
    }
}

struct ShortcutsOverlay: View {
    @ObservedObject var model: AppModel

    private let rows: [(String, String)] = [
        ("Espace", "key.play"),
        ("S", "tr.skip"),
        ("K", "tr.keep"),
        ("X", "tr.cut"),
        ("← / →", "key.frame"),
        ("⌘Z", "key.undo"),
        ("⌥ + / ⌥ − / ⌥ 0", "look.size")
    ]

    var body: some View {
        ZStack {
            Color.black.opacity(0.38).ignoresSafeArea().onTapGesture { model.showShortcuts = false }
            VStack(alignment: .leading, spacing: 10) {
                HStack {
                    Text(L.t("bar.shortcuts")).font(Theme.font(size: 16, weight: .bold))
                    Spacer()
                    Button("✕") { model.showShortcuts = false }.buttonStyle(FlatButton(height: 26))
                }
                ForEach(rows, id: \.0) { k, l in
                    HStack {
                        KeyCap(k)
                        Text(L.t(l)).font(Theme.font(size: 12.5))
                        Spacer()
                    }
                }
            }
            .padding(20)
            .frame(width: Theme.s(380))
            .background(Theme.solid2, in: RoundedRectangle(cornerRadius: Theme.rSheet, style: .continuous))
            .overlay(RoundedRectangle(cornerRadius: Theme.rSheet, style: .continuous).strokeBorder(Theme.line, lineWidth: 0.5))
            .shadow(color: .black.opacity(0.32), radius: 22, y: 12)
        }
    }
}
