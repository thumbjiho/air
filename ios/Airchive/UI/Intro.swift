import SwiftUI

// MARK: 시작 페이지

/// 처음 한 번만: 발권, 비행, 보관을 한 장씩 소개한다
struct IntroView: View {
    let done: () -> Void
    @State private var page = 0

    private struct Page { let title: String; let text: String }
    private let pages = [
        Page(title: "비행을 티켓으로", text: "공항과 시간을 넣으면\n나만의 탑승권이 발권돼요."),
        Page(title: "절취선을 뜯고 이륙", text: "체크인한 티켓의 절취선을 뜯으면\n도착할 때까지 함께 날아가요."),
        Page(title: "다녀온 비행은 보관", text: "도착한 티켓은 보관하고\n뒷면에 그날의 사진을 끼워 두세요."),
    ]

    var body: some View {
        VStack(spacing: 0) {
            HStack {
                Spacer()
                Button("건너뛰기") { finish() }
                    .font(.system(size: 15, weight: .medium))
                    .foregroundStyle(Color.muted)
                    .padding(.horizontal, 20)
                    .frame(height: 44)
                    .opacity(page < pages.count - 1 ? 1 : 0)
            }
            TabView(selection: $page) {
                ForEach(pages.indices, id: \.self) { i in
                    VStack(spacing: 0) {
                        Spacer(minLength: 0)
                        IntroArt(index: i).frame(height: 300)
                        Text(pages[i].title).ui(26, 32, .bold, .ink).tracking(-0.8).padding(.top, 36)
                        Text(pages[i].text).ui(15, 22, .regular, .muted).multilineTextAlignment(.center).padding(.top, 10)
                        Spacer(minLength: 0)
                    }
                    .tag(i)
                }
            }
            .tabViewStyle(.page(indexDisplayMode: .never))
            HStack(spacing: 6) {
                ForEach(pages.indices, id: \.self) { i in
                    Capsule().fill(i == page ? Color.ink : Color.track).frame(width: i == page ? 18 : 6, height: 6)
                }
            }
            .animation(Bezier.out.animation(0.3), value: page)
            .padding(.bottom, 24)
            Button {
                Haptics.tap()
                if page < pages.count - 1 { withAnimation(Bezier.out.animation(0.4)) { page += 1 } } else { finish() }
            } label: {
                Text(page < pages.count - 1 ? "다음" : "시작하기").ui(17, 22, .semibold, .white)
                    .frame(maxWidth: .infinity).frame(height: 60)
                    .background(Capsule().fill(Color.ink))
                    .contentShape(Capsule())
            }
            .buttonStyle(PressStyle())
            .padding(.horizontal, 24)
            .padding(.bottom, 10)
        }
        .background(Color.appBg.ignoresSafeArea())
    }

    private func finish() {
        Haptics.tap()
        done()
    }
}

/// 시작 페이지의 그림. 앱이 실제로 그리는 티켓을 쓴다
private struct IntroArt: View {
    let index: Int

    private static let sample: Flight = {
        var f = Flight()
        f.no = "KE081"
        f.airline = "대한항공"
        f.from = Airports.airport("ICN")
        f.to = Airports.airport("JFK")
        f.dep = WallTime(y: 2026, m: 5, d: 14, h: 10, mi: 0)
        f.durH = 14
        f.durM = 0
        f.color = .blue
        return f
    }()

    var body: some View {
        let w: CGFloat = 270
        switch index {
        case 0:
            ticket(Self.sample, .front, w).rotationEffect(.degrees(-4))
        case 1:
            // 절취선을 따라 아래 조각이 떨어져 나간다
            var f = Self.sample
            let _ = f.color = .yellow
            let img = TicketRenderer.image(f, .front)
            // 떨어져 나간 조각까지 그림 칸(300) 안에 들어오게 조금 작게 그린다
            let w: CGFloat = 214
            let h = w * TicketRenderer.H / TicketRenderer.W, cut = h * TicketRenderer.ny / TicketRenderer.H
            ZStack(alignment: .top) {
                piece(img, w, h).mask(alignment: .top) { Rectangle().frame(height: h - cut).offset(y: cut) }
                    .rotationEffect(.degrees(5), anchor: .topLeading)
                    .offset(x: 6, y: 14)
                piece(img, w, h).mask(alignment: .top) { Rectangle().frame(height: cut) }
            }
            .frame(width: w, height: h, alignment: .top)
            .rotationEffect(.degrees(-3))
        default:
            var f = Self.sample
            let _ = (f.color = .light, f.kept = true)
            ticket(f, .keptFront, w).rotationEffect(.degrees(-3))
        }
    }

    private func piece(_ img: UIImage, _ w: CGFloat, _ h: CGFloat) -> some View {
        Image(uiImage: img).resizable().frame(width: w, height: h)
            .shadow(color: Color(hex: 0x0F1115, alpha: 0.14), radius: 14, y: 10)
    }

