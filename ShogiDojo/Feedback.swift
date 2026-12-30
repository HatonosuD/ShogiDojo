import AVFoundation
import UIKit

/// 駒音は音源ファイルを使わず、その場で合成する
@MainActor
final class Feedback {
    static let shared = Feedback()
    private let engine = AVAudioEngine()
    private let player = AVAudioPlayerNode()
    private let format = AVAudioFormat(standardFormatWithSampleRate: 44_100, channels: 1)!
    private lazy var tap = render(0.12) { t in
        let click = Float.random(in: -1...1) * exp(-t * 420) * 0.5
        return click + (sin(2 * .pi * 1150 * t) * 0.5 + sin(2 * .pi * 2480 * t) * 0.25) * exp(-t * 60)
    }
    private lazy var win = render(0.9) { t in
        [(Float(0), Float(587)), (0.13, 740), (0.26, 880)].reduce(0) { a, n in
            t < n.0 ? a : a + sin(2 * .pi * n.1 * (t - n.0)) * exp(-(t - n.0) * 6) * 0.25
        }
    }
    var sound: Bool { UserDefaults.standard.object(forKey: "sound") as? Bool ?? true }
    var haptic: Bool { UserDefaults.standard.object(forKey: "haptic") as? Bool ?? true }

    private init() {
        try? AVAudioSession.sharedInstance().setCategory(.ambient, options: .mixWithOthers)
        engine.attach(player)
        engine.connect(player, to: engine.mainMixerNode, format: format)
    }
    private func render(_ seconds: Double, _ f: (Float) -> Float) -> AVAudioPCMBuffer {
        let n = AVAudioFrameCount(seconds * 44_100)
        let b = AVAudioPCMBuffer(pcmFormat: format, frameCapacity: n)!
        b.frameLength = n
        for i in 0..<Int(n) { b.floatChannelData![0][i] = f(Float(i) / 44_100) }
        return b
    }
    private func play(_ b: AVAudioPCMBuffer) {
        guard sound else { return }
        if !engine.isRunning { guard (try? engine.start()) != nil else { return } }
        player.scheduleBuffer(b, at: nil, options: .interrupts)
        player.play()
    }
    func move() { play(tap); if haptic { UIImpactFeedbackGenerator(style: .rigid).impactOccurred() } }
    func success() { play(win); if haptic { UINotificationFeedbackGenerator().notificationOccurred(.success) } }
    func wrong() { if haptic { UINotificationFeedbackGenerator().notificationOccurred(.warning) } }
}
