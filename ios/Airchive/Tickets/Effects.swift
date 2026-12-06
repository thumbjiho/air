import SwiftUI

/// 원상복구: 위 조각만 남아 있던 자리에서 온전한 티켓으로 자라난다.
/// 움츠려 부르르 떨다가, 세 번에 걸쳐 울컥울컥 튀어나오고, 다 나오면 길게 늘어났다가 제자리를 찾는다
struct RegrowCard: View {
    let flight: Flight
    let width: CGFloat
    let done: () -> Void

    private struct Key {
        var u: Double
        var grown: Double
        var x = 0.0
        var y = 0.0
        var r = 0.0
        var sx = 1.0
        var sy = 1.0
        var blur = 0.0
    }

    @State private var keys: [Key] = RegrowCard.makeKeys()
    @State private var start = Date()
    private static let duration = 2.2
    private static let curve = Bezier(0.32, 0, 0.3, 1)

    private static func makeKeys() -> [Key] {
        func any(_ k: Double) -> Double { Double.random(in: -1...1) * k }
        func ease(_ t: Double) -> Double { t * t * (3 - 2 * t) }
        // 튀어나올 때는 처음에 확 나오고 끝에서 잦아든다. 도로 들어갈 때는 천천히 시작해 천천히 멎는다
        func push(_ t: Double) -> Double { 1 - pow(1 - t, 4) }
        // [구간 끝 시점, 그때까지 자란 정도]
        let beats: [(Double, Double)] = [(0, 0), (0.15, 0), (0.26, 0.46), (0.33, 0.36), (0.44, 0.82), (0.51, 0.7), (0.62, 1)]
        func grown(_ u: Double) -> Double {
            for k in 1..<beats.count where u <= beats[k].0 {
                let (u0, g0) = beats[k - 1], (u1, g1) = beats[k], t = (u - u0) / (u1 - u0)
                return g0 + (g1 - g0) * (g1 > g0 ? push(t) : ease(t))
            }
            return 1
        }
        var out: [Key] = []
        let n = 62
        for k in 0...n {
            let u = 0.62 * Double(k) / Double(n), g = grown(u), speed = abs(grown(min(0.62, u + 0.01)) - g) * 100
            if u < 0.15 {
                let t = u / 0.15
                out.append(Key(u: u, grown: 0, x: any(1.5 + 4 * t), y: any(1 + 2 * t), r: any(1 + 3 * t), sx: 1 + 0.07 * t, sy: 1 - 0.1 * t, blur: 0.5 * t))
            } else {
                out.append(Key(u: u, grown: g, x: any(3.2), y: any(2.4), r: any(2.6), sx: 1 - min(0.06, speed * 0.012), sy: 1 + min(0.1, speed * 0.02), blur: min(3.2, 0.4 + speed * 0.55)))
            }
        }
        // 다 나온 뒤: 살짝 늘어났다가 제 크기로 가라앉는다. 감쇠 곡선을 촘촘히 찍어 속도가 끊기지 않는다
        for k in 1...30 {
            let t = Double(k) / 30, fade = exp(-6.5 * t) * (1 - t * t * t), bob = cos(t * .pi * 1.6)
            out.append(Key(u: 0.62 + 0.2 * t, grown: 1, sx: 1 - 0.06 * fade * bob, sy: 1 + 0.1 * fade * bob, blur: 1.6 * exp(-9 * t)))
        }
        out.append(Key(u: 1, grown: 1))
        return out
    }

    private func sample(_ u: Double) -> Key {
        guard let n = keys.firstIndex(where: { $0.u >= u }), n > 0 else { return keys.first ?? Key(u: 0, grown: 0) }
        let a = keys[n - 1], b = keys[n], t = b.u > a.u ? (u - a.u) / (b.u - a.u) : 1
        func mix(_ p: Double, _ q: Double) -> Double { p + (q - p) * t }
        return Key(u: u, grown: mix(a.grown, b.grown), x: mix(a.x, b.x), y: mix(a.y, b.y), r: mix(a.r, b.r), sx: mix(a.sx, b.sx), sy: mix(a.sy, b.sy), blur: mix(a.blur, b.blur))
    }

    var body: some View {
        let k = width / TicketRenderer.W, h = width * TicketRenderer.H / TicketRenderer.W
        TimelineView(.animation) { tl in
            let t = min(1, tl.date.timeIntervalSince(start) / Self.duration)
            let s = sample(Self.curve(t)), g = min(1, s.grown)
            // 자라나기 시작하는 자리는 보관했던 조각의 자리다
            let shown = (TicketRenderer.ny + (TicketRenderer.H - TicketRenderer.ny) * g) * k
            Image(uiImage: TicketRenderer.image(flight, .front))
                .resizable()
                .frame(width: width, height: h)
                .mask(alignment: .top) { Rectangle().frame(height: shown + 2) }
                .scaleEffect(x: s.sx, y: s.sy)
                .rotationEffect(.degrees(s.r))
                .offset(x: s.x * k, y: (Double(TicketRenderer.keptTop) * (1 - g) + s.y) * k)
                .blur(radius: s.blur)
        }
        .task {
            try? await Task.sleep(for: .seconds(Self.duration))
            done()
        }
    }
}

