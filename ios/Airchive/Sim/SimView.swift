import SwiftUI

/// 체크인한 티켓의 비행. 절취선을 그어 티켓을 뜯으면 떠나고, 남은 조각은 창 밑에 놓인다
struct SimView: View {
    @Environment(AppModel.self) private var app
    /// 긋는 중인 절취선
    @State private var cut: Cut?
    /// 뜯긴 아래 조각: 기울기, 축(0 왼쪽, 1 오른쪽), 떨어진 거리
    @State private var fallAngle = 0.0
    @State private var fallAnchor: CGFloat = 0
    @State private var fallDrop: CGFloat = 0
    @State private var bits = Bits()
    @State private var bitsOn = false
    @State private var bitsToken = 0
    /// 도착해 색종이를 뿌리기 시작한 때
    @State private var confettiAt: Date?

    private struct Cut {
        var minX: CGFloat
        var maxX: CGFloat
        /// 가장자리에서 손끝까지 처진 조각. 가운데서 시작한 칼집은 가장자리에 닿기 전에는 처지지 않는다
        var hinge: CGFloat?
        var fromLeft = true
        var angle = 0.0
        var released = false
    }

    private static let W = TicketRenderer.W, H = TicketRenderer.H, lineY = TicketRenderer.ny
    /// 남은 조각이 내려가 놓이는 높이와, 그 아래 여백까지 더한 칸의 높이
    static let drop: CGFloat = 378
    private static let sceneH: CGFloat = 565

    private var sim: SimModel { app.sim }
    private var store: Store { app.store }
    private var dark: Bool { store.lightsOff }
    private var live: Bool { sim.stage == .fly }

