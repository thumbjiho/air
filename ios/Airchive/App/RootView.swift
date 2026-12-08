import SwiftUI

/// 화면 셋(내 티켓, 편집, 시뮬레이터)과 그 위에 늘 떠 있는 아래 버튼 줄
struct RootView: View {
    @Environment(AppModel.self) private var app
    /// 앱을 처음 열 때만 보이는 여는 장면
    @State private var splash = true

    var body: some View {
        let night = app.screen == .sim && app.store.lightsOff
        ZStack {
            (night ? Color(hex: 0x0E0F14) : Color.appBg).ignoresSafeArea()
                .animation(.easeInOut(duration: 0.9), value: night)
            Group {
                switch app.screen {
                // 내 티켓 화면은 앞으로 다가가듯 조금 커지며 사라진다. 양옆 티켓은 바깥으로 벌어진다
                case .tickets: TicketsView().transition(.opacity.combined(with: .scale(scale: 1.05)))
                // 입력 칸은 티켓이 접혀 들어간 뒤에 조금 늦게 올라온다
                case .make: EditorView().transition(.asymmetric(
                    insertion: .opacity.combined(with: .offset(y: 28)).animation(Bezier.out.animation(0.5).delay(0.08)),
                    removal: .opacity.combined(with: .offset(y: 16))))
                case .sim: SimView().transition(.opacity)
                }
            }
            DockView()
                .frame(maxHeight: .infinity, alignment: .bottom)
                .ignoresSafeArea(.keyboard)
            TossHost().ignoresSafeArea().allowsHitTesting(false)
            if let h = app.hopping, let f = app.store.flight(h.id) {
                HopOverlay(hop: h, flight: f) { app.hopped() }
                    .id(h.nonce)
                    .ignoresSafeArea()
                    .allowsHitTesting(false)
                    .transition(.identity)
            }
            if let id = app.printing, let f = app.store.flight(id) {
                PrintOverlay(flight: f) { app.printed() }
                    .ignoresSafeArea()
                    // 발권구는 진짜 아일랜드 위에 겹쳐 있으므로 흐릿하게 나타나면 두 겹으로 보인다. 화면 전환에 묻어 서서히 나타나지 않게 한다
                    .transition(.identity)
            }
            if let r = app.confirm {
                ConfirmOverlay(request: r) { yes in
                    app.confirm = nil
                    if yes { r.action() }
                }
                .zIndex(10)
            }
            if splash {
                SplashOverlay { splash = false }
                    .allowsHitTesting(false)
                    .transition(.identity)
                    .zIndex(20)
            }
        }
        .animation(.easeOut(duration: 0.18), value: app.confirm?.id)
        // 발권구가 아일랜드에서 양옆으로 넓어지면 상태 막대의 시계와 배터리 위로 겹친다.
        // 상태 막대는 앱보다 위층이라 덮을 수 없으므로, 시스템 아일랜드가 넓어질 때처럼 잠시 숨긴다
        .statusBarHidden(app.printing != nil || splash)
        // 불을 끄면 상태 막대의 글자도 밝아진다
        .preferredColorScheme(night ? .dark : .light)
    }
}

// MARK: 아래 버튼 줄

/// 왼쪽 60, 가운데 200x60, 오른쪽 60. 칸은 늘 자리를 지키고 안의 버튼만 바뀐다
struct DockView: View {
    @Environment(AppModel.self) private var app
    @State private var diceTurn = 0.0
    @Environment(\.horizontalSizeClass) private var sizeClass

    private var store: Store { app.store }
    private var sim: SimModel { app.sim }
    private var dark: Bool { app.screen == .sim && store.lightsOff }

    var body: some View {
        // 넓은 화면의 내 티켓에서만 양옆 버튼을 가장자리로 벌린다. 휴대폰에서는 화면마다 버튼 사이가 조금씩 달라지면 오히려 눈에 띄어 늘 같은 배치를 쓴다
        let spread = app.screen == .tickets && sizeClass == .regular
        HStack(spacing: 12) {
            left.frame(width: 60, height: 60)
            if spread { Spacer(minLength: 0) }
            main.frame(width: 200, height: 60)
            if spread { Spacer(minLength: 0) }
            right.frame(width: 60, height: 60)
        }
        .padding(.horizontal, 20)
        .padding(.bottom, 10)
        .disabled(app.busy)
    }

