#if canImport(UIKit)
import UIKit
#else
import Foundation
import CoreGraphics
#endif

struct GeoPoint { var lat: Double; var lon: Double }

/* 기내에서 본 창밖 풍경(cabin.js의 real 창 + photo 풍경을 옮긴 것).
   하늘은 실제 비행을 따른다: 대권 항로 위의 위치와 그 시각의 해 높이·방향으로 낮, 노을, 밤과 해가 보이는 쪽을 정한다. */
enum Cabin {
    /// 비행 상태: 고도(0 지상 ~ 1 순항), 눈에 보이는 지평선 위로 해가 떠 있는 정도(e, 도), 해가 기수에서 어느 쪽인지(rel, 오른쪽이 +)
    struct FlightState: Equatable { var high, climb, sink, e, rel: Double; var moving: Bool }

    private typealias V = SIMD3<Double>
    private struct Box { var x, y, w, h: Double }

    private static let rad = Double.pi / 180, deg = 180 / Double.pi
    private static func clamp(_ v: Double, _ a: Double = 0, _ b: Double = 1) -> Double { max(a, min(b, v)) }
    private static func smooth(_ v: Double) -> Double { let t = clamp(v); return t * t * (3 - 2 * t) }
    private static func mix(_ a: V, _ b: V, _ t: Double) -> V { a + (b - a) * t }
    private static func wrap(_ v: Double, _ span: Double) -> Double { (v.truncatingRemainder(dividingBy: span) + span).truncatingRemainder(dividingBy: span) }
    // 고정된 난수: 별과 구름의 자리가 그릴 때마다 같다
    private static func rnd(_ k: Double) -> Double { let x = sin(k * 127.1 + 311.7) * 43758.5453; return x - floor(x) }

    private static let srgb = CGColorSpace(name: CGColorSpace.sRGB) ?? CGColorSpaceCreateDeviceRGB()
    // 캔버스의 rgba(): 색 성분은 소수점 아래를 버린다
    private static func rgb(_ c: V, _ a: Double = 1) -> CGColor {
        let t = c.rounded(.towardZero) / 255
        return CGColor(colorSpace: srgb, components: [CGFloat(t.x), CGFloat(t.y), CGFloat(t.z), CGFloat(a)]) ?? CGColor(gray: 0, alpha: 0)
    }
    private static let white = V(255, 255, 255)

    // MARK: 비행 상태

    // 대권 항로 위의 점
    private static func along(_ a: GeoPoint, _ b: GeoPoint, _ f: Double) -> GeoPoint {
        let p1 = a.lat * rad, l1 = a.lon * rad, p2 = b.lat * rad, l2 = b.lon * rad
        let s1 = sin((p2 - p1) / 2), s2 = sin((l2 - l1) / 2)
        let d = 2 * asin(sqrt(s1 * s1 + cos(p1) * cos(p2) * s2 * s2))
        if d < 1e-6 { return GeoPoint(lat: a.lat, lon: a.lon) }
        let x = sin((1 - f) * d) / sin(d), y = sin(f * d) / sin(d)
        let X = x * cos(p1) * cos(l1) + y * cos(p2) * cos(l2)
        let Y = x * cos(p1) * sin(l1) + y * cos(p2) * sin(l2)
        let Z = x * sin(p1) + y * sin(p2)
        return GeoPoint(lat: atan2(Z, hypot(X, Y)) * deg, lon: atan2(Y, X) * deg)
    }
    // 해의 높이와 방위 (NOAA 간이식). t는 UTC epoch 밀리초
    private static func sun(_ t: Double, _ lat: Double, _ lon: Double) -> (alt: Double, az: Double) {
        let n = t / 86400000 + 2440587.5 - 2451545.0
        let L = (280.460 + 0.9856474 * n).truncatingRemainder(dividingBy: 360)
        let g = (357.528 + 0.9856003 * n).truncatingRemainder(dividingBy: 360) * rad
        let lam = (L + 1.915 * sin(g) + 0.020 * sin(2 * g)) * rad, eps = (23.439 - 0.0000004 * n) * rad
        let ra = atan2(cos(eps) * sin(lam), cos(lam)), dec = asin(sin(eps) * sin(lam))
        let gmst = (18.697374558 + 24.06570982441908 * n).truncatingRemainder(dividingBy: 24)
        let ha = (gmst * 15 + lon) * rad - ra, p = lat * rad
        let alt = asin(sin(p) * sin(dec) + cos(p) * cos(dec) * cos(ha))
        let az = atan2(-sin(ha), tan(dec) * cos(p) - sin(p) * cos(ha))
        return (alt * deg, (az * deg + 360).truncatingRemainder(dividingBy: 360))
    }
    private static func bearing(_ a: GeoPoint, _ b: GeoPoint) -> Double {
        let y = sin((b.lon - a.lon) * rad) * cos(b.lat * rad)
        let x = cos(a.lat * rad) * sin(b.lat * rad) - sin(a.lat * rad) * cos(b.lat * rad) * cos((b.lon - a.lon) * rad)
        return (atan2(y, x) * deg + 360).truncatingRemainder(dividingBy: 360)
    }

    /// dep, arr: UTC epoch 밀리초. p: 0...1 진행률
    static func state(from: GeoPoint, to: GeoPoint, dep: Double, arr: Double, p: Double) -> FlightState {
        let time = dep + (arr - dep) * p
        let pos = along(from, to, p), next = along(from, to, min(1, p + 0.002)), prev = along(from, to, max(0, p - 0.002))
        var head = p < 0.998 ? bearing(pos, next) : bearing(prev, pos)
        if head == 0 || head.isNaN { head = 90 }
        let s = sun(time, pos.lat, pos.lon)
        let mins = (arr - dep) / 60000, up = smooth(p * mins / 16), down = smooth((1 - p) * mins / 22), high = min(up, down)
        return FlightState(
            high: high,
            climb: p > 0 && up < 1 ? sin(up * .pi) : 0,
            sink: p < 1 && down < 1 && up >= 1 ? sin(down * .pi) : 0,
            e: s.alt + 0.8 + 3.4 * high,
            rel: (s.az - head + 540).truncatingRemainder(dividingBy: 360) - 180,
            moving: p > 0 && p < 1)
    }

