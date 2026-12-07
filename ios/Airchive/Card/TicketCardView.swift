import SwiftUI

/// 좌우로 뒤집히는 카드. 옆면을 지나는 순간에 앞뒤가 바뀌고, 도는 도중에는 살짝 비껴 돈다
struct Flip3D<Back: View>: ViewModifier, Animatable {
    /// 돈 각도(도). 0이면 앞면, ±180이면 뒷면
    var angle: Double
    var lean: Double
    @ViewBuilder var back: () -> Back

    var animatableData: Double {
        get { angle }
        set { angle = newValue }
    }

    func body(content: Content) -> some View {
        let r = angle * .pi / 180, showBack = cos(r) < 0, k = abs(sin(r))
        ZStack {
            content.opacity(showBack ? 0 : 1)
            // 뒷면은 미리 좌우로 뒤집어 두어, 카드가 돈 뒤에 바로 보인다
            back().scaleEffect(x: -1, y: 1).opacity(showBack ? 1 : 0)
        }
        .rotation3DEffect(.degrees(angle), axis: (x: lean * k, y: 1, z: 0), perspective: 0.3)
    }
}

/// 티켓 한 장. 온전한 티켓이면 뒷면은 빈 종이고, 보관한 조각이면 뒷면에 사진이 끼워져 있다
struct TicketCardView: View {
    @Environment(AppModel.self) private var app
    let flight: Flight
    /// 돈 방향(180 또는 -180). nil이면 앞면
    var flip: FlipTurn?
    var width: CGFloat = TicketRenderer.W
    @State private var lean = 0.0

    var body: some View {
        let h = width * TicketRenderer.H / TicketRenderer.W
        // 사진이 인쇄되어 나오는 동안에는 아직 끼우지 않은 것처럼 그린다
        let flight = app.pinning == self.flight.id ? self.flight.withoutPhoto : self.flight
        Image(uiImage: TicketRenderer.image(flight, flight.kept ? .keptFront : .front))
            .resizable()
            .frame(width: width, height: h)
            .modifier(Flip3D(angle: flip ?? 0, lean: lean) {
                Image(uiImage: TicketRenderer.image(flight, flight.kept ? .keptBack : .blank, photo: app.store.photo(flight.photo?.id)))
                    .resizable()
                    .frame(width: width, height: h)
            })
            .onChange(of: flip) { lean = Double.random(in: -0.3...0.3) }
    }
}

extension Flight {
    var withoutPhoto: Flight { var f = self; f.photo = nil; return f }
}

/// 카드를 뒤집을 때 쓰는 가감속
let flipCurve = Bezier(0.3, 0.7, 0.2, 1)