    @ViewBuilder
    private var left: some View {
        switch app.screen {
        case .tickets:
            fab(store.listMode == .grid ? .cards : .grid) {
                withAnimation(Bezier.out.animation(0.42)) { store.listMode = store.listMode == .grid ? .carousel : .grid }
            }
            .away(store.flights.isEmpty)
        case .make:
            if app.draftIsNew {
                Button {
                    Haptics.tap()
                    withAnimation(Bezier.pop.animation(0.42)) { diceTurn += 180 }
                    var f = app.draft
                    Store.randomize(&f)
                    app.draft = f
                } label: {
                    AppIcon.dice.view(22).foregroundStyle(Color.ink).rotationEffect(.degrees(diceTurn)).glassCircle()
                }
                .buttonStyle(PressStyle(scale: 0.92))
            } else {
                Button {
                    let f = app.draftOriginal
                    app.confirmDelete(f) {
                        app.go(.tickets)
                        app.drop(f.id)
                    }
                } label: {
                    AppIcon.trash.view(20).foregroundStyle(Color.danger).glassCircle()
                }
                .buttonStyle(PressStyle(scale: 0.92))
            }
        case .sim:
            fab(.back) { exitSim() }
                .away(sim.stage == .ready || sim.playing)
        }
    }

    @ViewBuilder
    private var main: some View {
        switch app.screen {
        case .tickets:
            if store.flights.isEmpty {
                big("새 티켓 만들기", bg: .ink, fg: .white) { app.newTicket() }
            } else if store.listMode == .grid {
                big("모두 뒤집기", bg: .field, fg: .ink) { flipAll() }
            } else {
                let f = app.centerFlight, ok = f.map { TimeCalc.ready($0) } ?? false, kept = f?.kept ?? false
                let theme = f.map { TicketTheme.of($0.color) }
                big("체크인", bg: theme.map { Color(uiColor: $0.card) } ?? .ink, fg: theme.map { Color(uiColor: $0.text) } ?? .white) { app.checkIn() }
                    .disabled(!ok)
                    .away(kept)
            }
        case .make:
            let ok = TimeCalc.ready(app.draft)
            big("발권", bg: .ink, fg: .white) { app.issue() }
                .opacity(ok ? 1 : 0.35)
                .disabled(!ok)
        case .sim:
            if sim.stage == .ready {
                big("뒤로", icon: .back, bg: dark ? Color(hex: 0xF1F2F5) : .ink, fg: dark ? .ink : .white) { app.leaveSim() }
            } else if sim.arrived {
                big("보관하기", bg: dark ? Color(hex: 0xF1F2F5) : .ink, fg: dark ? .ink : .white) { keep() }
            } else {
                big(sim.playing ? "일시정지" : "계속", icon: sim.playing ? .pause : .play, bg: dark ? Color(hex: 0xF1F2F5) : .ink, fg: dark ? .ink : .white) {
                    sim.togglePlay()
                }
            }
        }
    }

    @ViewBuilder
    private var right: some View {
        switch app.screen {
        case .tickets:
            fab(.plus) { app.newTicket() }.away(store.flights.isEmpty)
        case .make:
            fab(.close) { app.closeEditor() }
        case .sim:
            fab(.reset) { withAnimation(Bezier.out.animation(0.4)) { sim.reset() } }
                .away(sim.stage == .ready || sim.playing)
        }
    }