    // MARK: 하늘색

    // 해 높이에 따른 하늘색: 위, 가운데, 지평선
    private static let SKY: [(e: Double, top: V, mid: V, hor: V)] = [
        (-16, V(5, 7, 15), V(9, 14, 34), V(20, 28, 58)),
        (-7, V(14, 22, 54), V(52, 50, 100), V(150, 84, 108)),
        (-1.5, V(38, 58, 118), V(214, 122, 100), V(255, 174, 96)),
        (3, V(52, 100, 180), V(236, 186, 150), V(255, 220, 168)),
        (14, V(44, 108, 208), V(122, 178, 238), V(218, 234, 250)),
    ]
    private static func skyAt(_ e: Double) -> (top: V, mid: V, hor: V) {
        if e <= SKY[0].e { return (SKY[0].top, SKY[0].mid, SKY[0].hor) }
        for i in 1..<SKY.count where e <= SKY[i].e {
            let a = SKY[i - 1], b = SKY[i], k = (e - a.e) / (b.e - a.e)
            return (mix(a.top, b.top, k), mix(a.mid, b.mid, k), mix(a.hor, b.hor, k))
        }
        let z = SKY[SKY.count - 1]
        return (z.top, z.mid, z.hor)
    }

    // MARK: 그리기 도구

    // 캔버스 fillRect + 세로 선형 그라데이션: rect 안만 칠하고, 시작·끝 바깥은 끝 색으로 이어진다
    private static func gradient(_ stops: [(Double, CGColor)]) -> CGGradient? {
        CGGradient(colorsSpace: srgb, colors: stops.map { $0.1 } as CFArray, locations: stops.map { CGFloat($0.0) })
    }
    private static let both: CGGradientDrawingOptions = [.drawsBeforeStartLocation, .drawsAfterEndLocation]
    private static func linear(_ g: CGContext, _ y0: Double, _ y1: Double, _ stops: [(Double, CGColor)]) {
        guard let gr = gradient(stops) else { return }
        g.drawLinearGradient(gr, start: CGPoint(x: 0, y: y0), end: CGPoint(x: 0, y: y1), options: both)
    }
    private static func fillLinear(_ g: CGContext, _ rect: CGRect, _ y0: Double, _ y1: Double, _ stops: [(Double, CGColor)]) {
        g.saveGState(); g.clip(to: rect); linear(g, y0, y1, stops); g.restoreGState()
    }
    private static func fillRadial(_ g: CGContext, _ rect: CGRect, _ c: CGPoint, _ r0: Double, _ r1: Double, _ stops: [(Double, CGColor)]) {
        guard let gr = gradient(stops) else { return }
        g.saveGState(); g.clip(to: rect)
        g.drawRadialGradient(gr, startCenter: c, startRadius: r0, endCenter: c, endRadius: r1, options: both)
        g.restoreGState()
    }
    private static func dot(_ g: CGContext, _ x: Double, _ y: Double, _ r: Double, _ color: CGColor) {
        g.setFillColor(color); g.fillEllipse(in: CGRect(x: x - r, y: y - r, width: r * 2, height: r * 2))
    }
    // y가 아래로 자라는 좌표에서 이미지를 바로 세워 그린다
    private static func image(_ g: CGContext, _ img: CGImage, _ x: Double, _ y: Double, _ w: Double, _ h: Double) {
        g.saveGState(); g.translateBy(x: x, y: y + h); g.scaleBy(x: 1, y: -1)
        g.draw(img, in: CGRect(x: 0, y: 0, width: w, height: h)); g.restoreGState()
    }
    private static func bitmap(_ w: Int, _ h: Int) -> CGContext? {
        CGContext(data: nil, width: w, height: h, bitsPerComponent: 8, bytesPerRow: 0, space: srgb,
                  bitmapInfo: CGImageAlphaInfo.premultipliedFirst.rawValue | CGBitmapInfo.byteOrder32Little.rawValue)
    }
    // 화면 배율(원본의 dpr)
    private static var dpr: Double {
        #if canImport(UIKit)
        return Double(min(2, UIScreen.main.scale))
        #else
        return 2
        #endif
    }
    // 캔버스의 그림자는 변환을 따르지 않고 기기 픽셀로 잡힌다. UIKit 컨텍스트의 그림자는 pt 단위라 배율로 나눈다
    private static func shadow(_ g: CGContext, _ dy: Double, _ blur: Double, _ color: CGColor) {
        // 화면 밖 그림판(layer)에 그릴 때는 그림판의 픽셀로 잡는다
        let s = layerScale == nil ? dpr : 1
        g.setShadow(offset: CGSize(width: 0, height: dy / s), blur: blur / s, color: color)
    }

    // 꼭짓점을 둥글린 다각형
    private static func poly(_ g: CGContext, _ pts: [CGPoint], _ r: Double) {
        let n = pts.count
        func mid(_ a: CGPoint, _ b: CGPoint) -> CGPoint { CGPoint(x: (a.x + b.x) / 2, y: (a.y + b.y) / 2) }
        g.beginPath(); g.move(to: mid(pts[n - 1], pts[0]))
        for i in 0..<n { g.addArc(tangent1End: pts[i], tangent2End: mid(pts[i], pts[(i + 1) % n]), radius: CGFloat(r)) }
        g.closePath()
    }
    private static func grow(_ pts: [CGPoint], _ d: Double) -> [CGPoint] {
        let n = CGFloat(pts.count), cx = pts.reduce(0) { $0 + $1.x } / n, cy = pts.reduce(0) { $0 + $1.y } / n
        func sgn(_ v: CGFloat) -> CGFloat { v > 0 ? 1 : (v < 0 ? -1 : 0) }
        return pts.map { CGPoint(x: $0.x + sgn($0.x - cx) * CGFloat(d), y: $0.y + sgn($0.y - cy) * CGFloat(d)) }
    }

