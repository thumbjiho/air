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
            depDate: d.dateLong, arrDate: a.dateLong, depTime: d.hm, arrTime: a.hm)
        current = try? Activity.request(attributes: attr, content: .init(state: state, staleDate: nil))
    }

    static func update(_ state: FlightActivityAttributes.ContentState) {
        guard let current else { return }
        Task { await current.update(.init(state: state, staleDate: nil)) }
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