    var body: some View {
        GeometryReader { geo in
            let fit = max(0.7, min(1, (geo.size.height - 104 - 92) / Self.sceneH))
            let top = sceneTop(geo, fit: fit)
            ZStack(alignment: .top) {
                // 남은 시간은 화면 맨 위와 창 윗변의 한가운데에 둔다
                timer.frame(height: 64)
                    .position(x: geo.size.width / 2, y: (top - geo.safeAreaInsets.top) / 2)
                    .opacity(live ? 1 : 0)
                Text("절취선을 끝까지 그어 주세요")
                    .ui(13, 18, .semibold, .white)
                    .colorMultiply(dark ? Color(hex: 0xF4F5F8) : .ink)
                    .opacity(sim.stage == .ready ? 1 : 0)
                    .position(x: geo.size.width / 2, y: top - 23)
                // 도착하면 남은 시간과 창 사이 한가운데에 크게 알린다
                Text(arrivedText)
                    .ui(22, 28, .bold, .white)
                    .colorMultiply(dark ? Color(hex: 0xF4F5F8) : .ink)
                    .opacity(live && sim.arrived ? 1 : 0)
                    .scaleEffect(live && sim.arrived ? 1 : 0.9)
                    .position(x: geo.size.width / 2, y: ((top - geo.safeAreaInsets.top) / 2 + 32 + top) / 2)
                scene(screenH: geo.size.height / fit)
                    .frame(width: Self.W, height: Self.sceneH, alignment: .topLeading)
                    .scaleEffect(fit, anchor: .top)
                    .frame(width: Self.W * fit, height: Self.sceneH * fit, alignment: .top)
                    // 체크인하는 티켓이 날아와 앉을 자리를 알린다. 날아오는 동안에는 진짜 티켓을 감춰 둔다
                    .onGeometryChange(for: CGRect.self) { $0.frame(in: .global) } action: { r in
                        // 화면을 떠나며 티켓을 내려놓으면 빈 칸의 자리가 틀어진다. 돌아가는 티켓의 출발점이 흔들리지 않게 그때는 두고 간다
                        guard sim.flight != nil else { return }
                        app.simFrame = CGRect(x: r.minX, y: r.minY, width: Self.W * fit, height: Self.H * fit)
                    }
                    // 체크인하거나 뜯기 전에 돌아갈 때만 칸 전체를 감춘다. 보관할 때는 창은 그대로 두고 조각만 떠난다
                    .opacity(app.hopping == nil || app.hopping?.from == .stub ? 1 : 0)
                    .offset(y: top)
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
            .overlay(alignment: .topTrailing) { options.padding(.trailing, 16).padding(.top, 4) }
            // 도착을 축하하는 색종이. 화면 전체(안전 영역 밖까지)에 뿌리고, 손가락은 그대로 아래로 지나간다
            .overlay { if let at = confettiAt { Confetti(start: at).ignoresSafeArea().allowsHitTesting(false).id(at) } }
            .contentShape(Rectangle())
            // 비행 중에는 남은 조각이 손가락이 있는 쪽을 바라본다
            .simultaneousGesture(DragGesture(minimumDistance: 10, coordinateSpace: .local)
                .onChanged { v in
                    // 창 덮개를 끄는 중이면 시선은 따라가지 않는다
                    guard live, sim.shadeHeld == nil else { return }
                    sim.dragging = true
                    let cx = geo.size.width / 2, cy = sceneTop(geo, fit: fit) + (Self.drop + Self.lineY / 2) * fit
                    let px = max(-1, min(1, (v.location.x - cx) / max(1, cx))), py = max(-1, min(1, (v.location.y - cy) / max(cy, geo.size.height - cy)))
                    sim.gazeGoal = CGPoint(x: px * 22, y: -py * 16)
                }
                .onEnded { _ in sim.dragging = false })
        }
        .animation(.easeInOut(duration: 0.5), value: live)
        .animation(.easeInOut(duration: 0.3), value: sim.arrived)
        .onChange(of: sim.arrived) { _, a in
            guard a, live else { confettiAt = nil; return }
            confettiAt = .now
            ArrivalChime.play()
        }
        .onChange(of: sim.stage) { _, s in
            guard s == .ready else { return }
            // 처음으로 돌아가면 아래 조각이 밑에서 다시 들어와 붙는다
            cut = nil
            withAnimation(Bezier(0.2, 0.9, 0.3, 1).animation(0.7)) { fallDrop = 0; fallAngle = 0 }
        }
    }

    /// 티켓(그리고 뜯은 뒤의 창)이 놓이는 칸의 윗변. 체크인한 티켓이 화면 한가운데에 오게 하면, 창 가운데도 거의 화면 한가운데에 온다.
    /// 다만 뜯겨 내려간 조각이 아래 버튼 줄에 닿지 않게 그 위로 묶는다
    private func sceneTop(_ geo: GeometryProxy, fit: CGFloat) -> CGFloat {
        let inset = geo.safeAreaInsets, full = inset.top + geo.size.height + inset.bottom
        let center = full / 2 - inset.top - Self.H * fit / 2
        let floor = geo.size.height - 100 - (Self.drop + Self.lineY + 12) * fit
        return max(104, min(center, floor))
    }

    private var arrivedText: String {
        let to = sim.flight?.to
        return "\((to?.city.isEmpty ?? true) ? (to?.code.uppercased() ?? "") : (to?.city ?? ""))에 도착했습니다"
    }

    // MARK: 남은 시간

    /// 13:12:00처럼 시:분:초로 적는다. 한 시간이 안 남으면 분:초만
    private var timer: some View {
        let s = sim.remaining, h = s / 3600, m = s % 3600 / 60, sec = s % 60
        let text = h > 0 ? "\(h):\(TimeCalc.pad(m)):\(TimeCalc.pad(sec))" : "\(m):\(TimeCalc.pad(sec))"
        return Text(text)
            .ui(48, 52, .semibold, .white, tabular: true)
            .kerning(-1)
            // 글자 색을 바꾸면 SwiftUI는 옛 글자와 새 글자를 겹쳐 바꾸느라 불을 끄고 켤 때 중간에 흐려진다.
            // 흰 글자에 색을 곱하면 색이 섞여 가며 부드럽게 바뀐다
            .colorMultiply(dark ? Color(hex: 0xF4F5F8) : .ink)
            .contentTransition(.numericText(countsDown: true))
            .animation(Bezier.overshoot.animation(0.5), value: s)
    }

    // MARK: 소음, 조명, 배속, 자리

    private var options: some View {
        VStack(spacing: 8) {
            round(on: store.noiseOn) { (store.noiseOn ? AppIcon.sound : AppIcon.mute).view(20) } action: {
                store.noiseOn.toggle()
                sim.syncSideEffects()
            }
            round(on: store.lightsOff) { AppIcon.moon.view(20) } action: {
                // 창밖과 배경이 0.9초에 걸쳐 어두워지므로, 버튼과 숫자의 색도 같은 빠르기로 따라 바뀐다
                withAnimation(.easeInOut(duration: 0.9)) { store.lightsOff.toggle() }
            }
            round(on: false, off: dark ? Color(hex: 0xE6E8EE) : .ink) { Text("\(sim.speed)x").ui(14, 20, .bold, .white, tabular: true) } action: { sim.nextSpeed() }
            round(on: false, off: dark ? Color(hex: 0xE6E8EE) : .ink) { Text(store.seat == .right ? "R" : "L").ui(14, 20, .bold, .white) } action: {
                store.seat = store.seat == .right ? .left : .right
                sim.frame &+= 1
            }
        }
        .opacity(live ? 1 : 0)
        .allowsHitTesting(live)
    }

    /// 단추의 글자와 아이콘은 흰색으로 그리고 색을 곱해 입힌다(불을 끄고 켤 때 색이 섞여 가며 바뀌도록). off는 꺼진 단추의 색
    private func round<L: View>(on: Bool, off: Color? = nil, @ViewBuilder label: () -> L, action: @escaping () -> Void) -> some View {
        Button {
            Haptics.tap()
            action()
        } label: {
            label()
                .foregroundStyle(Color.white)
                .colorMultiply(on ? (dark ? Color.ink : Color.white) : (off ?? (dark ? Color(hex: 0xE6E8EE) : Color.muted)))
                .glassCircle(44, dark: dark, tint: on ? (dark ? Color(hex: 0xF1F2F5) : Color.ink) : nil)
        }
        .buttonStyle(PressStyle(scale: 0.94))
    }

    // MARK: 티켓과 창

    @ViewBuilder
    private func scene(screenH: CGFloat) -> some View {
        if let f = sim.flight {
            let W = Self.W, H = Self.H, ny = Self.lineY
            let front = TicketRenderer.image(f, .front), tone = Color(white: dark ? 0.72 : 1)
            ZStack(alignment: .topLeading) {
                Color.clear
                CabinWindows(sim: sim, flight: f, seatRight: store.seat == .right)
                    .frame(width: 1100, height: 500)
                    .position(x: W / 2, y: 210)
                    .opacity(live ? 1 : 0)
                    .allowsHitTesting(live)

                // 아래 조각: 긋는 동안에는 그은 데까지만 손끝을 축으로 처지고, 다 그으면 통째로 떨어져 화면 밖으로 나간다
                let lower = Image(uiImage: front).resizable().frame(width: W, height: H)
                    .frame(width: W, height: H - ny, alignment: .bottom).clipped()
                Group {
                    if let c = cut, let hinge = c.hinge {
                        let left = c.fromLeft
                        lower.mask(alignment: left ? .trailing : .leading) { Rectangle().frame(width: left ? W - hinge : hinge) }
                        lower.overlay(alignment: left ? .leading : .trailing) { fold(left: left).frame(width: left ? hinge : W - hinge) }
                            .mask(alignment: left ? .leading : .trailing) { Rectangle().frame(width: left ? hinge : W - hinge) }
                            .rotationEffect(.degrees(c.released ? 0 : c.angle), anchor: UnitPoint(x: hinge / W, y: 0))
                            .animation(Bezier(0.3, 1.4, 0.5, 1).animation(0.22), value: c.angle)
                            .animation(Bezier(0.3, 1.4, 0.5, 1).animation(0.26), value: c.released)
                    } else {
                        lower
                            .rotationEffect(.degrees(fallAngle), anchor: UnitPoint(x: fallAnchor, y: 0))
                            .offset(y: fallDrop * screenH * 1.1)
                    }
                }
                .colorMultiply(tone)
                .offset(y: ny)
                .opacity(live && fallDrop >= 1 ? 0 : 1)

                // 위 조각: 뜯기면 창 밑으로 내려가 조금 비뚤게 놓인다. 누르면 뒤집히고, 기기를 기울인 쪽을 바라본다
                Image(uiImage: front).resizable().frame(width: W, height: H)
                    .frame(width: W, height: ny, alignment: .top).clipped()
                    .modifier(Flip3D(angle: sim.stubFlip ?? 0, lean: 0) {
                        Image(uiImage: TicketRenderer.image(f, .blank)).resizable().frame(width: W, height: H)
                            .frame(width: W, height: ny, alignment: .top).clipped()
                    })
                    .contentShape(Rectangle())
                    .onTapGesture {
                        guard live else { return }
                        withAnimation(flipCurve.animation(0.6)) { sim.stubFlip = sim.stubFlip == nil ? (Bool.random() ? 180 : -180) : nil }
                    }
                    .allowsHitTesting(live)
                    .colorMultiply(tone)
                    .shadow(color: Color(hex: 0x0F1115, alpha: live ? 0.22 : 0), radius: 14, y: 10)
                    .rotation3DEffect(.degrees(live ? sim.gazeY : 0), axis: (x: 1, y: 0, z: 0), perspective: 0.3)
                    .rotation3DEffect(.degrees(live ? sim.gazeX : 0), axis: (x: 0, y: 1, z: 0), perspective: 0.3)
                    .rotationEffect(.degrees(live ? sim.stubRot : 0))
                    .opacity(app.hopping?.from == .stub ? 0 : 1)
                    .offset(x: live ? sim.stubX : 0, y: live ? Self.drop + sim.stubY : 0)
                    .animation(Bezier(0.3, 1.15, 0.4, 1).animation(0.75).delay(live ? 0.12 : 0), value: live)

                scraps.frame(width: W + 140, height: H + 140).offset(x: -70, y: -70).allowsHitTesting(false)
            }
            .animation(.easeInOut(duration: 0.9), value: dark)
            .contentShape(Rectangle())
            .gesture(tear(f), including: live ? .subviews : .all)
        }
    }

    /// 접힌 자리의 그늘: 접힌 선 쪽이 조금 어둡다
    private func fold(left: Bool) -> some View {
        LinearGradient(stops: [.init(color: Color(hex: 0x0A0E1C, alpha: 0.09), location: 0), .init(color: Color(hex: 0x0A0E1C, alpha: 0.03), location: 0.3),
                               .init(color: Color(hex: 0x0A0E1C, alpha: 0), location: 1)],
                       startPoint: left ? .trailing : .leading, endPoint: left ? .leading : .trailing)
            .frame(maxWidth: 90, maxHeight: .infinity)
            .frame(maxWidth: .infinity, alignment: left ? .trailing : .leading)
    }

    // MARK: 절취선

    private func tear(_ f: Flight) -> some Gesture {
        DragGesture(minimumDistance: 0, coordinateSpace: .local)
            .onChanged { v in
                guard sim.stage == .ready, fallDrop == 0 else { return }
                let W = Self.W, x = min(max(v.location.x, 0), W)
                if cut == nil || cut?.released == true {
                    guard abs(v.startLocation.y - Self.lineY) <= 48 else { return }
                    cut = Cut(minX: x, maxX: x)
                    emit(x, f, n: 6, power: 0.9, size: 1.6)
                    bitsOn = true
                    bitsToken += 1
                }
                guard var c = cut else { return }
                c.minX = min(c.minX, x); c.maxX = max(c.maxX, x)
                let left = c.minX <= W * 0.04, right = c.maxX >= W * 0.96
                if left || right {
                    let hinge = left ? c.maxX : c.minX, len = left ? hinge : W - hinge
                    c.hinge = hinge; c.fromLeft = left
                    c.angle = (1 + 3.2 * Double(len / W)) * (left ? -1 : 1)
                }
                cut = c
                emit(x, f, n: 2, power: 0.9, size: 1.6)
            }
            .onEnded { _ in
                guard let c = cut, !c.released, sim.stage == .ready else { return }
                let W = Self.W
                // 손을 뗐을 때 끝에서 끝까지(폭의 92%) 그어져 있으면 뜯기고, 모자라면 도로 붙는다
                if c.maxX - c.minX >= W * 0.92 {
                    for k in 0...16 { emit(W * CGFloat(k) / 16, f, n: 2, power: 1.4, size: 2) }
                    Haptics.tap(.medium)
                    // 처져 있던 모습 그대로 통째로 떨어진다. 마지막까지 붙어 있던 쪽이 축이다
                    fallAnchor = c.hinge != nil && c.fromLeft ? 1 : 0
                    fallAngle = c.hinge != nil ? c.angle : 0
                    cut = nil
                    withAnimation(Bezier(0.5, 0, 0.9, 0.5).animation(0.8)) {
                        fallDrop = 1
                        fallAngle = fallAnchor == 1 ? -1.4 : 1.4
                    }
                    sim.torn()
                } else {
                    cut?.released = true
                    DispatchQueue.main.asyncAfter(deadline: .now() + 0.27) { if cut?.released == true { cut = nil } }
                }
                let token = bitsToken
                DispatchQueue.main.asyncAfter(deadline: .now() + 2.6) { if token == bitsToken { bitsOn = false } }
            }
    }

    private func emit(_ x: CGFloat, _ f: Flight, n: Int, power: Double, size: Double) {
        let theme = TicketTheme.of(f.color)
        bits.emit(x: Double(x), y: Double(Self.lineY), n: n, power: power, size: size, colors: [theme.card, theme.card, theme.text])
    }

    /// 긋는 동안 손끝에서 떨어지는 종이 부스러기
    private var scraps: some View {
        TimelineView(.animation(paused: !bitsOn)) { tl in
            Canvas { ctx, _ in
                bits.step(tl.date.timeIntervalSinceReferenceDate)
                for q in bits.parts {
                    var c = ctx
                    c.opacity = min(1, q.life * 1.4)
                    c.translateBy(x: q.x + 70, y: q.y + 70)
                    c.rotate(by: .radians(q.rot))
                    c.fill(Path(CGRect(x: -q.size, y: -q.size * 0.6, width: q.size * 2, height: q.size * 1.2)), with: .color(Color(uiColor: q.color)))
                }
            }
        }
    }
}

/// 종이 부스러기: 튀어나와 떨어지며 서서히 사라진다
final class Bits {
    struct Part {
        var x, y, vx, vy, life, fade, size, rot, vr: Double
        var color: UIColor
    }

