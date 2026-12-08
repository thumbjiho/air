import SwiftUI
import PhotosUI

/// 내 티켓: 한 장씩 넘겨 보는 캐러셀과 격자
struct TicketsView: View {
    @Environment(AppModel.self) private var app
    @State private var pickingPhoto = false
    @State private var picked: PhotosPickerItem?
    @State private var sharing: URL?
    /// 가운데 카드가 움직이는 동안에는 버튼 줄이 잠깐 사라진다
    @State private var moving = false
    /// 캐러셀이 가운데 카드에 자리를 잡은 뒤에야 보인다. 그 전에 그리면 첫 장에서 건너뛰는 한 프레임이 보인다
    @State private var settled = false

    /// 캐러셀과 격자를 오갈 때: 앞의 것이 먼저 다 사라진 다음에 새것으로 바꿔 떠오르게 한다. 둘이 겹쳐 보이는 순간이 없다
    @State private var shown: ListMode?
    @State private var veil = 1.0

    private var store: Store { app.store }

    var body: some View {
        GeometryReader { geo in
            let none = store.flights.isEmpty
            VStack(spacing: 0) {
                brand.padding(.top, 8).padding(.bottom, 14)
                if none {
                    empty
                } else if (shown ?? store.listMode) == .grid {
                    wall.opacity(veil).scaleEffect(0.97 + 0.03 * veil).transition(.identity)
                } else {
                  VStack(spacing: 0) {
                    // 가운데 티켓은 원래 크기의 80%로 두어 양옆 티켓이 보이게 한다. 짧은 화면에서는 한 화면에 들어오게 더 줄인다
                    let rest: CGFloat = 8 + 38 + 14 + 40 + 16 + 14 + 44 + 110
                    let fit = max(0.62, min(Self.peek, (geo.size.height - rest) / TicketRenderer.H))
                    // 버튼-티켓-버튼 묶음은 로고와 아래 버튼 줄 사이의 세로 가운데에 선다
                    Spacer(minLength: 0)
                    topBar.frame(width: TicketRenderer.W * fit).opacity(moving ? 0 : 1).padding(.bottom, 16)
                    carousel(width: geo.size.width, fit: fit)
                    bottomBar.frame(width: TicketRenderer.W * fit).opacity(moving ? 0 : 1).padding(.top, 14)
                    Spacer(minLength: 0)
                    // 아래 버튼 줄(높이 60, 아래 여백 10)이 덮는 자리에, 로고 아래 여백(14)만큼 더 비워 위아래로 보이는 간격을 맞춘다
                    Color.clear.frame(height: 70 + 14)
                  }
                  .opacity(settled ? veil : 0)
                  .scaleEffect(0.97 + 0.03 * veil)
                  .transition(.identity)
                }
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
        }
        .photosPicker(isPresented: $pickingPhoto, selection: $picked, matching: .images)
        .onChange(of: picked) { _, item in
            guard let item else { return }
            picked = nil
            Task { await attach(item) }
        }
        .sheet(item: $sharing) { url in ShareSheet(items: [url]).presentationDetents([.medium, .large]) }
        .onChange(of: store.listMode) { _, mode in
            if shown == nil { shown = mode == .grid ? .carousel : .grid }
            withAnimation(.easeOut(duration: 0.14)) { veil = 0 }
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.15) {
                shown = store.listMode
                withAnimation(Bezier.out.animation(0.32)) { veil = 1 }
            }
        }
        .onAppear { Motion.shared.start() }
        .onDisappear { Motion.shared.stop() }
    }

    // MARK: 머리

    private var brand: some View {
        BrandMark().onGeometryChange(for: CGRect.self) { $0.frame(in: .global) } action: { app.brandFrame = $0 }
    }

