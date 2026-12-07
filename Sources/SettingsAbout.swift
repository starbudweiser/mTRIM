// mTRIM — fenêtre Réglages (Flat Mat : Apparence, Police très lisible, Taille d'interface, Transcription, Mises à jour) et fenêtre À propos (Socle).
import AppKit
import SwiftUI

struct SettingsView: View {
    @ObservedObject var model: AppModel
    @ObservedObject private var whisper = WhisperModelManager.shared
    @State private var tab = 0

    var body: some View {
        VStack(spacing: 0) {
            HStack(spacing: 8) {
                tabButton(0, "gearshape", L.t("set.tab.general"))
                tabButton(1, "waveform", L.t("set.tab.stt"))
                tabButton(2, "arrow.triangle.2.circlepath", L.t("set.tab.updates"))
            }
            .padding(.horizontal, 20)
            .frame(minHeight: Theme.s(68))
            .frame(maxWidth: .infinity)
            .background(Theme.bg)
            .overlay(alignment: .bottom) { Rectangle().fill(Theme.line).frame(height: 0.5) }

            ScrollView(showsIndicators: false) {
                VStack(alignment: .leading, spacing: 18) {
                    if tab == 0 {
                        generalSection
                    } else if tab == 1 {
                        speechSection
                    } else {
                        updatesSection
                    }
                }
                .padding(20)
            }
        }
        .frame(width: Theme.s(620), height: Theme.s(420))
        .background(Theme.bg)
        .id("\(model.readableFont)-\(model.textScale)")
    }

    private func tabButton(_ index: Int, _ sym: String, _ title: String) -> some View {
        Button { tab = index } label: {
            VStack(spacing: 4) {
                Image(systemName: sym).font(.system(size: 16, weight: .medium))
                Text(title).font(Theme.font(size: 11, weight: tab == index ? .semibold : .regular))
            }
            .frame(minWidth: Theme.s(92), minHeight: Theme.s(50))
            .foregroundStyle(tab == index ? Theme.text : Theme.text2)
            .background(tab == index ? Theme.sel : Color.clear, in: RoundedRectangle(cornerRadius: 12, style: .continuous))
        }
        .buttonStyle(.plain)
    }

    private var generalSection: some View {
        let area = NSScreen.main?.visibleFrame.size ?? NSSize(width: 1920, height: 1080)
        let allowed = InterfaceZoom.available(in: area, base: Theme.baseWindowSize)

        return VStack(alignment: .leading, spacing: 6) {
            Text(L.t("set.appearance")).font(Theme.font(size: 12, weight: .semibold)).foregroundStyle(Theme.text2).padding(.leading, 6)
            VStack(spacing: 0) {
                settingRow {
                    Text(L.t("set.theme")).font(Theme.font(size: 13))
                    Spacer()
                    Segmented(options: [(.light, Appearance.light.title), (.dark, Appearance.dark.title), (.auto, Appearance.auto.title)], selection: $model.appearance)
                        .frame(width: Theme.s(220))
                }
                Divider().background(Theme.line)
                settingRow {
                    VStack(alignment: .leading, spacing: 2) {
                        Text(L.t("set.readableFont")).font(Theme.font(size: 13, weight: .medium))
                        Text(L.t("set.readableFontSub")).font(Theme.font(size: 11.5)).foregroundStyle(Theme.text2)
                    }
                    Spacer()
                    FlatSwitch(isOn: $model.readableFont)
                }
                Divider().background(Theme.line)
                settingRow {
                    Text(L.t("look.textSize")).font(Theme.font(size: 13, weight: .medium)).fixedSize(horizontal: false, vertical: true)
                    Spacer()
                    Segmented(options: [(1.0, "100 %"), (1.15, "115 %"), (1.3, "130 %"), (1.5, "150 %")], selection: $model.textScale)
                        .frame(width: 300)
                }
                Divider().background(Theme.line)
                settingRow {
                    VStack(alignment: .leading, spacing: 2) {
                        Text(L.t("look.size")).font(Theme.font(size: 13, weight: .medium))
                    }
                    Spacer()
                    HStack(spacing: 3) {
                        ForEach(InterfaceZoom.levels, id: \.self) { level in
                            let ok = allowed.contains(where: { abs($0 - level) < 0.001 })
                            let active = abs(model.interfaceZoom - level) < 0.001
                            Button {
                                AppDelegate.shared?.applyZoom(level)
                            } label: {
                                Text(InterfaceZoom.label(level))
                                    .fixedSize()
                                    .font(Theme.font(size: 11, weight: .semibold))
                                    .monospacedDigit()
                                    .padding(.horizontal, 8)
                                    .frame(minHeight: Theme.s(24))
                                    .foregroundStyle(active ? Theme.onAccent : Theme.text2)
                                    .background(active ? Theme.accent : .clear, in: Capsule())
                            }
                            .buttonStyle(.plain)
                            .disabled(!ok)
                            .opacity(ok ? 1 : 0.35)
                            .help(ok ? "" : L.t("look.sizeTooBig"))
                        }
                    }
                    .padding(3)
                    .background(Theme.ctl, in: Capsule())
                }
            }
            .background(Theme.solid, in: RoundedRectangle(cornerRadius: 12, style: .continuous))
            .overlay(RoundedRectangle(cornerRadius: 12, style: .continuous).strokeBorder(Theme.line, lineWidth: 0.5))
        }
    }

