import SwiftUI

/// 끝까지 둥근 세그먼트. 고른 칸의 알약은 한 장이 미끄러져 옮겨 간다
struct PillSegment<T: Hashable>: View {
    let items: [(T, String)]
    @Binding var selection: T
    var dark = false
    var fill = false
    @Namespace private var ns

    var body: some View {
        HStack(spacing: 2) {
            ForEach(items, id: \.0) { item in
                let on = item.0 == selection
                Button {
                    withAnimation(Bezier.pop.animation(0.34)) { selection = item.0 }
                } label: {
                    Text(item.1)
                        .ui(13, 18, on ? .semibold : .medium, on ? (dark ? .white : .ink) : (dark ? Color(hex: 0x8E93A0) : .muted))
                        .lineLimit(1)
                        .minimumScaleFactor(0.85)
                        .padding(.horizontal, fill ? 6 : 16)
                        .frame(maxWidth: fill ? .infinity : nil)
                        .frame(height: 36)
                        .background {
                            if on { Capsule().fill(dark ? Color(hex: 0x3B3E4A) : Color.field).matchedGeometryEffect(id: "thumb", in: ns) }
                        }
                        .contentShape(Capsule())
                }
                .buttonStyle(.plain)
            }
        }
        .padding(4)
        .background(Capsule().fill(dark ? Color(hex: 0x23252E) : Color.track))
    }
}

/// 눌렀을 때 살짝 줄어드는 버튼
struct PressStyle: ButtonStyle {
    var scale: CGFloat = 0.96
    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .scaleEffect(configuration.isPressed ? scale : 1)
            .animation(.spring(response: 0.25, dampingFraction: 0.7), value: configuration.isPressed)
    }
}

/// 화면 위에 떠 있는 단추의 바탕. 떠 있는 단추는 모두 이 유리 하나만 쓴다(테두리·그림자를 따로 더하지 않는다).
/// tint가 있으면 그 색이 든 유리(주요 단추), 없으면 맑은 유리. iOS 26 전에는 같은 모양의 단색으로 대신한다
struct FloatingGlass: ViewModifier {
    var tint: Color?
    var dark = false
    func body(content: Content) -> some View {
        if #available(iOS 26, *) {
            content
                .glassEffect(glass, in: Capsule())
                .contentShape(Capsule())
        } else {
            content
                .background {
                    Capsule().fill(tint ?? (dark ? Color(hex: 0x28292F) : Color(hex: 0xEEEFF1)))
                    Capsule().strokeBorder(Color.white.opacity(tint != nil || dark ? 0.12 : 0.85), lineWidth: 1)
                }
                .shadow(color: Color(hex: 0x0F1115, alpha: dark ? 0.4 : 0.16), radius: 14, y: 8)
                .contentShape(Capsule())
        }
    }

    @available(iOS 26, *)
    private var glass: Glass {
        if let tint { return .regular.tint(tint) }
        return dark ? .regular.tint(Color.black.opacity(0.3)) : .regular
    }
}

extension View {
    func floatingGlass(tint: Color? = nil, dark: Bool = false) -> some View { modifier(FloatingGlass(tint: tint, dark: dark)) }
    /// 떠 있는 둥근 단추
    func glassCircle(_ size: CGFloat = 60, dark: Bool = false, tint: Color? = nil) -> some View {
        frame(width: size, height: size).floatingGlass(tint: tint, dark: dark)
    }
}

extension View {
    /// 티켓이 바닥에 드리우는 그림자. 어느 화면에서든 같은 그림자를 쓴다(k는 티켓 원래 크기 대비 배율)
    func ticketShadow(_ k: CGFloat = 1) -> some View {
        shadow(color: Color(hex: 0x0F1115, alpha: 0.18), radius: 18 * k, y: 12 * k)
    }
}

/// 카드 위아래에 놓이는 작은 알약 버튼
struct MiniButton: View {
    var title: String?
    var icon: AppIcon?
    var height: CGFloat = 40
    var fill = false
    var action: () -> Void

    var body: some View {
        Button(action: action) {
            HStack(spacing: 6) {
                if let icon { icon.view(16).foregroundStyle(Color.ink) }
                if let title { Text(title).ui(14, 20, .semibold, .ink).lineLimit(1) }
            }
            .padding(.horizontal, title == nil ? 0 : 15)
            .frame(minWidth: height, maxWidth: fill ? .infinity : nil)
            .frame(height: height)
            .background(Capsule().fill(Color.field))
            .contentShape(Capsule())
        }
        .buttonStyle(PressStyle())
    }
}

/// 선으로 그린 작은 아이콘들
enum AppIcon {
    case pen, gyro, download, photo, more, trash, dice, back, close, plus, reset, play, pause, grid, cards, sound, mute, moon, plane

