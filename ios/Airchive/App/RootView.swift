import SwiftUI

/// 화면 셋(내 티켓, 편집, 시뮬레이터)과 그 위에 늘 떠 있는 아래 버튼 줄
struct RootView: View {
    @Environment(AppModel.self) private var app

    var body: some View {
        let night = app.screen == .sim && app.store.lightsOff
        ZStack {
            (night ? Color(hex: 0x0E0F14) : Color.appBg).ignoresSafeArea()
                .animation(.easeInOut(duration: 0.9), value: night)
            Group {
                switch app.screen {
                case .tickets: TicketsView().transition(ticketsSwap)
                case .make: EditorView().transition(editorSwap)
                case .sim: SimView().transition(simSwap)
                }
            }
            // 단계를 밟는 전환에서는 앞 화면을 여기서 먼저 흐리게 한다
            .opacity(app.screenOff ? 0 : 1)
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
            if app.loadingPhoto {
                LoadingOverlay(text: "사진을 불러오는 중").zIndex(9)
            }
            if let c = app.coach, let r = app.coachFrames[c] {
                CoachOverlay(coach: c, target: r) { app.coachDone() }
                    .transition(.opacity)
                    .zIndex(8)
            }
            if app.intro && !app.splashing {
                IntroView { app.finishIntro() }
                    .transition(.opacity)
                    .zIndex(11)
            }
            if let r = app.confirm {
                ConfirmOverlay(request: r) { yes in
                    app.confirm = nil
                    if yes { r.action() }
                }
                .zIndex(10)
            }
            if app.splashing {
                SplashOverlay { app.splashing = false }
                    .allowsHitTesting(false)
                    .transition(.identity)
                    .zIndex(20)
            }
        }
        .animation(.easeOut(duration: 0.18), value: app.confirm?.id)
        .animation(.easeOut(duration: 0.18), value: app.loadingPhoto)
        // 발권구가 아일랜드에서 양옆으로 넓어지면 상태 막대의 시계와 배터리 위로 겹친다.
        // 상태 막대는 앱보다 위층이라 덮을 수 없으므로, 시스템 아일랜드가 넓어질 때처럼 잠시 숨긴다
        .statusBarHidden(app.printing != nil || app.splashing)
        // 화면이 가만히 자리 잡은 뒤에 아직 안 본 안내를 띄운다
        .task(id: app.coachDue) {
            guard let c = app.coachDue else { return }
            try? await Task.sleep(for: .seconds(0.6))
            guard app.coachDue == c, app.coachFrames[c] != nil else { return }
            Haptics.tap(.soft)
            withAnimation(.easeOut(duration: 0.25)) { app.coach = c }
        }
        // 불을 끄면 상태 막대의 글자도 밝아진다
        .preferredColorScheme(night ? .dark : .light)
    }
}

private extension RootView {
    /// 내 티켓 화면: 보통은 앞으로 다가가듯 조금 커지며 사라진다.
    /// 편집 화면을 오갈 때는 먼저 짧게 사라지고, 돌아올 때는 티켓이 제자리에 온 뒤에 나타난다
    var ticketsSwap: AnyTransition {
        switch app.swap {
        case .plain: return .opacity.combined(with: .scale(scale: 1.05))
        case .toEditor: return .asymmetric(insertion: .opacity, removal: .identity)
        case .fromEditor: return .asymmetric(insertion: .opacity.animation(.easeOut(duration: 0.3).delay(app.swapDelay)), removal: .identity)
        }
    }

    /// 편집 화면: 티켓이 아래로 다 내려간 뒤에 나타나고, 나갈 때는 먼저 사라져 티켓이 올라올 자리를 비운다
    var editorSwap: AnyTransition {
        switch app.swap {
        case .plain: return .opacity
        case .toEditor: return .asymmetric(insertion: .opacity.animation(.easeOut(duration: 0.3).delay(app.swapDelay)), removal: .identity)
        case .fromEditor: return .asymmetric(insertion: .opacity, removal: .identity)
        }
    }