/// 비행 완료: 비행을 하지 않고 바로 보관한다. 누군가 아래 조각을 밑에서부터 한 입씩 베어 먹는다.
/// 베어 문 자리는 이빨 자국처럼 가장자리가 오돌토돌하고, 물 때마다 부스러기가 떨어진다.
/// 절취선까지 남김없이 먹어 올라가면 남은 위 조각은 보관 자리(가운데)로 천천히 내려앉는다
struct BiteCard: View {
    let flight: Flight
    let width: CGFloat
    let done: () -> Void

    private struct Bite {
        var at: Double
        var x: Double
        var y: Double
        var ang: Double
        var shape: Path
    }

    private final class Sim: ObservableObject {
        var bites: [Bite] = []
        var flakes: [(x: Double, y: Double, vx: Double, vy: Double, rot: Double, vr: Double, s: Double, life: Double, born: Double)] = []
        var end = 0.0
        var lastStep = 0.0
        var fired = 0
    }

    @StateObject private var sim = BiteCard.plan()
    @State private var start = Date()
    private static let settle = Bezier(0.45, 0.05, 0.25, 1)
    /// 부스러기가 날아가는 거리(옆으로 약 85, 아래로 약 180)를 담는 캔버스 여백
    private static let pad: CGFloat = 90, fall: CGFloat = 200

    private static func plan() -> Sim {
        let W = Double(TicketRenderer.W), H = Double(TicketRenderer.H), ny = Double(TicketRenderer.ny)
        func any(_ k: Double) -> Double { Double.random(in: -1...1) * k }
        // 아래 조각을 촘촘한 점으로 나누고, 아직 안 먹힌 점 가운데 가장 아래 점을 향해 한 입씩 문다
        var left: [(Double, Double)] = []
        for y in stride(from: ny + 3, through: H, by: 5) { for x in stride(from: 0.0, through: W, by: 5) { left.append((x, y)) } }
        typealias Spot = (cx: Double, cy: Double, R: Double, ang: Double)
        // 한 입이 확실히 비우는 넓이(입 타원의 안쪽)
        func covers(_ s: Spot, _ q: (Double, Double)) -> Bool {
            let ca = cos(-s.ang - .pi / 2), sa = sin(-s.ang - .pi / 2), k = s.R * 0.78
            let dx = q.0 - s.cx, dy = q.1 - s.cy, lx = dx * ca - dy * sa, ly = dx * sa + dy * ca
            return pow(lx / (k * 0.9), 2) + pow(ly / (k * 0.8), 2) <= 1
        }
        let sim = Sim()
        var t = 0.0
        while !left.isEmpty, sim.bites.count < 60 {
            let maxY = left.map(\.1).max() ?? H, low = left.filter { $0.1 >= maxY - 14 }
            var best: Spot = (0, 0, 30, 0), most = -1
            for _ in 0..<6 {
                guard let p = low.randomElement() else { break }
                let R = 30 + Double.random(in: 0..<70)
                // 들어오는 방향: 대체로 아래에서 위로, 가장자리 가까이에서는 바깥쪽에서 비스듬히
                let ang = -Double.pi / 2 + (p.0 - W / 2) / (W / 2) * 0.7 + any(0.15)
                let c: Spot = (p.0 + cos(ang) * R * 0.45, p.1 + sin(ang) * R * 0.45, R, ang)
                let got = left.filter { covers(c, $0) }.count
                if got > most { most = got; best = c }
            }
            left.removeAll { covers(best, $0) }
            // 입 모양: 타원 하나와, 안쪽 가장자리에 줄지어 선 이빨 자국. 가운데 앞니가 가장 크다
            let R = best.R, rx = R, ry = R * (0.74 + Double.random(in: 0..<0.12)), n = 7 + Int.random(in: 0..<3)
            var shape = Path(ellipseIn: CGRect(x: -rx * 0.9, y: -ry * 0.88, width: rx * 1.8, height: ry * 1.76))
            for i in 0..<n {
                let u = Double(i) / Double(n - 1), a = -Double.pi * (0.9 - 0.8 * u) + any(0.05), mid = 1 - abs(u - 0.5) * 2
                let rt = R * (0.13 + 0.09 * mid) * (0.85 + Double.random(in: 0..<0.3))
                shape.addEllipse(in: CGRect(x: cos(a) * (rx - rt * 0.55) - rt, y: sin(a) * (ry - rt * 0.55) - rt, width: rt * 2, height: rt * 2))
            }
            sim.bites.append(Bite(at: t, x: best.cx, y: best.cy, ang: best.ang, shape: shape))
            // 박자: 서너 번 빠르게 먹고 아주 잠깐 쉰다
            t += sim.bites.count % 4 == 0 ? 0.14 : 0.055 + Double.random(in: 0..<0.03)
        }
        sim.end = t + 0.42
        return sim
    }

