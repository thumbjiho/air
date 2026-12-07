import SwiftUI
import UIKit

/// 뒤집어 둔 카드의 상태: 반 바퀴 돈 방향(180 또는 -180)
typealias FlipTurn = Double

enum ListMode: String, Codable { case carousel, grid }
enum Seat: String, Codable { case left, right }

/// 티켓과 설정을 기기 안에 보관한다. 서버로 보내지 않는다
@Observable
final class Store {
    static let maxTickets = 20

    var flights: [Flight] = [] { didSet { save() } }
    /// 내 티켓에서 뒤집어 둔 카드. 티켓 id → 돈 방향
    var flips: [String: FlipTurn] = [:] { didSet { save() } }
    var listMode: ListMode = .carousel { didSet { save() } }
    var seat: Seat = .left { didSet { save() } }
    var lightsOff = false { didSet { save() } }
    var noiseOn = false { didSet { save() } }
    /// 기기를 기울이면 티켓이 따라 기우는지
    var tiltOn = true { didSet { save() } }

    private struct Saved: Codable {
        var flights: [Flight]
        var flips: [String: FlipTurn]
        var listMode: ListMode
        var seat: Seat
        var lightsOff: Bool
        var noiseOn: Bool
        /// 나중에 더한 설정이라 예전 파일에는 없다
        var tiltOn: Bool?
    }

    @ObservationIgnored private var loading = false
    @ObservationIgnored private var photos: [String: UIImage] = [:]