    // MARK: 풍경이 쓰는 값

    private struct Sun { var on: Bool; var x, y, r: Double; var lowSun: Bool }
    private struct Base { var e, d: Double; var top, midc, hor: V; var hy, day, night, low, cloud: Double; var sun: Sun; var tilt: Double }
    // 하늘색 셋, 지평선 높이, 낮과 밤의 정도, 창 안에서의 해 자리
    private static func base(_ box: Box, _ st: FlightState, _ side: Double) -> Base {
        let e = st.e, d = (st.rel - side * 90 + 540).truncatingRemainder(dividingBy: 360) - 180
        let warm = 0.5 + 0.5 * clamp(cos(d * rad), -0.4, 1)
        let sky = skyAt(e), cool = mix(sky.top, sky.hor, 0.45)
        let midc = mix(cool, sky.mid, warm), hor = mix(mix(cool, sky.hor, 0.5), sky.hor, warm)
        let hy = box.y + box.h * (0.56 + 0.07 * st.high)
        let sun = Sun(on: abs(d) < 62 && e > -4 && e < 46, x: box.x + box.w / 2 + (d / 55) * (box.w / 2), y: hy - e * (box.h / 70),
                      r: max(8, box.h * 0.045), lowSun: e < 6)
        return Base(e: e, d: d, top: sky.top, midc: midc, hor: hor, hy: hy, day: clamp((e + 6) / 12), night: clamp((-e - 5) / 8),
                    low: 1 - smooth(st.high * 1.3), cloud: smooth((st.high - 0.35) * 2.2), sun: sun,
                    tilt: -side * (st.climb * 7 - st.sink * 3) * rad)
    }

    // MARK: 낟알과 구름 무늬

    // 고정된 낟알: 128x128 타일을 한 번 만들어 반복해 깐다. 타일은 좌표 원점에 맞춰 놓인다
    private static var grainCache: [String: CGImage] = [:]
    private static func grain(_ g: CGContext, _ box: Box, _ key: String, _ n: Int, _ color: CGColor, _ size: Double) {
        if grainCache[key] == nil, let q = bitmap(128, 128) {
            q.translateBy(x: 0, y: 128); q.scaleBy(x: 1, y: -1)
            q.setFillColor(color)
            for k in 0..<n { q.fill(CGRect(x: rnd(Double(k)) * 128, y: rnd(Double(k) + 500) * 128, width: size, height: size)) }
            grainCache[key] = q.makeImage()
        }
        guard let tile = grainCache[key] else { return }
        g.saveGState(); g.clip(to: CGRect(x: box.x, y: box.y, width: box.w, height: box.h))
        var ty = floor(box.y / 128) * 128
        while ty < box.y + box.h {
            var tx = floor(box.x / 128) * 128
            while tx < box.x + box.w { image(g, tile, tx, ty, 128, 128); tx += 128 }
            ty += 128
        }
        g.restoreGState()
    }

    // 이어 붙여도 끊기지 않는 덩어리 무늬(256x128). 농도만 담아 두고 그릴 때 색을 입힌다
    private static let texW = 256, texH = 128
    private static var cloudTex: [UInt8]?
    private static func clouds() -> [UInt8] {
        if let c = cloudTex { return c }
        let W = texW, H = texH
        var out = [UInt8](repeating: 0, count: W * H)
        func lat(_ o: Double, _ i: Double, _ j: Double, _ n: Double) -> Double { rnd(o * 131 + wrap(i, n) * 17 + j * 57) }
        func sm(_ t: Double) -> Double { t * t * (3 - 2 * t) }
        func noise(_ u: Double, _ v: Double, _ n: Double, _ o: Double) -> Double {
            let i = floor(u * n), j = floor(v * n), fu = sm(u * n - i), fv = sm(v * n - j)
            let a = lat(o, i, j, n) * (1 - fu) + lat(o, i + 1, j, n) * fu
            let b = lat(o, i, j + 1, n) * (1 - fu) + lat(o, i + 1, j + 1, n) * fu
            return a * (1 - fv) + b * fv
        }
        for j in 0..<H {
            for i in 0..<W {
                let u = Double(i) / Double(W), v = Double(j) / Double(H)
                let f = noise(u, v, 4, 1) * 0.5 + noise(u, v, 8, 2) * 0.28 + noise(u, v, 16, 3) * 0.14 + noise(u, v, 32, 4) * 0.08
                let edge = min(1, v * 5, (1 - v) * 5), a = clamp((f - 0.44) * 4.2) * edge
                out[j * W + i] = UInt8(clamp((a * 255).rounded(.toNearestOrEven), 0, 255))
            }
        }
        cloudTex = out
        return out
    }
    // 색을 입힌 구름 무늬. 색이 눈에 띄게 달라질 때만 다시 만든다
    private static var tints: [(key: [Int], image: CGImage?)] = [([], nil), ([], nil)]
    private static func tinted(_ slot: Int, _ col: V) -> CGImage? {
        if col.x.isNaN || col.y.isNaN || col.z.isNaN { return tints[slot].image }
        let key = [Int(floor(col.x / 3 + 0.5)), Int(floor(col.y / 3 + 0.5)), Int(floor(col.z / 3 + 0.5))]
        if tints[slot].key == key, let img = tints[slot].image { return img }
        let alpha = clouds(), count = texW * texH
        let r = Int(clamp(col.x, 0, 255)), gg = Int(clamp(col.y, 0, 255)), b = Int(clamp(col.z, 0, 255))
        var px = [UInt8](repeating: 0, count: count * 4)
        for i in 0..<count {
            let a = Int(alpha[i])
            if a == 0 { continue }
            px[i * 4] = UInt8((r * a + 127) / 255); px[i * 4 + 1] = UInt8((gg * a + 127) / 255); px[i * 4 + 2] = UInt8((b * a + 127) / 255); px[i * 4 + 3] = alpha[i]
        }
        guard let provider = CGDataProvider(data: Data(px) as CFData) else { return nil }
        let img = CGImage(width: texW, height: texH, bitsPerComponent: 8, bitsPerPixel: 32, bytesPerRow: texW * 4, space: srgb,
                          bitmapInfo: CGBitmapInfo(rawValue: CGImageAlphaInfo.premultipliedLast.rawValue), provider: provider,
                          decode: nil, shouldInterpolate: true, intent: .defaultIntent)
        tints[slot] = (key, img)
        return img
    }

