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
    /// 사진을 막 끼운 동안에는 사진과 클립을 따로 그려 차례로 들어오게 한다
    @State private var layered = false
    @State private var photoIn = 1.0
    @State private var clipIn = 1.0

    var body: some View {
        face(front: true)
            .modifier(Flip3D(angle: flip ?? 0, lean: lean) { face(front: false) })
            .onChange(of: flip) { lean = Double.random(in: -0.3...0.3) }
            // 발권구에서 인쇄된 사진이 제자리에 앉으면 클립만 내려와 물린다(사진은 이미 제자리에 있다)
            .onChange(of: app.pinning == flight.id) { was, now in
                guard was, !now, flight.photo != nil else { return }
                layered = true
                photoIn = 1
                clipIn = 0
                withAnimation(Bezier.overshoot.animation(0.42)) { clipIn = 1 }
                DispatchQueue.main.asyncAfter(deadline: .now() + 0.3) { Haptics.tap(.rigid) }
                DispatchQueue.main.asyncAfter(deadline: .now() + 0.6) { layered = false }
            }
            .onChange(of: flight.photo?.id) { _, id in
                // 인쇄되어 나오는 사진은 위에서 따로 들어온다
                guard id != nil, app.pinning != flight.id else { return }
                layered = true
                photoIn = 0
                clipIn = 0
                // 카드가 뒷면으로 돈 다음 사진이 밀려 들어오고, 그 위에 클립이 내려와 물린다
                withAnimation(Bezier.out.animation(0.5).delay(0.3)) { photoIn = 1 }
                withAnimation(Bezier.overshoot.animation(0.42).delay(0.7)) { clipIn = 1 }
                DispatchQueue.main.asyncAfter(deadline: .now() + 1.25) { layered = false }
            }
    }

    @ViewBuilder
    private func face(front: Bool) -> some View {
        let k = width / TicketRenderer.W
        let kind: TicketRenderer.Face = flight.kept ? (front ? .keptFront : .keptBack) : (front ? .front : .blank)
        let photo = front ? nil : app.store.photo(flight.photo?.id)
        if app.pinning == flight.id, flight.kept, flight.photo != nil {
            // 사진이 인쇄되어 나오는 동안에는 조각만 보인다
            part(kind, .stub, photo)
        } else if layered, flight.kept, flight.photo != nil {
            let stub = part(kind, .stub, photo)
            let picture = part(kind, .photo, photo)
                .scaleEffect(0.94 + 0.06 * photoIn)
                .offset(y: (1 - photoIn) * 28 * k)
                .opacity(photoIn)
            ZStack {
                // 앞에서는 사진이 조각 밑에 깔리고, 뒤에서는 조각 위에 놓인다
                if front { picture; stub } else { stub; picture }
                part(kind, .wire, photo)
                    .offset(y: -(1 - clipIn) * 30 * k)
                    .opacity(min(1, clipIn * 2.5))
            }
        } else {
            part(kind, .all, photo)
        }
    }

    private func part(_ kind: TicketRenderer.Face, _ parts: KeptParts, _ photo: UIImage?) -> some View {
        Image(uiImage: TicketRenderer.image(flight, kind, photo: photo, parts: parts))
            .resizable()
            .frame(width: width, height: width * TicketRenderer.H / TicketRenderer.W)
    }
}

/// 카드를 뒤집을 때 쓰는 가감속
let flipCurve = Bezier(0.3, 0.7, 0.2, 1)