    private var speechSection: some View {
        VStack(alignment: .leading, spacing: 14) {
            VStack(alignment: .leading, spacing: 6) {
                Text(L.t("set.sttGroup")).font(Theme.font(size: 12, weight: .semibold)).foregroundStyle(Theme.text2).padding(.leading, 6)
                VStack(spacing: 0) {
                    settingRow {
                        VStack(alignment: .leading, spacing: 2) {
                            Text(L.t("set.sttApple")).font(Theme.font(size: 13, weight: .medium))
                            Text(L.t("set.sttAppleSub")).font(Theme.font(size: 11.5)).foregroundStyle(Theme.text2)
                        }
                        Spacer()
                        Button { model.transcriptionEngine = .apple } label: {
                            Image(systemName: model.transcriptionEngine == .apple ? "largecircle.fill.circle" : "circle")
                                .foregroundStyle(model.transcriptionEngine == .apple ? Theme.accent : Theme.text2)
                        }.buttonStyle(.plain)
                    }
                    Divider().background(Theme.line)
                    settingRow {
                        VStack(alignment: .leading, spacing: 3) {
                            HStack(spacing: 8) {
                                Text(L.t("set.sttWhisper")).font(Theme.font(size: 13, weight: .medium))
                                if whisper.selectedModelURL != nil {
                                    Tag(text: L.t("stt.detectedBadge"), kind: .ok)
                                } else {
                                    Tag(text: L.t("stt.missingBadge"), kind: .warn)
                                }
                                if !whisper.hasCLI {
                                    Tag(text: L.t("stt.cliMissing"), kind: .warn)
                                }
                            }
                            if let url = whisper.selectedModelURL {
                                Text(L.t("set.sttWhisperReady", url.lastPathComponent))
                                    .font(Theme.font(size: 11.5)).foregroundStyle(Theme.text2).lineLimit(1).truncationMode(.middle)
                            } else {
                                Text(L.t("set.sttWhisperMissing"))
                                    .font(Theme.font(size: 11.5)).foregroundStyle(Theme.text2)
                            }
                        }
                        Spacer()
                        Button { model.transcriptionEngine = .whisper } label: {
                            Image(systemName: model.transcriptionEngine == .whisper ? "largecircle.fill.circle" : "circle")
                                .foregroundStyle(model.transcriptionEngine == .whisper ? Theme.accent : Theme.text2)
                        }.buttonStyle(.plain)
                    }
                }
                .background(Theme.solid, in: RoundedRectangle(cornerRadius: 12, style: .continuous))
                .overlay(RoundedRectangle(cornerRadius: 12, style: .continuous).strokeBorder(Theme.line, lineWidth: 0.5))
            }

            // Dossier des modèles + détection auto + téléchargement auto
            VStack(alignment: .leading, spacing: 6) {
                Text(L.t("stt.folderLabel")).font(Theme.font(size: 12, weight: .semibold)).foregroundStyle(Theme.text2).padding(.leading, 6)
                VStack(spacing: 0) {
                    settingRow {
                        VStack(alignment: .leading, spacing: 2) {
                            Text(whisper.installDirectory.path)
                                .font(Theme.font(size: 11.5, mono: true))
                                .foregroundStyle(Theme.text)
                                .lineLimit(1)
                                .truncationMode(.middle)
                                .help(whisper.installDirectory.path)
                        }
                        Spacer()
                        Button(L.t("stt.chooseFolder")) { whisper.chooseFolder() }
                            .buttonStyle(FlatButton(height: 26))
                        Button(L.t("stt.rescan")) { whisper.rescan() }
                            .buttonStyle(FlatButton(height: 26))
                        Button(L.t("set.openModels")) {
                            try? FileManager.default.createDirectory(at: whisper.installDirectory, withIntermediateDirectories: true)
                            NSWorkspace.shared.open(whisper.installDirectory)
                        }
                        .buttonStyle(FlatButton(height: 26))
                    }

                    if whisper.detectedModels.count > 1 {
                        Divider().background(Theme.line)
                        settingRow {
                            ScrollView(.horizontal, showsIndicators: false) {
                                HStack(spacing: 6) {
                                    ForEach(whisper.detectedModels, id: \.self) { url in
                                        let active = whisper.selectedModelURL == url
                                        Button { whisper.selectModel(url) } label: {
                                            Chip(text: url.lastPathComponent, on: active)
                                        }.buttonStyle(.plain)
                                    }
                                }
                            }
                        }
                    }

                    Divider().background(Theme.line)
                    settingRow {
                        if whisper.isDownloading {
                            VStack(alignment: .leading, spacing: 6) {
                                ProgressView(value: whisper.downloadProgress).tint(Theme.accent)
                                HStack {
                                    Text(whisper.downloadStatus ?? "").font(Theme.font(size: 11.5)).foregroundStyle(Theme.text2)
                                    Spacer()
                                    Button(L.t("exp.cancel")) { whisper.cancelDownload() }.buttonStyle(FlatButton(height: 24))
                                }
                            }
                        } else {
                            VStack(alignment: .leading, spacing: 2) {
                                Text(WhisperModelManager.recommendedFileName).font(Theme.font(size: 12, weight: .medium, mono: true))
                                if let status = whisper.downloadStatus {
                                    Text(status).font(Theme.font(size: 11.5)).foregroundStyle(Theme.text2)
                                }
                            }
                            Spacer()
                            if !whisper.hasCLI {
                                Button(whisper.isInstallingCLI ? L.t("stt.installingCLI") : L.t("stt.installCLI")) {
                                    whisper.installWhisperCLI()
                                }
                                .buttonStyle(FlatButton(height: 28))
                                .disabled(whisper.isInstallingCLI)
                            }
                            if whisper.selectedModelURL == nil {
                                Button(L.t("stt.download")) { whisper.startDownload() }
                                    .buttonStyle(FlatButton(kind: .primary, height: 28))
                            }
                        }
                    }
                }
                .background(Theme.solid, in: RoundedRectangle(cornerRadius: 12, style: .continuous))
                .overlay(RoundedRectangle(cornerRadius: 12, style: .continuous).strokeBorder(Theme.line, lineWidth: 0.5))
            }
        }
        .onAppear { whisper.rescan() }
    }