    var parts: [Part] = []
    private var last = 0.0

    func emit(x: Double, y: Double, n: Int, power: Double, size: Double, colors: [UIColor]) {
        for _ in 0..<n {
            let a = Double.random(in: 0..<(2 * .pi)), v = (0.6 + Double.random(in: 0..<1.6)) * power
            parts.append(Part(x: x, y: y, vx: cos(a) * v, vy: sin(a) * v - 0.6 * power, life: 1, fade: 0.011 + Double.random(in: 0..<0.02),
                              size: size * (0.7 + Double.random(in: 0..<0.9)), rot: Double.random(in: 0..<6), vr: Double.random(in: -0.25..<0.25),
                              color: colors.randomElement() ?? .white))
        }
    }

    /// 1/60초를 한 걸음으로 삼아, 지난 시간만큼 나아간다
    func step(_ now: Double) {
        let k = last == 0 ? 1 : min(4, max(0, (now - last) * 60))
        last = now
        guard !parts.isEmpty else { return }
        for i in parts.indices {
            parts[i].x += parts[i].vx * k
            parts[i].y += parts[i].vy * k
            parts[i].vy += 0.14 * k
            parts[i].vx *= pow(0.985, k)
            parts[i].life -= parts[i].fade * k
            parts[i].rot += parts[i].vr * k
        }
        parts.removeAll { $0.life <= 0 }
    }
}

/// 창 셋과 창밖 풍경. 벽(아래 층)과 덮개·유리 가장자리(위 층)는 조명이나 덮개가 바뀔 때(frame)만 CPU로 다시 그리고,
/// 그 사이의 풍경은 GPU 셰이더가 매 프레임(skyFrame) 그린다
private struct CabinWindows: View {
    let sim: SimModel
    let flight: Flight
    let seatRight: Bool
    @State private var held: (Int, Double)?

