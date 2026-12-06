import SwiftUI
import QuartzCore

/// 체크인한 티켓의 비행. 절취선을 긋기 전(ready)과 비행(fly) 두 단계가 있다
@Observable
final class SimModel {
    enum Stage { case ready, fly }
    static let speeds = [1, 2, 4, 8, 16]

    @ObservationIgnored weak var app: AppModel?

    var flightId: String?
    var flight: Flight?
    var time: FlightTime?
    var stage: Stage = .ready
    var playing = false
    /// 재생 속도: 실제 시간의 몇 배로 흐르는지. 탑승할 때마다 1배로 시작한다
    var speed = 1
    /// 남은 비행시간(초)
    var remaining = 0
    var arrived = false
    /// 창밖 풍경을 다시 그릴 때마다 올라간다
    var frame = 0
    /// 남은 조각이 바라보는 각도(도)
    var gazeX = 0.0
    var gazeY = 0.0
    /// 남은 조각이 놓인 자리와 기울기. 손으로 내려놓은 것처럼 그때그때 다르다
    var stubX = 0.0
    var stubY = 0.0
    var stubRot = 0.0
    var stubFlip: FlipTurn?

    /// 출발에서 도착까지의 진행률
    @ObservationIgnored var progress = 0.0
    @ObservationIgnored var drift = 0.0
    /// 조명이 꺼진 정도(0~1)
    @ObservationIgnored var dim = 0.0
    @ObservationIgnored var shades = [0.0, 0.0, 0.0]
    @ObservationIgnored var shadeGoals = [0.0, 0.0, 0.0]
    @ObservationIgnored var boxes: [CGRect] = []
    @ObservationIgnored var gazeGoal = CGPoint.zero
    @ObservationIgnored private var link: CADisplayLink?
    @ObservationIgnored private var last: CFTimeInterval = 0
    /// 비행 진행은 벽시계로 잰다. 화면을 끄거나 앱을 내려 둔 동안에도 비행은 흘러가야 한다
    @ObservationIgnored private var wall: Date?
    /// 구름을 마지막으로 다시 그린 뒤 흐른 시간(초)
    @ObservationIgnored private var sky = 0.0
    /// 손가락으로 끄는 동안에는 기기 기울기 대신 손가락을 바라본다
    @ObservationIgnored var dragging = false

    var done: Bool { stage == .fly && arrived }
    var paused: Bool { stage == .fly && !playing && !arrived }

    private var lightsOff: Bool { app?.store.lightsOff ?? false }

    // MARK: 싣고 내리기

    func load(_ f: Flight) {
        var g = f
        g.kept = false
        flight = g
        flightId = f.id
        time = try? TimeCalc.compute(g)
        reset()
        dim = lightsOff ? 1 : 0
        start()
    }

    func unload() {
        stop()
        flightId = nil
        flight = nil
        time = nil
        reset()
    }

    func reset() {
        playing = false
        arrived = false
        progress = 0
        stage = .ready
        speed = 1
        shades = [0, 0, 0]
        shadeGoals = [0, 0, 0]
        stubFlip = nil
        gazeX = 0; gazeY = 0; gazeGoal = .zero
        remaining = (time?.min ?? 0) * 60
        frame += 1
        CabinNoise.shared.set(false)
        FlightActivity.end()
    }

    // MARK: 비행

    /// 절취선을 다 그어 티켓이 뜯긴 순간. 바로 떠난다
    func torn() {
        stubX = Double.random(in: -14...14)
        stubY = Double.random(in: 0...12)
        stubRot = Double.random(in: -3.5...3.5) + (Bool.random() ? 1.5 : -1.5)
        stage = .fly
        progress = 0
        playing = true
        syncSideEffects()
        if let flight, let time { FlightActivity.start(flight, time, state: activityState()) }
    }

    func togglePlay() {
        guard stage == .fly, !arrived else { return }
        playing.toggle()
        syncSideEffects()
        FlightActivity.update(activityState())
    }

    func nextSpeed() {
        let i = Self.speeds.firstIndex(of: speed) ?? 0
        speed = Self.speeds[(i + 1) % Self.speeds.count]
        FlightActivity.update(activityState())
    }

