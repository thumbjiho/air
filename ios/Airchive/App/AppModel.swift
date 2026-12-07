import SwiftUI

enum Screen: Equatable { case tickets, make, sim }

/// 화면을 건너가는 티켓. 앞 화면의 티켓 자리에서 다음 화면의 티켓 자리로 옮겨 간다
struct TicketHop: Equatable {
    enum Spot: Equatable { case center, sim, below, cell, stub }
    /// 편집 화면을 오갈 때 티켓이 옮겨 가는 시간(초)
    static let calmMove = 0.46
    let id: String
    let from: Spot
    let to: Spot
    /// 출발하기 전에 기다리는 시간(초). 편집 화면을 오갈 때는 앞 화면의 UI가 사라지기 시작한 뒤에 움직인다
    var wait = 0.0
    /// 스프링 대신 일정한 가감속으로 차분히 옮긴다
    var calm = false
    /// 도착한 뒤에도 이만큼 더 머문다. 뒤 화면이 서서히 나타나는 동안 진짜 티켓 대신 자리를 지킨다
    var hold = 0.0
    /// 출발할 때의 기울기(도). 보관하는 조각은 비뚤게 놓인 그대로 떠나 곧게 앉는다
    var tilt = 0.0
    let nonce = UUID()
}

/// 편집 화면을 오갈 때 화면이 바뀌는 방식
enum Swap { case plain, toEditor, fromEditor }

/// 화면 사이를 오가는 상태. 티켓 자체는 Store가 가진다
@Observable
final class AppModel {
    let store = Store()
    let sim = SimModel()

    var screen: Screen = .tickets
    /// 캐러셀 가운데에 놓인 티켓
    var carId: String?
    /// 편집 중인 티켓. 발권하기 전에는 목록에 반영하지 않는다
    var draft = Flight()
    var draftIsNew = true
    var draftOriginal = Flight()
    /// 발권, 삭제, 원상복구 같은 애니메이션이 도는 동안에는 다른 조작을 받지 않는다
    var busy = false
    var confirm: ConfirmRequest?
    /// 발권구에서 나오는 중인 티켓
    var printing: String?
    /// 발권구에서 인쇄되어 나오는 면. 새로 발권하면 앞면, 사진을 끼우면 사진이 든 뒷면
    var printFace: TicketRenderer.Face = .front
    /// 화면에서 잠깐 감춰 둘 티켓(다른 층에서 대신 그리는 동안)
    var hidden: Set<String> = []
    /// 캐러셀 가운데 카드가 놓인 자리(화면 좌표)
    var centerFrame: CGRect = .zero
    /// 비행 화면에서 티켓이 놓인 자리(화면 좌표)
    var simFrame: CGRect = .zero
    /// 보관할 때 뜯긴 위 조각이 놓여 있던 자리(티켓 한 장 크기로)
    var stubFrame: CGRect = .zero
    /// 격자에서 티켓마다 놓인 자리(화면 좌표). 화면에 그려진 칸만 들어 있다
    var cellFrames: [String: CGRect] = [:]
    /// 화면을 건너가는 중인 티켓. 건너가는 동안 양쪽 화면의 그 티켓은 감춰 둔다
    var hopping: TicketHop?
    /// 지금 일어나는 화면 전환의 방식과, 뒤 화면이 나타나기 시작하는 때(초)
    var swap: Swap = .plain
    var swapDelay = 0.0
    /// 아래 버튼 줄이 잠시 물러나 있는지, 물러나 있는 동안 아직 앞 화면의 버튼을 보이는지
    var dockOff = false
    var dockHold: Screen?
    /// 단계를 밟는 전환에서 앞 화면이 먼저 서서히 물러나 있는지.
    /// 화면을 빼며 거는 사라지기 전환은 한 프레임에 꺼져 버려서, 앞 화면은 이것으로 먼저 흐리게 한 뒤에 바꾼다
    var screenOff = false
    var dock: Screen { dockHold ?? screen }
    /// 원상복구(자라나기)와 비행 완료(베어 먹기)가 진행 중인 티켓
    var regrowing: String?
    var biting: String?
    /// 앱을 열 때의 스플래시가 도는 중인지
    var splashing = true
    /// 처음 한 번 보는 시작 페이지
    var intro = !UserDefaults.standard.bool(forKey: "introSeen")
    /// 지금 떠 있는 코치마크와, 코치마크가 짚을 버튼들의 자리(화면 좌표)
    var coach: Coach?
    var coachFrames: [Coach: CGRect] = [:]

