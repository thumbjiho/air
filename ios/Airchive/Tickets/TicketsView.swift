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
    /// 로고 줄의 높이. 격자가 이만큼 내려와 시작한다
    @State private var headH: CGFloat = 60
    /// 캐러셀이 가운데 카드에 자리를 잡은 뒤에야 보인다. 그 전에 그리면 첫 장에서 건너뛰는 한 프레임이 보인다
    @State private var settled = false

    private var store: Store { app.store }

    var body: some View {
        GeometryReader { geo in
            let none = store.flights.isEmpty
            VStack(spacing: 0) {
                brand.padding(.top, 8).padding(.bottom, 14)
                    // 티켓이 있을 때만 오른쪽 위에 기울기 켜고 끄기가 선다
                    .frame(maxWidth: .infinity)
                    .overlay(alignment: .trailing) { if !none { gyroToggle.padding(.trailing, 16) } }
                    .onGeometryChange(for: CGFloat.self) { $0.size.height } action: { headH = $0 }
                if none {
                    empty
                } else if store.listMode == .grid {
                    // 격자는 아래 층에 깔려 로고 줄 밑으로 지나간다
                    Color.clear
                } else {
                    // 가운데 티켓은 원래 크기의 80%로 두어 양옆 티켓이 보이게 한다. 짧은 화면에서는 한 화면에 들어오게 더 줄인다
                    let rest: CGFloat = 8 + 38 + 14 + 40 + 16 + 14 + 44 + 110
                    let fit = max(0.62, min(Self.peek, (geo.size.height - rest) / TicketRenderer.H))
                    // 버튼-티켓-버튼 묶음은 로고와 아래 버튼 줄 사이의 세로 가운데에 선다
                    Spacer(minLength: 0)
                    Group {
                        topBar.frame(width: TicketRenderer.W * fit).opacity(moving ? 0 : 1).padding(.bottom, 16)
                        // 티켓 그림자가 아래 버튼 위로 드리워지게 카드를 버튼보다 위에 둔다. 발권할 때 떨어지는 티켓도 맨 위에 있어 그림자가 버튼에 진다
                        carousel(width: geo.size.width, fit: fit).zIndex(1)
                        bottomBar.frame(width: TicketRenderer.W * fit).opacity(moving ? 0 : 1).padding(.top, 14)
                    }
                    // 캐러셀이 가운데 카드에 자리를 잡기 전의 한 프레임은 감춘다
                    .opacity(settled ? 1 : 0)
                    .transition(Self.swap)
                    Spacer(minLength: 0)
                    // 아래 버튼 줄(높이 60, 아래 여백 10)이 덮는 자리에, 로고 아래 여백(14)만큼 더 비워 위아래로 보이는 간격을 맞춘다
                    Color.clear.frame(height: 70 + 14)
                }
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
            // 격자는 로고 줄 밑에 깔리고, 처음에는 로고 줄 아래에서 시작한다. 로고 줄은 배경 없이 그 위에 떠 있어 카드가 잘리지 않고 밑으로 지나간다
            .background(alignment: .top) {
                if !none && store.listMode == .grid {
                    wall(top: headH).transition(Self.swap)
                }
            }
        }
        .photosPicker(isPresented: $pickingPhoto, selection: $picked, matching: .images)
        .onChange(of: picked) { _, item in
            guard let item else { return }
            picked = nil
            // 사진을 불러오는 동안 로딩 화면으로 덮고 조작을 막는다
            app.busy = true
            app.loadingPhoto = true
            Task {
                let ok = await attach(item)
                app.loadingPhoto = false
                if !ok { app.busy = false }
            }
        }
        .sheet(item: $sharing) { url in ShareSheet(items: [url]).presentationDetents([.medium, .large]) }
        .onAppear { if store.tiltOn { Motion.shared.start() } }
        .onDisappear { if store.tiltOn { Motion.shared.stop() } }
        .onChange(of: store.tiltOn) { _, on in if on { Motion.shared.start() } else { Motion.shared.stop() } }
    }

    /// 격자와 한 장 보기를 오갈 때 날아가는 티켓 말고 나머지가 바뀌는 모양.
    /// 떠나는 쪽은 짧게 사라지고, 오는 쪽은 조금 늦게 천천히 나타나 날아가는 티켓과 함께 자리 잡는다
    private static let swap = AnyTransition.asymmetric(
        insertion: .opacity.combined(with: .scale(scale: 0.97)).animation(.easeInOut(duration: 0.48).delay(0.1)),
        removal: .opacity.animation(.easeOut(duration: 0.22))
    )

    // MARK: 머리

    private var brand: some View {
        BrandMark().onGeometryChange(for: CGRect.self) { $0.frame(in: .global) } action: { app.brandFrame = $0 }
    }

    /// 켜면 가운데 티켓이 기기를 기울인 쪽으로 기운다
    private var gyroToggle: some View {
        let on = store.tiltOn
        return Button {
            Haptics.tap()
            withAnimation(.easeOut(duration: 0.2)) { store.tiltOn.toggle() }
        } label: {
            AppIcon.gyro.view(18)
                .foregroundStyle(on ? Color.white : Color.muted)
                .frame(width: 40, height: 40)
                .background(Circle().fill(on ? Color.ink : Color.field))
                .contentShape(Circle())
        }
        .buttonStyle(PressStyle(scale: 0.92))
        .accessibilityLabel(on ? "기울기 끄기" : "기울기 켜기")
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
                // 편집과 더 보기를 티켓 양끝으로 벌려, 서로 잘못 누르지 않게 한다
                Spacer(minLength: 0)
                Menu {
                    if ready && f.kept { Button("원상복구", systemImage: "arrow.counterclockwise") { restore(f) } }
                    if f.kept && f.photo != nil { Button("사진 없애기", systemImage: "rectangle.badge.minus") { removePhoto(f) } }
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
            // 편집 화면에서 티켓이 아래로부터 올라오는 동안에는 숨겨 둔다. 먼저 나타나면 올라오는 티켓이 버튼을 덮고 지나간다
            let rising = app.hopping?.id == f.id && app.hopping?.from == .below
            MiniButton(title: "이미지 저장", icon: .download, height: 44, fill: true) { share(f) }
                .opacity(rising ? 0 : 1)
                .animation(.easeOut(duration: 0.25), value: rising)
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
        // 손으로 넘기는 동안만 버튼을 감춘다. 코드로 옮길 때(.animating)는 목록이 바뀌며 끝나면 idle이 오지 않을 때가 있다
        .onScrollPhaseChange { _, phase in
            // 자리를 잡으려고 코드로 옮기는 동안에는 버튼 줄을 건드리지 않는다
            guard settled else { return }
            let m = phase == .tracking || phase == .interacting || phase == .decelerating
            if m != moving { withAnimation(.easeOut(duration: m ? 0.1 : 0.22)) { moving = m } }
        }
    }

    @ViewBuilder
    private func card(_ f: Flight, width cardW: CGFloat, containerW: CGFloat, step: CGFloat) -> some View {
        let center = f.id == app.carId
        let tilt = center && !app.busy && store.tiltOn ? (x: Motion.shared.x, y: Motion.shared.y) : (x: 0.0, y: 0.0)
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

    private func wall(top: CGFloat) -> some View {
        ScrollViewReader { proxy in
            ScrollView {
                LazyVGrid(columns: [GridItem(.adaptive(minimum: 150), spacing: 14)], spacing: 16) {
                    ForEach(store.flights) { f in
                        GeometryReader { g in
                            TicketCardView(flight: f, flip: store.flips[f.id], width: g.size.width)
                                .ticketShadow(g.size.width / TicketRenderer.W)
                        }
                        .aspectRatio(TicketRenderer.W / TicketRenderer.H, contentMode: .fit)
                        // 한 장씩 보기와 오갈 때 날아가는 티켓이 이 자리를 쓴다
                        .onGeometryChange(for: CGRect.self) { $0.frame(in: .global) } action: { app.cellFrames[f.id] = $0 }
                        .opacity(app.hidden.contains(f.id) ? 0 : 1)
                        .id(f.id)
                        .contentShape(Rectangle())
                        .onTapGesture { app.switchList(.carousel, id: f.id) }
                    }
                }
                .padding(.horizontal, 16)
                .padding(.top, top)
                .padding(.bottom, 130)
            }
            .scrollIndicators(.hidden)
            // 스크롤 칸은 안전 영역 안에 두고, 카드는 칸 밖(상태 막대 밑)까지 그려지게 한다.
            // 안전 영역을 무시하면 전환하는 동안에만 위쪽 여백이 한 번 더 붙었다가 끝날 때 떨어져 격자가 튄다
            .scrollClipDisabled()
            .scrollDisabled(app.busy)
            // 한 장씩 보던 티켓이 격자 밖에 있으면 그 칸이 보이게 옮긴다
            .onAppear {
                guard let id = app.carId else { return }
                proxy.scrollTo(id, anchor: .center)
            }
        }
    }

    // MARK: 동작

    private func share(_ f: Flight) {
        let url = FileManager.default.temporaryDirectory.appendingPathComponent(TicketRenderer.exportName(f))
        guard let data = TicketRenderer.exportImage(f).pngData(), (try? data.write(to: url)) != nil else { return }
        sharing = url
    }

    private func delete(_ f: Flight) {
        app.confirmDelete(f) { app.toss(f) }
    }

    private func restore(_ f: Flight) {
        app.ask(ConfirmRequest(title: "티켓을 원상복구할까요?", text: "뜯기 전의 온전한 티켓으로 돌아갑니다.", ok: "원상복구") {
            app.busy = true
            store.flips[f.id] = nil
            // 뜯기 전으로 돌아가므로 뒷면에 끼운 사진도 뺀다. 두면 다시 날고 보관했을 때 예전 사진이 붙어 나온다
            let old = store.flight(f.id)?.photo?.id
            store.update(f.id) { $0.kept = false; $0.photo = nil }
            if let old { store.dropPhoto(old) }
            app.regrowing = f.id
        })
    }

    /// 뒷면에 끼운 사진을 빼고 빈 뒷면으로 돌아간다
    private func removePhoto(_ f: Flight) {
        app.ask(ConfirmRequest(title: "사진을 없앨까요?", text: "티켓 뒷면에 끼운 사진이 빠집니다.", ok: "없애기", danger: true) {
            guard let old = store.flight(f.id)?.photo?.id else { return }
            store.update(f.id) { $0.photo = nil }
            store.dropPhoto(old)
        })
    }

    private func finishFlight(_ f: Flight) {
        guard !app.busy, TimeCalc.ready(f), !f.kept else { return }
        if app.sim.flightId == f.id { app.sim.unload() }
        app.busy = true
        store.flips[f.id] = nil
        app.biting = f.id
    }

    /// 사진을 불러와 끼운다. 인쇄가 시작되면 true
    private func attach(_ item: PhotosPickerItem) async -> Bool {
        guard let id = app.carId, let f = store.flight(id), f.kept else { return false }
        guard let data = try? await item.loadTransferable(type: Data.self), let image = UIImage(data: data) else {
            app.loadingPhoto = false
            app.ask(ConfirmRequest(title: "사진을 열 수 없습니다", text: "다른 사진을 골라 주세요.", cancel: nil))
            return false
        }
        guard let place = store.attachPhoto(image, to: id) else {
            app.loadingPhoto = false
            app.ask(ConfirmRequest(title: "사진을 저장할 수 없습니다", text: "기기 저장 공간을 확인해 주세요.", cancel: nil))
            return false
        }
        let old = f.photo?.id
        app.loadingPhoto = false
        store.update(id) { $0.photo = place }
        if let old { store.dropPhoto(old) }
        // 카드가 뒷면으로 돌아선 뒤 사진이 발권구에서 인쇄되어 나와 제자리에 앉고 클립에 물린다. 끝날 때까지 조작을 막는다
        app.printPhoto(id)
        return true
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
