import SwiftUI
import UIKit

extension UIColor {
    convenience init(hex: UInt32, alpha: CGFloat = 1) {
        self.init(red: CGFloat((hex >> 16) & 0xFF) / 255, green: CGFloat((hex >> 8) & 0xFF) / 255, blue: CGFloat(hex & 0xFF) / 255, alpha: alpha)
    }
}

extension Color {
    init(hex: UInt32, alpha: Double = 1) { self.init(uiColor: UIColor(hex: hex, alpha: CGFloat(alpha))) }

    static let appBg = Color(hex: 0xEEF0F3)
    static let field = Color.white
    static let ink = Color(hex: 0x17191C)
    static let muted = Color(hex: 0x6B717B)
    static let danger = Color(hex: 0xD93A2B)
    static let placeholder = Color(hex: 0xA9AEB6)
    static let track = Color(hex: 0xDFE2E7)
}

/// 티켓 한 장의 색 묶음
struct TicketTheme {
    var card: UIColor
    var text: UIColor
    var muted: UIColor
    var line: UIColor

    static func of(_ c: TicketColor) -> TicketTheme {
        switch c {
        case .light: return .init(card: UIColor(hex: 0xFFFFFF), text: UIColor(hex: 0x17191C), muted: UIColor(hex: 0x7A808A), line: UIColor(hex: 0xCDD2D9))
        case .dark: return .init(card: UIColor(hex: 0x1A1C20), text: UIColor(hex: 0xF2F3F5), muted: UIColor(hex: 0x8B919B), line: UIColor(hex: 0x454A53))
        case .blue: return .init(card: UIColor(hex: 0x1F5BFF), text: UIColor(hex: 0xFFFFFF), muted: UIColor(hex: 0xC7D6FF), line: UIColor(hex: 0x7399FF))
        case .yellow: return .init(card: UIColor(hex: 0xFFD60A), text: UIColor(hex: 0x17191C), muted: UIColor(hex: 0x6E5C00), line: UIColor(hex: 0xC7A600))
        case .pink: return .init(card: UIColor(hex: 0xFF4D9D), text: UIColor(hex: 0xFFFFFF), muted: UIColor(hex: 0xFFD6E9), line: UIColor(hex: 0xFF9CC8))
        case .red: return .init(card: UIColor(hex: 0xF03A2E), text: UIColor(hex: 0xFFFFFF), muted: UIColor(hex: 0xFFD3CF), line: UIColor(hex: 0xF88D85))
        case .green: return .init(card: UIColor(hex: 0x10B36A), text: UIColor(hex: 0xFFFFFF), muted: UIColor(hex: 0xCFF4E1), line: UIColor(hex: 0x6CD8A5))
        case .orange: return .init(card: UIColor(hex: 0xFF7A1A), text: UIColor(hex: 0x17191C), muted: UIColor(hex: 0x6B2E00), line: UIColor(hex: 0xC95A0A))
        }
    }
}

/// 글자 크기, 행간, 굵기, 색을 한 번에 정한다. 화면의 모든 글자는 이 수식어를 거친다
struct UIText: ViewModifier {
    var size: CGFloat
    var line: CGFloat
    var weight: Font.Weight
    var color: Color
    var tabular = false

    func body(content: Content) -> some View {
        let font = UIFont.systemFont(ofSize: size)
        let extra = max(0, line - font.lineHeight)
        content
            .font(tabular ? .system(size: size, weight: weight).monospacedDigit() : .system(size: size, weight: weight))
            .foregroundStyle(color)
            .lineSpacing(extra)
            .padding(.vertical, extra / 2)
    }
}

extension View {
    func ui(_ size: CGFloat, _ line: CGFloat, _ weight: Font.Weight = .regular, _ color: Color = .ink, tabular: Bool = false) -> some View {
        modifier(UIText(size: size, line: line, weight: weight, color: color, tabular: tabular))
    }
}

/// CSS cubic-bezier와 같은 가감속 곡선
struct Bezier {
    var x1: Double
    var y1: Double
    var x2: Double
    var y2: Double

    init(_ x1: Double, _ y1: Double, _ x2: Double, _ y2: Double) {
        self.x1 = x1; self.y1 = y1; self.x2 = x2; self.y2 = y2
    }

    private func curve(_ t: Double, _ a: Double, _ b: Double) -> Double {
        let u = 1 - t
        return 3 * u * u * t * a + 3 * u * t * t * b + t * t * t
    }

    func callAsFunction(_ x: Double) -> Double {
        if x <= 0 { return 0 }
        if x >= 1 { return 1 }
        var lo = 0.0, hi = 1.0, t = x
        for _ in 0..<24 {
            let v = curve(t, x1, x2)
            if abs(v - x) < 1e-5 { break }
            if v < x { lo = t } else { hi = t }
            t = (lo + hi) / 2
        }
        return curve(t, y1, y2)
    }

    func animation(_ duration: Double) -> Animation { .timingCurve(x1, y1, x2, y2, duration: duration) }

    static let out = Bezier(0.2, 0.8, 0.2, 1)
    static let pop = Bezier(0.3, 1.35, 0.5, 1)
    static let overshoot = Bezier(0.34, 1.4, 0.64, 1)
    static let settle = Bezier(0.25, 1, 0.35, 1)
}

enum Haptics {
    static func tap(_ style: UIImpactFeedbackGenerator.FeedbackStyle = .light) {
        UIImpactFeedbackGenerator(style: style).impactOccurred()
    }
}