    private var updatesSection: some View {
        let ver = Bundle.main.infoDictionary?["CFBundleShortVersionString"] as? String ?? "1.0.0"
        return VStack(alignment: .leading, spacing: 6) {
            Text(L.t("set.tab.updates")).font(Theme.font(size: 12, weight: .semibold)).foregroundStyle(Theme.text2).padding(.leading, 6)
            VStack(spacing: 0) {
                settingRow {
                    Text(L.t("upd.current", ver)).font(Theme.font(size: 13)).foregroundStyle(Theme.text2)
                    Spacer()
                    Button(L.t("upd.check")) {
                        UpdateEngine.shared.checkNow()
                    }
                    .buttonStyle(FlatButton(kind: .primary))
                }
            }
            .background(Theme.solid, in: RoundedRectangle(cornerRadius: 12, style: .continuous))
            .overlay(RoundedRectangle(cornerRadius: 12, style: .continuous).strokeBorder(Theme.line, lineWidth: 0.5))
        }
    }

    private func settingRow<Content: View>(@ViewBuilder _ content: () -> Content) -> some View {
        HStack(spacing: 10) { content() }
            .padding(.horizontal, 14)
            .padding(.vertical, 10)
            .frame(minHeight: 44)
    }
}

// MARK: - Fenêtre À propos (modèle exact Socle AboutWindow.swift)