    var body: some View {
        let from = Airports.coordinate(flight.from.code) ?? (lat: 37.46, lon: 126.44), to = Airports.coordinate(flight.to.code) ?? from
        let a = GeoPoint(lat: from.lat, lon: from.lon), b = GeoPoint(lat: to.lat, lon: to.lon)
        let L = Cabin.layout(size: CGSize(width: 1100, height: 500))
        ZStack(alignment: .topLeading) {
            CabinBack(sim: sim, from: a, to: b)
            CabinSky(sim: sim, from: a, to: b, seatRight: seatRight, sky: L.sky)
                .mask(alignment: .topLeading) {
                    ZStack(alignment: .topLeading) {
                        ForEach(L.panes.indices, id: \.self) { k in
                            RoundedRectangle(cornerRadius: L.radius, style: .circular)
                                .frame(width: L.panes[k].width, height: L.panes[k].height)
                                .offset(x: L.panes[k].minX - L.sky.minX, y: L.panes[k].minY - L.sky.minY)
                        }
                    }
                }
                .offset(x: L.sky.minX, y: L.sky.minY)
            CabinShades(sim: sim, panes: L.panes, radius: L.radius)
            CabinOver(sim: sim)
        }
        .frame(width: 1100, height: 500, alignment: .topLeading)
        .contentShape(Rectangle())
        // 창을 누르면 그 창의 덮개가 닫히거나 열린다
        .onTapGesture { p in
            if let k = sim.boxes.firstIndex(where: { $0.contains(p) }) {
                Haptics.tap(.soft)
                sim.toggleShade(k)
            }
        }
        // 창을 잡고 위아래로 끌면 덮개가 손가락을 따라오고, 놓은 자리에 멈춘다(반만 닫을 수도 있다)
        .simultaneousGesture(DragGesture(minimumDistance: 8, coordinateSpace: .local)
            .onChanged { v in
                if held == nil, let k = sim.boxes.firstIndex(where: { $0.contains(v.startLocation) }), let s = sim.holdShade(k) {
                    held = (k, s)
                    Haptics.tap(.soft)
                }
                guard let (k, s) = held, sim.boxes.indices.contains(k) else { return }
                sim.dragShade(k, to: s + v.translation.height / max(1, sim.boxes[k].height * 0.925))
            }
            .onEnded { _ in
                guard let (k, _) = held else { return }
                held = nil
                sim.releaseShade(k)
                Haptics.tap(.soft)
            })
    }
}

/// 풍경 아래 층: 벽으로 번지는 빛, 벽과 턱
private struct CabinBack: View {
    let sim: SimModel
    let from: GeoPoint, to: GeoPoint