    // MARK: 필름 사진 풍경

    /* 대기 원근과 뭉게구름. 필름 낟알과 가장자리 어둠. side: 왼쪽 창 -1, 오른쪽 창 +1 */
    private static func scenePhoto(_ g: CGContext, _ box: Box, _ st: FlightState, _ side: Double, _ drift: Double) {
        let x = box.x, y = box.y, w = box.w, h = box.h
        let b = base(box, st, side), R = hypot(w, h)
        g.saveGState()
        // 뜨고 내릴 때는 기수가 들리고 숙여져 지평선이 기운다
        g.translateBy(x: x + w / 2, y: b.hy); g.rotate(by: b.tilt); g.translateBy(x: -(x + w / 2), y: -b.hy)

        fillLinear(g, CGRect(x: x - R, y: b.hy - R, width: w + R * 2, height: R), y - h * 0.1, b.hy, [
            (0, rgb(mix(b.top, V(4, 8, 24), 0.25))), (0.45, rgb(b.top)), (0.8, rgb(mix(b.top, b.midc, 0.8))),
            (1, rgb(mix(b.hor, white, 0.25 * b.day))),
        ])
        // 별
        if b.night > 0 {
            for i in 0..<90 {
                let k = Double(i), tw = rnd(k + 7)
                let sx = x + wrap(rnd(k) * (w + 60) - drift * side, w + 60) - 30
                dot(g, sx, y + rnd(k + 99) * (b.hy - y), 0.4 + rnd(k + 3) * 0.8, rgb(white, b.night * (0.2 + 0.8 * tw * tw * tw)))
            }
        }
        // 해와 그 둘레의 빛 번짐
        if b.sun.on {
            let c = b.sun.lowSun ? V(255, 170, 96) : V(255, 246, 226)
            fillRadial(g, CGRect(x: x - R, y: y - R, width: w + R * 2, height: R * 3), CGPoint(x: b.sun.x, y: b.sun.y), 0, h * 0.75, [
                (0, rgb(V(255, 255, 250), 1)), (0.04, rgb(c, 0.9)), (0.16, rgb(c, 0.32)), (0.5, rgb(c, 0.08)), (1, rgb(c, 0)),
            ])
        }
        // 지평선 아래: 지상에서는 땅, 올라가면 구름 바다
        let ground = mix(V(10, 12, 22), mix(V(78, 96, 92), b.hor, 0.35), b.day)
        let deck = mix(V(26, 32, 60), mix(b.hor, white, 0.55), 0.2 + 0.8 * b.day)
        let under = mix(deck, ground, b.low)
        fillLinear(g, CGRect(x: x - R, y: b.hy, width: w + R * 2, height: R), b.hy, y + h * 1.05, [
            (0, rgb(mix(under, b.hor, 0.7))), (0.3, rgb(mix(under, b.hor, 0.2))), (1, rgb(mix(under, V(8, 12, 28), 0.45))),
        ])
        // 구름 바다: 같은 무늬를 멀수록 납작하고 촘촘하게, 가까울수록 크게 겹친다
        if b.cloud > 0.02 {
            let lit = mix(V(58, 66, 104), mix(white, b.hor, 0.35 * (1 - clamp(b.e / 12))), 0.15 + 0.85 * b.day)
            let shadowCol = mix(under, V(14, 20, 44), 0.35)
            for (col, dy) in [(shadowCol, 5.0), (lit, 0.0)] {
                guard let tint = tinted(dy != 0 ? 0 : 1, col) else { continue }
                for k in 0..<6 {
                    let u = Double(k) / 5, rowY = b.hy + (y + h - b.hy) * (0.02 + u * u * 0.95), rowH = 14 + u * 70, tw = 150 + u * 420
                    let off = wrap(-drift * (6 + u * 60) * side + Double(k) * 97, tw)
                    g.setAlpha(b.cloud * (0.55 + 0.4 * u) * (dy != 0 ? 0.5 : 1))
                    var xx = x - off - tw
                    while xx < x + w + tw { image(g, tint, xx, rowY - rowH * 0.5 + dy * (0.4 + u), tw, rowH); xx += tw }
                }
            }
            g.setAlpha(1)
        }
        // 밤의 지상 불빛
        if b.low > 0.1 && b.day < 0.5 {
            for i in 0..<70 {
                let k = Double(i), depth = rnd(k + 40), span = w + 260
                let c = rnd(k) > 0.3 ? V(255, 200, 120) : V(214, 232, 255)
                let lx = x - 130 + wrap(rnd(k + 20) * span - drift * (20 + depth * 90) * side, span)
                dot(g, lx, b.hy + 5 + depth * depth * (y + h - b.hy), 0.5 + depth * 1.5, rgb(c, (1 - b.day) * b.low * (0.3 + 0.7 * rnd(k + 5))))
            }
        }
        // 지평선의 옅은 안개
        fillLinear(g, CGRect(x: x - R, y: b.hy - h * 0.1, width: w + R * 2, height: h * 0.2), b.hy - h * 0.1, b.hy + h * 0.1, [
            (0, rgb(b.hor, 0)), (0.5, rgb(mix(b.hor, white, 0.3 * b.day), 0.55)), (1, rgb(b.hor, 0)),
        ])
        g.restoreGState()
    }