private final class SolidFillView: NSView {
    let fill: NSColor
    init(_ fill: NSColor) { self.fill = fill; super.init(frame: .zero); wantsLayer = true }
    required init?(coder: NSCoder) { fatalError() }
    override var wantsUpdateLayer: Bool { true }
    override func updateLayer() { effectiveAppearance.performAsCurrentDrawingAppearance { layer?.backgroundColor = fill.cgColor } }
    override func viewDidChangeEffectiveAppearance() { needsDisplay = true }
}

@MainActor
enum AboutWindow {
    private static var window: NSWindow?
    private static let sideMargin: CGFloat = 28
    private static let textWidth: CGFloat = 300
    private static let supportURL = URL(string: "https://github.com/sponsors/starbudweiser")!
    private final class Opener: NSObject { @objc func go() { NSWorkspace.shared.open(AboutWindow.supportURL) } }
    private static let opener = Opener()

    static func show() {
        if window == nil { window = makeWindow() }
        guard let w = window else { return }
        if let host = NSApp.windows.first(where: { $0 !== w && $0.isVisible && $0.canBecomeMain }) {
            let f = host.frame
            w.setFrameOrigin(NSPoint(x: f.midX - w.frame.width / 2, y: f.midY - w.frame.height / 2))
        } else {
            w.center()
        }
        w.makeKeyAndOrderFront(nil)
    }

    private static func coloredAppName(_ text: String, font: NSFont, color: NSColor) -> NSAttributedString {
        let p = NSMutableParagraphStyle(); p.alignment = .center
        let attr = NSMutableAttributedString(string: text, attributes: [.font: font, .foregroundColor: color, .paragraphStyle: p])
        var searchStart = text.startIndex
        while let r = text.range(of: "mTRIM", range: searchStart ..< text.endIndex) {
            let ns = NSRange(r, in: text)
            attr.addAttribute(.foregroundColor, value: Theme.brandNS, range: NSRange(location: ns.location, length: 1))
            searchStart = r.upperBound
        }
        return attr
    }

    private static func label(_ text: String, size: CGFloat = 12, bold: Bool = false, secondary: Bool = false) -> NSTextField {
        let field = NSTextField(wrappingLabelWithString: text)
        let font = Theme.nsFont(size: size, weight: bold ? .bold : .regular)
        let color = secondary ? Theme.text2NS : Theme.textNS
        field.attributedStringValue = coloredAppName(text, font: font, color: color)
        field.alignment = .center
        field.preferredMaxLayoutWidth = textWidth
        field.isSelectable = false
        field.translatesAutoresizingMaskIntoConstraints = false
        field.widthAnchor.constraint(lessThanOrEqualToConstant: textWidth).isActive = true
        return field
    }

