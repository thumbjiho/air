import Foundation

/// 공항 목록, 좌표, 검색
enum Airports {
    private static let raw = """
    ICN|서울|인천|Asia/Seoul|37.46|126.44|Seoul Incheon
    GMP|서울|김포|Asia/Seoul|37.56|126.79|Seoul Gimpo
    PUS|부산|김해|Asia/Seoul|35.18|128.94|Busan Gimhae
    CJU|제주||Asia/Seoul|33.51|126.49|Jeju
    NRT|도쿄|나리타|Asia/Tokyo|35.77|140.39|Tokyo Narita
    HND|도쿄|하네다|Asia/Tokyo|35.55|139.78|Tokyo Haneda
    KIX|오사카|간사이|Asia/Tokyo|34.43|135.24|Osaka Kansai
    FUK|후쿠오카||Asia/Tokyo|33.59|130.45|Fukuoka
    CTS|삿포로|신치토세|Asia/Tokyo|42.78|141.69|Sapporo New Chitose
    OKA|오키나와|나하|Asia/Tokyo|26.20|127.65|Okinawa Naha
    PEK|베이징|서우두|Asia/Shanghai|40.08|116.58|Beijing Capital
    PVG|상하이|푸둥|Asia/Shanghai|31.14|121.81|Shanghai Pudong
    HKG|홍콩||Asia/Hong_Kong|22.31|113.91|Hong Kong
    TPE|타이베이|타오위안|Asia/Taipei|25.08|121.23|Taipei Taoyuan
    ULN|울란바토르||Asia/Ulaanbaatar|47.65|106.82|Ulaanbaatar
    BKK|방콕|수완나품|Asia/Bangkok|13.69|100.75|Bangkok Suvarnabhumi
    SGN|호찌민|떤선녓|Asia/Ho_Chi_Minh|10.82|106.65|Ho Chi Minh City
    HAN|하노이|노이바이|Asia/Ho_Chi_Minh|21.22|105.81|Hanoi Noi Bai
    DAD|다낭||Asia/Ho_Chi_Minh|16.04|108.20|Da Nang
    SIN|싱가포르|창이|Asia/Singapore|1.36|103.99|Singapore Changi
    KUL|쿠알라룸푸르||Asia/Kuala_Lumpur|2.75|101.71|Kuala Lumpur
    MNL|마닐라||Asia/Manila|14.51|121.02|Manila
    CEB|세부||Asia/Manila|10.31|123.98|Cebu
    DPS|발리|응우라라이|Asia/Makassar|-8.75|115.17|Bali Ngurah Rai
    CGK|자카르타||Asia/Jakarta|-6.13|106.66|Jakarta
    DEL|델리||Asia/Kolkata|28.56|77.10|Delhi
    BOM|뭄바이||Asia/Kolkata|19.09|72.87|Mumbai
    KTM|카트만두||Asia/Kathmandu|27.70|85.36|Kathmandu
    DXB|두바이||Asia/Dubai|25.25|55.36|Dubai
    DOH|도하||Asia/Qatar|25.27|51.61|Doha
    IST|이스탄불||Europe/Istanbul|41.26|28.74|Istanbul
    LHR|런던|히스로|Europe/London|51.47|-0.45|London Heathrow
    CDG|파리|샤를 드골|Europe/Paris|49.01|2.55|Paris Charles de Gaulle
    FRA|프랑크푸르트||Europe/Berlin|50.04|8.56|Frankfurt
    MUC|뮌헨||Europe/Berlin|48.35|11.79|Munich
    AMS|암스테르담|스키폴|Europe/Amsterdam|52.31|4.76|Amsterdam Schiphol
    FCO|로마|피우미치노|Europe/Rome|41.80|12.25|Rome Fiumicino
    MXP|밀라노|말펜사|Europe/Rome|45.63|8.72|Milan Malpensa
    BCN|바르셀로나||Europe/Madrid|41.30|2.08|Barcelona
    MAD|마드리드||Europe/Madrid|40.49|-3.57|Madrid
    ZRH|취리히||Europe/Zurich|47.46|8.55|Zurich
    VIE|빈||Europe/Vienna|48.11|16.57|Vienna
    PRG|프라하||Europe/Prague|50.10|14.26|Prague
    HEL|헬싱키||Europe/Helsinki|60.32|24.96|Helsinki
    JFK|뉴욕|존 F. 케네디|America/New_York|40.64|-73.78|New York JFK
    EWR|뉴욕|뉴어크|America/New_York|40.69|-74.17|New York Newark
    BOS|보스턴||America/New_York|42.36|-71.01|Boston
    IAD|워싱턴|덜레스|America/New_York|38.95|-77.46|Washington Dulles
    ATL|애틀랜타||America/New_York|33.64|-84.43|Atlanta
    YYZ|토론토||America/Toronto|43.68|-79.63|Toronto
    ORD|시카고|오헤어|America/Chicago|41.98|-87.90|Chicago O'Hare
    DFW|댈러스||America/Chicago|32.90|-97.04|Dallas
    MEX|멕시코시티||America/Mexico_City|19.44|-99.07|Mexico City
    LAX|로스앤젤레스||America/Los_Angeles|33.94|-118.41|Los Angeles
    SFO|샌프란시스코||America/Los_Angeles|37.62|-122.38|San Francisco
    SEA|시애틀||America/Los_Angeles|47.45|-122.31|Seattle
    LAS|라스베이거스||America/Los_Angeles|36.08|-115.15|Las Vegas
    YVR|밴쿠버||America/Vancouver|49.19|-123.18|Vancouver
    HNL|호놀룰루||Pacific/Honolulu|21.32|-157.92|Honolulu
    GRU|상파울루||America/Sao_Paulo|-23.43|-46.47|Sao Paulo
    SYD|시드니||Australia/Sydney|-33.94|151.18|Sydney
    MEL|멜버른||Australia/Melbourne|-37.67|144.84|Melbourne
    AKL|오클랜드||Pacific/Auckland|-37.01|174.79|Auckland
    GUM|괌||Pacific/Guam|13.48|144.80|Guam
    SPN|사이판||Pacific/Saipan|15.12|145.73|Saipan
    """

