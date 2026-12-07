import AVFoundation

/// 기내 소음: 낮게 깔리는 엔진 소리와 바람 소리, 그리고 가끔 울리는 기내 알림음(띵).
/// 처음 켤 때 만들고, 그 뒤로는 소리 크기만 올리고 내린다
final class CabinNoise {
    static let shared = CabinNoise()

    private var engine: AVAudioEngine?
    private var mixer = AVAudioMixerNode()
    private var timer: Timer?
    private var level: Float = 0
    private var goal: Float = 0
    /// 기내 알림음. 소음과 같은 믹서에 이어, 소음을 줄이면 함께 줄어든다
    private let dingPlayer = AVAudioPlayerNode()
    private var dingBuf: AVAudioPCMBuffer?
    private var dingTimer: Timer?
    private var nextDing = Date.distantFuture

    private func build() -> Bool {
        let engine = AVAudioEngine()
        guard let format = AVAudioFormat(standardFormatWithSampleRate: 44100, channels: 1) else { return false }
        let len = AVAudioFrameCount(format.sampleRate * 4)
        guard let buf = AVAudioPCMBuffer(pcmFormat: format, frameCapacity: len), let data = buf.floatChannelData?[0] else { return false }
        buf.frameLength = len
        // 브라운 노이즈. 끝과 처음이 이어지도록 마지막 구간을 처음 값으로 당긴다
        var last: Float = 0
        let n = Int(len)
        for i in 0..<n {
            last = (last + 0.02 * Float.random(in: -1...1)) / 1.02
            data[i] = last * 3.5
        }
        let fade = Int(format.sampleRate * 0.2)
        for i in 0..<fade {
            let k = Float(i) / Float(fade)
            data[n - fade + i] = data[n - fade + i] * (1 - k) + data[i] * k
        }

        func band(_ type: AVAudioUnitEQFilterType, _ freq: Float, _ bw: Float) -> AVAudioUnitEQ {
            let eq = AVAudioUnitEQ(numberOfBands: 1)
            eq.bands[0].filterType = type
            eq.bands[0].frequency = freq
            eq.bands[0].bandwidth = bw
            eq.bands[0].bypass = false
            return eq
        }
        let rumblePlayer = AVAudioPlayerNode(), airPlayer = AVAudioPlayerNode()
        let rumble = band(.lowPass, 420, 1), air = band(.bandPass, 1500, 3)
        for node in [rumblePlayer, airPlayer, rumble, air, dingPlayer, mixer] as [AVAudioNode] { engine.attach(node) }
        engine.connect(rumblePlayer, to: rumble, format: format)
        engine.connect(rumble, to: mixer, format: format)
        engine.connect(airPlayer, to: air, format: format)
        engine.connect(air, to: mixer, format: format)
        engine.connect(dingPlayer, to: mixer, format: format)
        dingBuf = Self.ding(format)
        engine.connect(mixer, to: engine.mainMixerNode, format: format)
        airPlayer.volume = 0.35
        mixer.outputVolume = 0
        do {
            try AVAudioSession.sharedInstance().setCategory(.ambient, options: [.mixWithOthers])
            try AVAudioSession.sharedInstance().setActive(true)
            try engine.start()
        } catch { return false }
        rumblePlayer.scheduleBuffer(buf, at: nil, options: .loops)
        airPlayer.scheduleBuffer(buf, at: nil, options: .loops)
        rumblePlayer.play()
        airPlayer.play()
        self.engine = engine
        return true
    }

    func set(_ on: Bool) {
        if !on && engine == nil { return }
        if engine == nil, !build() { return }
        if on, engine?.isRunning == false { try? engine?.start() }
        goal = on ? 0.5 : 0
        scheduleDings(on)
        guard timer == nil else { return }
        // 소리 크기는 목표를 향해 부드럽게 다가간다
        timer = Timer.scheduledTimer(withTimeInterval: 1.0 / 30, repeats: true) { [weak self] t in
            guard let self else { t.invalidate(); return }
            let rate: Float = self.goal > self.level ? 0.065 : 0.125
            self.level += (self.goal - self.level) * rate
            if abs(self.goal - self.level) < 0.003 {
                self.level = self.goal
                t.invalidate()
                self.timer = nil
                if self.goal == 0 { self.engine?.pause() }
            }
            self.mixer.outputVolume = self.level
        }
    }

    // MARK: 기내 알림음

    /// 켜져 있는 동안 1~3분에 한 번쯤 띵 하고 울린다. 켠 직후에는 조금 기다렸다가 첫 소리를 낸다
    private func scheduleDings(_ on: Bool) {
        guard on else { dingTimer?.invalidate(); dingTimer = nil; nextDing = .distantFuture; return }
        guard dingTimer == nil else { return }
        nextDing = Date().addingTimeInterval(.random(in: 12...30))
        dingTimer = Timer.scheduledTimer(withTimeInterval: 1, repeats: true) { [weak self] _ in
            guard let self, Date() >= self.nextDing else { return }
            self.nextDing = Date().addingTimeInterval(.random(in: 60...180))
            self.ding()
        }
    }

    private func ding() {
        guard let buf = dingBuf, engine?.isRunning == true else { return }
        dingPlayer.scheduleBuffer(buf, at: nil, options: .interrupts)
        if !dingPlayer.isPlaying { dingPlayer.play() }
    }

    /// 객실 천장 스피커의 부드러운 종소리 한 번: 맑은 기음에 금방 사라지는 배음을 얹고, 천천히 잦아든다
    private static func ding(_ format: AVAudioFormat) -> AVAudioPCMBuffer? {
        let rate = format.sampleRate
        let len = AVAudioFrameCount(rate * 2.8)
        guard let buf = AVAudioPCMBuffer(pcmFormat: format, frameCapacity: len), let data = buf.floatChannelData?[0] else { return nil }
        buf.frameLength = len
        let f = 932.3
        for i in 0..<Int(len) {
            let t = Double(i) / rate
            let env = min(1, t / 0.004) * exp(-t * 2.1)
            let w = sin(2 * .pi * f * t) + 0.22 * sin(2 * .pi * f * 2 * t) * exp(-t * 5) + 0.08 * sin(2 * .pi * f * 2.76 * t) * exp(-t * 8)
            data[i] = Float(env * w) * 0.5
        }
        return buf
    }
}