    @ViewBuilder
    func view(_ size: CGFloat) -> some View {
        switch self {
        case .gyro: Image(systemName: "gyroscope").font(.system(size: size * 0.95, weight: .semibold))
        case .pen: Image(systemName: "pencil").font(.system(size: size * 0.95, weight: .semibold))
        case .download: Image(systemName: "arrow.down.to.line").font(.system(size: size * 0.9, weight: .semibold))
        case .photo: Image(systemName: "photo").font(.system(size: size * 0.9, weight: .semibold))
        case .more: Image(systemName: "ellipsis").font(.system(size: size, weight: .bold))
        case .trash: Image(systemName: "trash").font(.system(size: size * 0.9, weight: .semibold))
        case .dice: Image(systemName: "die.face.5").font(.system(size: size, weight: .semibold))
        case .back: Image(systemName: "chevron.left").font(.system(size: size * 0.9, weight: .bold))
        case .close: Image(systemName: "xmark").font(.system(size: size * 0.85, weight: .bold))
        case .plus: Image(systemName: "plus").font(.system(size: size * 0.95, weight: .bold))
        case .reset: Image(systemName: "arrow.counterclockwise").font(.system(size: size * 0.9, weight: .bold))
        case .play: Image(systemName: "play.fill").font(.system(size: size * 0.8, weight: .bold))
        case .pause: Image(systemName: "pause.fill").font(.system(size: size * 0.8, weight: .bold))
        case .grid: Image(systemName: "square.grid.2x2.fill").font(.system(size: size * 0.9, weight: .semibold))
        case .cards: Image(systemName: "rectangle.portrait.on.rectangle.portrait.fill").font(.system(size: size * 0.85, weight: .semibold))
        case .sound: Image(systemName: "speaker.wave.2.fill").font(.system(size: size * 0.85, weight: .semibold))
        case .mute: Image(systemName: "speaker.slash.fill").font(.system(size: size * 0.85, weight: .semibold))
        case .moon: Image(systemName: "moon.fill").font(.system(size: size * 0.85, weight: .semibold))
        case .plane: PlaneShape().frame(width: size * 1.2, height: size)
        }
    }
}

/// 확인 창에 띄울 내용
struct ConfirmRequest: Identifiable {
    let id = UUID()
    var title: String
    var text = ""
    var ok = "확인"
    var cancel: String? = "취소"
    var danger = false
    var action: () -> Void = {}
}

struct ConfirmOverlay: View {
    let request: ConfirmRequest
    let close: (Bool) -> Void
    @State private var shown = false

    var body: some View {
        ZStack {
            Color(hex: 0x0F1115, alpha: 0.32).ignoresSafeArea()
                .background(.ultraThinMaterial.opacity(0.5))
                .onTapGesture { close(false) }
            VStack(spacing: 0) {
                Text(request.title).ui(16, 22, .bold, .ink).multilineTextAlignment(.center)
                if !request.text.isEmpty {
                    Text(request.text).ui(13, 18, .regular, .muted).multilineTextAlignment(.center).padding(.top, 6)
                }
                HStack(spacing: 8) {
                    if let cancel = request.cancel {
                        Button { close(false) } label: {
                            Text(cancel).ui(15, 20, .semibold, .ink).frame(maxWidth: .infinity).frame(height: 46).background(Capsule().fill(Color.appBg))
                        }.buttonStyle(PressStyle())
                    }
                    Button { close(true) } label: {
                        Text(request.ok).ui(15, 20, .semibold, .white).frame(maxWidth: .infinity).frame(height: 46)
                            .background(Capsule().fill(request.danger ? Color.danger : Color.ink))
                    }.buttonStyle(PressStyle())
                }
                .padding(.top, 18)
            }
            .padding(EdgeInsets(top: 22, leading: 18, bottom: 16, trailing: 18))
            .frame(width: 300)
            .background(RoundedRectangle(cornerRadius: 24, style: .continuous).fill(Color.field))
            .shadow(color: Color(hex: 0x0F1115, alpha: 0.28), radius: 30, y: 20)
            .scaleEffect(shown ? 1 : 0.92)
            .opacity(shown ? 1 : 0)
        }
        .onAppear { withAnimation(Bezier.overshoot.animation(0.32)) { shown = true } }
        .transition(.opacity.animation(.easeOut(duration: 0.16)))
    }
}

/// 고른 사진을 불러오는 동안 화면을 덮는다. 그동안 다른 조작을 받지 않아 같은 사진을 다시 고르지 않게 한다
struct LoadingOverlay: View {
    let text: String
    @State private var shown = false

    var body: some View {
        ZStack {
            Color(hex: 0x0F1115, alpha: 0.32).ignoresSafeArea()
                .background(.ultraThinMaterial.opacity(0.5))
                .contentShape(Rectangle())
                .onTapGesture {}
            VStack(spacing: 12) {
                ProgressView().controlSize(.large).tint(Color.ink)
                Text(text).ui(15, 20, .semibold, .ink)
            }
            .padding(.vertical, 24)
            .frame(width: 200)
            .background(RoundedRectangle(cornerRadius: 24, style: .continuous).fill(Color.field))
            .shadow(color: Color(hex: 0x0F1115, alpha: 0.28), radius: 30, y: 20)
            .scaleEffect(shown ? 1 : 0.92)
            .opacity(shown ? 1 : 0)
        }
        .onAppear { withAnimation(Bezier.overshoot.animation(0.32)) { shown = true } }
        .transition(.opacity.animation(.easeOut(duration: 0.16)))
    }
}

/// 이미지 공유 시트
struct ShareSheet: UIViewControllerRepresentable {
    let items: [Any]
    func makeUIViewController(context: Context) -> UIActivityViewController { UIActivityViewController(activityItems: items, applicationActivities: nil) }
    func updateUIViewController(_ vc: UIActivityViewController, context: Context) {}
}

/// 이름 글씨
struct BrandMark: View {
    var body: some View {
        Text("Airchive").ui(32, 38, .bold, .ink).tracking(-1.7)
    }
}