    /// 가장자리 어둠과 필름 낟알. 풍경이 흘러도 그대로라 한 번만 선명하게 그려 두고 풍경 위에 덮는다
    private static func film(_ g: CGContext, _ box: Box) {
        let x = box.x, y = box.y, w = box.w, h = box.h
        fillRadial(g, CGRect(x: x, y: y, width: w, height: h), CGPoint(x: x + w / 2, y: y + h * 0.5), min(w, h) * 0.3, hypot(w, h) * 0.62, [
            (0, rgb(V(6, 8, 20), 0)), (1, rgb(V(6, 8, 20), 0.38)),
        ])
        grain(g, box, "filmD", 1400, rgb(V(0, 0, 0), 0.035), 1)
        grain(g, box, "filmL", 1100, rgb(white, 0.035), 1)
    }

    // MARK: 창

    private struct Pane { var pts: [CGPoint]; var r, rim: Double; var box: Box; var shade: Double }

    // 불 꺼진 기내: 창밖 빛이 벽으로 번진다. 창 전체를 감싸는 납작한 빛 하나로 깔고, 그림 경계에 닿기 전에 완만하게 사그라들게 한다
    private static func glow(_ g: CGContext, _ panes: [Pane], _ st: FlightState, _ k: Double, _ W: Double, _ H: Double) {
        guard let a = panes.first?.box, let z = panes.last?.box else { return }
        let cx = (a.x + z.x + z.w) / 2, cy = a.y + a.h / 2
        let rx = min(cx, W - cx) - 2, ry = min(cy, H - cy, rx * 0.86) - 2
        guard rx > 0, ry > 0 else { return }
        let sky = skyAt(st.e), c = mix(sky.hor, sky.mid, 0.35)
        g.saveGState(); g.translateBy(x: cx, y: cy); g.scaleBy(x: rx / ry, y: 1)
        let stops: [(Double, Double)] = [(0, 0.2), (0.3, 0.15), (0.5, 0.085), (0.68, 0.04), (0.84, 0.012), (1, 0)]
        fillRadial(g, CGRect(x: -ry, y: -ry, width: ry * 2, height: ry * 2), .zero, 0, ry, stops.map { ($0.0, rgb(c, $0.1 * k)) })
        g.restoreGState()
    }

    /* 실제 비행기 창: 벽 패널, 안으로 한 단 들어간 턱, 유리 순서로 쌓는다.
       덮개가 움직이는 동안에도 벽과 턱(back), 유리 가장자리(top)는 그대로이므로 따로 그려 두고, 매번은 유리 안(glass)만 그린다 */
    private static func tone(_ a: V, _ b: V, _ d: Double, _ aa: Double = 1, _ ba: Double = 1) -> CGColor { rgb(mix(a, b, d), aa + (ba - aa) * d) }
    private static func dimOf(_ dim: Double) -> Double { dim.isNaN ? 0 : clamp(dim) }

    private static func paneBack(_ g: CGContext, _ q: Pane, _ dim: Double) {
        let y = q.box.y, h = q.box.h, R = q.rim, r2 = R * 0.47, d = dimOf(dim)
        func path(_ o: Double) { poly(g, grow(q.pts, o), q.r + o) }
        func down(_ a: CGColor, _ b: CGColor) { linear(g, y - R, y + h + R, [(0, a), (1, b)]) }
        // 벽 패널: 부드럽게 떠 있고 위쪽 모서리가 빛을 받는다. 그림자는 불투명한 면으로 먼저 깔고 그 위에 그라데이션을 채운다
        let wallTop = tone(white, V(48, 51, 61), d), wallBottom = tone(V(231, 233, 238), V(27, 29, 36), d)
        g.saveGState(); shadow(g, 8, 22, tone(V(30, 40, 64), V(0, 0, 0), d, 0.15, 0.5))
        path(R); g.setFillColor(wallBottom); g.fillPath(); g.restoreGState()
        g.saveGState(); path(R); g.clip(); down(wallTop, wallBottom); g.restoreGState()
        g.saveGState(); path(R - 0.5); g.setLineWidth(1); g.replacePathWithStrokedPath(); g.clip()
        down(rgb(white, 0.95 - 0.79 * d), rgb(white, 0.2 - 0.17 * d)); g.restoreGState()
        // 턱: 위가 어둡고 아래가 밝아 안으로 들어가 보인다
        g.saveGState(); path(r2); g.clip(); down(tone(V(205, 209, 218), V(15, 16, 21), d), tone(V(244, 245, 248), V(42, 45, 54), d)); g.restoreGState()
        path(r2); g.setLineWidth(1); g.setStrokeColor(rgb(V(20, 28, 50), 0.07)); g.strokePath()
    }

    private static func paneGlass(_ g: CGContext, _ q: Pane, _ shot: CGImage?, _ grainy: CGImage?, _ vbox: Box, _ dim: Double, withShade: Bool = true) {
        let x = q.box.x, y = q.box.y, w = q.box.w, h = q.box.h, d = dimOf(dim)
        g.saveGState(); poly(g, q.pts, q.r); g.clip()
        // 풍경은 창마다 다시 그리지 않고, 한 번 그려 둔 그림에서 이 창에 해당하는 자리만 비춘다
        if let shot = shot { image(g, shot, vbox.x, vbox.y, vbox.w, vbox.h) }
        if let grainy = grainy { image(g, grainy, vbox.x, vbox.y, vbox.w, vbox.h) }
        // 덮개: 화면에서는 따로 그린 한 장을 옮겨 쓰고(shadeImage), 한 장에 다 그릴 때만 여기서 그린다
        if withShade { drawShade(g, x: x, y: y, w: w, h: h, sh: shadeTop(h, q.shade), d: d) }
        g.restoreGState()
    }

    /// 덮개 아래 끝의 높이. 평소에는 맨 위에 조금만 내려와 있고, 닫으면(shade 0~1) 창 아래까지 내려온다
    static func shadeTop(_ h: Double, _ shade: Double) -> Double { h * (0.075 + 0.925 * clamp(shade)) }