    init() {
        carId = store.flights.first?.id
        sim.app = self
        // 안내가 생기기 전부터 쓰던 사람에게는 시작 페이지와 코치마크를 띄우지 않는다
        if intro && !store.flights.isEmpty {
            UserDefaults.standard.set(true, forKey: "introSeen")
            intro = false
            Coach.allCases.forEach { $0.markSeen() }
        }
        // 첫 화면이 자리 잡은 뒤 한가할 때, 비행 화면의 창밖 그림을 미리 만들어 둔다
        DispatchQueue.main.asyncAfter(deadline: .now() + 1.2) { [weak self] in
            guard let self, self.screen != .sim else { return }
            self.sim.prewarm()
        }
    }

    var centerFlight: Flight? { store.flight(carId) }

    func finishIntro() {
        UserDefaults.standard.set(true, forKey: "introSeen")
        withAnimation(.easeOut(duration: 0.3)) { intro = false }
    }

    /// 지금 화면이 가만히 있을 때 띄울 만한, 아직 안 본 코치마크
    var coachDue: Coach? {
        guard !splashing, !intro, coach == nil, !busy, printing == nil, hopping == nil, confirm == nil, !screenOff, !dockOff, dockHold == nil else { return nil }
        let c: Coach?
        switch screen {
        case .tickets:
            if store.flights.isEmpty { c = .newTicket }
            else if store.listMode == .carousel, let f = centerFlight, TimeCalc.ready(f), !f.kept { c = .checkIn }
            else { c = nil }
        case .make: c = draftIsNew ? .dice : nil
        case .sim: c = nil
        }
        guard let c, !c.seen else { return nil }
        return c
    }

    /// 코치마크를 닫거나 짚은 버튼을 눌렀으면 다시 띄우지 않는다
    func coachDone(_ c: Coach? = nil) {
        guard let cur = c ?? coach else { return }
        cur.markSeen()
        if coach == cur { withAnimation(.easeOut(duration: 0.2)) { coach = nil } }
    }

    func ask(_ r: ConfirmRequest) { confirm = r }

    func go(_ s: Screen) {
        withAnimation(Bezier.out.animation(0.42)) { screen = s }
    }

    /// 티켓 한 장을 다음 화면의 자리로 옮기며 화면을 바꾼다
    private func go(_ s: Screen, carrying id: String, from: TicketHop.Spot, to: TicketHop.Spot) {
        hidden.insert(id)
        busy = true
        hopping = TicketHop(id: id, from: from, to: to)
        go(s)
    }

