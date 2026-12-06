import Foundation

struct Airport: Codable, Equatable, Hashable {
    var code = ""
    var city = ""
    var name = ""
    var tz = ""

    /// 도시와 공항 이름을 이어 쓴 것. 예: "서울 인천"
    var place: String { [city, name].filter { !$0.isEmpty }.joined(separator: " ") }
}

/// 현지 벽시계 시각. 시간대는 공항이 정한다
struct WallTime: Codable, Equatable, Hashable {
    var y: Int
    var m: Int
    var d: Int
    var h: Int
    var mi: Int

    static func today(hour: Int = 10) -> WallTime {
        let c = Calendar(identifier: .gregorian).dateComponents([.year, .month, .day], from: Date())
        return WallTime(y: c.year ?? 2026, m: c.month ?? 1, d: c.day ?? 1, h: hour, mi: 0)
    }
}

enum TicketColor: String, Codable, CaseIterable { case light, dark, blue, yellow, pink, red, green, orange }

enum TicketPattern: String, Codable, CaseIterable {
    case none, dots, lines, grid, waves
    var label: String {
        switch self {
        case .none: return "없음"
        case .dots: return "점"
        case .lines: return "빗금"
        case .grid: return "모눈"
        case .waves: return "물결"
        }
    }
}

enum TicketFont: String, Codable, CaseIterable {
    case system, rounded, futura, didot, typer, din, marker, mono
    var label: String {
        switch self {
        case .system: return "기본"
        case .rounded: return "둥근"
        case .futura: return "기하"
        case .didot: return "패션"
        case .typer: return "타자기"
        case .din: return "산업"
        case .marker: return "손글씨"
        case .mono: return "터미널"
        }
    }
}

enum FontScope: String, Codable, CaseIterable { case title, all }

enum TicketCorner: String, Codable, CaseIterable {
    case sharp, soft, round, pill
    var label: String {
        switch self {
        case .sharp: return "각지게"
        case .soft: return "기본"
        case .round: return "둥글게"
        case .pill: return "아주 둥글게"
        }
    }
    var radius: CGFloat {
        switch self {
        case .sharp: return 2
        case .soft: return 10
        case .round: return 20
        case .pill: return 30
        }
    }
}

enum ArrivalMode: String, Codable { case dur, arr }

/// 보관한 티켓 뒷면에 끼운 사진이 놓인 자리. 그림 파일은 따로 두고 여기에는 자리만 적는다
struct PhotoPlace: Codable, Equatable, Hashable {
    var id: String
    var iw: Double
    var ih: Double
    var cx: Double
    var cy: Double
    var w: Double
    var h: Double
    var b: Double
    var rot: Double
    var clip: Double
    var tint: Int
}

struct Flight: Codable, Identifiable, Equatable, Hashable {
    var id: String = Flight.newID()
    var no = ""
    var airline = ""
    var from = Airport()
    var to = Airport()
    var dep = WallTime.today()
    var arr: WallTime?
    var mode: ArrivalMode = .dur
    var durH = 2
    var durM = 0
    var color: TicketColor = .light
    var pattern: TicketPattern = .none
    var gloss = false
    var font: TicketFont = .system
    var fontScope: FontScope = .title
    var corner: TicketCorner = .soft
    /// 다녀온 뒤 위 조각만 남겨 보관한 티켓
    var kept = false
    var photo: PhotoPlace?

    static func newID() -> String { String(UUID().uuidString.prefix(8)).lowercased() }

    var routeText: String {
        "\(from.code.isEmpty ? "?" : from.code.uppercased()) → \(to.code.isEmpty ? "?" : to.code.uppercased())"
    }
}