    private var empty: some View {
        VStack(spacing: 8) {
            PlaneShape(scale: 1.9).fill(Color(hex: 0xC3C7CE)).frame(width: 46, height: 40).padding(.bottom, 6)
            Text("아직 티켓이 없습니다").ui(17, 24, .bold, .ink)
            Text("항공편을 입력해 첫 티켓을 발권해 보세요. 발권한 티켓은 꾸미고, 체크인해서 비행을 따라가 볼 수 있습니다.")
                .ui(13, 19, .regular, .muted)
                .multilineTextAlignment(.center)
                .frame(maxWidth: 280)
        }
        .padding(.top, 150)
        .padding(.horizontal, 16)
    }

    // MARK: 버튼 줄

    @ViewBuilder
    private var topBar: some View {
        if let f = app.centerFlight {
            let ready = TimeCalc.ready(f)
            HStack(spacing: 8) {
                // 보관한 티켓은 편집할 수 없다. 편집 자리에 사진 추가(있으면 바꾸기)가 온다
                if ready && f.kept {
                    MiniButton(title: f.photo == nil ? "사진 추가" : "사진 바꾸기", icon: .photo) { if !app.busy { pickingPhoto = true } }
                } else {
                    MiniButton(title: "편집", icon: .pen) { if !app.busy { app.edit(f.id) } }
                }
                Menu {
                    if ready && f.kept { Button("원상복구", systemImage: "arrow.counterclockwise") { restore(f) } }
                    if ready && !f.kept { Button("비행 완료", systemImage: "airplane") { finishFlight(f) } }
                    Button("삭제", systemImage: "trash", role: .destructive) { delete(f) }
                } label: {
                    AppIcon.more.view(18).foregroundStyle(Color.ink).frame(width: 40, height: 40).background(Circle().fill(Color.field)).contentShape(Circle())
                }
                .disabled(app.busy)
            }
            .frame(maxWidth: .infinity)
        }
    }

    @ViewBuilder
    private var bottomBar: some View {
        if let f = app.centerFlight, TimeCalc.ready(f) {
            MiniButton(title: "이미지 저장", icon: .download, height: 44, fill: true) { share(f) }
        } else {
            Color.clear.frame(height: 44)
        }
    }

    // MARK: 캐러셀

    /// 가운데 티켓의 크기(원래 크기 대비). 남는 폭으로 양옆 티켓이 보인다
    private static let peek: CGFloat = 0.8
    /// 티켓 사이 간격
    private static let gap: CGFloat = 12

    /// 가운데 한 장이 크게 보이고, 양옆 티켓은 조금 작고 흐리게 가장자리에 걸쳐 보인다
    private func carousel(width: CGFloat, fit: CGFloat) -> some View {
        @Bindable var app = app
        let cardW = TicketRenderer.W * fit, cardH = TicketRenderer.H * fit
        return ScrollViewReader { proxy in
            ScrollView(.horizontal) {
                HStack(spacing: Self.gap) {
                    ForEach(store.flights) { f in
                        card(f, width: cardW, containerW: width, step: cardW + Self.gap)
                            .id(f.id)
                            // 가운데 카드가 기울거나 뜯길 때 옆 카드 밑으로 들어가지 않게 맨 위에 둔다
                            .zIndex(f.id == app.carId ? 1 : 0)
                    }
                }
                .scrollTargetLayout()
            }
            // 화면이 새로 그려질 때 scrollPosition의 첫 값은 무시되어 첫 장에 머문다(발권·보관 직후).
            // 배치가 끝난 다음 가운데 카드로 한 번 맞춘다
            .onAppear {
                guard let id = app.carId else { settled = true; return }
                DispatchQueue.main.async {
                    proxy.scrollTo(id, anchor: .center)
                    DispatchQueue.main.async { settled = true }
                }
            }
            .onDisappear { settled = false }
        }
        .scrollIndicators(.hidden)
        .contentMargins(.horizontal, max(0, (width - cardW) / 2), for: .scrollContent)
        .scrollTargetBehavior(.viewAligned)
        .scrollPosition(id: $app.carId, anchor: .center)
        .scrollClipDisabled()
        .scrollDisabled(app.busy)
        .frame(height: cardH)
        // 가운데 카드는 늘 이 칸의 한가운데에 선다
        .onGeometryChange(for: CGRect.self) { $0.frame(in: .global) } action: { r in
            app.centerFrame = CGRect(x: r.midX - cardW / 2, y: r.minY, width: cardW, height: cardH)
        }
        .onScrollPhaseChange { _, phase in
            // 자리를 잡으려고 코드로 옮기는 동안에는 버튼 줄을 건드리지 않는다
            guard settled else { return }
            withAnimation(.easeOut(duration: phase == .idle ? 0.22 : 0.1)) { moving = phase != .idle }
        }
    }

