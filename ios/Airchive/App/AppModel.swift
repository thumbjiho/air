import SwiftUI

enum Screen: Equatable { case tickets, make, sim }

/// 화면을 건너가는 티켓. 앞 화면의 티켓 자리에서 다음 화면의 티켓 자리로 옮겨 간다
struct TicketHop: Equatable {
    enum Spot: Equatable { case center, sim, title }
    let id: String
    let from: Spot
    let to: Spot
    let nonce = UUID()
}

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
    /// 화면에서 잠깐 감춰 둘 티켓(다른 층에서 대신 그리는 동안)
    var hidden: Set<String> = []
    /// 캐러셀 가운데 카드가 놓인 자리(화면 좌표)
    var centerFrame: CGRect = .zero
    /// 내 티켓 화면의 로고 자리. 여는 장면의 로고가 이 자리로 온다
    var brandFrame: CGRect = .zero
    /// 비행 화면에서 티켓이 놓인 자리(화면 좌표)
    var simFrame: CGRect = .zero
    /// 화면을 건너가는 중인 티켓. 건너가는 동안 양쪽 화면의 그 티켓은 감춰 둔다
    var hopping: TicketHop?
    /// 원상복구(자라나기)와 비행 완료(베어 먹기)가 진행 중인 티켓
    var regrowing: String?
    var biting: String?

    init() {
        carId = store.flights.first?.id
        sim.app = self
    }

    var centerFlight: Flight? { store.flight(carId) }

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
        go(.make)
    }

    func edit(_ id: String) {
        guard let f = store.flight(id), !f.kept else { return }
        draft = f
        draftOriginal = f
        draftIsNew = false
        // 티켓이 줄어들며 편집 화면의 제목 자리로 접혀 들어간다
        go(.make, carrying: id, from: .center, to: .title)
    }

    func closeEditor() {
        guard draft != draftOriginal else { leaveEditor(); return }
        ask(ConfirmRequest(title: "변경한 내용을 버릴까요?", text: "발권하지 않은 내용은 사라집니다.", ok: "버리기", danger: true) { [weak self] in self?.leaveEditor() })
    }

    /// 고치던 티켓은 제목 자리에서 다시 펼쳐져 캐러셀 가운데로 돌아간다
    private func leaveEditor() {
        if !draftIsNew, store.flight(draftOriginal.id) != nil, carId == draftOriginal.id {
            go(.tickets, carrying: draftOriginal.id, from: .title, to: .center)
        } else {
            go(.tickets)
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
        screen = .tickets
        printing = id
    }

    func printed() {
        if let id = printing { hidden.remove(id) }
        printing = nil
        busy = false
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
