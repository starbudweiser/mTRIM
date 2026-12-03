// mTRIM — lecteur AVPlayer avec saut automatique des coupes en temps réel.
import AppKit
import AVFoundation
import SwiftUI

@MainActor
final class PlayerModel: ObservableObject {
    let player = AVPlayer()
    @Published var time: Double = 0
    @Published var isPlaying: Bool = false

    private var timeObserver: Any?
    private var endObserver: Any?
    private var duration: Double = 0
    private var skipProvider: () -> (Bool, [CutRegion]) = { (false, []) }

    init() {
        player.actionAtItemEnd = .pause
    }

    func load(doc: RushDoc, skipProvider: @escaping () -> (Bool, [CutRegion])) {
        clear()
        self.duration = doc.duration
        self.skipProvider = skipProvider
        let item = AVPlayerItem(url: doc.info.url)
        player.replaceCurrentItem(with: item)
        time = 0
        isPlaying = false

        let interval = CMTime(seconds: 0.03, preferredTimescale: 600)
        timeObserver = player.addPeriodicTimeObserver(forInterval: interval, queue: .main) { [weak self] cm in
            Task { @MainActor in
                self?.handleTick(cm.seconds)
            }
        }
        endObserver = NotificationCenter.default.addObserver(forName: .AVPlayerItemDidPlayToEndTime, object: item, queue: .main) { [weak self] _ in
            Task { @MainActor in
                self?.isPlaying = false
            }
        }
    }

    func clear() {
        player.pause()
        if let obs = timeObserver { player.removeTimeObserver(obs); timeObserver = nil }
        if let obs = endObserver { NotificationCenter.default.removeObserver(obs); endObserver = nil }
        player.replaceCurrentItem(with: nil)
        time = 0
        isPlaying = false
        duration = 0
    }

    private func handleTick(_ t: Double) {
        guard t.isFinite else { return }
        time = t
        isPlaying = player.rate > 0.01
        guard isPlaying else { return }
        let (skip, cuts) = skipProvider()
        if skip, let hit = cuts.first(where: { t >= $0.start && t < $0.end - 0.03 }) {
            let target = min(hit.end + 0.01, max(0, duration - 0.02))
            if target >= duration - 0.03 {
                pause()
            } else {
                seek(target)
            }
        }
    }

    func togglePlay() {
        if isPlaying {
            pause()
        } else {
            if duration > 0, time >= duration - 0.05 { seek(0) }
            player.play()
            isPlaying = true
        }
    }

    func pause() {
        player.pause()
        isPlaying = false
    }

    func seek(_ seconds: Double) {
        let clamped = min(max(0, seconds), max(duration, 0))
        time = clamped
        let cm = CMTime(seconds: clamped, preferredTimescale: 600)
        player.seek(to: cm, toleranceBefore: .zero, toleranceAfter: .zero)
    }

    func stepFrame(by frames: Int, fps: Double) {
        pause()
        seek(time + Double(frames) / max(fps, 1))
    }
}

struct PlayerSurface: NSViewRepresentable {
    let player: AVPlayer

    final class HostView: NSView {
        let playerLayer = AVPlayerLayer()
        override init(frame: NSRect) {
            super.init(frame: frame)
            wantsLayer = true
            playerLayer.videoGravity = .resizeAspect
            layer?.addSublayer(playerLayer)
        }
        required init?(coder: NSCoder) { fatalError() }
        override func layout() {
            super.layout()
            CATransaction.begin()
            CATransaction.setDisableActions(true)
            playerLayer.frame = bounds
            CATransaction.commit()
        }
    }

    func makeNSView(context: Context) -> HostView {
        let v = HostView()
        v.playerLayer.player = player
        return v
    }

    func updateNSView(_ nsView: HostView, context: Context) {
        if nsView.playerLayer.player !== player {
            nsView.playerLayer.player = player
        }
    }
}