    @ViewBuilder
    private func card(_ f: Flight, width cardW: CGFloat, containerW: CGFloat, step: CGFloat) -> some View {
        let center = f.id == app.carId
        let tilt = center && !app.busy ? (x: Motion.shared.x, y: Motion.shared.y) : (x: 0.0, y: 0.0)
        Group {
            if app.regrowing == f.id {
                RegrowCard(flight: f, width: cardW) { app.regrowing = nil; app.busy = false }
            } else if app.biting == f.id {
                BiteCard(flight: f, width: cardW) {
                    store.update(f.id) { $0.kept = true }
                    app.biting = nil
                    app.busy = false
                }
            } else {
                TicketCardView(flight: f, flip: store.flips[f.id], width: cardW)
            }
        }
        .ticketShadow(cardW / TicketRenderer.W)
        // 가운데 카드는 기기를 기울인 쪽으로 기운다
        .rotation3DEffect(.degrees(tilt.x * 14), axis: (x: 0, y: 1, z: 0), perspective: 0.45)
        .rotation3DEffect(.degrees(-tilt.y * 10), axis: (x: 1, y: 0, z: 0), perspective: 0.45)
        .opacity(app.hidden.contains(f.id) ? 0 : 1)
        .visualEffect { content, proxy in
            // 축소와 흐림은 그림에만 준다. 자리는 그대로여서 넘기는 동안 멈출 자리가 흔들리지 않는다
            // 보이는 칸의 가운데에서 얼마나 떨어져 있는지(카드 한 장 간격이 1)
            let view = proxy.bounds(of: .scrollView(axis: .horizontal)) ?? CGRect(x: 0, y: 0, width: proxy.size.width, height: 1)
            let d = (proxy.size.width / 2 - view.midX) / max(1, step)
            let a = abs(d) < 0.02 ? 0 : min(abs(d), 2), near = min(a, 1)
            return content
                .scaleEffect(1 - a * 0.08)
                .opacity(1 - near * 0.3)
        }
        .contentShape(Rectangle())
        .onTapGesture { tap(f) }
    }

    /// 옆에 있는 티켓을 누르면 가운데로 오고, 가운데 티켓을 누르면 제자리에서 반 바퀴 돌아 뒷면을 보인다
    private func tap(_ f: Flight) {
        guard !app.busy else { return }
        if f.id != app.carId {
            withAnimation(Bezier.out.animation(0.45)) { app.carId = f.id }
            return
        }
        withAnimation(flipCurve.animation(0.6)) {
            store.flips[f.id] = store.flips[f.id] == nil ? (Bool.random() ? 180 : -180) : nil
        }
    }

    // MARK: 격자

    private var wall: some View {
        ScrollView {
            LazyVGrid(columns: [GridItem(.adaptive(minimum: 150), spacing: 14)], spacing: 16) {
                ForEach(store.flights) { f in
                    GeometryReader { g in
                        TicketCardView(flight: f, flip: store.flips[f.id], width: g.size.width)
                            .ticketShadow(g.size.width / TicketRenderer.W)
                    }
                    .aspectRatio(TicketRenderer.W / TicketRenderer.H, contentMode: .fit)
                    .contentShape(Rectangle())
                    .onTapGesture {
                        guard !app.busy else { return }
                        app.carId = f.id
                        withAnimation(Bezier.out.animation(0.42)) { store.listMode = .carousel }
                    }
                }
            }
            .padding(.horizontal, 16)
            .padding(.bottom, 130)
        }
        .scrollIndicators(.hidden)
    }

    // MARK: 동작