    private func fab(_ icon: AppIcon, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            icon.view(21).foregroundStyle(dark ? Color(hex: 0xE6E8EE) : Color.ink).glassCircle(dark: dark)
        }
        .buttonStyle(PressStyle(scale: 0.92))
    }

    private func big(_ title: String, icon: AppIcon? = nil, bg: Color, fg: Color, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            HStack(spacing: 8) {
                if let icon { icon.view(18).foregroundStyle(fg) }
                Text(title).ui(17, 22, .semibold, fg).lineLimit(1)
            }
            .frame(width: 200, height: 60)
            .background(Capsule().fill(bg))
            .shadow(color: Color(hex: 0x0F1115, alpha: 0.22), radius: 15, y: 10)
            .contentShape(Capsule())
            .animation(.easeInOut(duration: 0.35), value: bg)
        }
        .buttonStyle(PressStyle())
    }

    /// 앞뒤가 섞여 있으면 먼저 모두 뒷면으로 맞추고, 다 같은 면이면 다 같이 뒤집는다. 왼쪽 위부터 차례로 조금씩 늦게 돈다
    private func flipAll() {
        let all = store.flights
        let toBack = !all.allSatisfy { store.flips[$0.id] != nil }
        for (i, f) in all.filter({ (store.flips[$0.id] != nil) != toBack }).enumerated() {
            withAnimation(flipCurve.animation(0.62).delay(Double(i) * 0.045)) {
                store.flips[f.id] = toBack ? (Bool.random() ? 180 : -180) : nil
            }
        }
    }

    /// 비행 중에 나가면 진행이 사라지므로 한 번 묻는다
    private func exitSim() {
        let leave = { app.leaveSim() }
        if sim.stage == .fly && !sim.arrived {
            app.ask(ConfirmRequest(title: "비행을 그만둘까요?", text: "지금까지의 진행은 사라지고 티켓은 온전한 채로 남습니다.", ok: "나가기", action: leave))
        } else {
            leave()
        }
    }

    /// 도착한 뒤 보관하면 남은 위 조각만 내 티켓에 남는다
    private func keep() {
        guard let id = sim.flightId else { return }
        store.flips[id] = nil
        store.update(id) { $0.kept = true }
        app.carId = id
        store.listMode = .carousel
        app.go(.tickets)
        sim.unload()
    }
}

private extension View {
    /// 자리는 지킨 채 버튼만 물러난다
    func away(_ gone: Bool) -> some View {
        self.opacity(gone ? 0 : 1)
            .scaleEffect(gone ? 0.8 : 1)
            .allowsHitTesting(!gone)
            .animation(Bezier(0.3, 1.4, 0.5, 1).animation(0.3), value: gone)
    }
}

// MARK: 화면 사이를 건너가는 티켓

/// 앞 화면의 티켓 자리에서 다음 화면의 티켓 자리로 티켓을 옮긴다. 도착하면 다음 화면의 진짜 티켓과 바꿔 낀다
struct HopOverlay: View {
    @Environment(AppModel.self) private var app
    let hop: TicketHop
    let flight: Flight
    let done: () -> Void
    @State private var there = false

    var body: some View {
        let spot = there ? hop.to : hop.from, r = frame(spot)
        Image(uiImage: TicketRenderer.image(flight, .front))
            .resizable()
            .frame(width: r.width, height: r.height)
            // 불을 끈 기내에서는 티켓도 어둑하다
            .colorMultiply(Color(white: spot == .sim && app.store.lightsOff ? 0.72 : 1))
            .ticketShadow(r.width / TicketRenderer.W)
            .opacity(spot == .title ? 0 : 1)
            .position(x: r.midX, y: r.midY)
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
            .task {
                // 다음 화면이 한 번 배치되어 티켓 자리를 알려 줄 때까지 한 프레임 기다린다
                try? await Task.sleep(for: .milliseconds(30))
                withAnimation(.spring(duration: 0.55, bounce: 0.12)) { there = true }
                try? await Task.sleep(for: .milliseconds(560))
                done()
            }
    }

    private func frame(_ spot: TicketHop.Spot) -> CGRect {
        let center = app.centerFrame.width > 0 ? app.centerFrame
            : CGRect(x: 40, y: 190, width: TicketRenderer.W * 0.8, height: TicketRenderer.H * 0.8)
        switch spot {
        case .center: return center
        case .sim: return app.simFrame.width > 0 ? app.simFrame : center
        case .title:
            // 편집 화면의 제목("HKG → DAD")이 있는 왼쪽 위 자리
            let k: CGFloat = 0.3
            return CGRect(x: 16, y: PrintOverlay.safeTop + 12, width: center.width * k, height: center.height * k)
        }
    }
}

