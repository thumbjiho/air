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
    /// 벽, 덮개, 조명을 다시 그릴 때마다 올라간다
    var frame = 0
    /// 창밖 풍경(GPU)을 다시 그릴 때마다 올라간다. 비행 중에는 매 프레임
    var skyFrame = 0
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
    /// 조명이 꺼진 정도(0~1). 화면의 다른 것들(배경, 단추, 티켓)과 같은 곡선(easeInOut 0.9초)으로 바뀐다
    @ObservationIgnored var dim = 0.0
    /// dim이 곡선을 따라가기 전의 시간 진행(0~1)
    @ObservationIgnored private var dimT = 0.0
    private static let dimCurve = Bezier(0.42, 0, 0.58, 1)
    @ObservationIgnored var shades = [0.0, 0.0, 0.0]
    /// 화면에 그린 덮개 자리. 덮개는 미리 그린 한 장을 이 자리로 옮기기만 한다(매 프레임 다시 그리지 않는다)
    var shadeView = [0.0, 0.0, 0.0]
    @ObservationIgnored private var shadeGlowAge = 0.0
    @ObservationIgnored var shadeGoals = [0.0, 0.0, 0.0]
    /// 손가락으로 끌고 있는 덮개(그동안은 손가락을 바로 따라간다)
    @ObservationIgnored var shadeHeld: Int?
    @ObservationIgnored var boxes: [CGRect] = []
    @ObservationIgnored var gazeGoal = CGPoint.zero
    @ObservationIgnored private var link: CADisplayLink?
    @ObservationIgnored private var last: CFTimeInterval = 0
    /// 비행 진행은 벽시계로 잰다. 화면을 끄거나 앱을 내려 둔 동안에도 비행은 흘러가야 한다
    @ObservationIgnored private var wall: Date?
    /// 벽으로 번지는 빛을 마지막으로 다시 그린 뒤 흐른 시간(초)
    @ObservationIgnored private var glowAge = 0.0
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
        dimT = dim
        start()
    }

    /// 창밖을 보이지 않는 작은 그림판에 한 번 그려 그림 저장소를 채운다.
    /// 벽과 유리 테두리, 낟알, 구름 무늬는 처음 그릴 때만 크게 드는데(수십 ms), 비행 화면이 뜨는 순간 이걸 치르면
    /// 티켓이 날아가다 멈칫한다. 앱을 켜고 한가할 때 미리 치러 둔다
    func prewarm() {
        let f = flight
        let from = f.flatMap { Airports.coordinate($0.from.code) } ?? (lat: 37.46, lon: 126.44)
        let to = f.flatMap { Airports.coordinate($0.to.code) } ?? (lat: 35.77, lon: 140.39)
        let state = Cabin.state(from: GeoPoint(lat: from.lat, lon: from.lon), to: GeoPoint(lat: to.lat, lon: to.lon),
                                dep: Double(time?.dep ?? 0), arr: Double(time?.arr ?? 60), p: progress)
        let size = CGSize(width: 1100, height: 500), d = lightsOff ? 1.0 : 0.0
        _ = UIGraphicsImageRenderer(size: size).image { ctx in
            Cabin.drawBack(in: ctx.cgContext, size: size, state: state, dim: d, shades: shades)
            Cabin.drawOver(in: ctx.cgContext, size: size, dim: d, shades: shades)
        }
        _ = Cabin.cloudMask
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
        shadeView = [0, 0, 0]
        stubFlip = nil
        gazeX = 0; gazeY = 0; gazeGoal = .zero
        remaining = (time?.min ?? 0) * 60
        skyFrame &+= 1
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
        skyFrame &+= 1
        playing = true
        // 소리를 처음 켜면 소음을 만들고 오디오 엔진을 띄우느라, 라이브 액티비티는 시스템에 요청하느라 잠깐 멈칫한다.
        // 뜯긴 조각이 떨어지는 동안 끊기지 않게, 다 떨어진 뒤에 시작한다
        let id = flightId
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.9) { [weak self] in
            guard let self, self.flightId == id, self.stage == .fly, !self.arrived else { return }
            self.syncSideEffects()
            if let flight = self.flight, let time = self.time { FlightActivity.start(flight, time, state: self.activityState()) }
        }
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

    /// 덮개를 끌기 시작한다. 손가락 아래 덮개의 높이(0~1)를 돌려준다
    func holdShade(_ k: Int) -> Double? {
        guard shadeGoals.indices.contains(k) else { return nil }
        shadeHeld = k
        return shades[k]
    }

    func dragShade(_ k: Int, to v: Double) {
        guard shadeGoals.indices.contains(k) else { return }
        shadeGoals[k] = min(1, max(0, v))
    }

    /// 놓으면 실제 창 덮개처럼 그 자리에 멈춘다(끝에 아주 가까우면 끝까지 붙는다)
    func releaseShade(_ k: Int) {
        guard shadeGoals.indices.contains(k) else { return }
        shadeHeld = nil
        if shadeGoals[k] < 0.04 { shadeGoals[k] = 0 } else if shadeGoals[k] > 0.96 { shadeGoals[k] = 1 }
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
            // 풍경은 GPU가 그리므로 매 프레임 흘려 보낸다
            skyFrame &+= 1
            // 벽으로 번지는 빛(불 꺼졌을 때)은 하늘색을 따라 천천히 바뀌므로 가끔만 다시 그린다
            glowAge += dt
            if (glowAge >= 0.5 && dim > 0) || progress >= 1 { glowAge = 0; redraw = true }
        }

        // 창 덮개: 목표만 바꾸고, 실제 높이는 매 프레임 목표를 향해 따라간다
        let follow = 1 - pow(0.87, dt * 60)
        let held = 1 - pow(0.4, dt * 60)
        var moved = false, settled = false
        for k in shades.indices {
            let d = shadeGoals[k] - shades[k]
            if abs(d) > 0.002 { shades[k] += d * (k == shadeHeld ? held : follow); moved = true } else if shades[k] != shadeGoals[k] { shades[k] = shadeGoals[k]; moved = true; settled = true }
        }
        if moved {
            shadeView = shades
            // 불이 꺼져 있으면 덮개를 닫은 만큼 벽으로 번지는 빛이 줄어든다. 빛은 부드러워 가끔(초당 12번)만 다시 그린다
            shadeGlowAge += dt
            if dim > 0 && (settled || shadeGlowAge >= 1.0 / 12) { shadeGlowAge = 0; redraw = true }
        }

        // 조명: 배경, 단추와 같은 빠르기(0.9초), 같은 곡선으로 따라간다
        let goal = lightsOff ? 1.0 : 0.0
        if dimT != goal {
            let s = dt / 0.9
            dimT = goal > dimT ? min(goal, dimT + s) : max(goal, dimT - s)
            dim = Self.dimCurve(dimT)
            redraw = true
        }
        if redraw { frame &+= 1 }

        // 남은 조각은 기기를 기울인 쪽(또는 손가락이 있는 쪽)을 바라본다
        if stage == .fly {
            if !dragging { gazeGoal = app?.store.tiltOn ?? true ? CGPoint(x: Motion.shared.x * 22, y: -Motion.shared.y * 16) : .zero }
            let k = 1 - pow(0.84, dt * 60)
            let nx = gazeX + (Double(gazeGoal.x) - gazeX) * k, ny = gazeY + (Double(gazeGoal.y) - gazeY) * k
            if abs(nx - gazeX) > 0.01 || abs(ny - gazeY) > 0.01 { gazeX = nx; gazeY = ny }
        }
    }
}