    private func ticket(_ f: Flight, _ face: TicketRenderer.Face, _ w: CGFloat) -> some View {
        Image(uiImage: TicketRenderer.image(f, face))
            .resizable()
            .aspectRatio(contentMode: .fit)
            .frame(width: w)
            .shadow(color: Color(hex: 0x0F1115, alpha: 0.16), radius: 18, y: 12)
    }
}

// MARK: 코치마크

/// 처음 그 자리에 왔을 때 한 번씩 버튼 하나를 짚어 주는 안내
enum Coach: String, CaseIterable {
    case newTicket, dice, checkIn

    var step: Int { Self.allCases.firstIndex(of: self).map { $0 + 1 } ?? 1 }

    var title: String {
        switch self {
        case .newTicket: return "여기서 첫 티켓을 만들어요"
        case .dice: return "주사위로 바로 채워 보세요"
        case .checkIn: return "체크인하고 떠나 볼까요"
        }
    }

    var text: String {
        switch self {
        case .newTicket: return "항공편 정보를 넣으면 탑승권이 발권돼요."
        case .dice: return "탈 비행기가 없어도 그럴듯한 항공편과 꾸밈이 한 번에 채워져요."
        case .checkIn: return "티켓을 누르면 뒤집혀요. 체크인하면 절취선을 뜯어 이륙할 수 있어요."
        }
    }

    private var key: String { "coach.\(rawValue)" }
    var seen: Bool { UserDefaults.standard.bool(forKey: key) }
    func markSeen() { UserDefaults.standard.set(true, forKey: key) }
}

extension View {
    /// 코치마크가 짚을 수 있게 이 뷰의 자리를 알린다
    func coachTarget(_ c: Coach) -> some View { modifier(CoachTarget(coach: c)) }
}

private struct CoachTarget: ViewModifier {
    @Environment(AppModel.self) private var app
    let coach: Coach
    func body(content: Content) -> some View {
        content.onGeometryChange(for: CGRect.self) { $0.frame(in: .global) } action: { r in
            // 같은 값을 다시 쓰면 지켜보는 화면이 또 그려져 배치가 맴돈다
            if app.coachFrames[coach] != r { app.coachFrames[coach] = r }
        }
    }
}

/// 화면을 어둡게 덮고 짚는 버튼만 뚫어 둔다. 뚫린 자리는 그대로 누를 수 있고, 다른 곳을 누르면 닫힌다
struct CoachOverlay: View {
    let coach: Coach
    let target: CGRect
    let close: () -> Void

    var body: some View {
        GeometryReader { geo in
            let hole = target.insetBy(dx: -8, dy: -8)
            let r = min(hole.width, hole.height) / 2
            let shape = CoachHole(hole: hole, radius: r)
            ZStack(alignment: .topLeading) {
                shape.fill(Color.black.opacity(0.55), style: FillStyle(eoFill: true))
                    .contentShape(shape, eoFill: true)
                    .onTapGesture { close() }
                RoundedRectangle(cornerRadius: r, style: .continuous)
                    .stroke(Color.white.opacity(0.35), lineWidth: 2)
                    .frame(width: hole.width, height: hole.height)
                    .position(x: hole.midX, y: hole.midY)
                    .allowsHitTesting(false)
                // 말풍선은 짚는 버튼 바로 위에 아래 끝을 맞춰 선다
                bubble
                    .frame(width: 280)
                    .offset(x: min(max(hole.midX, 156), geo.size.width - 156) - 140)
                    .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .bottomLeading)
                    .padding(.bottom, geo.size.height - hole.minY + 14)
            }
        }
        .ignoresSafeArea()
    }

    private var bubble: some View {
        VStack(alignment: .leading, spacing: 6) {
            Text(coach.title).ui(16, 22, .bold, .ink)
            Text(coach.text).ui(13, 19, .regular, .muted).fixedSize(horizontal: false, vertical: true)
            HStack {
                Text("\(coach.step) / \(Coach.allCases.count)").ui(12, 16, .medium, .muted)
                Spacer()
                Button(coach.step < Coach.allCases.count ? "다음" : "완료") { close() }
                    .font(.system(size: 14, weight: .semibold))
                    .foregroundStyle(Color(uiColor: TicketTheme.of(.blue).card))
            }
            .padding(.top, 4)
        }
        .padding(.horizontal, 16)
        .padding(.vertical, 14)
        .background(RoundedRectangle(cornerRadius: 18, style: .continuous).fill(Color.white))
    }
}

private struct CoachHole: Shape {
    let hole: CGRect
    let radius: CGFloat
    func path(in rect: CGRect) -> Path {
        var p = Path(rect.insetBy(dx: -50, dy: -50))
        p.addRoundedRect(in: hole, cornerSize: CGSize(width: radius, height: radius), style: .continuous)
        return p
    }
}
