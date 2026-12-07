import ActivityKit
import SwiftUI
import UIKit
import WidgetKit

/// 비행 중 잠금 화면과 다이내믹 아일랜드에 뜨는 라이브 액티비티.
/// 웹 앱의 라이브 액티비티 카드(card.js liveCard)와 같은 모양이다: 공항 코드 사이의 궤적과 비행기, 비행시간, 편명과 시차, 날짜, 두 줄 시계.
/// 글자 크기는 웹과 같게 두고, 가로 자리만 주어진 폭에 맞춰 넓힌다
struct FlightLiveActivity: Widget {
    var body: some WidgetConfiguration {
        ActivityConfiguration(for: FlightActivityAttributes.self) { context in
            LiveCard(attr: context.attributes, state: context.state, part: .full)
                .padding(.horizontal, 6)
                // 숨은 비행기와 점은 검게 덮여 있으므로, 바탕도 비치지 않는 검정이어야 보이지 않는다
                .background(Color.black)
                .activityBackgroundTint(Color.black)
                .activitySystemActionForegroundColor(.white)
        } dynamicIsland: { context in
            let a = context.attributes, s = context.state
            return DynamicIsland {
                // 펼친 아일랜드: 큰 공항 코드는 카메라 양옆에, 비행시간과 편명·시차는 두 줄로 카메라 바로 아래에.
                // 그 아래로 비행 단면(지상, 상승, 순항, 하강, 지상) 선과 비행기, 날짜와 두 줄 시계, 맨 아래에 지금 자리의 점
                DynamicIslandExpandedRegion(.leading) {
                    Text(a.fromCode).font(IslandRoute.codeFont).foregroundStyle(.white).fixedSize()
                        .frame(height: IslandRoute.codeBox)
                }
                DynamicIslandExpandedRegion(.trailing) {
                    Text(a.toCode).font(IslandRoute.codeFont).foregroundStyle(.white).fixedSize()
                        .frame(height: IslandRoute.codeBox)
                }
                DynamicIslandExpandedRegion(.center) {
                    VStack(spacing: 1) {
                        Text(a.durationText).font(.system(size: 13, weight: .semibold)).foregroundStyle(.white)
                        Text("\(a.flightNo.isEmpty ? "편명 없음" : a.flightNo) · \(a.diffText)")
                            .font(.system(size: 11, weight: .medium)).foregroundStyle(LiveCard.muted).lineLimit(1)
                    }
                    .fixedSize()
                }
                DynamicIslandExpandedRegion(.bottom) {
                    VStack(spacing: 0) {
                        IslandRoute(state: s).frame(height: IslandRoute.height).padding(.top, 2)
                        LiveCard(attr: a, state: s, part: .lower).padding(.top, 3)
                    }
                }
            } compactLeading: {
                HStack(spacing: 6) {
                    PlaneShape(scale: 0.62).fill(.white).frame(width: 15, height: 13)
                    Text(a.toCode).font(.system(size: 14, weight: .semibold)).foregroundStyle(.white)
                }
            } compactTrailing: {
                CompactRemaining(state: s)
            } minimal: {
                PlaneShape(scale: 0.62).fill(.white).frame(width: 15, height: 13)
            }
            // 펼친 아일랜드는 160pt보다 높아질 수 없어 시안의 여백(24)을 다 쓰지 못한다. 위·좌우를 고르게 18로 두고,
            // 아래는 맨 아래 점이 여백 안에 걸리도록 그만큼 덜 준다
            .contentMargins(.horizontal, 30, for: .expanded)
            .contentMargins(.top, 14, for: .expanded)
            .contentMargins(.bottom, 6, for: .expanded)
        }
    }
}

/// 펼친 아일랜드의 비행 단면 선: 양 끝은 지상(낮게), 그 사이로 오르고 순항하다 내려온다. 비행기가 그 위를 따라가고,
/// 지나온 만큼 하얗게 칠해진다(가로 자리가 진행에 정비례하므로 진행 막대를 선 모양으로 오려 쓴다)
private struct IslandRoute: View {
    let state: FlightActivityAttributes.ContentState
    static let codeFont = Font.system(size: 40, weight: .bold)
    /// 공항 코드가 차지하는 높이. 대문자에는 아래로 내려가는 획이 없어 글줄의 아래 여유를 잘라 아일랜드 높이를 아낀다
    static let codeBox: CGFloat = 38
    static let height: CGFloat = 16
    /// 지상과 순항의 높이(그림 안에서)
    private static let ground: CGFloat = 13, cruise: CGFloat = 2

