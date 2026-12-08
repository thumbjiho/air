import SwiftUI

/// 세로로 돌리는 휠 한 줄. 시스템 휠은 멈춘 뒤에야 값을 알려 주므로, 돌아가는 동안에도 가운데 칸의 값을 바로 내보내는 휠을 따로 둔다
struct Wheel: View {
    static let row: CGFloat = 36

    let count: Int
    @Binding var index: Int
    let label: (Int) -> String
    var alignment: Alignment = .center
    /// 이 휠이 마지막으로 내보낸 값. 밖에서 값이 바뀌었을 때만 휠을 그 자리로 옮긴다
    @State private var sent = -1

    var body: some View {
        ScrollViewReader { proxy in
            ScrollView {
                LazyVStack(spacing: 0) {
                    ForEach(0..<count, id: \.self) { i in
                        Text(label(i))
                            .ui(19, 24, i == index ? .semibold : .regular, i == index ? .ink : .muted, tabular: true)
                            .lineLimit(1)
                            .frame(maxWidth: .infinity, alignment: alignment)
                            .frame(height: Self.row)
                            .id(i)
                    }
                }
                .scrollTargetLayout()
            }
            .scrollIndicators(.hidden)
            .scrollTargetBehavior(.viewAligned)
            .contentMargins(.vertical, Self.row * 2, for: .scrollContent)
            .frame(height: Self.row * 5)
            .onScrollGeometryChange(for: Int.self) { g in
                Int(((g.contentOffset.y + g.contentInsets.top) / Self.row).rounded())
            } action: { _, raw in
                // 처음 자리를 잡기 전에 나오는 값은 버린다
                guard sent >= 0 else { return }
                let i = min(max(0, raw), count - 1)
                guard i != sent else { return }
                sent = i
                index = i
            }
            .onAppear {
                proxy.scrollTo(index, anchor: .center)
                // 자리를 다 잡은 뒤부터 값을 내보낸다
                DispatchQueue.main.asyncAfter(deadline: .now() + 0.15) { sent = index }
            }
            .onChange(of: index) { _, v in
                guard sent >= 0, v != sent else { return }
                sent = v
                withAnimation(Bezier.out.animation(0.3)) { proxy.scrollTo(v, anchor: .center) }
            }
        }
        .sensoryFeedback(.selection, trigger: index)
        // 위아래 끝은 흐려져 사라진다
        .mask(LinearGradient(stops: [.init(color: .clear, location: 0), .init(color: .black, location: 0.28),
                                     .init(color: .black, location: 0.72), .init(color: .clear, location: 1)],
                             startPoint: .top, endPoint: .bottom))
    }
}

/// 날짜, 시, 분을 한 번에 돌리는 휠. 출발 일시와 도착 일시가 같이 쓴다
struct WheelDateTime: View {
    @Binding var value: WallTime

    private static let cal: Calendar = {
        var c = Calendar(identifier: .gregorian)
        c.timeZone = TimeZone(identifier: "UTC") ?? .gmt
        return c
    }()
    /// 휠에 실리는 날짜 범위: 올해 앞뒤로 세 해
    private static let thisYear = cal.component(.year, from: Date())
    private static let first = cal.date(from: DateComponents(year: thisYear - 3, month: 1, day: 1)) ?? Date()
    private static let days = (cal.dateComponents([.day], from: first, to: cal.date(from: DateComponents(year: thisYear + 4, month: 1, day: 1)) ?? first).day ?? 2557)

    private static func wall(_ day: Int) -> WallTime {
        let d = cal.date(byAdding: .day, value: day, to: first) ?? first
        let c = cal.dateComponents([.year, .month, .day], from: d)
        return WallTime(y: c.year ?? thisYear, m: c.month ?? 1, d: c.day ?? 1, h: 0, mi: 0)
    }

    private static func day(_ w: WallTime) -> Int {
        let d = cal.date(from: DateComponents(year: w.y, month: w.m, day: w.d)) ?? first
        return min(max(0, cal.dateComponents([.day], from: first, to: d).day ?? 0), days - 1)
    }

    var body: some View {
        HStack(spacing: 0) {
            Wheel(count: Self.days, index: Binding(get: { Self.day(value) }, set: { i in
                let w = Self.wall(i)
                value = WallTime(y: w.y, m: w.m, d: w.d, h: value.h, mi: value.mi)
            }), label: { i in
                let w = Self.wall(i)
                let year = w.y == Self.thisYear ? "" : "\(w.y % 100)년 "
                return "\(year)\(w.m)월 \(w.d)일 (\(TimeCalc.weekday(w)))"
            }, alignment: .trailing)
            .frame(maxWidth: .infinity)
            .padding(.trailing, 18)
            Wheel(count: 24, index: Binding(get: { value.h }, set: { value.h = $0 }), label: { TimeCalc.pad($0) })
                .frame(width: 52)
            Text(":").ui(19, 24, .semibold, .ink)
            Wheel(count: 60, index: Binding(get: { value.mi }, set: { value.mi = $0 }), label: { TimeCalc.pad($0) })
                .frame(width: 52)
        }
        .padding(.horizontal, 22)
        // 가운데 칸이 지금 고른 값이다
        .background { RoundedRectangle(cornerRadius: 10, style: .continuous).fill(Color.appBg).frame(height: Wheel.row).padding(.horizontal, 10) }
        .padding(.vertical, 4)
        .background(RoundedRectangle(cornerRadius: 18, style: .continuous).fill(Color.field))
    }
}
