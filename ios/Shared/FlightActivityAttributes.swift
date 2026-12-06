import ActivityKit
import Foundation

/// 비행 중 잠금 화면과 다이내믹 아일랜드에 띄우는 라이브 액티비티의 내용
struct FlightActivityAttributes: ActivityAttributes {
    struct ContentState: Codable, Hashable {
        /// 재생 중일 때: 지금 배속으로 도착하는 시각. 이 시각까지 타이머가 스스로 줄어든다
        var arrival: Date
        /// 재생 중일 때: 지금 배속으로 거슬러 올라간 출발 시각. 진행 막대가 이 구간을 스스로 채운다
        var departure: Date
        /// 멈춰 있을 때 보여 줄 남은 시간(초)과 진행률
        var remaining: Int
        var progress: Double
        var playing: Bool
        var arrived: Bool
    }

    var fromCode: String
    var toCode: String
    var flightNo: String
    var durationText: String
    var diffText: String
    var depDate: String
    var arrDate: String
    var depTime: String
    var arrTime: String
}