    /// 가로 비율(0~1)에서 선의 높이. 지상 → 부드러운 상승 → 순항 → 하강 → 지상 (시안의 372pt 폭 단면을 비율로 옮긴 것)
    private static func y(_ u: CGFloat) -> CGFloat {
        let a0: CGFloat = 24 / 372, a1: CGFloat = 70 / 372, b0: CGFloat = 302 / 372, b1: CGFloat = 348 / 372
        func ease(_ t: CGFloat) -> CGFloat { let k = min(1, max(0, t)); return k * k * (3 - 2 * k) }
        let lift = u < a1 ? ease((u - a0) / (a1 - a0)) : u > b0 ? 1 - ease((u - b0) / (b1 - b0)) : 1
        return ground + (cruise - ground) * lift
    }

    var body: some View {
        GeometryReader { g in
            let w = g.size.width, h = Self.height, x0: CGFloat = 1, x1 = w - 1
            let at = { (t: CGFloat) -> CGPoint in CGPoint(x: x0 + (x1 - x0) * t, y: Self.y(t)) }
            // 라이브 액티비티는 그림 데이터에 크기 한도가 있어(넘으면 조용히 뜨지 않는다), 점을 잇지 않고 곡선 다섯 토막으로 그린다
            let k = (x1 - x0) / 370, X = { (v: CGFloat) in x0 + (v - 1) * k }, G = Self.ground, C = Self.cruise
            let path = Path { p in
                p.move(to: CGPoint(x: x0, y: G))
                p.addLine(to: CGPoint(x: X(24), y: G))
                p.addCurve(to: CGPoint(x: X(70), y: C), control1: CGPoint(x: X(47), y: G), control2: CGPoint(x: X(47), y: C))
                p.addLine(to: CGPoint(x: X(302), y: C))
                p.addCurve(to: CGPoint(x: X(348), y: G), control1: CGPoint(x: X(325), y: C), control2: CGPoint(x: X(325), y: G))
                p.addLine(to: CGPoint(x: x1, y: G))
            }
            let stroke = path.strokedPath(StrokeStyle(lineWidth: 2, lineCap: .round, lineJoin: .round))
            ZStack(alignment: .topLeading) {
                stroke.fill(LiveCard.line)
                LiveCard.fill(state)
                    .frame(width: x1 - x0)
                    .scaleEffect(x: 1, y: 14)
                    .position(x: w / 2, y: h / 2)
                    .frame(width: w, height: h, alignment: .topLeading)
                    .mask(stroke.fill(.white).frame(width: w, height: h, alignment: .topLeading))
                MovingPlane(state: state, at: at, scale: 0.75, steps: 12)
            }
            .frame(width: w, height: h, alignment: .topLeading)
        }
    }
}

/// 접힌 아일랜드의 남은 시간. 한 시간 넘게 남으면 시:분, 그 밑으로는 분:초
private struct CompactRemaining: View {
    let state: FlightActivityAttributes.ContentState
    static let green = Color(red: 0x9F / 255, green: 0xE0 / 255, blue: 0xB8 / 255)

    private var still: String {
        let h = state.remaining / 3600, m = state.remaining % 3600 / 60, s = state.remaining % 60
        func pad(_ n: Int) -> String { n < 10 ? "0\(n)" : "\(n)" }
        return h > 0 ? "\(h):\(pad(m))" : "\(m):\(pad(s))"
    }

    static let font = UIFont.monospacedDigitSystemFont(ofSize: 14, weight: .semibold)
    /// 끝의 ":초"가 차지하는 너비. 숫자 너비가 고르므로 늘 같다
    static let seconds = (":00" as NSString).size(withAttributes: [.font: font]).width
    static let box: CGFloat = 64