    struct Entry {
        let airport: Airport
        let lat: Double
        let lon: Double
        let english: String
    }

    static let all: [Entry] = raw.components(separatedBy: "\n").filter { !$0.isEmpty }.map { (line: String) -> Entry in
        let p: [String] = line.trimmingCharacters(in: .whitespaces).components(separatedBy: "|")
        return Entry(airport: Airport(code: p[0], city: p[1], name: p[2], tz: p[3]), lat: Double(p[4]) ?? 0, lon: Double(p[5]) ?? 0, english: p[6])
    }

    private static let byCode: [String: Entry] = Dictionary(uniqueKeysWithValues: all.map { ($0.airport.code, $0) })
    static let codes: [String] = all.map { $0.airport.code }
    static let popular = ["ICN", "GMP", "CJU", "NRT", "KIX", "BKK", "JFK", "LAX"]

    static func known(_ code: String) -> Airport? { byCode[code.uppercased()]?.airport }

    /// 목록에 있으면 그 공항을, 없으면 코드만 든 빈 공항을 돌려준다
    static func airport(_ code: String) -> Airport { known(code) ?? Airport(code: code) }

    static func coordinate(_ code: String) -> (lat: Double, lon: Double)? {
        byCode[code.uppercased()].map { ($0.lat, $0.lon) }
    }

    /// 코드, 도시, 공항 이름(한글·영문)으로 찾는다. 검색어가 없으면 모든 공항을 보여 준다
    static func find(_ query: String) -> [Airport] {
        let q = query.trimmingCharacters(in: .whitespaces)
        if q.isEmpty {
            // 자주 가는 공항을 먼저, 나머지는 코드의 알파벳 차례로
            let rest = all.map(\.airport).filter { !popular.contains($0.code) }.sorted { $0.code < $1.code }
            return popular.compactMap { known($0) } + rest
        }
        let up = q.uppercased(), low = q.lowercased()
        let ranked: [(Airport, Int)] = all.compactMap { e in
            let a = e.airport, ko = "\(a.city) \(a.name)", en = e.english.lowercased()
            let rank: Int
            if a.code == up { rank = 0 }
            else if a.code.hasPrefix(up) { rank = 1 }
            else if a.city.hasPrefix(q) { rank = 2 }
            else if en.hasPrefix(low) { rank = 3 }
            else if ko.contains(q) { rank = 4 }
            else if en.contains(low) { rank = 5 }
            else { return nil }
            return (a, rank)
        }
        // 같은 순위 안에서는 목록의 차례를 지킨다
        return ranked.enumerated().sorted { ($0.element.1, $0.offset) < ($1.element.1, $1.offset) }.map { $0.element.0 }
    }

    /// 두 공항 사이의 대권 거리(km). 좌표를 모르면 nil
    static func distanceKm(_ a: String, _ b: String) -> Double? {
        guard let A = coordinate(a), let B = coordinate(b) else { return nil }
        let rad = Double.pi / 180
        let s = pow(sin((B.lat - A.lat) * rad / 2), 2) + cos(A.lat * rad) * cos(B.lat * rad) * pow(sin((B.lon - A.lon) * rad / 2), 2)
        return 2 * 6371 * asin(sqrt(s))
    }
}