    /// 비행 화면: 보관할 때는 앞서 흐려진 채로 빠진다
    var simSwap: AnyTransition {
        app.swap == .plain ? .opacity : .asymmetric(insertion: .opacity, removal: .identity)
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
    private var dark: Bool { app.dock == .sim && store.lightsOff }

    var body: some View {
        // 넓은 화면의 내 티켓에서만 양옆 버튼을 가장자리로 벌린다. 휴대폰에서는 화면마다 버튼 사이가 조금씩 달라지면 오히려 눈에 띄어 늘 같은 배치를 쓴다
        let spread = app.dock == .tickets && sizeClass == .regular
        HStack(spacing: 12) {
            left.frame(width: 60, height: 60)
            if spread { Spacer(minLength: 0) }
            main.frame(width: 200, height: 60)
            if spread { Spacer(minLength: 0) }
            right.frame(width: 60, height: 60)
        }
        .padding(.horizontal, 20)
        .padding(.bottom, 10)
        // 편집 화면을 오가는 동안에는 버튼 줄이 통째로 물러났다가 다음 화면의 버튼으로 다시 나타난다
        .opacity(app.dockOff ? 0 : 1)
        .disabled(app.busy)
    }

    @ViewBuilder
    private var left: some View {
        switch app.dock {
        case .tickets:
            fab(store.listMode == .grid ? .cards : .grid) {
                app.switchList(store.listMode == .grid ? .carousel : .grid)
            }
            .away(store.flights.isEmpty)
        case .make:
            if app.draftIsNew {
                Button {
                    Haptics.tap()
                    app.coachDone(.dice)
                    withAnimation(Bezier.pop.animation(0.42)) { diceTurn += 180 }
                    var f = app.draft
                    Store.randomize(&f)
                    app.draft = f
                } label: {
                    AppIcon.dice.view(22).foregroundStyle(Color.ink).rotationEffect(.degrees(diceTurn)).glassCircle()
                }
                .buttonStyle(PressStyle(scale: 0.92))
                .coachTarget(.dice)
            } else {
                Button {
                    app.deleteEditing()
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
        switch app.dock {
        case .tickets:
            if store.flights.isEmpty {
                big("새 티켓 만들기", bg: .ink, fg: .white) { app.coachDone(.newTicket); app.newTicket() }
                    .coachTarget(.newTicket)
            } else if store.listMode == .grid {
                big("모두 뒤집기", bg: .field, fg: .ink) { flipAll() }
            } else {
                let f = app.centerFlight, ok = f.map { TimeCalc.ready($0) } ?? false, kept = f?.kept ?? false
                let theme = f.map { TicketTheme.of($0.color) }
                big("체크인", bg: theme.map { Color(uiColor: $0.card) } ?? .ink, fg: theme.map { Color(uiColor: $0.text) } ?? .white) { app.coachDone(.checkIn); app.checkIn() }
                    .coachTarget(.checkIn)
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
        switch app.dock {
        case .tickets:
            fab(.plus, filled: true) { app.newTicket() }.away(store.flights.isEmpty)
        case .make:
            fab(.close) { app.closeEditor() }
        case .sim:
            fab(.reset) { withAnimation(Bezier.out.animation(0.4)) { sim.reset() } }
                .away(sim.stage == .ready || sim.playing)
        }
    }

    /// filled: 검은 단추에 흰 아이콘. 새 티켓 만들기처럼 눈에 잘 띄어야 하는 단추에 쓴다
    private func fab(_ icon: AppIcon, filled: Bool = false, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            if filled {
                icon.view(21).foregroundStyle(Color.white)
                    .frame(width: 60, height: 60)
                    .background(Circle().fill(Color.ink))
                    .shadow(color: Color(hex: 0x0F1115, alpha: 0.22), radius: 14, y: 8)
                    .contentShape(Circle())
            } else {
                // 흰 아이콘에 색을 곱해 입힌다. 불을 끄고 켤 때 색이 섞여 가며 바뀐다
                icon.view(21).foregroundStyle(Color.white).colorMultiply(dark ? Color(hex: 0xE6E8EE) : Color.ink).glassCircle(dark: dark)
            }
        }
        .buttonStyle(PressStyle(scale: 0.92))
    }

    private func big(_ title: String, icon: AppIcon? = nil, bg: Color, fg: Color, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            HStack(spacing: 8) {
                if let icon { icon.view(18).foregroundStyle(Color.white) }
                Text(title).ui(17, 22, .semibold, .white).lineLimit(1)
            }
            // 흰 글자에 색을 곱해 입힌다. 글자 색을 바로 바꾸면 불을 끄고 켤 때 중간에 흐려진다
            .colorMultiply(fg)
            .frame(width: 200, height: 60)
            .background(Capsule().fill(bg))
            .shadow(color: Color(hex: 0x0F1115, alpha: 0.22), radius: 15, y: 10)
            .contentShape(Capsule())
            // 불을 끄고 켤 때 배경(0.9초)과 같은 빠르기로 바뀐다
            .animation(.easeInOut(duration: 0.9), value: bg)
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

    /// 비행 중에 나가면 비행은 거기서 끝나고, 도착했을 때처럼 남은 위 조각이 비행 완료로 보관된다. 되돌릴 수 없으니 한 번 묻는다
    private func exitSim() {
        if sim.stage == .fly && !sim.arrived {
            app.ask(ConfirmRequest(title: "비행을 그만둘까요?", text: "비행이 종료되고 비행 완료로 표기됩니다.", ok: "그만두기") { keep() })
        } else if sim.stage == .fly {
            keep()
        } else {
            app.leaveSim()
        }
    }

    /// 도착한 뒤 보관하면 남은 위 조각만 내 티켓에 남는다
    private func keep() {
        app.keepFromSim()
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
        // 뒤집혀 있던 카드는 보이던 면 그대로 날아간다
        let carryFlip = hop.from == .cell || hop.to == .cell || hop.from == .stub
        TicketCardView(flight: flight, flip: carryFlip ? app.store.flips[flight.id] : nil, width: r.width)
            // 불을 끈 기내에서는 티켓도 어둑하다
            .colorMultiply(Color(white: (spot == .sim || spot == .stub) && app.store.lightsOff ? 0.72 : 1))
            .ticketShadow(r.width / TicketRenderer.W)
            // 보관하는 조각은 비뚤게 놓인 그대로 떠난다. 보관한 티켓 그림에서 조각은 한가운데에 있으므로 가운데를 축으로 돈다
            .rotationEffect(.degrees(there ? 0 : hop.tilt))
            .position(x: r.midX, y: r.midY)
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
            .task {
                // 다음 화면이 한 번 배치되어 티켓 자리를 알려 줄 때까지 한 프레임 기다린다
                // 격자로 갈 때는 격자가 그 티켓까지 스크롤한 뒤의 자리를 써야 해서 조금 더 기다린다
                try? await Task.sleep(for: .milliseconds(hop.to == .cell ? 70 : 30))
                if hop.wait > 0 { try? await Task.sleep(for: .seconds(hop.wait)) }
                // 편집 화면을 오갈 때는 튕기지 않고 차분하게 내려가고 올라온다
                withAnimation(hop.calm ? Bezier(0.45, 0, 0.2, 1).animation(TicketHop.calmMove) : .spring(duration: 0.55, bounce: 0.12)) { there = true }
                try? await Task.sleep(for: .seconds(hop.calm ? TicketHop.calmMove + 0.01 : 0.56))
                if hop.hold > 0 { try? await Task.sleep(for: .seconds(hop.hold)) }
                done()
            }
    }

    private func frame(_ spot: TicketHop.Spot) -> CGRect {
        let center = app.centerFrame.width > 0 ? app.centerFrame
            : CGRect(x: 40, y: 190, width: TicketRenderer.W * 0.8, height: TicketRenderer.H * 0.8)
        switch spot {
        case .center: return center
        case .sim: return app.simFrame.width > 0 ? app.simFrame : center
        case .stub: return app.stubFrame.width > 0 ? app.stubFrame : center
        case .cell: return app.cellFrames[hop.id] ?? center
        case .below:
            // 같은 크기 그대로 화면 아래 가장자리 밖
            return center.offsetBy(dx: 0, dy: PrintOverlay.screenH - center.minY + 24)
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
    /// 바닥에 닿은 뒤 살짝 튀어 오르는 높이
    @State private var lift: CGFloat = 0
    /// 사진만 인쇄할 때 나오는 종이. 매 프레임 다시 그리지 않도록 한 번만 그려 둔다
    @State private var sheet: UIImage?
    /// 사진만 인쇄하는지. 처음에 정해 두어 클립이 물린 뒤에도 끝까지 같은 모습을 유지한다
    @State private var photoMode = false
    /// 크게 인쇄된 사진이 뒷면 제자리 크기로 줄어 앉았는지
    @State private var shrunk = false
    /// 사진이 클립에 물려 카드가 직접 그리게 되었는지. 그 뒤로는 겹친 사진을 치워 클립이 가려지지 않게 한다
    @State private var clipped = false

    /// 발권구가 열리면 아일랜드 아래로 이만큼 두꺼워진다
    private static let depth: CGFloat = 46

    /// 이 층은 안전 영역을 무시하므로 창의 안전 영역에서 위쪽 여백을 읽는다
    static var screenH: CGFloat {
        UIApplication.shared.connectedScenes.compactMap { $0 as? UIWindowScene }.first?.screen.bounds.height ?? 956
    }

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
            let y = placed ? target.minY + lift : slotY - h + h * out
            ZStack(alignment: .topLeading) {
                if let island {
                    // 발권구는 위 끝을 아일랜드에 맞춘 채 아래로 두꺼워진다. 종이는 그 검은 면 위로 나와 구멍 속에서 밀려 나오는 것처럼 보인다
                    // 사진을 인쇄할 때는 크게 나오는 사진이 들어가도록 화면 폭 가득 넓어진다
                    let slotH = open ? island.height + Self.depth : island.height
                    let wide = photoMode ? geo.size.width - 12 : max(island.width, min(372, geo.size.width - 16))
                    Capsule()
                        .fill(Color.black)
                        .frame(width: open ? wide : island.width, height: slotH)
                        .position(x: island.midX, y: island.minY + slotH / 2)
                }
                if photoMode, let p = flight.photo {
                    // 사진은 화면 폭 가득 곧게 인쇄되어 나와 잘 보이게 머문 뒤, 뒷면 제자리 크기로 줄며 기울어 앉는다
                    let fit = w / TicketRenderer.W
                    let big = min((geo.size.width - 40) / p.w, geo.size.height * 0.52 / p.h)
                    let k = shrunk ? fit : big
                    let pw = p.w * k, ph = p.h * k
                    let landing = CGPoint(x: target.minX + p.cx * fit, y: target.minY + p.cy * fit)
                    let bigH = p.h * big
                    let mid = shrunk ? landing : CGPoint(x: island?.midX ?? geo.size.width / 2, y: slotY - bigH / 2 + bigH * out)
                    Image(uiImage: sheet ?? UIImage())
                        .resizable()
                        .frame(width: pw, height: ph)
                        // 카드 뒷면에 그려진 사진과 같은 그림자
                        .shadow(color: Color(hex: 0x0F1115, alpha: 0.2), radius: 2.4 * k, y: 2 * k)
                        .rotationEffect(.degrees(shrunk ? p.rot : 0))
                        .position(mid)
                        .opacity(clipped ? 0 : 1)
                        .frame(width: geo.size.width, height: geo.size.height, alignment: .topLeading)
                        .mask(alignment: .top) { Rectangle().padding(.top, slotY) }
                } else {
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
        }
        .task {
            if app.pinning == flight.id, let p = flight.photo {
                photoMode = true
                sheet = KeptRenderer.photoImage(p, photo: app.store.photo(p.id))
                await printPhoto()
                return
            }
            withAnimation(Bezier.out.animation(0.32)) { open = true }
            try? await Task.sleep(for: .seconds(0.34))
            Haptics.tap(.soft)
            // 종이는 프린터처럼 고른 빠르기로 끝까지 밀려 나오고, 다 나오면 그 자리에서 딱 멈춘다
            withAnimation(Bezier(0.4, 0, 0.92, 0.94).animation(1.05)) { out = 1 }
            try? await Task.sleep(for: .seconds(1.05 + 0.2))
            // 잘린 것처럼 붙잡고 있던 데가 끊기면 제자리로 뚝 떨어진다
            Haptics.tap(.rigid)
            withAnimation(Bezier(0.55, 0, 1, 0.5).animation(0.3)) { placed = true }
            // 떨어지는 애니메이션은 다음 화면 갱신에 시작하므로, 바닥에 완전히 닿을 때까지 한 박자 더 기다린다
            try? await Task.sleep(for: .seconds(0.34))
            // 바닥에 닿으면 종이답게 가볍게 한 번 튀었다가 앉는다
            Haptics.tap(.soft)
            withAnimation(Bezier(0.2, 0.7, 0.4, 1).animation(0.16)) { lift = -14 }
            try? await Task.sleep(for: .seconds(0.16))
            withAnimation(Bezier(0.5, 0, 0.8, 0.4).animation(0.15)) { lift = 0 }
            try? await Task.sleep(for: .seconds(0.15))
            withAnimation(Bezier(0.2, 0.7, 0.4, 1).animation(0.09)) { lift = -3.5 }
            try? await Task.sleep(for: .seconds(0.09))
            withAnimation(Bezier(0.5, 0, 0.8, 0.4).animation(0.09)) { lift = 0 }
            try? await Task.sleep(for: .seconds(0.12))
            // 티켓이 다 앉은 다음에야 발권구가 아일랜드로 줄어든다
            withAnimation(Bezier.out.animation(0.34)) { open = false }
            try? await Task.sleep(for: .seconds(0.36))
            done()
        }
    }

    /// 사진 인쇄: 발권구가 화면 폭 가득 열리고, 사진이 크게 인쇄되어 나와 잠시 머문 뒤, 제자리 크기로 줄어 앉고 클립이 물린다
    private func printPhoto() async {
        withAnimation(Bezier.out.animation(0.36)) { open = true }
        try? await Task.sleep(for: .seconds(0.38))
        Haptics.tap(.soft)
        withAnimation(Bezier(0.4, 0, 0.92, 0.94).animation(1.1)) { out = 1 }
        try? await Task.sleep(for: .seconds(1.1))
        // 다 나온 사진을 잘 볼 수 있게 잠시 그대로 둔다
        try? await Task.sleep(for: .seconds(0.7))
        // 뒷면의 사진 자리로 줄어들며 내려가 앉는다
        withAnimation(Bezier(0.45, 0, 0.2, 1).animation(0.6)) { shrunk = true }
        try? await Task.sleep(for: .seconds(0.62))
        // 카드가 사진을 넘겨받고 클립을 내려 물린다
        app.clipPhoto()
        clipped = true
        withAnimation(Bezier.out.animation(0.34)) { open = false }
        // 클립이 물리는 동안은 조작을 막는다
        try? await Task.sleep(for: .seconds(0.6))
        done()
    }
}
