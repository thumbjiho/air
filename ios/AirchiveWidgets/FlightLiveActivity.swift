import ActivityKit
import SwiftUI
import WidgetKit

/// 비행 중 잠금 화면과 다이내믹 아일랜드에 뜨는 라이브 액티비티
struct FlightLiveActivity: Widget {
    var body: some WidgetConfiguration {
        ActivityConfiguration(for: FlightActivityAttributes.self) { context in
            LockScreenView(attr: context.attributes, state: context.state)
                .activityBackgroundTint(Color.black.opacity(0.82))
                .activitySystemActionForegroundColor(.white)
        } dynamicIsland: { context in
            let a = context.attributes, s = context.state
            return DynamicIsland {
                DynamicIslandExpandedRegion(.leading) {
                    VStack(alignment: .leading, spacing: 0) {
                        Text(a.fromCode).font(.system(size: 26, weight: .bold)).foregroundStyle(.white).lineLimit(1)
                        Text(a.depTime).font(.system(size: 13, weight: .medium)).monospacedDigit().foregroundStyle(.white.opacity(0.6))
                    }
                    .padding(.leading, 6)
                }
                DynamicIslandExpandedRegion(.trailing) {
                    VStack(alignment: .trailing, spacing: 0) {
                        Text(a.toCode).font(.system(size: 26, weight: .bold)).foregroundStyle(.white).lineLimit(1)
                        Text(a.arrTime).font(.system(size: 13, weight: .medium)).monospacedDigit().foregroundStyle(.white.opacity(0.6))
                    }
                    .padding(.trailing, 6)
                }
                DynamicIslandExpandedRegion(.center) {
                    VStack(spacing: 0) {
                        RemainingText(state: s, size: 20)
                        Text(s.arrived ? "도착" : a.diffText).font(.system(size: 12, weight: .medium)).foregroundStyle(.white.opacity(0.6)).lineLimit(1)
                    }
                    // 타이머 글자는 남은 폭을 다 차지해 양옆 공항 코드를 밀어내므로 폭을 묶어 둔다
                    .frame(maxWidth: 110)
                }
                DynamicIslandExpandedRegion(.bottom) {
                    FlightBar(state: s).padding(.horizontal, 6).padding(.top, 4)
                }
            } compactLeading: {
                HStack(spacing: 5) {
                    PlaneShape(scale: 0.62).fill(.white).frame(width: 15, height: 13)
                    Text(a.toCode).font(.system(size: 13, weight: .semibold)).foregroundStyle(.white)
                }
            } compactTrailing: {
                RemainingText(state: s, size: 13).frame(maxWidth: 56, alignment: .trailing)
            } minimal: {
                PlaneShape(scale: 0.62).fill(.white).frame(width: 15, height: 13)
            }
        }
    }
}

/// 남은 시간. 재생 중에는 시스템이 스스로 줄여 나가고, 멈춰 있으면 그 순간의 값을 보여 준다
private struct RemainingText: View {
    let state: FlightActivityAttributes.ContentState
    let size: CGFloat

    private var still: String {
        let h = state.remaining / 3600, m = state.remaining % 3600 / 60, s = state.remaining % 60
        func pad(_ n: Int) -> String { n < 10 ? "0\(n)" : "\(n)" }
        return h > 0 ? "\(h):\(pad(m)):\(pad(s))" : "\(m):\(pad(s))"
    }

    var body: some View {
        Group {
            if state.arrived {
                Text("도착")
            } else if state.playing, state.arrival > Date() {
                Text(timerInterval: Date()...state.arrival, countsDown: true)
            } else {
                Text(still)
            }
        }
        .font(.system(size: size, weight: .semibold))
        .monospacedDigit()
        .foregroundStyle(.white)
        .multilineTextAlignment(.center)
        .lineLimit(1)
    }
}

/// 출발에서 도착까지의 진행 막대
private struct FlightBar: View {
    let state: FlightActivityAttributes.ContentState

    var body: some View {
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

private struct LockScreenView: View {
    let attr: FlightActivityAttributes
    let state: FlightActivityAttributes.ContentState

    var body: some View {
        VStack(spacing: 10) {
            HStack(alignment: .firstTextBaseline) {
                VStack(alignment: .leading, spacing: 0) {
                    Text(attr.fromCode).font(.system(size: 28, weight: .bold)).foregroundStyle(.white)
                    Text("\(attr.depDate) \(attr.depTime)").font(.system(size: 12, weight: .medium)).monospacedDigit().foregroundStyle(.white.opacity(0.6))
                }
                Spacer(minLength: 8)
                VStack(spacing: 0) {
                    RemainingText(state: state, size: 22)
                    Text(attr.flightNo.isEmpty ? attr.durationText : "\(attr.flightNo) · \(attr.durationText)")
                        .font(.system(size: 12, weight: .medium)).foregroundStyle(.white.opacity(0.6)).lineLimit(1)
                }
                Spacer(minLength: 8)
                VStack(alignment: .trailing, spacing: 0) {
                    Text(attr.toCode).font(.system(size: 28, weight: .bold)).foregroundStyle(.white)
                    Text("\(attr.arrDate) \(attr.arrTime)").font(.system(size: 12, weight: .medium)).monospacedDigit().foregroundStyle(.white.opacity(0.6))
                }
            }
            FlightBar(state: state)
        }
        .padding(.horizontal, 18)
        .padding(.vertical, 14)
    }
}
