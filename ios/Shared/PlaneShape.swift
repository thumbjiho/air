import SwiftUI

/// 티켓과 아이콘에 쓰는 비행기 모양. 기수가 오른쪽(+x)을 향하고, 가운데가 원점이다(-11...11 x -9...9)
enum PlaneGlyph {
    static func path() -> Path {
        var p = Path()
        p.move(to: CGPoint(x: 11, y: 0))
        p.addCurve(to: CGPoint(x: 7, y: -1.8), control1: CGPoint(x: 11, y: -1.2), control2: CGPoint(x: 9, y: -1.8))
        let a: [(CGFloat, CGFloat)] = [(2, -1.8), (-3, -9), (-5.5, -9), (-2.5, -1.8), (-7, -1.8), (-9, -4.5), (-10.8, -4.5), (-9.6, 0),
                                       (-10.8, 4.5), (-9, 4.5), (-7, 1.8), (-2.5, 1.8), (-5.5, 9), (-3, 9), (2, 1.8), (7, 1.8)]
        for (x, y) in a { p.addLine(to: CGPoint(x: x, y: y)) }
        p.addCurve(to: CGPoint(x: 11, y: 0), control1: CGPoint(x: 9, y: 1.8), control2: CGPoint(x: 11, y: 1.2))
        p.closeSubpath()
        return p
    }
}

/// 주어진 칸 가운데에 비행기를 그린다. angle은 기수 방향(0이면 오른쪽)
struct PlaneShape: Shape {
    var angle: Angle = .zero
    var scale: CGFloat = 1

    func path(in rect: CGRect) -> Path {
        let t = CGAffineTransform(translationX: rect.midX, y: rect.midY).rotated(by: angle.radians).scaledBy(x: scale, y: scale)
        return PlaneGlyph.path().applying(t)
    }
}