    var body: some View {
        Group {
            if state.arrived {
                Text("도착")
            } else if state.playing, state.arrival.timeIntervalSinceNow > 3600 {
                // 스스로 흐르는 시계 글자 가운데 시:분만 내는 형식은 없다(두 칸으로 줄이면 "21시간 9분"처럼 단위를 붙인다).
                // 시:분:초 타이머를 오른쪽에 붙여 두고 끝의 ":초"만큼을 상자 밖으로 밀어 잘라, 21:09처럼 보이게 한다.
                // 한 시간 밑으로 내려가는 순간은 낡는 시각(staleDate)으로 걸어 두어, 그때 다시 그려지며 분:초로 바뀐다
                Text(timerInterval: Date()...state.arrival, countsDown: true, showsHours: true)
                    .multilineTextAlignment(.trailing)
                    .frame(width: Self.box + Self.seconds, alignment: .trailing)
                    .frame(width: Self.box, alignment: .leading)
                    .clipped()
            } else if state.playing, state.arrival > Date() {
                Text(timerInterval: Date()...state.arrival, countsDown: true, showsHours: false)
                    .multilineTextAlignment(.trailing)
            } else {
                Text(still)
            }
        }
        .font(Font(Self.font))
        .foregroundStyle(Self.green)
        .lineLimit(1)
        .frame(width: Self.box, alignment: .trailing)
    }
}

/// 라이브 액티비티 카드(371x160pt). 웹 카드의 좌표를 그대로 쓰고, 주어진 자리에 맞춰 줄이거나 늘린다

/// 라이브 액티비티 카드. 좌표는 웹 카드(371pt 폭)의 것을 쓰되, 가로는 주어진 폭에 맞춰 늘린다(글자 크기는 그대로).
/// part가 lower면 날짜와 두 줄 시계만 그린다(펼친 아일랜드의 아래쪽)
struct LiveCard: View {
    enum Part { case full, lower }
    let attr: FlightActivityAttributes
    let state: FlightActivityAttributes.ContentState
    let part: Part

    static let baseW: CGFloat = 371
    static let muted = Color(red: 0x98 / 255, green: 0x98 / 255, blue: 0x9F / 255)
    static let line = Color(red: 0x48 / 255, green: 0x48 / 255, blue: 0x4A / 255)
    static let faint = 0.25
    /// lower일 때 위로 올리는 만큼(웹 카드에서 날짜 줄 위쪽)
    private var dy: CGFloat { part == .full ? 0 : 86 }
    private var height: CGFloat { part == .full ? 160 : 54 }
    /// 날짜, 두 줄 시계, 지금 자리 점의 기준선(웹 카드 좌표). 펼친 아일랜드는 높이 한도(160pt) 때문에 줄 간격을 조금 좁힌다
    private var rowYs: (date: CGFloat, a: CGFloat, b: CGFloat, dot: CGFloat) { part == .full ? (98, 117, 134, 142) : (98, 115, 130, 137) }
    /// 좌우 여백. 펼친 아일랜드에서는 아일랜드의 여백(24)을 그대로 쓴다
    private var inset: CGFloat { part == .full ? 16 : 0 }

    var body: some View {
        GeometryReader { geo in
            card(max(Self.baseW * 0.8, geo.size.width))
        }
        .frame(height: height)
    }

    /// SVG 글자는 기준선(y)에 놓인다. SwiftUI는 가운데로 놓으므로 숫자와 대문자 높이의 반만큼 올린다
    private func mid(_ baseline: CGFloat, _ size: CGFloat) -> CGFloat { baseline - size * 0.35 - dy }

    private func width(_ s: String, _ size: CGFloat, _ weight: UIFont.Weight) -> CGFloat {
        (s as NSString).size(withAttributes: [.font: UIFont.systemFont(ofSize: size, weight: weight)]).width
    }

    private func card(_ W: CGFloat) -> some View {
        let L = inset, R = W - inset, cx = W / 2
        let ax = L + width(attr.fromCode, 24, .bold) + 10, bx = R - width(attr.toCode, 24, .bold) - 10
        let no = attr.flightNo.isEmpty ? "편명 없음" : attr.flightNo
        return ZStack(alignment: .topLeading) {
            if part == .full {
                Text(attr.fromCode).font(.system(size: 24, weight: .bold)).foregroundStyle(.white)
                    .frame(width: R - L, alignment: .leading).position(x: cx, y: mid(46, 24))
                Text(attr.toCode).font(.system(size: 24, weight: .bold)).foregroundStyle(.white)
                    .frame(width: R - L, alignment: .trailing).position(x: cx, y: mid(46, 24))
                if bx - ax >= 60 { route(ax, bx, W) }
                Text(attr.durationText).font(.system(size: 12, weight: .semibold)).foregroundStyle(.white)
                    .fixedSize().position(x: cx, y: mid(47, 12))
                Text("\(no) · \(attr.diffText)").font(.system(size: 12)).foregroundStyle(Self.muted).lineLimit(1)
                    .frame(width: 220).position(x: cx, y: mid(63, 12))
            }
            Text(attr.depDate).font(.system(size: 12)).foregroundStyle(.white)
                .frame(width: R - L, alignment: .leading).position(x: cx, y: mid(rowYs.date, 12))
            Text(attr.arrDate).font(.system(size: 12)).foregroundStyle(.white)
                .frame(width: R - L, alignment: .trailing).position(x: cx, y: mid(rowYs.date, 12))
            let rows = Array(attr.rows.prefix(2))
            let cols = rows.map { Columns($0, L: L, R: R) }
            ForEach(Array(rows.enumerated()), id: \.offset) { i, row in
                clockRow(row, cols[i], y: (i == 0 ? rowYs.a : rowYs.b) - dy, W: W,
                         startAlpha: i == 0 ? 1 : Self.faint, endAlpha: i == 0 ? Self.faint : 1)
            }
            // 맨 아래: 지금 지나고 있는 자리의 점. 위 줄(출발지 시각)의 칸 사이를 시간에 맞춰 옮겨 간다
            if let c = cols.first {
                TimelineDot(state: state, xs: c.centers, fracs: c.fracs, W: W, y: rowYs.dot - dy)
            }
        }
        .frame(width: W, height: height, alignment: .topLeading)
    }

