// mTRIM — point d'entrée, fenêtre principale ZoomableWindow, menus macOS, raccourcis clavier et selftest CLI.
import AppKit
import SwiftUI

@main
enum MTrimEntry {
    static func main() {
        let args = CommandLine.arguments
        if args.contains("--check-l10n") {
            let issues = L.checkCompleteness()
            if issues.isEmpty {
                print("OK: 4 languages complete (\(L.table[.fr]!.count) keys)")
                exit(0)
            } else {
                issues.forEach { fputs($0 + "\n", stderr) }
                exit(1)
            }
        }
        if let idx = args.firstIndex(of: "--selftest"), idx + 1 < args.count {
            let path = args[idx + 1]
            let code = runSelfTest(path: path)
            exit(code)
        }

        let app = NSApplication.shared
        let delegate = AppDelegate()
        app.delegate = delegate
        app.setActivationPolicy(.regular)
        app.run()
    }

    static func runSelfTest(path: String) -> Int32 {
        let url = URL(fileURLWithPath: path)
        guard let info = Probe.read(url) else {
            fputs("SELFTEST FAIL: Probe.read failed for \(path)\n", stderr)
            return 1
        }
        let sem = DispatchSemaphore(value: 0)
        var ok = false
        Task {
            let prof = await LoudnessProfile.measure(info)
            let silences = prof?.silences(thresholdDB: -38, minDuration: 0.35) ?? []
            let sampleWords = [
                TranscriptWord(text: "Bonjour", start: 0.1, end: 0.5),
                TranscriptWord(text: "euh", start: 0.6, end: 0.8),
                TranscriptWord(text: "test", start: 0.9, end: 1.2)
            ]
            let fillers = Detectors.detectFillers(words: sampleWords, activeFillers: ["euh"])
            let resolved = CutPlanner.resolve(
                duration: info.duration,
                silences: silences,
                padding: 0.12,
                enableSilences: true,
                fillers: fillers,
                enableFillers: true,
                repetitions: [],
                enableRepetitions: true,
                manualCuts: [],
                keptOverrides: []
            )
            let track = ExportTrackItem(info: info, offsetSeconds: 0, isMasterAudio: true)
            let fcpxml = ExportNLE.makeFCPXML(projectName: "SelfTest", tracks: [track], segments: resolved.kept, includeMarkers: true)
            let prxml = ExportNLE.makePremiereXML(projectName: "SelfTest", tracks: [track], segments: resolved.kept)
            let tmpOut = FileManager.default.temporaryDirectory.appendingPathComponent("mtrim-selftest-\(UUID().uuidString).mp4")
            let vidRes = await ExportVideo.export(info: info, segments: resolved.kept, outputURL: tmpOut, codec: .h264, cancel: CancelToken(), progress: { _ in })
            let vidOK = resolved.kept.isEmpty || (vidRes.status == 0 && FileManager.default.fileExists(atPath: tmpOut.path))
            try? FileManager.default.removeItem(at: tmpOut)
            ok = prof != nil && fillers.count == 1 && fcpxml.contains("<fcpxml") && prxml.contains("<xmeml") && vidOK
            // Régressions : restauration d'un silence, sens du décalage multicam, 29,97 ips, timecode.
            let one = CutPlanner.resolve(duration: 10, silences: [(2, 4)], padding: 0.1, enableSilences: true, fillers: [], enableFillers: true, repetitions: [], enableRepetitions: true, manualCuts: [], keptOverrides: [CutRegion.stableID(.silence, 2)])
            let env: [Float] = (0 ..< 4000).map { (i: Int) -> Float in
                let noise: Int = (i * 7919 + (i / 37) * 131) % 97
                let gain: Float = (i / 53) % 3 == 0 ? 1 : 0.1
                return Float(noise) / 97 * gain
            }
            let late = Array(env.dropFirst(80))
            let lag = MulticamSync.align(master: LoudnessProfile(frameDB: env, peaks: env, duration: 100), track: LoudnessProfile(frameDB: late, peaks: late, duration: 98)).offsetSeconds
            let r = ExportNLE.rate(30000.0 / 1001)
            let restored: Bool = one.regions.first?.keptOverride == true && one.kept.count == 1
            let synced: Bool = abs(lag + 2) < 0.03
            let ntscOK: Bool = r.num == 30000 && r.den == 1001 && r.ntsc
            let tc: Double = MediaInfo.seconds(timecode: "00:10:00;00", fps: 30000.0 / 1001)
            let checks: Bool = restored && synced && ntscOK && abs(tc - 600) < 0.05
            print("REGRESSIONS: \(checks ? "OK" : "FAIL") (offset \(lag))")
            ok = ok && checks
            print("SELFTEST: duration=\(String(format: "%.2f", info.duration))s silences=\(silences.count) kept=\(resolved.kept.count) fcpxml=\(fcpxml.count)B prxml=\(prxml.count)B video=\(vidOK ? "OK" : "FAIL(\(vidRes.err))")")
            sem.signal()
        }
        sem.wait()
        return ok ? 0 : 1
    }
}

