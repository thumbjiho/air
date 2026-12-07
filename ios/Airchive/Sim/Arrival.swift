import SwiftUI
import AVFoundation

/// 도착을 축하하는 색종이. 화면 아래 양쪽 모서리에서 위로 쏘아 올리고, 공기에 느려지며 팔랑팔랑 내려온다
struct Confetti: View {
    let start: Date
    @State private var over = false

    private struct Piece {
        var left: Bool
        var angle: Double, speed: Double
        var color: Color
        var w: Double, h: Double
        var spin: Double, phase: Double, sway: Double
        var round: Bool
    }

    private static let colors: [Color] = [
        Color(hex: 0xFFD60A), Color(hex: 0x2F5BFF), Color(hex: 0xFF5A8A),
        Color(hex: 0x34C759), Color(hex: 0xFF9F0A), Color(hex: 0xAF52DE),
    ]
    private static let life = 4.6

    private let pieces: [Piece] = (0..<150).map { i in
        let left = i % 2 == 0
        return Piece(left: left,
                     angle: .random(in: 58...82) * .pi / 180,
                     speed: .random(in: 850...1500),
                     color: colors[i % colors.count],
                     w: .random(in: 6...10), h: .random(in: 9...15),
                     spin: .random(in: 4...11) * (Bool.random() ? 1 : -1),
                     phase: .random(in: 0...(2 * .pi)),
                     sway: .random(in: 10...28),
                     round: i % 7 == 0)
    }

    var body: some View {
        if !over {
            TimelineView(.animation) { tl in
                Canvas { g, size in
                    let t = tl.date.timeIntervalSince(start)
                    guard t >= 0, t < Self.life else { return }
                    // 공기 저항(k)으로 처음의 빠르기는 곧 사라지고, 중력(gr)으로 일정한 빠르기에 가까워지며 떨어진다
                    let k = 1.7, gr = 520.0, ease = (1 - exp(-k * t)) / k
                    let fade = min(1, (Self.life - t) / 1.0)
                    for p in pieces {
                        let x0 = p.left ? -10 : size.width + 10, y0 = size.height * 0.78
                        let dir = p.left ? 1.0 : -1.0
                        let x = x0 + dir * cos(p.angle) * p.speed * ease + sin(t * 3 + p.phase) * p.sway * min(1, t)
                        let y = y0 - sin(p.angle) * p.speed * ease + gr / k * (t - ease)
                        guard y < size.height + 30 else { continue }
                        var c = g
                        c.opacity = fade
                        c.translateBy(x: x, y: y)
                        c.rotate(by: .radians(p.phase + t * p.spin * 0.6))
                        // 종이가 뒤집히는 모양: 폭을 접었다 폈다 한다
                        let flip = cos(p.phase + t * p.spin)
                        c.scaleBy(x: max(0.12, abs(flip)), y: 1)
                        let r = CGRect(x: -p.w / 2, y: -p.h / 2, width: p.w, height: p.round ? p.w : p.h)
                        c.fill(p.round ? Path(ellipseIn: r) : Path(r), with: .color(p.color))
                    }
                }
            }
            .task {
                try? await Task.sleep(for: .seconds(Self.life + 0.2))
                over = true
            }
        }
    }
}

/// 도착 축하 소리: 도-미-솔-도로 올라가는 맑은 종소리. 파일 없이 그 자리에서 만들어 한 번 울린다
enum ArrivalChime {
    private static var engine: AVAudioEngine?

    static func play() {
        let rate = 44100.0
        guard let format = AVAudioFormat(standardFormatWithSampleRate: rate, channels: 1) else { return }
        let len = AVAudioFrameCount(rate * 2.4)
        guard let buf = AVAudioPCMBuffer(pcmFormat: format, frameCapacity: len), let data = buf.floatChannelData?[0] else { return }
        buf.frameLength = len
        let n = Int(len)
        for i in 0..<n { data[i] = 0 }
        // (주파수, 시작 시각, 크기). 마지막 높은 도에는 화음을 얹어 끝을 밝게 맺는다
        let notes: [(Double, Double, Float)] = [
            (523.25, 0.00, 0.16), (659.25, 0.11, 0.16), (783.99, 0.22, 0.16),
            (1046.5, 0.34, 0.17), (1318.5, 0.34, 0.07), (1568.0, 0.34, 0.06),
        ]
        for (f, at, amp) in notes {
            let s = Int(at * rate)
            for j in 0..<(n - s) {
                let t = Double(j) / rate
                let env = min(1, t / 0.004) * exp(-t * 3.2)
                let w = sin(2 * .pi * f * t) + 0.3 * sin(2 * .pi * f * 2 * t) * exp(-t * 6) + 0.12 * sin(2 * .pi * f * 3.01 * t) * exp(-t * 9)
                data[s + j] += amp * Float(env * w)
            }
        }

        let engine = AVAudioEngine(), player = AVAudioPlayerNode()
        engine.attach(player)
        engine.connect(player, to: engine.mainMixerNode, format: format)
        do {
            try AVAudioSession.sharedInstance().setCategory(.ambient, options: [.mixWithOthers])
            try AVAudioSession.sharedInstance().setActive(true)
            try engine.start()
        } catch { return }
        self.engine = engine
        player.scheduleBuffer(buf, at: nil, options: []) {
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.3) {
                if self.engine === engine { engine.stop(); self.engine = nil }
            }
        }
        player.play()
    }
}