    /// 두 줄 시계의 칸. 시작 시각, 정시들, 끝 시각을 글자 사이 간격이 고르게 늘어놓는다(양 끝은 카드 끝에 붙는다)
    struct Columns {
        var texts: [String] = [], lefts: [CGFloat] = [], rights: [CGFloat] = [], centers: [CGFloat] = []
        /// 각 칸의 시각이 비행에서 차지하는 자리(0~1). 정시의 자리는 웹 카드 좌표(76~295, 시간에 정비례)에서 거꾸로 구한다
        var fracs: [Double] = []
        /// 웹 카드 좌표에서 각 칸의 자리. 날짜가 바뀌는 점을 새 자리로 옮길 때 쓴다
        var old: [Double] = []

        static let font = UIFont.monospacedDigitSystemFont(ofSize: 12, weight: .regular)

        init(_ row: FlightActivityAttributes.ClockRow, L: CGFloat, R: CGFloat) {
            texts = [row.start] + row.ticks.map(\.text) + [row.end]
            old = [76] + row.ticks.map(\.x) + [295]
            fracs = old.map { min(1, max(0, ($0 - 76) / 219)) }
            let ws = texts.map { ($0 as NSString).size(withAttributes: [.font: Self.font]).width }
            let gap = max(4, (R - L - ws.reduce(0, +)) / CGFloat(max(1, ws.count - 1)))
            var x = L
            for w in ws {
                lefts.append(x); rights.append(x + w); centers.append(x + w / 2)
                x += w + gap
            }
        }

        /// 웹 카드 좌표의 날짜 점을 새 칸 사이로 옮긴다
        func place(_ x: Double) -> CGFloat {
            guard let i = old.indices.dropLast().last(where: { old[$0] <= x }) else { return lefts.first ?? 0 }
            return (rights[i] + lefts[i + 1]) / 2
        }
    }

    private func clockRow(_ row: FlightActivityAttributes.ClockRow, _ c: Columns, y: CGFloat, W: CGFloat,
                          startAlpha: Double, endAlpha: Double) -> some View {
        let font = Font(Columns.font)
        let text = y - 12 * 0.35
        let alphas = [startAlpha] + row.ticks.map(\.alpha) + [endAlpha]
        return ZStack(alignment: .topLeading) {
            ForEach(Array(c.texts.enumerated()), id: \.offset) { i, t in
                Text(t).font(font).foregroundStyle(.white.opacity(alphas[i])).fixedSize().position(x: c.centers[i], y: text)
            }
            ForEach(Array(row.dots.enumerated()), id: \.offset) { _, d in
                Circle().fill(.white.opacity(d.alpha)).frame(width: 2.8, height: 2.8).position(x: c.place(d.x), y: y - 12 * 0.36)
            }
        }
        .frame(width: W, height: height, alignment: .topLeading)
    }

