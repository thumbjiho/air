import ActivityKit
import Foundation

/// 비행 중 잠금 화면과 다이내믹 아일랜드에 띄우는 라이브 액티비티를 시작하고, 고치고, 끝낸다
enum FlightActivity {
    private static var current: Activity<FlightActivityAttributes>?

    static func start(_ f: Flight, _ t: FlightTime, state: FlightActivityAttributes.ContentState) {
        end()
        guard ActivityAuthorizationInfo().areActivitiesEnabled else { return }
        let d = TimeCalc.parts(t.dep, f.from.tz), a = TimeCalc.parts(t.arr, f.to.tz)
        let attr = FlightActivityAttributes(
            fromCode: f.from.code.uppercased(), toCode: f.to.code.uppercased(), flightNo: f.no.uppercased(),
            durationText: TimeCalc.spanText(t.min), diffText: TimeCalc.diffLabel(f, t),
            depDate: d.dateLong, arrDate: a.dateLong, depTime: d.hm, arrTime: a.hm, rows: clockRows(f, t))
        current = try? Activity.request(attributes: attr, content: .init(state: state, staleDate: stale(state)))
    }

    /// 접힌 아일랜드는 한 시간 넘게 남으면 시:분, 그 밑으로는 분:초로 적는다. 그 경계에서 시스템이 다시 그리도록 이때를 낡는 시각으로 건다
    private static func stale(_ s: FlightActivityAttributes.ContentState) -> Date? {
        let hour = s.arrival.addingTimeInterval(-3600)
        return s.playing && !s.arrived && hour > Date() ? hour : nil
    }

    /// 웹의 라이브 액티비티 카드(card.js liveCard, drawTicks, drawEnds)와 같은 두 줄 시계. 카드(371pt) 좌표로 자리를 잡는다.
    /// 위 줄은 출발지 시각, 아래 줄은 도착지 시각. 탑승권에 찍히는 쪽 끝이 가장 진하고 반대쪽으로 갈수록 옅어진다
    private static func clockRows(_ f: Flight, _ t: FlightTime) -> [FlightActivityAttributes.ClockRow] {
        let L = 16.0, R = 371.0 - 16, x0 = L + 60, x1 = R - 60, minGap = 24.0, edge = 6.0, faint = 0.25
        let lb = L + 36, rb = R - 36, half = 7.0   // half: 12pt "00" 너비의 반
        let span = Double(max(1, t.arr - t.dep))
        func X(_ ms: Int) -> Double { x0 + Double(ms - t.dep) / span * (x1 - x0) }
        let perHour = (x1 - x0) / (Double(max(1, t.min)) / 60)
        let step = max(1, Int((minGap / perHour).rounded(.up)))
        return [(f.from.tz, true), (f.to.tz, false)].map { tz, fromStart in
            func fade(_ x: Double) -> Double { let k = (x - x0) / (x1 - x0); return 1 - (1 - faint) * (fromStart ? k : 1 - k) }
            let all = TimeCalc.ticks(dep: t.dep, arr: t.arr, tz: tz)
            let first = all.first?.t ?? 0
            let shown = all.filter { k in
                let x = X(k.t)
                return x - x0 >= edge && x1 - x >= edge && Int((Double(k.t - first) / 3_600_000).rounded()) % step == 0
            }
            var midnights = all.filter { $0.h == 0 }.map(\.t)
            let end = TimeCalc.parts(t.arr, tz)
            if end.h == 0 && end.mi == 0 { midnights.append(t.arr) }
            let dots = midnights.map { m -> FlightActivityAttributes.ClockRow.Dot in
                let before = shown.last { $0.t < m }, after = shown.first { $0.t >= m }
                let a = before.map { X($0.t) + half } ?? lb, b = after.map { X($0.t) - half } ?? rb
                let mx = (a + b) / 2
                return .init(x: mx, alpha: min(1, max(faint, fade(mx))))
            }
            return .init(ticks: shown.map { .init(x: X($0.t), text: TimeCalc.pad($0.h), alpha: fade(X($0.t))) },
                         dots: dots, start: TimeCalc.parts(t.dep, tz).hm, end: end.hm)
        }
    }

    static func update(_ state: FlightActivityAttributes.ContentState) {
        guard let current else { return }
        Task { await current.update(.init(state: state, staleDate: stale(state))) }
    }

    /// 앱이 비행 중에 꺼졌다 다시 켜지면 붙잡고 있던 액티비티를 잃는다. 남은 것은 모두 내린다
    static func endOrphans() {
        guard current == nil else { return }
        for a in Activity<FlightActivityAttributes>.activities {
            Task { await a.end(nil, dismissalPolicy: .immediate) }
        }
    }

    static func end() {
        guard let a = current else { return }
        current = nil
        Task { await a.end(nil, dismissalPolicy: .immediate) }
    }
}