    var body: some View {
        let time = sim.time, frame = sim.frame
        Canvas(opaque: false, rendersAsynchronously: false) { ctx, size in
            _ = frame
            let state = Cabin.state(from: from, to: to, dep: Double(time?.dep ?? 0), arr: Double(time?.arr ?? 1), p: sim.progress)
            ctx.withCGContext { g in
                sim.boxes = Cabin.drawBack(in: g, size: size, state: state, dim: sim.dim, shades: sim.shades)
            }
        }
    }
}

/// 창 덮개: 미리 그린 한 장을 창마다 자리만 옮겨 얹는다. 끄는 동안 CPU로 다시 그리지 않아 손가락을 부드럽게 따라온다
private struct CabinShades: View {
    let sim: SimModel
    let panes: [CGRect]
    let radius: CGFloat

    var body: some View {
        // frame은 조명이 바뀔 때도 올라가므로, 그때 덮개 색을 새로 받는다
        let pos = sim.shadeView, _ = sim.frame
        let img = panes.first.flatMap { Cabin.shadeImage(w: $0.width, h: $0.height, dim: sim.dim) }
        ZStack(alignment: .topLeading) {
            if let img {
                ForEach(panes.indices, id: \.self) { k in
                    let p = panes[k], s = k < pos.count ? pos[k] : 0
                    Image(decorative: img, scale: Cabin.scale)
                        .resizable()
                        .frame(width: p.width, height: p.height + 9)
                        .offset(y: Cabin.shadeTop(p.height, s) - p.height)
                        .frame(width: p.width, height: p.height, alignment: .topLeading)
                        .clipShape(RoundedRectangle(cornerRadius: radius, style: .circular))
                        .offset(x: p.minX, y: p.minY)
                }
            }
        }
        .frame(width: 1100, height: 500, alignment: .topLeading)
        .allowsHitTesting(false)
    }
}

/// 풍경 위 층: 필름, 유리 가장자리
private struct CabinOver: View {
    let sim: SimModel

