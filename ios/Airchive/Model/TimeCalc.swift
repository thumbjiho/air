import Foundation

/// 한 시간대에서 본 날짜와 시각
struct ClockParts: Equatable {
    var y: Int
    var m: Int
    var d: Int
    var h: Int
    var mi: Int

    var hm: String { "\(TimeCalc.pad(h)):\(TimeCalc.pad(mi))" }
    var dateLong: String { "\(m)월 \(d)일" }
    /// 10:00 AM 꼴
    var ampm: String { "\(h % 12 == 0 ? 12 : h % 12):\(TimeCalc.pad(mi)) \(h < 12 ? "AM" : "PM")" }
    var wall: WallTime { WallTime(y: y, m: m, d: d, h: h, mi: mi) }
}

/// 출발과 도착 순간(UTC 밀리초)과 비행시간(분)
struct FlightTime: Equatable {
    var dep: Int
    var arr: Int
    var min: Int
}

struct FlightError: Error, Equatable {
    var message: String
}

/// IANA 시간대 계산. 현지 시각과 UTC 사이를 오가고, 비행의 출발·도착 순간을 구한다
enum TimeCalc {
    static func pad(_ n: Int) -> String { n < 10 ? "0\(n)" : "\(n)" }

    private static var zones: [String: TimeZone] = [:]
    private static var calendars: [String: Calendar] = [:]

    static func zone(_ id: String) -> TimeZone? {
        if let z = zones[id] { return z }
        // 약어("KST" 같은 것)는 받지 않고 지역 이름만 받는다
        guard id.contains("/") || id == "UTC", let z = TimeZone(identifier: id) else { return nil }
        zones[id] = z
        return z
    }

    private static func calendar(_ id: String) -> Calendar? {
        if let c = calendars[id] { return c }
        guard let z = zone(id) else { return nil }
        var c = Calendar(identifier: .gregorian)
        c.timeZone = z
        calendars[id] = c
        return c
    }

    static func parts(_ utc: Int, _ tz: String) -> ClockParts {
        guard let cal = calendar(tz) else { return ClockParts(y: 1970, m: 1, d: 1, h: 0, mi: 0) }
        let c = cal.dateComponents([.year, .month, .day, .hour, .minute], from: Date(timeIntervalSince1970: Double(utc) / 1000))
        return ClockParts(y: c.year ?? 1970, m: c.month ?? 1, d: c.day ?? 1, h: c.hour ?? 0, mi: c.minute ?? 0)
    }

    /// 그 순간에 시간대가 UTC보다 얼마나 앞서는지(밀리초)
    static func offset(_ utc: Int, _ tz: String) -> Int {
        guard let z = zone(tz) else { return 0 }
        return z.secondsFromGMT(for: Date(timeIntervalSince1970: Double(utc) / 1000)) * 1000
    }

    private static let utcCalendar: Calendar = {
        var c = Calendar(identifier: .gregorian)
        c.timeZone = TimeZone(identifier: "UTC")!
        return c
    }()

    static func utcMillis(_ w: WallTime) -> Int {
        let d = utcCalendar.date(from: DateComponents(year: w.y, month: w.m, day: w.d, hour: w.h, minute: w.mi)) ?? Date(timeIntervalSince1970: 0)
        return Int((d.timeIntervalSince1970 * 1000).rounded())
    }

    /// 현지 벽시계 시각을 UTC 순간으로 바꾼다. 서머타임 경계에서도 두 번 어림해 맞춘다
    static func toUtc(_ local: WallTime, _ tz: String) -> Int {
        let guess = utcMillis(local)
        let u = guess - offset(guess, tz)
        return guess - offset(u, tz)
    }

    static func weekday(_ w: WallTime) -> String {
        let n = utcCalendar.component(.weekday, from: Date(timeIntervalSince1970: Double(utcMillis(w)) / 1000))
        return ["일", "월", "화", "수", "목", "금", "토"][(n - 1) % 7]
    }