    private static func drawShade(_ g: CGContext, x: Double, y: Double, w: Double, h: Double, sh: Double, d: Double) {
        fillLinear(g, CGRect(x: x, y: y, width: w, height: sh), y + sh - h * 0.3, y + sh, [
            (0, tone(V(228, 231, 236), V(35, 37, 45), d)), (1, tone(V(246, 247, 249), V(52, 55, 65), d)),
        ])
        fillLinear(g, CGRect(x: x, y: y + sh, width: w, height: 9), y + sh, y + sh + 9, [(0, rgb(V(8, 12, 30), 0.26)), (1, rgb(V(8, 12, 30), 0))])
        g.setFillColor(tone(V(20, 26, 44), white, d, 0.16, 0.14))
        g.addPath(CGPath(roundedRect: CGRect(x: x + w / 2 - w * 0.07, y: y + sh - 6, width: w * 0.14, height: 2.6), cornerWidth: 1.3, cornerHeight: 1.3, transform: nil))
        g.fillPath()
    }

    private static var shadeCache: (key: [Int], img: CGImage)?
    /// 다 닫힌 덮개 한 장(창 높이 + 아래 그늘 9pt). 덮개가 움직이는 동안은 다시 그리지 않고 자리만 옮긴다. 조명이 바뀔 때만 새로 그린다
    static func shadeImage(w: Double, h: Double, dim: Double) -> CGImage? {
        let d = dimOf(dim), key = [Int(w * 10), Int(h * 10), Int((d * 60).rounded())]
        if let c = shadeCache, c.key == key { return c.img }
        guard let img = layer(CGRect(x: 0, y: 0, width: w, height: h + 9), { g in drawShade(g, x: 0, y: 0, w: w, h: h, sh: h, d: d) }) else { return nil }
        shadeCache = (key, img)
        return img
    }

    static var scale: CGFloat { CGFloat(dpr) }

    private static func paneTop(_ g: CGContext, _ q: Pane) {
        let x = q.box.x, y = q.box.y, w = q.box.w, h = q.box.h
        func path() { poly(g, q.pts, q.r) }
        g.saveGState(); path(); g.clip()
        // 유리 가장자리의 그늘과 아래쪽 숨구멍
        g.saveGState(); shadow(g, 2, 12, rgb(V(6, 10, 26), 0.5))
        path(); g.setLineWidth(4); g.setStrokeColor(rgb(V(6, 10, 26), 0.3)); g.strokePath(); g.restoreGState()
        dot(g, x + w / 2, y + h - 9, 1.2, rgb(white, 0.6))
        g.restoreGState()
        path(); g.setLineWidth(1); g.setStrokeColor(rgb(V(10, 16, 34), 0.3)); g.strokePath()
    }

    // MARK: 미리 그려 두는 그림

    /// 화면 밖 그림판에 그리는 중이면 그 배율
    private static var layerScale: Double?

    /// rect 자리(pt)를 덮는 투명 그림판에 그린다. 그리는 좌표는 화면과 같다
    private static func layer(_ rect: CGRect, _ draw: (CGContext) -> Void) -> CGImage? {
        let k = dpr, bw = Int((rect.width * k).rounded(.up)), bh = Int((rect.height * k).rounded(.up))
        guard bw > 0, bh > 0, let c = bitmap(bw, bh) else { return nil }
        c.translateBy(x: 0, y: CGFloat(bh)); c.scaleBy(x: CGFloat(k), y: CGFloat(-k)); c.translateBy(x: -rect.minX, y: -rect.minY)
        layerScale = k
        draw(c)
        layerScale = nil
        return c.makeImage()
    }

    private struct ShotKey: Equatable { var w, h: Int; var st: FlightState; var side, drift: Double }
    /// 벽과 턱은 불이 켜졌을 때(0)와 꺼졌을 때(1) 두 장만 그려 두고, 그 사이는 두 장을 섞는다.
    /// 벽의 색과 그림자는 dim에 따라 곧게 섞이는 색이라 두 장을 섞어도 같은 그림이 되고, 불을 끄고 켜는 동안 매 프레임 다시 그리지 않아도 된다
    private static var backCache: (rect: CGRect, lit: CGImage?, off: CGImage?)?
    private static var topCache: (key: CGRect, img: CGImage)?
    private static var shotCache: (key: ShotKey, img: CGImage)?
    private static var filmCache: (key: CGRect, img: CGImage)?
    /// 풍경을 그리는 배율. 구름과 하늘은 원래 부드러워 낮은 배율로 그려 늘려도 티가 나지 않는다.
    /// 비행 중에는 1/20초마다 풍경을 새로 그리므로, 픽셀 수가 곧 프레임이 떨어지는 정도다
    private static let shotScale = 1.0

    // MARK: 화면 전체

    // 창 셋에 걸친 풍경을 담는 화면 밖 그림판
    private static var shotCtx: CGContext?

    /// 창 셋의 자리. v는 셋에 걸친 유리 영역, area는 벽 그림자까지 넉넉히 잡은 자리
    private static func panes(_ W: Double, _ H: Double, _ shades: [Double], _ cy: CGFloat, _ ww: CGFloat, _ gap: CGFloat) -> (v: Box, panes: [Pane], area: CGRect) {
        // 작은 창 셋이 나란히 놓인다. 풍경은 창마다 따로가 아니라 셋에 걸쳐 하나로 이어진다
        let n = 3, pw = ww != 0 ? Double(ww) : 90, pg = gap != 0 ? Double(gap) : 30, wh = pw * 1.38
        let total = Double(n) * pw + Double(n - 1) * pg, x0 = W / 2 - total / 2, y0 = cy != 0 ? Double(cy) - wh / 2 : 104
        let v = Box(x: x0, y: y0, w: total, h: wh)
        var panes: [Pane] = []
        for k in 0..<n {
            let x = x0 + Double(k) * (pw + pg), shade = k < shades.count && !shades[k].isNaN ? shades[k] : 0
            panes.append(Pane(pts: [CGPoint(x: x, y: y0), CGPoint(x: x + pw, y: y0), CGPoint(x: x + pw, y: y0 + wh), CGPoint(x: x, y: y0 + wh)],
                              r: pw * 0.46, rim: floor(pw * 0.12 + 0.5), box: Box(x: x, y: y0, w: pw, h: wh), shade: shade))
        }
        return (v, panes, CGRect(x: v.x, y: v.y, width: v.w, height: v.h).insetBy(dx: -72, dy: -72))
    }