    var body: some View {
        let frame = sim.frame
        Canvas(opaque: false, rendersAsynchronously: false) { ctx, size in
            _ = frame
            ctx.withCGContext { g in Cabin.drawOver(in: g, size: size, dim: sim.dim, shades: sim.shades) }
        }
        .allowsHitTesting(false)
    }
}

/// 창밖 풍경: 셋에 걸친 유리 영역 하나를 셰이더로 칠한다
private struct CabinSky: View {
    let sim: SimModel
    let from: GeoPoint, to: GeoPoint
    let seatRight: Bool
    let sky: CGRect
    private static let clouds = Cabin.cloudMask.map { Image(decorative: $0, scale: 1) } ?? Image(systemName: "circle")

    var body: some View {
        let _ = sim.skyFrame, time = sim.time
        let state = Cabin.state(from: from, to: to, dep: Double(time?.dep ?? 0), arr: Double(time?.arr ?? 1), p: sim.progress)
        Rectangle()
            .fill(ShaderLibrary.cabinSky(
                .floatArray(Cabin.skyUniforms(size: sky.size, state: state, seatRight: seatRight, drift: sim.drift)),
                .floatArray(Cabin.skyStars),
                .floatArray(Cabin.skyLights(width: Double(sky.width), seatRight: seatRight, drift: sim.drift)),
                .image(Self.clouds)))
            .frame(width: sky.width, height: sky.height)
            .allowsHitTesting(false)
    }
}
