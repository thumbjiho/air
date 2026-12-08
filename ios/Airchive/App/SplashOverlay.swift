import SwiftUI

/// 앱을 열 때: 파란 화면에서 아일랜드가 발권구로 넓어지고 이름이 찍힌 회색 티켓이 발권되어 나온다. /// 티켓이 커져 화면을 가득 채우며 앱의 바탕이 되고, 티켓 위의 이름은 내 티켓 화면의 이름 자리로 올라가 이어진다
struct SplashOverlay: View {
    @Environment(AppModel.self) private var app
    let done: () -> Void
    @State private var open = false
    @State private var out = 0.0
    /// 다 나온 뒤에는 발권구 가림막을 걷는다
    @State private var free = false
    @State private var grown = false
    @State private var covered = false
    @State private var lifted = false

    static let blue = Color(hex: 0x1F5BFF)

    var body: some View {
        GeometryReader { geo in
            let w = TicketRenderer.W * 0.8, h = TicketRenderer.H * 0.8
            let rest = CGRect(x: (geo.size.width - w) / 2, y: (geo.size.height - h) / 2 - 20, width: w, height: h)
            let island = DynamicIsland.frame(screenWidth: geo.size.width, safeTop: PrintOverlay.safeTop)
            let slotY = island?.maxY ?? 0
            // 나오기 전에는 가림막 선에 티켓 끝이 비치지 않게 조금 더 올려 둔다
            let y = slotY - h - 4 + (rest.minY - slotY + h + 4) * out
            // 화면 모서리와 절취 홈까지 다 덮을 만큼 키운다
            let fill = max(geo.size.width / w, geo.size.height / h) * 1.6
            let home = app.brandFrame.width > 0 ? CGPoint(x: app.brandFrame.midX, y: app.brandFrame.midY)
                : CGPoint(x: geo.size.width / 2, y: PrintOverlay.safeTop + 8 + 19)
            ZStack(alignment: .topLeading) {
                // 파란 바탕은 티켓이 화면을 다 덮은 뒤에야 치운다
                Self.blue.opacity(covered ? 0 : 1)
                if let island {
                    // 발권구: 진짜 아일랜드 자리에서 양옆과 아래로 넓어진다
                    let slotH = open ? island.height + 46 : island.height
                    Capsule()
                        .fill(Color.black)
                        .frame(width: open ? max(island.width, min(372, geo.size.width - 16)) : island.width, height: slotH)
                        .position(x: island.midX, y: island.minY + slotH / 2)
                }
                ZStack(alignment: .topLeading) {
                    TicketShell()
                        .fill(Color.appBg)
                        .frame(width: w, height: h)
                        .scaleEffect(grown ? fill : 1)
                        .opacity(lifted ? 0 : 1)
                        .offset(x: rest.minX, y: y)
                    BrandMark()
                        .fixedSize()
                        .scaleEffect(grown ? 1 : 0.86)
                        .position(x: grown ? home.x : rest.midX, y: grown ? home.y : y + h / 2)
                }
                .frame(width: geo.size.width, height: geo.size.height, alignment: .topLeading)
                .mask(alignment: .top) { Rectangle().padding(.top, free ? 0 : slotY) }
            }
        }
        .ignoresSafeArea()
        .task {
            try? await Task.sleep(for: .seconds(0.3))
            withAnimation(Bezier.out.animation(0.36)) { open = true }
            try? await Task.sleep(for: .seconds(0.4))
            Haptics.tap(.soft)
            withAnimation(Bezier(0.25, 0.8, 0.3, 1).animation(1.2)) { out = 1 }
            try? await Task.sleep(for: .seconds(1.45))
            free = true
            withAnimation(Bezier.out.animation(0.32)) { open = false }
            withAnimation(Bezier(0.6, 0, 0.2, 1).animation(0.7)) { grown = true }
            try? await Task.sleep(for: .seconds(0.72))
            // 바탕이 된 티켓이 걷히며 그 아래의 티켓과 버튼이 드러난다. 로고는 같은 자리에 겹쳐 있어 그대로 이어진다
            covered = true
            withAnimation(.easeOut(duration: 0.4)) { lifted = true }
            try? await Task.sleep(for: .seconds(0.42))
            done()
        }
    }
}

/// 티켓 외곽선(둥근 모서리와 양옆 절취 홈)
private struct TicketShell: Shape {
    func path(in rect: CGRect) -> Path {
        let k = rect.width / TicketRenderer.W
        return Path(TicketRenderer.shellPath(corner: 18).cgPath).applying(CGAffineTransform(scaleX: k, y: k))
    }
}