@MainActor
final class AppDelegate: NSObject, NSApplicationDelegate, NSWindowDelegate {
    static weak var shared: AppDelegate?

    var mainWindow: ZoomableWindow?
    var settingsWindow: NSWindow?
    private var keyMonitor: Any?

    func applicationDidFinishLaunching(_ notification: Notification) {
        Self.shared = self
        Theme.registerBundledFonts()
        Socle.brand("mTRIM", color: Theme.brand)
        AppModel.shared.appearance.apply()

        UpdateEngine.shared.configure(repo: "mTRIM", lang: { L.lang.rawValue })
        UpdateEngine.shared.canInstall = { MainActor.assumeIsolated { !AppModel.shared.isBusy } }
        UpdateEngine.shared.start()

        buildMenus()
        openMainWindow()
        installKeyboardMonitor()

        // Fichiers passés en argument CLI (hors flags)
        let files = CommandLine.arguments.dropFirst().filter { !$0.hasPrefix("-") }.map { URL(fileURLWithPath: $0) }
        if !files.isEmpty { AppModel.shared.open(files) }
    }

    func application(_ application: NSApplication, open urls: [URL]) {
        AppModel.shared.open(urls)
    }

    func applicationShouldTerminateAfterLastWindowClosed(_ sender: NSApplication) -> Bool { true }

    private func openMainWindow() {
        let model = AppModel.shared
        let screen = screenUnderMouse()
        let zoom = InterfaceZoom.fitting(model.interfaceZoom, in: screen.visibleFrame.size, base: Theme.baseWindowSize)
        model.interfaceZoom = zoom
        WindowChrome.scale = CGFloat(zoom)

        let size = NSSize(
            width: (Theme.baseWindowSize.width * CGFloat(zoom)).rounded(),
            height: (Theme.baseWindowSize.height * CGFloat(zoom)).rounded()
        )
        let w = ZoomableWindow(
            contentRect: NSRect(origin: .zero, size: size),
            styleMask: [.titled, .closable, .miniaturizable, .resizable],
            backing: .buffered,
            defer: false
        )
        w.title = "mTRIM"
        w.backgroundColor = Theme.bgNS
        w.contentMinSize = NSSize(
            width: (Theme.minWindowSize.width * CGFloat(zoom)).rounded(),
            height: (Theme.minWindowSize.height * CGFloat(zoom)).rounded()
        )
        w.delegate = self
        WindowChrome.apply(w)
        w.contentViewController = NSHostingController(rootView: RootZoomView(model: model))

        // Lancement centré sur l'écran du pointeur
        let v = screen.visibleFrame
        w.setFrameOrigin(NSPoint(x: (v.midX - w.frame.width / 2).rounded(), y: (v.midY - w.frame.height / 2).rounded()))
        mainWindow = w

        let silent = CommandLine.arguments.contains("--silent")
        if silent {
            w.orderFront(nil)
        } else {
            w.makeKeyAndOrderFront(nil)
            NSApp.activate(ignoringOtherApps: true)
        }
        DispatchQueue.main.async { WindowChrome.placeButtons(w) }
    }

    private func screenUnderMouse() -> NSScreen {
        let m = NSEvent.mouseLocation
        return NSScreen.screens.first(where: { NSMouseInRect(m, $0.frame, false) }) ?? NSScreen.main ?? NSScreen.screens[0]
    }

    // MARK: - WindowDelegate

    func windowDidResize(_ notification: Notification) {
        if let w = mainWindow { WindowChrome.placeButtons(w) }
    }
    func windowDidBecomeKey(_ notification: Notification) {
        if let w = mainWindow { WindowChrome.placeButtons(w) }
    }
    func windowDidResignKey(_ notification: Notification) {
        if let w = mainWindow { WindowChrome.placeButtons(w) }
    }
    func windowDidExitFullScreen(_ notification: Notification) {
        if let w = mainWindow { WindowChrome.placeButtons(w) }
    }

    // MARK: - Zoom d'interface

    func applyZoom(_ requested: Double) {
        guard let w = mainWindow else { return }
        let area = (w.screen ?? screenUnderMouse()).visibleFrame.size
        let fitted = InterfaceZoom.fitting(requested, in: area, base: Theme.baseWindowSize)
        AppModel.shared.interfaceZoom = fitted
        InterfaceZoom.resize(w, to: CGFloat(fitted), base: Theme.baseWindowSize)
    }

    @objc func zoomInAction() { stepZoom(1) }
    @objc func zoomOutAction() { stepZoom(-1) }
    @objc func zoomResetAction() { stepZoom(0) }

    private func stepZoom(_ step: Int) {
        guard let w = mainWindow else { return }
        let area = (w.screen ?? screenUnderMouse()).visibleFrame.size
        let allowed = InterfaceZoom.available(in: area, base: Theme.baseWindowSize)
        let target = InterfaceZoom.next(from: AppModel.shared.interfaceZoom, step: step, in: allowed)
        applyZoom(target)
    }