    /// 공항 코드 사이에 위로 굽은 궤적. 꼭대기에 비행기가 있고, 지나온 만큼 궤적이 하얗게 칠해진다.
    /// 잠금 화면의 그림은 스스로 움직일 수 없어, 시스템이 스스로 채우는 진행 막대를 궤적 모양으로 오려 쓴다
    /// (궤적의 가로 자리는 진행에 정비례하므로 막대가 찬 만큼이 곧 지나온 구간이다)
    private func route(_ ax: CGFloat, _ bx: CGFloat, _ W: CGFloat) -> some View {
        let ay: CGFloat = 38, top: CGFloat = 10, cx = W / 2, scale: CGFloat = 0.75
        func at(_ t: CGFloat) -> CGPoint {
            let u = 1 - t
            return CGPoint(x: u * u * ax + 2 * t * u * cx + t * t * bx, y: u * u * ay + 2 * t * u * top + t * t * ay)
        }
        var path = Path()
        for i in 0...40 {
            let p = at(CGFloat(i) / 40)
            if i == 0 { path.move(to: p) } else { path.addLine(to: p) }
        }
        let stroke = path.strokedPath(StrokeStyle(lineWidth: 1.5, lineCap: .round, lineJoin: .round))
        let peak = (ay + top) / 2
        return ZStack(alignment: .topLeading) {
            stroke.fill(Self.line)
            Self.fill(state)
                .frame(width: bx - ax)
                .scaleEffect(x: 1, y: 10)
                .position(x: (ax + bx) / 2, y: (peak + ay) / 2)
                .frame(width: W, height: height, alignment: .topLeading)
                .mask(stroke.fill(.white).frame(width: W, height: height, alignment: .topLeading))
            MovingPlane(state: state, at: at, scale: scale, steps: 12)
        }
        .frame(width: W, height: height, alignment: .topLeading)
    }

    /// 지나온 만큼 차는 진행 막대. 재생 중에는 시스템이 스스로 채운다
    @ViewBuilder
    static func fill(_ state: FlightActivityAttributes.ContentState) -> some View {
        Group {
            if state.playing, !state.arrived, state.arrival > state.departure {
                ProgressView(timerInterval: state.departure...state.arrival, countsDown: false) { EmptyView() } currentValueLabel: { EmptyView() }
            } else {
                ProgressView(value: state.arrived ? 1 : min(1, max(0, state.progress)))
            }
        }
        .progressViewStyle(.linear)
        .tint(.white)
    }
}

/// 정해진 시간 동안만 보이는 그림 하나.
/// 라이브 액티비티는 스스로 다시 그려지지 않고, 스스로 움직이는 것은 시스템의 시계 글자와 진행 막대뿐이다(섞기 효과는 먹지 않는다).
/// 그래서 흰 그림을 진행 막대로 오려 낸다: 하나는 시작할 때 차오르고, 하나는 끝날 때 비워진다. 둘 다 찬 동안에만 그림이 보인다.
/// 빈 막대(트랙)도 반투명하게 남아 그림이 흐리게 비치므로, 같은 막대로 세 번씩 오려 그 흔적을 지운다
private struct TimedSlot<S: Shape>: View {
    let shape: S
    let size: CGSize
    let from: Date
    let to: Date
    /// 그림 둘레의 검은 테두리 두께. 비행기가 선 위에 있어도 선과 구분되게 한다
    var outline: CGFloat = 0

    private func bar(_ r: ClosedRange<Date>, down: Bool) -> some View {
        ProgressView(timerInterval: r, countsDown: down) { EmptyView() } currentValueLabel: { EmptyView() }
            .progressViewStyle(.linear).tint(.white)
            .frame(width: size.width + 6)
            .scaleEffect(x: 1, y: max(4, size.height / 2))
            .frame(width: size.width, height: size.height)
    }

    var body: some View {
        let e: TimeInterval = 0.3
        let start = from.addingTimeInterval(-e)...from, end = to.addingTimeInterval(-e)...to
        shape.fill(Color.white)
            .outlined(outline)
            .frame(width: size.width, height: size.height)
            .mask(bar(start, down: false))
            .mask(bar(start, down: false))
            .mask(bar(start, down: false))
            .mask(bar(end, down: true))
            .mask(bar(end, down: true))
            .mask(bar(end, down: true))
    }
}

private extension View {
    /// 검은 테두리. 겹친 그림(ZStack)으로 그리면 진행 막대 가리개가 겹마다 따로 먹지 않아 숨은 비행기가 비치므로,
    /// 같은 그림에 어긋난 검은 그림자를 여러 방향으로 붙여 테두리를 만든다
    @ViewBuilder
    func outlined(_ w: CGFloat) -> some View {
        if w > 0 {
            self.shadow(color: .black, radius: 0, x: w, y: 0)
                .shadow(color: .black, radius: 0, x: -w, y: 0)
                .shadow(color: .black, radius: 0, x: 0, y: w)
                .shadow(color: .black, radius: 0, x: 0, y: -w)
        } else {
            self
        }
    }
}