    /// 편집 화면을 오갈 때는 앞 화면의 UI(아래 버튼 줄까지)가 사라지고, 티켓이 옮겨 가고, 뒤 화면의 UI가 나타난다.
    /// 순서는 지키되 한 단계가 끝나기 전에 다음 단계가 시작되도록 조금씩 겹친다
    private func stage(_ s: Screen, carrying id: String? = nil, from: TicketHop.Spot = .center, to: TicketHop.Spot = .center, tilt: Double = 0, then: (() -> Void)? = nil) {
        let fade = 0.2, move = TicketHop.calmMove
        let toEditor = s == .make
        // 티켓은 UI가 반쯤 사라졌을 때 떠나고, 뒤 화면의 UI는 티켓이 절반 넘게 옮겨 갔을 때 나타나기 시작한다
        let leave = fade * 0.5
        // 옮길 티켓이 없으면(새 티켓) UI만 바뀐다
        let appear = id == nil ? fade * 0.7 : leave + move * 0.5
        swap = toEditor ? .toEditor : .fromEditor
        // 화면은 앞 화면이 다 흐려진 뒤에 바뀌므로, 뒤 화면이 기다리는 시간도 그만큼 줄인다
        swapDelay = max(0, appear - fade)
        busy = true
        dockHold = screen
        // 버튼 줄은 화면보다 조금 먼저 다 사라진다. 다음 화면을 그리느라 한 박자 멈칫하면, 흐려지던 버튼 줄이 덜 사라진 채 다음 화면의 버튼으로 바뀌어 보인다
        withAnimation(.easeOut(duration: fade * 0.7)) { dockOff = true }
        withAnimation(.easeOut(duration: fade)) { screenOff = true }
        if let id {
            hidden.insert(id)
            // 편집 화면으로 갈 때는 티켓이 화면 밖에 있으니 바로 끝내고, 돌아올 때는 내 티켓 화면이 다 나타날 때까지 자리를 지킨다
            hopping = TicketHop(id: id, from: from, to: to, wait: leave, calm: true, hold: toEditor ? 0 : max(0, appear + 0.3 - leave - move), tilt: tilt)
        }
        // 앞 화면이 다 흐려진 뒤에 화면을 바꾼다. 흐림을 거두는 것과 화면을 바꾸는 것은 한 번에 일어나, 앞 화면은 다시 보이지 않고 그대로 빠진다
        DispatchQueue.main.asyncAfter(deadline: .now() + fade) { [weak self] in
            guard let self else { return }
            self.screenOff = false
            self.go(s)
        }
        let release = fade + 0.12
        DispatchQueue.main.asyncAfter(deadline: .now() + release) { [weak self] in self?.dockHold = nil }
        // 버튼 줄은 다음 화면의 버튼으로 바뀐 뒤에만 다시 나타난다. 더 일찍 나타나면 앞 화면의 버튼(발권, 체크인)이 잠깐 되살아난다.
        // 편집 화면으로 갈 때는 내려가는 티켓이 버튼 줄 자리를 다 지나간 뒤에 나타난다. 일찍 나타나면 티켓이 발권 버튼 위를 덮고 지나간다
        let dockAt = max(toEditor && id != nil ? leave + move : appear, release)
        DispatchQueue.main.asyncAfter(deadline: .now() + dockAt) { [weak self] in
            guard let self else { return }
            withAnimation(.easeOut(duration: 0.3)) { self.dockOff = false }
        }
        DispatchQueue.main.asyncAfter(deadline: .now() + dockAt + 0.35) { [weak self] in
            guard let self else { return }
            self.swap = .plain
            if self.hopping == nil { self.busy = false }
            then?()
        }
    }

    /// 한 장씩 보기와 격자를 오간다. 가운데 티켓(또는 격자에서 누른 티켓)이 제자리에서 다음 자리로 날아가 이어지고, 나머지는 서서히 바뀐다
    func switchList(_ mode: ListMode, id: String? = nil) {
        guard !busy, store.listMode != mode else { return }
        let id = id ?? carId
        if let id { carId = id }
        guard let id, store.flight(id) != nil else {
            withAnimation(Bezier.out.animation(0.42)) { store.listMode = mode }
            return
        }
        hidden.insert(id)
        busy = true
        hopping = TicketHop(id: id, from: mode == .grid ? .center : .cell, to: mode == .grid ? .cell : .center)
        withAnimation(Bezier.out.animation(0.42)) { store.listMode = mode }
    }

    func hopped() {
        if let id = hopping?.id { hidden.remove(id) }
        hopping = nil
        busy = false
    }

    // MARK: 편집

    func newTicket() {
        guard store.flights.count < Store.maxTickets else {
            ask(ConfirmRequest(title: "티켓은 \(Store.maxTickets)장까지 만들 수 있습니다", text: "새로 만들려면 가지고 있는 티켓을 먼저 삭제해 주세요.", cancel: nil))
            return
        }
        draft = Flight()
        draftOriginal = draft
        draftIsNew = true
        stage(.make)
    }

    func edit(_ id: String) {
        guard let f = store.flight(id), !f.kept else { return }
        draft = f
        draftOriginal = f
        draftIsNew = false
        // UI가 사라지고, 티켓이 아래로 비켜 내려간 뒤, 입력 칸이 나타난다
        stage(.make, carrying: id, from: .center, to: .below)
    }