    // MARK: - Fenêtres secondaires

    @objc func openSettings() {
        if settingsWindow == nil {
            let w = NSWindow(
                contentRect: NSRect(x: 0, y: 0, width: 620, height: 420),
                styleMask: [.titled, .closable],
                backing: .buffered,
                defer: false
            )
            w.title = L.t("set.title")
            w.isReleasedWhenClosed = false
            w.backgroundColor = Theme.bgNS
            w.contentViewController = NSHostingController(rootView: SettingsView(model: AppModel.shared))
            settingsWindow = w
        }
        guard let w = settingsWindow else { return }
        if let host = mainWindow {
            let f = host.frame
            w.setFrameOrigin(NSPoint(x: f.midX - w.frame.width / 2, y: f.midY - w.frame.height / 2))
        } else {
            w.center()
        }
        w.makeKeyAndOrderFront(nil)
    }

    @objc func openAbout() { AboutWindow.show() }
    @objc func openFilesAction() { AppModel.shared.chooseFiles() }
    @objc func exportAction() { AppModel.shared.exportCurrent() }
    @objc func checkUpdatesAction() { UpdateEngine.shared.checkNow() }
    @objc func undoAction() {
        if let doc = AppModel.shared.current {
            _ = doc.undo(opts: AppModel.shared.opts)
        }
    }

    // MARK: - Menus

    private func buildMenus() {
        let main = NSMenu()

        // Menu App
        let appItem = NSMenuItem()
        let appMenu = NSMenu()
        appMenu.addItem(withTitle: L.t("about.menu"), action: #selector(openAbout), keyEquivalent: "")
        appMenu.addItem(.separator())
        appMenu.addItem(withTitle: L.t("menu.settings"), action: #selector(openSettings), keyEquivalent: ",")
        appMenu.addItem(withTitle: L.t("menu.checkUpdates"), action: #selector(checkUpdatesAction), keyEquivalent: "")
        appMenu.addItem(.separator())
        appMenu.addItem(withTitle: L.t("menu.quit"), action: #selector(NSApplication.terminate(_:)), keyEquivalent: "q")
        appItem.submenu = appMenu
        main.addItem(appItem)

        // Menu Fichier
        let fileItem = NSMenuItem()
        let fileMenu = NSMenu(title: L.t("menu.file"))
        fileMenu.addItem(withTitle: L.t("menu.open"), action: #selector(openFilesAction), keyEquivalent: "o")
        fileMenu.addItem(withTitle: L.t("menu.export"), action: #selector(exportAction), keyEquivalent: "e")
        fileItem.submenu = fileMenu
        main.addItem(fileItem)

        // Menu Édition
        let editItem = NSMenuItem()
        let editMenu = NSMenu(title: L.t("menu.edit"))
        editMenu.addItem(withTitle: L.t("menu.undo"), action: #selector(undoAction), keyEquivalent: "z")
        editItem.submenu = editMenu
        main.addItem(editItem)

        // Menu Présentation (Zoom d'interface obligatoire Socle)
        let viewItem = NSMenuItem()
        let viewMenu = NSMenu(title: L.t("menu.view"))
        InterfaceZoom.addMenuItems(
            to: viewMenu,
            titles: (L.t("menu.zoomIn"), L.t("menu.zoomOut"), L.t("menu.zoomReset")),
            target: self,
            actions: (#selector(zoomInAction), #selector(zoomOutAction), #selector(zoomResetAction))
        )
        viewItem.submenu = viewMenu
        main.addItem(viewItem)

        NSApp.mainMenu = main
    }

    // MARK: - Clavier global

    private func installKeyboardMonitor() {
        keyMonitor = NSEvent.addLocalMonitorForEvents(matching: .keyDown) { [weak self] event in
            guard let self else { return event }
            if let step = InterfaceZoom.shortcut(event) {
                self.stepZoom(step)
                return nil
            }
            if NSApp.keyWindow?.firstResponder is NSTextView { return event }
            let mods = event.modifierFlags.intersection([.command, .option, .control])
            if mods == .command, event.charactersIgnoringModifiers == "/" {
                AppModel.shared.showShortcuts.toggle()
                return nil
            }
            guard mods.isEmpty, let doc = AppModel.shared.current else { return event }
            switch event.keyCode {
            case 49: // Espace
                AppModel.shared.player.togglePlay(); return nil
            case 123: // ←
                AppModel.shared.player.stepFrame(by: -1, fps: doc.info.fps); return nil
            case 124: // →
                AppModel.shared.player.stepFrame(by: 1, fps: doc.info.fps); return nil
            default:
                break
            }
            switch event.charactersIgnoringModifiers?.lowercased() {
            case "s":
                AppModel.shared.opts.skipCutsOnPlayback.toggle(); return nil
            case "k":
                doc.markKeepAt(AppModel.shared.player.time, opts: AppModel.shared.opts); return nil
            case "x":
                doc.markCutAt(AppModel.shared.player.time, opts: AppModel.shared.opts); return nil
            default:
                return event
            }
        }
    }
}