    /// 창 셋의 자리: 셋에 걸친 유리 영역(sky), 창마다의 유리 영역(panes), 유리 모서리 반지름
    static func layout(size: CGSize, cy: CGFloat = 240, ww: CGFloat = 243, gap: CGFloat = 96) -> (sky: CGRect, panes: [CGRect], radius: CGFloat) {
        let L = panes(Double(size.width), Double(size.height), [], cy, ww, gap)
        return (CGRect(x: L.v.x, y: L.v.y, width: L.v.w, height: L.v.h),
                L.panes.map { CGRect(x: $0.box.x, y: $0.box.y, width: $0.box.w, height: $0.box.h) }, CGFloat(L.panes.first?.r ?? 0))
    }

    // 벽과 턱: 조명이 켜졌을 때와 꺼졌을 때 두 장을 섞어 그린다
    private static func backLayer(_ g: CGContext, _ panes: [Pane], _ area: CGRect, _ dim: Double) {
        let d = dimOf(dim)
        func back(_ e: Double) -> CGImage? {
            if backCache?.rect != area { backCache = (area, nil, nil) }
            if let img = e == 0 ? backCache?.lit : backCache?.off { return img }
            let img = layer(area, { c in for q in panes { paneBack(c, q, e) } })
            if e == 0 { backCache?.lit = img } else { backCache?.off = img }
            return img
        }
        if d <= 0 || d >= 1 {
            if let b = back(d <= 0 ? 0 : 1) { image(g, b, area.minX, area.minY, area.width, area.height) }
        } else if let lit = back(0), let off = back(1) {
            // 두 장을 (1-d) : d로 더한다. 투명한 그림자 자리까지 정확히 섞이도록 빈 층에 더해서 얹는다
            g.beginTransparencyLayer(in: area, auxiliaryInfo: nil)
            g.setAlpha(CGFloat(1 - d)); image(g, lit, area.minX, area.minY, area.width, area.height)
            g.setBlendMode(.plusLighter); g.setAlpha(CGFloat(d)); image(g, off, area.minX, area.minY, area.width, area.height)
            g.endTransparencyLayer()
        }
    }

    // 유리 가장자리와 필름(가장자리 어둠, 낟알)은 한 번만 그려 둔다
    private static func prepareTop(_ panes: [Pane], _ v: Box, _ area: CGRect) {
        if topCache?.key != area, let img = layer(area, { c in for q in panes { paneTop(c, q) } }) { topCache = (area, img) }
        let filmRect = CGRect(x: v.x, y: v.y, width: v.w, height: v.h)
        if filmCache?.key != filmRect, let img = layer(filmRect, { c in film(c, v) }) { filmCache = (filmRect, img) }
    }

    /// 풍경 아래에 까는 층: 벽으로 번지는 빛, 벽과 턱. 조명과 덮개가 바뀔 때만 다시 그린다. 창 셋의 자리를 돌려준다
    @discardableResult
    static func drawBack(in g: CGContext, size: CGSize, state: FlightState, dim: Double, shades: [Double],
                         cy: CGFloat = 240, ww: CGFloat = 243, gap: CGFloat = 96) -> [CGRect] {
        let W = Double(size.width), H = Double(size.height)
        g.clear(CGRect(x: 0, y: 0, width: W, height: H))
        let L = panes(W, H, shades, cy, ww, gap)
        // 덮개를 닫은 만큼 벽으로 번지는 빛도 줄어든다
        if dim != 0 && !dim.isNaN {
            let closed: Double = L.panes.reduce(0) { $0 + $1.shade } / Double(L.panes.count)
            glow(g, L.panes, state, clamp(dim) * (1 - 0.9 * closed), W, H)
        }
        backLayer(g, L.panes, L.area, dim)
        return L.panes.map { CGRect(x: $0.box.x, y: $0.box.y, width: $0.box.w, height: $0.box.h) }
    }

    /// 풍경 위에 덮는 층: 필름, 덮개, 유리 가장자리. 조명과 덮개가 바뀔 때만 다시 그린다
    static func drawOver(in g: CGContext, size: CGSize, dim: Double, shades: [Double], cy: CGFloat = 240, ww: CGFloat = 243, gap: CGFloat = 96) {
        let W = Double(size.width), H = Double(size.height)
        g.clear(CGRect(x: 0, y: 0, width: W, height: H))
        let L = panes(W, H, shades, cy, ww, gap)
        prepareTop(L.panes, L.v, L.area)
        for q in L.panes { paneGlass(g, q, nil, filmCache?.img, L.v, dim, withShade: false) }
        if let t = topCache?.img { image(g, t, L.area.minX, L.area.minY, L.area.width, L.area.height) }
    }