    func closeEditor() {
        guard draft != draftOriginal else { leaveEditor(); return }
        ask(ConfirmRequest(title: "변경한 내용을 버릴까요?", text: "발권하지 않은 내용은 사라집니다.", ok: "버리기", danger: true) { [weak self] in self?.leaveEditor() })
    }

    /// 발권하지 않고 나가면 입력 칸이 사라지고, 내려가 있던 티켓이 아래에서 그대로 올라온 뒤 내 티켓 화면이 나타난다
    private func leaveEditor(then: (() -> Void)? = nil) {
        if !draftIsNew, store.flight(draftOriginal.id) != nil {
            carId = draftOriginal.id
            stage(.tickets, carrying: draftOriginal.id, from: .below, to: .center, then: then)
        } else {
            stage(.tickets, then: then)
        }
    }

    /// 편집하던 티켓을 지운다. 티켓이 내 티켓 화면 가운데로 돌아온 다음, 목록에서 지울 때처럼 접혀 날아간다
    func deleteEditing() {
        let f = draftOriginal
        confirmDelete(f) { [weak self] in
            guard let self else { return }
            // 격자에서는 가운데 자리가 없으니 한 장씩 보기로 돌아와 지운다
            self.store.listMode = .carousel
            self.leaveEditor { [weak self] in
                guard let self, let g = self.store.flight(f.id) else { return }
                self.toss(g)
            }
        }
    }