    static func daysInMonth(y: Int, m: Int) -> Int {
        let d = utcCalendar.date(from: DateComponents(year: y, month: m, day: 1)) ?? Date()
        return utcCalendar.range(of: .day, in: .month, for: d)?.count ?? 30
    }

    /// 그 달 1일의 요일(일요일 0)
    static func firstWeekday(y: Int, m: Int) -> Int {
        let d = utcCalendar.date(from: DateComponents(year: y, month: m, day: 1)) ?? Date()
        return (utcCalendar.component(.weekday, from: d) - 1) % 7
    }

    static func spanText(_ min: Int) -> String {
        let h = min / 60, m = min % 60
        let s = [h > 0 ? "\(h)시간" : "", m > 0 ? "\(m)분" : ""].filter { !$0.isEmpty }.joined(separator: " ")
        return s.isEmpty ? "0분" : s
    }

    static func compute(_ f: Flight) throws -> FlightTime {
        guard !f.from.tz.isEmpty, !f.to.tz.isEmpty else { throw FlightError(message: "공항 코드를 입력해 주세요.") }
        guard zone(f.from.tz) != nil, zone(f.to.tz) != nil else { throw FlightError(message: "타임존을 확인해 주세요.") }
        let dep = toUtc(f.dep, f.from.tz)
        let arr: Int
        if f.mode == .arr {
            guard let a = f.arr else { throw FlightError(message: "일시를 입력해 주세요.") }
            arr = toUtc(a, f.to.tz)
        } else {
            arr = dep + (f.durH * 60 + f.durM) * 60000
        }
        guard arr > dep else { throw FlightError(message: f.mode == .arr ? "도착이 출발보다 빠릅니다." : "비행시간을 입력해 주세요.") }
        guard arr - dep <= 30 * 3_600_000 else { throw FlightError(message: "비행시간이 너무 깁니다.") }
        return FlightTime(dep: dep, arr: arr, min: Int((Double(arr - dep) / 60000).rounded()))
    }

    static func ready(_ f: Flight) -> Bool { (try? compute(f)) != nil }

    struct Tick {
        var t: Int
        var h: Int
        var mi: Int
    }

    /// 기내에서 지나가는 정시들. every분 단위로 고른다
    static func ticks(dep: Int, arr: Int, tz: String, every: Int = 60) -> [Tick] {
        var out: [Tick] = []
        let q = 15 * 60000
        var t = Int((Double(dep) / Double(q)).rounded(.down)) * q + q
        while t < arr {
            let p = parts(t, tz)
            if p.mi % every == 0 { out.append(Tick(t: t, h: p.h, mi: p.mi)) }
            t += q
        }
        return out
    }

    /// 숫자만 쓰는 시차: +9:00, −14:00
    static func diffShort(_ f: Flight, _ time: FlightTime) -> String {
        let diff = Int((Double(offset(time.dep, f.to.tz) - offset(time.dep, f.from.tz)) / 60000).rounded()), a = abs(diff)
        return "\(diff > 0 ? "+" : diff < 0 ? "\u{2212}" : "\u{00B1}")\(a / 60):\(pad(a % 60))"
    }

    /// 시차: 도착지가 출발지보다 빠르면 +, 느리면 −
    static func diffLabel(_ f: Flight, _ time: FlightTime) -> String {
        let diff = Int((Double(offset(time.dep, f.to.tz) - offset(time.dep, f.from.tz)) / 60000).rounded()), a = abs(diff)
        if diff == 0 { return "시차 없음" }
        return "시차 (\(diff > 0 ? "+" : "\u{2212}")\(a / 60)\(a % 60 > 0 ? ":" + pad(a % 60) : ""))"
    }

    /// 비행시간 ↔ 도착 일시: 기준이 아닌 쪽을 지금 값으로 채운다. 계산할 수 없으면 그대로 둔다
    static func syncTimes(_ f: inout Flight) {
        if f.mode == .dur {
            var g = f
            g.mode = .dur
            if let t = try? compute(g) { f.arr = parts(t.arr, f.to.tz).wall }
        } else if let t = try? compute(f) {
            f.durH = t.min / 60
            f.durM = t.min % 60
        }
    }
}