    private static var folder: URL {
        let base = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask)[0].appendingPathComponent("Airchive", isDirectory: true)
        try? FileManager.default.createDirectory(at: base.appendingPathComponent("photos", isDirectory: true), withIntermediateDirectories: true)
        return base
    }
    private static var file: URL { folder.appendingPathComponent("tickets.json") }
    private static func photoFile(_ id: String) -> URL { folder.appendingPathComponent("photos/\(id).jpg") }

    init() {
        loading = true
        if let data = try? Data(contentsOf: Self.file), let s = try? JSONDecoder().decode(Saved.self, from: data) {
            flights = s.flights; flips = s.flips; listMode = s.listMode; seat = s.seat; lightsOff = s.lightsOff; noiseOn = s.noiseOn; tiltOn = s.tiltOn ?? true
        }
        loading = false
        // 티켓이 가리키지 않는 사진은 지운다
        let used = Set(flights.compactMap { $0.photo?.id })
        let dir = Self.folder.appendingPathComponent("photos")
        for name in (try? FileManager.default.contentsOfDirectory(atPath: dir.path)) ?? [] where !used.contains((name as NSString).deletingPathExtension) {
            try? FileManager.default.removeItem(at: dir.appendingPathComponent(name))
        }
    }

    private func save() {
        guard !loading else { return }
        let s = Saved(flights: flights, flips: flips.filter { k, _ in flights.contains { $0.id == k } }, listMode: listMode, seat: seat, lightsOff: lightsOff, noiseOn: noiseOn, tiltOn: tiltOn)
        if let data = try? JSONEncoder().encode(s) { try? data.write(to: Self.file, options: .atomic) }
    }

    func flight(_ id: String?) -> Flight? { flights.first { $0.id == id } }

    func update(_ id: String, _ change: (inout Flight) -> Void) {
        guard let i = flights.firstIndex(where: { $0.id == id }) else { return }
        change(&flights[i])
    }

    /// 발권: 새 티켓이면 맨 뒤에 넣고, 있던 티켓이면 그 자리에서 바꾼다
    func issue(_ f: Flight) {
        var g = f
        g.kept = false
        if let i = flights.firstIndex(where: { $0.id == f.id }) { flights[i] = g } else { flights.append(g) }
        flips[f.id] = nil
    }

    func remove(_ id: String) {
        if let p = flight(id)?.photo { dropPhoto(p.id) }
        flights.removeAll { $0.id == id }
        flips[id] = nil
    }

    func removeAll() {
        for f in flights { if let p = f.photo { dropPhoto(p.id) } }
        flights = []
        flips = [:]
    }

    // MARK: 사진

    func photo(_ id: String?) -> UIImage? {
        guard let id else { return nil }
        if let hit = photos[id] { return hit }
        guard let img = UIImage(contentsOfFile: Self.photoFile(id).path) else { return nil }
        photos[id] = img
        return img
    }

    /// 고른 사진을 긴 변 1400px 이하의 JPEG로 줄여 보관하고, 티켓 뒷면에 놓일 자리를 정한다
    func attachPhoto(_ image: UIImage, to id: String) -> PhotoPlace? {
        let k = min(1, 1400 / max(image.size.width * image.scale, image.size.height * image.scale))
        let px = CGSize(width: (image.size.width * image.scale * k).rounded(), height: (image.size.height * image.scale * k).rounded())
        let fmt = UIGraphicsImageRendererFormat()
        fmt.scale = 1
        fmt.opaque = true
        let small = UIGraphicsImageRenderer(size: px, format: fmt).image { _ in image.draw(in: CGRect(origin: .zero, size: px)) }
        let pid = Flight.newID()
        guard let data = small.jpegData(compressionQuality: 0.86), (try? data.write(to: Self.photoFile(pid), options: .atomic)) != nil else { return nil }
        photos[pid] = small
        return KeptRenderer.place(id: pid, iw: px.width, ih: px.height)
    }

    func dropPhoto(_ id: String) {
        photos[id] = nil
        try? FileManager.default.removeItem(at: Self.photoFile(id))
    }

    // MARK: 무작위 티켓

    private static let airlines = [("KE", "대한항공"), ("OZ", "아시아나항공"), ("7C", "제주항공"), ("JL", "일본항공"), ("SQ", "싱가포르항공"),
                                   ("QF", "콴타스"), ("UA", "유나이티드항공"), ("QR", "카타르항공"), ("LH", "루프트한자"), ("AF", "에어프랑스")]

    /// 탈 비행기가 없어도 써 볼 수 있게, 그럴듯한 항공편과 꾸밈을 한 번에 채운다
    static func randomize(_ f: inout Flight) {
        let from = Airports.codes.randomElement() ?? "ICN"
        var to = Airports.codes.randomElement() ?? "JFK"
        while to == from { to = Airports.codes.randomElement() ?? "JFK" }
        let (al, name) = airlines.randomElement() ?? ("KE", "대한항공")
        let day = Calendar(identifier: .gregorian).date(byAdding: .day, value: Int.random(in: 0..<60), to: Date()) ?? Date()
        let c = Calendar(identifier: .gregorian).dateComponents([.year, .month, .day], from: day)
        // 비행시간은 두 공항 사이 거리로 어림한다: 시속 850km에 뜨고 내리는 30분을 더하고 5분 단위로 맞춘다
        let km = Airports.distanceKm(from, to) ?? 3000
        let min = Swift.min(24 * 60, max(45, Int(((km / 850 * 60 + 30) / 5).rounded()) * 5))
        f.no = "\(al)\(Int.random(in: 100..<1000))"
        f.airline = name
        f.from = Airports.airport(from)
        f.to = Airports.airport(to)
        f.dep = WallTime(y: c.year ?? 2026, m: c.month ?? 1, d: c.day ?? 1, h: Int.random(in: 0..<24), mi: Int.random(in: 0..<12) * 5)
        f.mode = .dur
        f.durH = min / 60
        f.durM = min % 60
        f.arr = nil
        f.color = TicketColor.allCases.randomElement() ?? .light
        f.pattern = TicketPattern.allCases.randomElement() ?? .none
        f.gloss = Double.random(in: 0..<1) < 0.4
        f.font = TicketFont.allCases.randomElement() ?? .system
        f.fontScope = .title
        f.corner = TicketCorner.allCases.randomElement() ?? .soft
        TimeCalc.syncTimes(&f)
    }
}