// MARK: 발권

/// 발권구가 넓어지고, 완성된 티켓이 인쇄되어 나온 뒤 제자리로 내려앉는다
struct PrintOverlay: View {
    @Environment(AppModel.self) private var app
    let flight: Flight
    let done: () -> Void
    @State private var open = false
    @State private var out = 0.0
    @State private var placed = false

    /// 발권구가 열리면 아일랜드 아래로 이만큼 두꺼워진다
    private static let depth: CGFloat = 46

    /// 이 층은 안전 영역을 무시하므로 창의 안전 영역에서 위쪽 여백을 읽는다
    static var safeTop: CGFloat {
        UIApplication.shared.connectedScenes.compactMap { $0 as? UIWindowScene }
            .flatMap(\.windows).first(where: \.isKeyWindow)?.safeAreaInsets.top ?? 0
    }

    var body: some View {
        GeometryReader { geo in
            let target = app.centerFrame.width > 0 ? app.centerFrame
                : CGRect(x: (geo.size.width - TicketRenderer.W) / 2, y: 190, width: TicketRenderer.W, height: TicketRenderer.H)
            // 발권구는 진짜 다이내믹 아일랜드와 같은 자리, 같은 크기에서 시작해 양옆으로 넓어진다.
            // 아일랜드가 없는 기기는 발권구를 그리지 않고 화면 위 가장자리에서 종이가 나온다
            let island = DynamicIsland.frame(screenWidth: geo.size.width, safeTop: Self.safeTop)
            let w = target.width, h = target.height
            // 종이는 아일랜드 바로 아래에서 나온다. 그 위는 아일랜드가 덮고 있어 티켓을 놓을 수 없다
            let slotY = island?.maxY ?? 0
            let y = placed ? target.minY : slotY - h + (h * 0.62) * out
            ZStack(alignment: .topLeading) {
                if let island {
                    // 발권구는 위 끝을 아일랜드에 맞춘 채 아래로 두꺼워진다. 종이는 그 검은 면 위로 나와 구멍 속에서 밀려 나오는 것처럼 보인다
                    let slotH = open ? island.height + Self.depth : island.height
                    Capsule()
                        .fill(Color.black)
                        .frame(width: open ? max(island.width, min(372, geo.size.width - 16)) : island.width, height: slotH)
                        .position(x: island.midX, y: island.minY + slotH / 2)
                }
                Image(uiImage: TicketRenderer.image(flight, .front))
                    .resizable()
                    .frame(width: w, height: h)
                    .ticketShadow(w / TicketRenderer.W)
                    .offset(x: target.minX, y: y)
                    .frame(width: geo.size.width, height: geo.size.height, alignment: .topLeading)
                    // 종이는 아일랜드 아래 끝 선 아래로만 보인다. 가림막을 티켓 크기로 잡으면 내려앉는 티켓의 아래, 오른쪽, 그림자가 잘리므로 화면 전체로 잡는다
                    .mask(alignment: .top) { Rectangle().padding(.top, slotY) }
            }
        }
        .task {
            withAnimation(Bezier.out.animation(0.32)) { open = true }
            try? await Task.sleep(for: .seconds(0.34))
            Haptics.tap(.soft)
            withAnimation(Bezier(0.25, 0.8, 0.3, 1).animation(1.3)) { out = 1 }
            try? await Task.sleep(for: .seconds(1.3 + 0.38))
            withAnimation(Bezier(0.3, 1.15, 0.4, 1).animation(0.62)) { placed = true }
            try? await Task.sleep(for: .seconds(0.3))
            withAnimation(Bezier.out.animation(0.32)) { open = false }
            try? await Task.sleep(for: .seconds(0.36))
            done()
        }
    }
}