    /// 좌상단 원점, y가 아래로 자라는 CGContext(UIKit 좌표, 이미 화면 배율이 적용된 상태)에 size(기본 1100x500pt) 크기로 그린다.
    /// 풍경까지 CPU로 한 장에 다 그린다(미리 데워 두기와 비교용). 창 셋의 자리(유리 영역 box)를 돌려준다.
    /// shades는 창마다 덮개가 닫힌 정도 0...1, dim은 기내 조명이 꺼진 정도 0...1
    @discardableResult
    static func draw(in g: CGContext, size: CGSize, state: FlightState, seatRight: Bool, drift: Double,
                     dim: Double, shades: [Double], cy: CGFloat = 240, ww: CGFloat = 243, gap: CGFloat = 96) -> [CGRect] {
        let st = state, s = min(dpr, shotScale), W = Double(size.width), H = Double(size.height), side: Double = seatRight ? 1 : -1
        g.clear(CGRect(x: 0, y: 0, width: W, height: H))
        let L = panes(W, H, shades, cy, ww, gap), v = L.v

        // 풍경을 화면 밖 그림판에 그린다. 하늘이 그대로면(멈춰 있는 동안 덮개만 움직일 때) 지난번 그림을 쓴다
        let bw = Int((v.w * s).rounded()), bh = Int((v.h * s).rounded())
        let shotKey = ShotKey(w: bw, h: bh, st: st, side: side, drift: drift)
        var shot: CGImage? = shotCache?.key == shotKey ? shotCache?.img : nil
        if shot == nil {
            if shotCtx == nil || shotCtx?.width != bw || shotCtx?.height != bh { shotCtx = bw > 0 && bh > 0 ? bitmap(bw, bh) : nil }
            if let og = shotCtx {
                og.saveGState()
                og.clear(CGRect(x: 0, y: 0, width: bw, height: bh))
                og.translateBy(x: 0, y: CGFloat(bh)); og.scaleBy(x: CGFloat(s), y: CGFloat(-s)); og.translateBy(x: CGFloat(-v.x), y: CGFloat(-v.y))
                scenePhoto(og, v, st, side, drift)
                og.restoreGState()
                shot = og.makeImage()
                if let shot { shotCache = (shotKey, shot) }
            }
        }
        if dim != 0 && !dim.isNaN {
            let closed: Double = L.panes.reduce(0) { $0 + $1.shade } / Double(L.panes.count)
            glow(g, L.panes, st, clamp(dim) * (1 - 0.9 * closed), W, H)
        }
        backLayer(g, L.panes, L.area, dim)
        prepareTop(L.panes, v, L.area)
        for q in L.panes { paneGlass(g, q, shot, filmCache?.img, v, dim) }
        if let t = topCache?.img { image(g, t, L.area.minX, L.area.minY, L.area.width, L.area.height) }
        return L.panes.map { CGRect(x: $0.box.x, y: $0.box.y, width: $0.box.w, height: $0.box.h) }
    }

    // MARK: GPU 풍경

    /// 셰이더에 넘기는 값: 풍경의 크기와 하늘색, 해, 구름 등. 색은 0~255
    static func skyUniforms(size: CGSize, state st: FlightState, seatRight: Bool, drift: Double) -> [Float] {
        let side: Double = seatRight ? 1 : -1, w = Double(size.width), h = Double(size.height)
        let b = base(Box(x: 0, y: 0, w: w, h: h), st, side)
        let ground = mix(V(10, 12, 22), mix(V(78, 96, 92), b.hor, 0.35), b.day)
        let deck = mix(V(26, 32, 60), mix(b.hor, white, 0.55), 0.2 + 0.8 * b.day)
        let under = mix(deck, ground, b.low)
        let lit = mix(V(58, 66, 104), mix(white, b.hor, 0.35 * (1 - clamp(b.e / 12))), 0.15 + 0.85 * b.day)
        let shadowCol = mix(under, V(14, 20, 44), 0.35)
        // 흐르는 양은 Double로 미리 접어 넘긴다(Float로 넘기면 오래 날수록 자리가 떨린다)
        var u: [Double] = [w, h, b.hy, b.tilt, wrap(-drift * side, w + 60), side, b.day, b.night, b.low, b.cloud, b.e]
        for c in [b.top, b.midc, b.hor] { u += [c.x, c.y, c.z] }
        u += [b.sun.on ? 1 : 0, b.sun.x, b.sun.y, b.sun.lowSun ? 1 : 0]
        for c in [under, lit, shadowCol] { u += [c.x, c.y, c.z] }
        for k in 0..<6 { let q = Double(k) / 5; u.append(wrap(-drift * (6 + q * 60) * side + Double(k) * 97, 150 + q * 420)) }
        return u.map { Float($0.isFinite ? $0 : 0) }
    }

    /// 별 90개: 가로 자리(0~w+60 중), 세로 비율, 반지름, 밝기. 가로 자리는 풍경 폭에 따라 달라지므로 비율로 넘긴다
    static let skyStars: [Float] = (0..<90).flatMap { i -> [Float] in
        let k = Double(i), tw = rnd(k + 7)
        return [Float(rnd(k)), Float(rnd(k + 99)), Float(0.4 + rnd(k + 3) * 0.8), Float(0.2 + 0.8 * tw * tw * tw)]
    }
    /// 지상 불빛 70개: 가로 자리(pt), 깊이, 따뜻한 빛인지, 밝기
    static func skyLights(width w: Double, seatRight: Bool, drift: Double) -> [Float] {
        let side: Double = seatRight ? 1 : -1, span = w + 260
        return (0..<70).flatMap { i -> [Float] in
            let k = Double(i), depth = rnd(k + 40)
            return [Float(-130 + wrap(rnd(k + 20) * span - drift * (20 + depth * 90) * side, span)), Float(depth),
                    rnd(k) > 0.3 ? 1 : 0, Float(0.3 + 0.7 * rnd(k + 5))]
        }
    }

    /// 구름 무늬의 농도를 흰색의 투명도로 담은 그림. 셰이더가 알파만 읽는다
    static let cloudMask: CGImage? = {
        let alpha = clouds(), count = texW * texH
        var px = [UInt8](repeating: 0, count: count * 4)
        for i in 0..<count { let a = alpha[i]; px[i * 4] = a; px[i * 4 + 1] = a; px[i * 4 + 2] = a; px[i * 4 + 3] = a }
        guard let provider = CGDataProvider(data: Data(px) as CFData) else { return nil }
        return CGImage(width: texW, height: texH, bitsPerComponent: 8, bitsPerPixel: 32, bytesPerRow: texW * 4, space: srgb,
                       bitmapInfo: CGBitmapInfo(rawValue: CGImageAlphaInfo.premultipliedLast.rawValue), provider: provider,
                       decode: nil, shouldInterpolate: true, intent: .defaultIntent)
    }()
}