    func toggleShade(_ k: Int) {
        guard shadeGoals.indices.contains(k) else { return }
        shadeGoals[k] = shadeGoals[k] > 0 ? 0 : 1
    }

    func syncSideEffects() {
        CabinNoise.shared.set((app?.store.noiseOn ?? false) && playing)
    }

    private func activityState() -> FlightActivityAttributes.ContentState {
        let total = Double(time?.min ?? 0) * 60, left = total * (1 - progress), k = Double(max(1, speed)), now = Date()
        return .init(arrival: now.addingTimeInterval(left / k), departure: now.addingTimeInterval(-(total - left) / k),
                     remaining: Int(left.rounded()), progress: progress, playing: playing, arrived: arrived)
    }

    // MARK: 프레임

    func start() {
        guard link == nil else { return }
        last = 0
        let l = CADisplayLink(target: self, selector: #selector(tick(_:)))
        // 창 덮개, 조명, 남은 조각의 시선은 120Hz 화면에서 120프레임으로 따라간다
        l.preferredFrameRateRange = CAFrameRateRange(minimum: 60, maximum: 120, preferred: 120)
        l.add(to: .main, forMode: .common)
        link = l
        Motion.shared.start()
    }

    func stop() {
        guard link != nil else { return }
        link?.invalidate()
        link = nil
        Motion.shared.stop()
        CabinNoise.shared.set(false)
    }

    @objc private func tick(_ l: CADisplayLink) {
        let dt = last == 0 ? 1.0 / 60 : min(0.1, l.timestamp - last)
        last = l.timestamp
        var redraw = false

        if !playing { wall = nil }
        if playing, let time {
            let total = Double(time.min) * 60, now = Date()
            // 프레임 간격(dt)은 0.1초로 묶여 있어 백그라운드에 있던 시간을 잃는다. 진행은 실제로 흐른 시간만큼 더한다
            let elapsed = wall.map { max(0, now.timeIntervalSince($0)) } ?? dt
            wall = now
            progress = min(1, progress + elapsed * Double(speed) / max(1, total))
            // 구름은 재생 중에만 흘러간다. 배속이 높을수록 조금 더 빨리 흐른다
            drift += dt * (1 + log2(Double(speed)) * 0.6)
            let left = Int((total * (1 - progress)).rounded())
            if left != remaining { remaining = left }
            if progress >= 1 {
                playing = false
                arrived = true
                syncSideEffects()
                FlightActivity.update(activityState())
            }
            // 구름은 천천히 흐르므로 1/20초에 한 번만 다시 그린다. 프레임 수로 세면 120Hz 화면에서 두 배로 그리게 된다
            sky += dt
            if sky >= 1.0 / 20 || progress >= 1 { sky = 0; redraw = true }
        }

        // 창 덮개: 목표만 바꾸고, 실제 높이는 매 프레임 목표를 향해 따라간다
        let follow = 1 - pow(0.87, dt * 60)
        for k in shades.indices {
            let d = shadeGoals[k] - shades[k]
            if abs(d) > 0.002 { shades[k] += d * follow; redraw = true } else if shades[k] != shadeGoals[k] { shades[k] = shadeGoals[k]; redraw = true }
        }

        // 조명: 배경과 같은 빠르기(0.9초)로 서서히 따라간다
        let goal = lightsOff ? 1.0 : 0.0
        if dim != goal {
            let s = dt / 0.9
            dim = goal > dim ? min(goal, dim + s) : max(goal, dim - s)
            redraw = true
        }
        if redraw { frame &+= 1 }

        // 남은 조각은 기기를 기울인 쪽(또는 손가락이 있는 쪽)을 바라본다
        if stage == .fly {
            if !dragging { gazeGoal = CGPoint(x: Motion.shared.x * 22, y: -Motion.shared.y * 16) }
            let k = 1 - pow(0.84, dt * 60)
            let nx = gazeX + (Double(gazeGoal.x) - gazeX) * k, ny = gazeY + (Double(gazeGoal.y) - gazeY) * k
            if abs(nx - gazeX) > 0.01 || abs(ny - gazeY) > 0.01 { gazeX = nx; gazeY = ny }
        }
    }
}