    /// 캐러셀 가운데 티켓이 종이비행기로 접혀 날아가거나, 접고 또 접혀 툭 떨어진 뒤 목록에서 빠진다
    func toss(_ f: Flight) {
        guard let host = TossStage.shared.view, centerFrame.width > 0, screen == .tickets, store.listMode == .carousel else { drop(f.id); return }
        busy = true
        store.flips[f.id] = nil
        let image = TicketRenderer.image(f, f.kept ? .keptFront : .front), paper = TicketTheme.of(f.color).card
        let finish = { [weak self] in
            guard let self else { return }
            self.drop(f.id)
            self.busy = false
        }
        // 한 박자 뒤에 원래 카드를 감추고 접기 시작한다(뒤집혀 있던 카드가 앞면으로 돌아올 틈)
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.05) { [weak self] in
            guard let self else { return }
            self.hidden.insert(f.id)
            // 보관한 위 조각은 가로로 길어 비행기로 접지 않고 늘 접어 떨어뜨린다
            if f.kept {
                let H = TicketRenderer.H
                PaperToss.halves(in: host, frame: self.centerFrame, image: image, paper: paper,
                                 band: (TicketRenderer.keptTop / H)...((TicketRenderer.keptTop + TicketRenderer.ny) / H), completion: finish)
            } else if Double.random(in: 0..<1) < 0.3 {
                PaperToss.halves(in: host, frame: self.centerFrame, image: image, paper: paper, band: nil, completion: finish)
            } else {
                PaperToss.plane(in: host, frame: self.centerFrame, image: image, paper: paper, completion: finish)
            }
        }
    }

    /// 발권하면 내 티켓으로 돌아와, 완성된 티켓이 발권구에서 인쇄되어 나온다
    func issue() {
        guard TimeCalc.ready(draft) else { return }
        let id = draft.id
        store.issue(draft)
        store.listMode = .carousel
        carId = id
        hidden.insert(id)
        busy = true
        // 내 티켓 화면이 커졌다 줄며 들어오면 티켓이 내려앉을 자리도 따라 움직인다. 제자리에서 흐려졌다 나타나게만 한다
        swap = .fromEditor
        swapDelay = 0
        DispatchQueue.main.async { [weak self] in
            guard let self else { return }
            self.screen = .tickets
            self.printFace = .front
            self.printing = id
        }
    }

    /// 사진이 인쇄되어 나오는 중인 티켓. 사진이 제자리에 앉아 클립에 끼워지기 전까지 카드는 사진 없이 보인다
    var pinning: String?
    /// 고른 사진을 불러오는 중
    var loadingPhoto = false

    /// 보관한 티켓에 사진을 끼우면, 카드가 먼저 뒷면으로 돌아선 뒤 사진만 발권구에서 인쇄되어 나와 뒷면 제자리에 떨어지고 클립에 끼워진다
    func printPhoto(_ id: String) {
        guard printing == nil else { return }
        busy = true
        pinning = id
        let turn = store.flips[id] == nil
        if turn { withAnimation(flipCurve.animation(0.6)) { store.flips[id] = Bool.random() ? 180 : -180 } }
        DispatchQueue.main.asyncAfter(deadline: .now() + (turn ? 0.55 : 0)) { [weak self] in
            guard let self else { return }
            self.printFace = .keptBack
            self.printing = id
        }
    }

    /// 인쇄된 사진이 제자리에 앉으면 클립이 끼워진 뒷면으로 바뀐다
    func clipPhoto() {
        guard pinning != nil else { return }
        Haptics.tap(.rigid)
        pinning = nil
    }

    func printed() {
        if let id = printing { hidden.remove(id) }
        pinning = nil
        printing = nil
        busy = false
        swap = .plain
    }

    // MARK: 삭제

    func confirmDelete(_ f: Flight, then: @escaping () -> Void) {
        ask(ConfirmRequest(title: "\(f.routeText) 티켓을 삭제할까요?", text: "삭제하면 되돌릴 수 없습니다.", ok: "삭제", danger: true, action: then))
    }

    /// 목록에서 빼고, 가운데 카드를 옆 카드로 옮긴다
    func drop(_ id: String) {
        let i = store.flights.firstIndex { $0.id == id } ?? 0
        if sim.flightId == id { sim.unload() }
        withAnimation(Bezier(0.45, 0, 0.2, 1).animation(0.8)) {
            store.remove(id)
            if carId == id || carId == nil { carId = store.flights.indices.contains(i) ? store.flights[i].id : store.flights.last?.id }
        }
        // 목록에서 빠져나가는 동안에도 감춰 둔다
        DispatchQueue.main.asyncAfter(deadline: .now() + 1) { [weak self] in self?.hidden.remove(id) }
    }

    // MARK: 체크인

    func checkIn() {
        guard let f = centerFlight, !busy, TimeCalc.ready(f), !f.kept else { return }
        sim.load(f)
        // 가운데 티켓이 그대로 비행 화면의 자리로 옮겨 간다
        go(.sim, carrying: f.id, from: .center, to: .sim)
    }

    /// 도착한 티켓을 보관한다. 창 밑에 비뚤게 놓인 위 조각이 그 자리에서 떠나 캐러셀 가운데로 곧게 날아가 앉는다
    func keepFromSim() {
        guard let id = sim.flightId, !busy else { return }
        let fit = simFrame.width / TicketRenderer.W
        // 보관한 티켓 그림에서 조각은 맨 위가 아니라 한가운데(keptTop)에 그려지므로, 그만큼 올려 잡아야 조각이 제자리에서 출발한다
        stubFrame = CGRect(x: simFrame.minX + sim.stubX * fit, y: simFrame.minY + (SimView.drop + sim.stubY - TicketRenderer.keptTop) * fit,
                           width: simFrame.width, height: simFrame.height)
        store.flips[id] = sim.stubFlip
        store.update(id) { $0.kept = true }
        carId = id
        store.listMode = .carousel
        // 편집 화면을 오갈 때처럼 버튼 줄과 비행 화면이 먼저 서서히 물러나고, 조각이 옮겨 간 뒤 내 티켓 화면이 서서히 나타난다
        stage(.tickets, carrying: id, from: .stub, to: .center, tilt: sim.stubRot)
        // 창이 서서히 사라지는 동안에는 비행 화면을 그대로 둔다
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.7) { [weak self] in
            guard let self, self.screen != .sim else { return }
            self.sim.unload()
        }
    }

    /// 절취선을 긋기 전이면 티켓이 캐러셀 가운데로 돌아간다. 뜯은 뒤에는 남은 조각이 달라 그냥 넘어간다
    func leaveSim() {
        if sim.stage == .ready, let id = sim.flightId, store.flight(id) != nil {
            carId = id
            go(.tickets, carrying: id, from: .sim, to: .center)
        } else {
            go(.tickets)
        }
        sim.unload()
    }
}