    private func step(_ t: Double) {
        let ny = Double(TicketRenderer.ny)
        // 새로 문 자리에서 부스러기가 튀어나온다. 큰 입일수록 많이 떨어진다
        while sim.fired < sim.bites.count, sim.bites[sim.fired].at <= t {
            let b = sim.bites[sim.fired], r0 = Double(b.shape.boundingRect.width) / 1.8
            for _ in 0..<(3 + Int((r0 / 12).rounded())) {
                let a = b.ang + Double.random(in: -1.1...1.1)
                sim.flakes.append((b.x + cos(a) * r0 * 0.8, max(ny + 4, b.y + sin(a) * r0 * 0.7), Double.random(in: -2.2...2.2), -1.2 - Double.random(in: 0..<2),
                                   Double.random(in: 0..<360), Double.random(in: -18...18), 2 + Double.random(in: 0..<4), 1, t))
            }
            sim.fired += 1
            Haptics.tap(.soft)
        }
        let frames = min(6, Int(((t - sim.lastStep) * 60).rounded()))
        guard frames > 0 else { return }
        sim.lastStep = t
        for _ in 0..<frames {
            for i in sim.flakes.indices {
                sim.flakes[i].x += sim.flakes[i].vx; sim.flakes[i].y += sim.flakes[i].vy; sim.flakes[i].vy += 0.35
                sim.flakes[i].rot += sim.flakes[i].vr; sim.flakes[i].life -= 0.026
            }
        }
        sim.flakes.removeAll { $0.life <= 0 }
    }

    var body: some View {
        let k = width / TicketRenderer.W, h = width * TicketRenderer.H / TicketRenderer.W
        let image = Image(uiImage: TicketRenderer.image(flight, .front)), paper = Color(uiColor: TicketTheme.of(flight.color).card)
        TimelineView(.animation) { tl in
            let t = tl.date.timeIntervalSince(start)
            // 다 먹은 뒤 남은 위 조각이 보관 자리로 내려앉는다
            let lift = t > sim.end ? Self.settle(min(1, (t - sim.end) / 0.9)) * Double(TicketRenderer.keptTop) : 0
            Canvas { ctx, size in
                step(t)
                // 부스러기는 카드 밖으로 떨어진다. 캔버스는 넉넉히 잡고 카드는 여백만큼 안쪽에 그린다
                ctx.translateBy(x: Self.pad, y: Self.pad)
                ctx.scaleBy(x: k, y: k)
                ctx.translateBy(x: 0, y: lift)
                let W = TicketRenderer.W, H = TicketRenderer.H, ny = TicketRenderer.ny
                ctx.drawLayer { layer in
                    layer.draw(image, in: CGRect(x: 0, y: 0, width: W, height: H))
                    // 절취선 위(조각)는 늘 지켜, 물어도 조각은 먹히지 않는다
                    layer.clip(to: Path(CGRect(x: -40, y: ny + 0.5, width: W + 80, height: H)))
                    layer.blendMode = .destinationOut
                    if t > sim.end { layer.fill(Path(CGRect(x: -40, y: ny, width: W + 80, height: H)), with: .color(.black)) }
                    for b in sim.bites where b.at <= t {
                        // 무는 순간: 자국이 조금 작게 생겼다가 바로 제 크기로 벌어진다
                        let pop = 0.6 + 0.4 * Bezier(0.2, 0.9, 0.3, 1.2)(min(1, (t - b.at) / 0.08))
                        let m = CGAffineTransform(translationX: b.x, y: b.y).rotated(by: b.ang + .pi / 2).scaledBy(x: pop, y: pop)
                        layer.fill(b.shape.applying(m), with: .color(.black))
                    }
                }
                for f in sim.flakes {
                    let m = CGAffineTransform(translationX: f.x, y: f.y).rotated(by: f.rot * .pi / 180)
                    ctx.fill(Path(CGRect(x: -f.s / 2, y: -f.s / 2, width: f.s, height: f.s * 0.7)).applying(m), with: .color(paper.opacity(min(1, f.life * 1.6))))
                }
            }
            .frame(width: width + Self.pad * 2, height: h + Self.pad + Self.fall)
            // 자리는 카드 크기만큼만 차지한다
            .padding(.horizontal, -Self.pad).padding(.top, -Self.pad).padding(.bottom, -Self.fall)
            .allowsHitTesting(false)
        }
        .task {
            try? await Task.sleep(for: .seconds(sim.end + 0.9))
            done()
        }
    }
}