/// 궤적을 따라가는 비행기. 재생 중에는 궤적을 steps 칸으로 나눈 자리마다 비행기를 두고, 지금 칸의 것만 보이게 한다.
/// at은 진행(0~1)에서 자리로 가는 함수이고, 가로 자리가 진행에 정비례해야 한다
private struct MovingPlane: View {
    let state: FlightActivityAttributes.ContentState
    let at: (CGFloat) -> CGPoint
    let scale: CGFloat
    let steps: Int
    private let size = CGSize(width: 22, height: 18)
    private let outline: CGFloat = 1.5

    private func angle(_ t: CGFloat) -> Angle {
        let a = at(max(0, t - 0.01)), b = at(min(1, t + 0.01))
        return .radians(atan2(b.y - a.y, b.x - a.x))
    }

    var body: some View {
        ZStack(alignment: .topLeading) {
            if state.playing, !state.arrived, state.arrival > state.departure {
                let T = state.arrival.timeIntervalSince(state.departure)
                ForEach(0..<steps, id: \.self) { i in
                    let t0 = Double(i) / Double(steps), t1 = Double(i + 1) / Double(steps), t = CGFloat((Double(i) + 0.5) / Double(steps))
                    TimedSlot(shape: PlaneShape(scale: scale), size: size,
                              from: i == 0 ? .distantPast : state.departure.addingTimeInterval(t0 * T),
                              to: state.departure.addingTimeInterval(t1 * T), outline: outline)
                        .rotationEffect(angle(t))
                        .position(at(t))
                }
            } else {
                let t = CGFloat(state.arrived ? 1 : min(1, max(0, state.progress)))
                PlaneShape(scale: scale).fill(.white)
                    .outlined(outline)
                    .frame(width: size.width, height: size.height)
                    .rotationEffect(angle(t)).position(at(t))
            }
        }
    }
}

/// 두 줄 시계 맨 아래에서 지금 자리를 가리키는 점. 재생 중에는 칸 사이를 고르게 나눈 자리마다 점을 두고, 그 자리를 지나는 동안만 보이게 한다
private struct TimelineDot: View {
    let state: FlightActivityAttributes.ContentState
    let xs: [CGFloat]
    let fracs: [Double]
    let W: CGFloat
    let y: CGFloat
    static let size: CGFloat = 5
    static let steps = 14

    /// 가로 자리에서 비행 진행(0~1)으로
    private func frac(_ x: CGFloat) -> Double {
        guard let k = xs.indices.dropLast().last(where: { xs[$0] <= x }) else { return 0 }
        let w = xs[k + 1] - xs[k]
        return w <= 0 ? fracs[k + 1] : fracs[k] + (fracs[k + 1] - fracs[k]) * Double((x - xs[k]) / w)
    }

    /// 비행 진행에서 가로 자리로
    private func x(_ p: Double) -> CGFloat {
        guard let first = xs.first, let last = xs.last else { return 0 }
        guard let k = fracs.indices.dropLast().last(where: { fracs[$0] <= p }) else { return first }
        let f0 = fracs[k], f1 = fracs[k + 1]
        if f1 <= f0 { return k + 1 < xs.count ? xs[k + 1] : last }
        return xs[k] + (xs[k + 1] - xs[k]) * CGFloat((p - f0) / (f1 - f0))
    }

    var body: some View {
        ZStack(alignment: .topLeading) {
            if let first = xs.first, let last = xs.last {
                if state.playing, !state.arrived, state.arrival > state.departure {
                    let T = state.arrival.timeIntervalSince(state.departure), n = Self.steps
                    let step = (last - first) / CGFloat(n - 1)
                    ForEach(0..<n, id: \.self) { i in
                        let cx = first + step * CGFloat(i)
                        TimedSlot(shape: Circle(), size: CGSize(width: Self.size, height: Self.size),
                                  from: i == 0 ? .distantPast : state.departure.addingTimeInterval(frac(cx - step / 2) * T),
                                  to: i == n - 1 ? .distantFuture : state.departure.addingTimeInterval(frac(cx + step / 2) * T))
                            .position(x: cx, y: y)
                    }
                } else {
                    Circle().fill(.white).frame(width: Self.size, height: Self.size)
                        .position(x: x(state.arrived ? 1 : min(1, max(0, state.progress))), y: y)
                }
            }
        }
        .frame(width: W, alignment: .topLeading)
    }
}