    private func share(_ f: Flight) {
        let url = FileManager.default.temporaryDirectory.appendingPathComponent(TicketRenderer.exportName(f))
        guard let data = TicketRenderer.exportImage(f).pngData(), (try? data.write(to: url)) != nil else { return }
        sharing = url
    }

    private func delete(_ f: Flight) {
        app.confirmDelete(f) {
            // 캐러셀에서는 티켓이 종이비행기로 접혀 날아가거나, 접고 또 접혀 툭 떨어진다
            guard let host = TossStage.shared.view, app.centerFrame.width > 0, app.screen == .tickets, store.listMode == .carousel else { app.drop(f.id); return }
            app.busy = true
            store.flips[f.id] = nil
            let image = TicketRenderer.image(f, f.kept ? .keptFront : .front), paper = TicketTheme.of(f.color).card
            let finish = { app.drop(f.id); app.busy = false }
            // 한 박자 뒤에 원래 카드를 감추고 접기 시작한다(뒤집혀 있던 카드가 앞면으로 돌아올 틈)
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.05) {
                app.hidden.insert(f.id)
                // 보관한 위 조각은 가로로 길어 비행기로 접지 않고 늘 접어 떨어뜨린다
                if f.kept {
                    let H = TicketRenderer.H
                    PaperToss.halves(in: host, frame: app.centerFrame, image: image, paper: paper,
                                     band: (TicketRenderer.keptTop / H)...((TicketRenderer.keptTop + TicketRenderer.ny) / H), completion: finish)
                } else if Double.random(in: 0..<1) < 0.3 {
                    PaperToss.halves(in: host, frame: app.centerFrame, image: image, paper: paper, band: nil, completion: finish)
                } else {
                    PaperToss.plane(in: host, frame: app.centerFrame, image: image, paper: paper, completion: finish)
                }
            }
        }
    }

    private func restore(_ f: Flight) {
        app.ask(ConfirmRequest(title: "티켓을 원상복구할까요?", text: "뜯기 전의 온전한 티켓으로 돌아갑니다.", ok: "원상복구") {
            app.busy = true
            store.flips[f.id] = nil
            store.update(f.id) { $0.kept = false }
            app.regrowing = f.id
        })
    }

    private func finishFlight(_ f: Flight) {
        guard !app.busy, TimeCalc.ready(f), !f.kept else { return }
        if app.sim.flightId == f.id { app.sim.unload() }
        app.busy = true
        store.flips[f.id] = nil
        app.biting = f.id
    }

    private func attach(_ item: PhotosPickerItem) async {
        guard let id = app.carId, let f = store.flight(id), f.kept else { return }
        guard let data = try? await item.loadTransferable(type: Data.self), let image = UIImage(data: data) else {
            app.ask(ConfirmRequest(title: "사진을 열 수 없습니다", text: "다른 사진을 골라 주세요.", cancel: nil))
            return
        }
        guard let place = store.attachPhoto(image, to: id) else {
            app.ask(ConfirmRequest(title: "사진을 저장할 수 없습니다", text: "기기 저장 공간을 확인해 주세요.", cancel: nil))
            return
        }
        let old = f.photo?.id
        store.update(id) { $0.photo = place }
        if let old { store.dropPhoto(old) }
        // 사진을 끼운 뒷면이 보이도록 카드를 뒤집는다
        if store.flips[id] == nil {
            withAnimation(flipCurve.animation(0.7)) { store.flips[id] = Bool.random() ? 180 : -180 }
        }
    }
}

extension URL: @retroactive Identifiable {
    public var id: String { absoluteString }
}

/// 종이접기 애니메이션이 그려지는 층. 화면 전체를 덮는다
final class TossStage {
    static let shared = TossStage()
    weak var view: UIView?
}

struct TossHost: UIViewRepresentable {
    func makeUIView(context: Context) -> UIView {
        let v = UIView()
        v.isUserInteractionEnabled = false
        v.backgroundColor = .clear
        TossStage.shared.view = v
        return v
    }
    func updateUIView(_ v: UIView, context: Context) {}
}