    private static func makeWindow() -> NSWindow {
        let info = Bundle.main.infoDictionary ?? [:]
        let version = info["CFBundleShortVersionString"] as? String ?? "1.0.0"
        let build = info["CFBundleVersion"] as? String ?? "1"

        let icon = NSImageView(image: NSApp.applicationIconImage)
        icon.imageScaling = .scaleProportionallyUpOrDown
        icon.translatesAutoresizingMaskIntoConstraints = false
        icon.widthAnchor.constraint(equalToConstant: 84).isActive = true
        icon.heightAnchor.constraint(equalToConstant: 84).isActive = true

        let supportTitle = NSAttributedString(string: "♥ " + L.t("about.support"), attributes: [
            .font: Theme.nsFont(size: 12, weight: .medium),
            .foregroundColor: Theme.textNS,
            .underlineStyle: NSUnderlineStyle.single.rawValue
        ])
        let supportBtn = NSButton(title: "", target: opener, action: #selector(Opener.go))
        supportBtn.isBordered = false
        supportBtn.attributedTitle = supportTitle

        let views: [NSView] = [
            icon,
            label("mTRIM", size: 17, bold: true),
            label(L.t("about.version", version, build), secondary: true),
            label(L.t("app.tagline")),
            label(L.t("about.authors"), bold: true),
            label(L.t("about.license")),
            label(L.t("about.disclaimer"), secondary: true),
            supportBtn
        ]

        let stack = NSStackView(views: views)
        stack.orientation = .vertical
        stack.alignment = .centerX
        stack.spacing = 12
        stack.setCustomSpacing(6, after: views[1])
        stack.setCustomSpacing(18, after: views[2])
        stack.edgeInsets = NSEdgeInsets(top: 28, left: sideMargin, bottom: 28, right: sideMargin)
        stack.translatesAutoresizingMaskIntoConstraints = false
        stack.widthAnchor.constraint(equalToConstant: textWidth + 2 * sideMargin).isActive = true

        let w = NSWindow(contentRect: .zero, styleMask: [.titled, .closable, .fullSizeContentView], backing: .buffered, defer: false)
        w.title = L.t("about.menu")
        w.isReleasedWhenClosed = false
        w.titlebarAppearsTransparent = true
        w.titleVisibility = .hidden
        w.standardWindowButton(.miniaturizeButton)?.isHidden = true
        w.standardWindowButton(.zoomButton)?.isHidden = true
        w.backgroundColor = Theme.bgNS

        let content = SolidFillView(Theme.bgNS)
        let bar = SolidFillView(Theme.solidNS); bar.translatesAutoresizingMaskIntoConstraints = false
        let rule = SolidFillView(Theme.lineNS); rule.translatesAutoresizingMaskIntoConstraints = false
        content.addSubview(stack); content.addSubview(bar); bar.addSubview(rule)
        NSLayoutConstraint.activate([
            bar.topAnchor.constraint(equalTo: content.topAnchor), bar.leadingAnchor.constraint(equalTo: content.leadingAnchor),
            bar.trailingAnchor.constraint(equalTo: content.trailingAnchor), bar.heightAnchor.constraint(equalToConstant: 30),
            rule.leadingAnchor.constraint(equalTo: bar.leadingAnchor), rule.trailingAnchor.constraint(equalTo: bar.trailingAnchor),
            rule.bottomAnchor.constraint(equalTo: bar.bottomAnchor), rule.heightAnchor.constraint(equalToConstant: 1),
            stack.topAnchor.constraint(equalTo: bar.bottomAnchor),
            stack.leadingAnchor.constraint(equalTo: content.leadingAnchor),
            stack.trailingAnchor.constraint(equalTo: content.trailingAnchor),
            stack.bottomAnchor.constraint(equalTo: content.bottomAnchor)
        ])
        w.contentView = content
        content.layoutSubtreeIfNeeded()
        content.layoutSubtreeIfNeeded()
        w.setContentSize(content.fittingSize)
        return w
    }
}
