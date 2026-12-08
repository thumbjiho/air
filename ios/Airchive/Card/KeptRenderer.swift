import UIKit

/// 보관한 티켓: 다녀온 뒤 남은 위 조각만 온전한 티켓 자리의 가운데에 놓는다.
/// 사진을 붙였으면 조각 뒷면에 클립으로 끼워 둔다. 앞면은 조각만 보이고, 뒤집으면 사진이 보인다
/// 보관한 티켓을 이루는 겹. 사진을 끼우는 동안에는 겹마다 따로 그려 따로 움직인다
struct KeptParts: OptionSet, Hashable {
    let rawValue: Int
    static let stub = KeptParts(rawValue: 1), photo = KeptParts(rawValue: 2), wire = KeptParts(rawValue: 4)
    static let all: KeptParts = [.stub, .photo, .wire]
}

enum KeptRenderer {
    static let photoDrop: CGFloat = 16
    static let clipEdge: CGFloat = 12
    /// 클립 색: [철사 색, 반짝이는 결 색]
    static let tints: [(UInt32, UInt32)] = [
        (0x8E949C, 0xE4E7EB), (0xB0843A, 0xF3D9A0), (0xD2463C, 0xF7A69C), (0x2F6FD6, 0xA8CBFF), (0x2E9E6A, 0xA3E6C4),
        (0xE06AA0, 0xFFC8E0), (0x2A2D33, 0x7E848E), (0xE39A2A, 0xFFE0A6), (0x7A5BD6, 0xCDBDFF),
    ]

    /// 사진이 놓일 자리를 정한다. 윗변은 조각 윗변보다 조금 아래에서 시작하고 좌우는 가운데다
    static func place(id: String, iw: Double, ih: Double) -> PhotoPlace {
        let W = Double(TicketRenderer.W), H = Double(TicketRenderer.H), A = W - 14
        let top = Double(TicketRenderer.keptTop + photoDrop), bottom = H - 8, b = 12.0
        let rot = (1 + Double.random(in: 0..<1) * 1.6) * (Bool.random() ? -1 : 1), t = abs(rot) * .pi / 180, c = cos(t), sn = sin(t)
        func fits(_ w: Double, _ h: Double) -> Bool { w * c + h * sn <= A && top + w * sn + h * c <= bottom }
        // 테두리 포함 크기가 들어가는 가장 큰 배율을 이분법으로 찾는다
        var lo = 0.0, hi = max(A, H) / min(iw, ih)
        for _ in 0..<40 {
            let k = (lo + hi) / 2
            if fits(k * iw + 2 * b, k * ih + 2 * b) { lo = k } else { hi = k }
        }
        let w = lo * iw + 2 * b, h = lo * ih + 2 * b, bh = w * sn + h * c
        // 클립은 사진 윗변의 왼쪽이나 오른쪽 1/4 즈음에 꽂힌다
        let clip = (Bool.random() ? -1.0 : 1.0) * w * (0.18 + Double.random(in: 0..<1) * 0.14)
        return PhotoPlace(id: id, iw: iw, ih: ih, cx: W / 2, cy: top + bh / 2, w: w, h: h, b: b, rot: rot, clip: clip, tint: Int.random(in: 0..<tints.count))
    }

    /// 종이 클립: 철사 한 가닥이 세 번 감긴 모양. 위 끝(y=0)이 종이 윗변보다 clipEdge만큼 위로 나온다
    private static func wirePath() -> CGPath {
        let p = CGMutablePath()
        // M2.6 17 V49 a3.6 3.6 0 0 1 -7.2 0 V6.2 a6.1 6.1 0 0 1 12.2 0 V54.4 a7.6 7.6 0 0 1 -15.2 0 V21
        p.move(to: CGPoint(x: 2.6, y: 17))
        p.addLine(to: CGPoint(x: 2.6, y: 49))
        p.addArc(center: CGPoint(x: -1, y: 49), radius: 3.6, startAngle: 0, endAngle: .pi, clockwise: false)
        p.addLine(to: CGPoint(x: -4.6, y: 6.2))
        p.addArc(center: CGPoint(x: 1.5, y: 6.2), radius: 6.1, startAngle: .pi, endAngle: 0, clockwise: false)
        p.addLine(to: CGPoint(x: 7.6, y: 54.4))
        p.addArc(center: CGPoint(x: 0, y: 54.4), radius: 7.6, startAngle: 0, endAngle: .pi, clockwise: false)
        p.addLine(to: CGPoint(x: -7.6, y: 21))
        return p
    }

    private static func stub(_ g: CGContext, _ f: Flight, blank: Bool) {
        g.saveGState()
        g.translateBy(x: 0, y: TicketRenderer.keptTop)
        g.clip(to: CGRect(x: -2, y: -2, width: TicketRenderer.W + 4, height: TicketRenderer.ny + 2))
        if blank { TicketRenderer.drawBlank(g, f) } else { TicketRenderer.drawFront(g, f) }
        g.restoreGState()
    }

    /// 사진 좌표계(가운데가 원점, 기울기 적용)로 옮긴다
    private static func atPhoto(_ g: CGContext, _ p: PhotoPlace) {
        g.translateBy(x: p.cx, y: p.cy)
        g.rotate(by: p.rot * .pi / 180)
    }

    /// 클립을 그린다. hide는 클립 좌표의 가릴 칸들이고, 종이 윗변(조각의 윗변) 아래에서만 가린다
    private static func wire(_ g: CGContext, _ p: PhotoPlace, hide: [CGRect]) {
        let (wc, hc) = tints[((p.tint % tints.count) + tints.count) % tints.count]
        g.saveGState()
        g.setShadow(offset: CGSize(width: 0.5, height: 1.2), blur: 1.8, color: UIColor(hex: 0x0F1115, alpha: 0.35).cgColor)
        g.beginTransparencyLayer(auxiliaryInfo: nil)
        g.saveGState()
        atPhoto(g, p)
        g.translateBy(x: p.clip, y: -p.h / 2 - photoDrop - clipEdge)
        let path = wirePath()
        g.setLineCap(.round); g.setLineJoin(.round)
        g.addPath(path); g.setStrokeColor(UIColor(hex: wc).cgColor); g.setLineWidth(2.8); g.strokePath()
        g.addPath(path); g.setStrokeColor(UIColor(hex: hc, alpha: 0.55).cgColor); g.setLineWidth(1); g.strokePath()
        let toCard = g.ctm
        g.restoreGState()
        // 보는 쪽 반대편에 있는 갈래는 종이 윗변에서 잘려 종이 뒤로 들어간다
        g.saveGState()
        g.clip(to: CGRect(x: -60, y: TicketRenderer.keptTop, width: TicketRenderer.W + 120, height: TicketRenderer.H))
        g.setBlendMode(.clear)
        let base = g.ctm
        g.concatenate(base.inverted())
        g.concatenate(toCard)
        for r in hide { g.fill(r) }
        g.restoreGState()
        g.endTransparencyLayer()
        g.restoreGState()
    }

    private static func mirror(_ g: CGContext) {
        // 카드는 좌우로 뒤집히므로, 뒷면에서 보이는 자리는 앞면에서 좌우가 바뀐 자리다
        g.translateBy(x: TicketRenderer.W, y: 0)
        g.scaleBy(x: -1, y: 1)
    }

    static func drawFront(_ g: CGContext, _ f: Flight, parts: KeptParts = .all) {
        guard let p = f.photo else { if parts.contains(.stub) { stub(g, f, blank: false) }; return }
        if parts.contains(.photo) {
        // 조각 아래에 깔리는 사진 뒷면
        g.saveGState()
        mirror(g)
        atPhoto(g, p)
        g.setShadow(offset: CGSize(width: 0, height: 2), blur: 4.8, color: UIColor(hex: 0x0F1115, alpha: 0.2).cgColor)
        g.addPath(UIBezierPath(roundedRect: CGRect(x: -p.w / 2, y: -p.h / 2, width: p.w, height: p.h), cornerRadius: 2).cgPath)
        g.setFillColor(UIColor(hex: 0xF6F5F2).cgColor)
        g.fillPath()
        g.restoreGState()
        }
        if parts.contains(.stub) {
        g.saveGState()
        g.setShadow(offset: CGSize(width: 0, height: 2), blur: 4.8, color: UIColor(hex: 0x0F1115, alpha: 0.2).cgColor)
        g.beginTransparencyLayer(auxiliaryInfo: nil)
        stub(g, f, blank: false)
        g.endTransparencyLayer()
        g.restoreGState()
        }
        guard parts.contains(.wire) else { return }
        // 앞에서는 바깥 고리(양옆 바깥 다리와 아래 굽이)가 종이 뒤로 들어간다
        g.saveGState()
        mirror(g)
        wire(g, p, hide: [
            CGRect(x: 5.1, y: -5, width: 12, height: 80), CGRect(x: -17, y: -5, width: 10.9, height: 80), CGRect(x: -17, y: 53.4, width: 11.5, height: 20),
            CGRect(x: 5.5, y: 53.4, width: 11.5, height: 20), CGRect(x: -5.5, y: 57.8, width: 11, height: 16),
        ])
        g.restoreGState()
    }

    /// 발권구에서 인쇄되어 나오는 사진 한 장(흰 테두리 포함, 그림자 없음). 뒷면에 그리는 사진과 같은 모습이다
    static func photoImage(_ p: PhotoPlace, photo: UIImage?) -> UIImage {
        let fmt = UIGraphicsImageRendererFormat()
        // 화면 너비만큼 크게 인쇄되므로 넉넉한 배율로 그린다
        fmt.scale = 6
        fmt.opaque = false
        return UIGraphicsImageRenderer(size: CGSize(width: p.w, height: p.h), format: fmt).image { ctx in
            let g = ctx.cgContext
            let frame = CGRect(x: 0, y: 0, width: p.w, height: p.h)
            g.addPath(UIBezierPath(roundedRect: frame, cornerRadius: 2).cgPath)
            g.setFillColor(UIColor.white.cgColor)
            g.fillPath()
            guard let photo else { return }
            let inner = frame.insetBy(dx: p.b, dy: p.b)
            g.clip(to: inner)
            let k = max(inner.width / photo.size.width, inner.height / photo.size.height)
            let sz = CGSize(width: photo.size.width * k, height: photo.size.height * k)
            photo.draw(in: CGRect(x: inner.midX - sz.width / 2, y: inner.midY - sz.height / 2, width: sz.width, height: sz.height))
        }
    }

    static func drawBack(_ g: CGContext, _ f: Flight, photo: UIImage?, parts: KeptParts = .all) {
        guard let p = f.photo else { if parts.contains(.stub) { stub(g, f, blank: true) }; return }
        if parts.contains(.stub) {
        g.saveGState()
        g.setShadow(offset: CGSize(width: 0, height: 2), blur: 4.8, color: UIColor(hex: 0x0F1115, alpha: 0.2).cgColor)
        g.beginTransparencyLayer(auxiliaryInfo: nil)
        stub(g, f, blank: true)
        g.endTransparencyLayer()
        g.restoreGState()
        }
        if parts.contains(.photo) {
        // 흰 테두리를 두른 사진
        g.saveGState()
        atPhoto(g, p)
        let frame = CGRect(x: -p.w / 2, y: -p.h / 2, width: p.w, height: p.h)
        g.saveGState()
        g.setShadow(offset: CGSize(width: 0, height: 2), blur: 4.8, color: UIColor(hex: 0x0F1115, alpha: 0.2).cgColor)
        g.addPath(UIBezierPath(roundedRect: frame, cornerRadius: 2).cgPath)
        g.setFillColor(UIColor.white.cgColor)
        g.fillPath()
        g.restoreGState()
        if let photo {
            let inner = frame.insetBy(dx: p.b, dy: p.b)
            g.saveGState()
            g.clip(to: inner)
            // 칸을 꽉 채우도록 맞추고 넘치는 쪽은 자른다
            let k = max(inner.width / photo.size.width, inner.height / photo.size.height)
            let sz = CGSize(width: photo.size.width * k, height: photo.size.height * k)
            UIGraphicsPushContext(g)
            photo.draw(in: CGRect(x: inner.midX - sz.width / 2, y: inner.midY - sz.height / 2, width: sz.width, height: sz.height))
            UIGraphicsPopContext()
            g.restoreGState()
        }
        g.restoreGState()
        }
        guard parts.contains(.wire) else { return }
        // 뒤에서는 안쪽 고리가 종이 뒤로 들어간다
        wire(g, p, hide: [CGRect(x: -6.1, y: -5, width: 11.2, height: 60.6)])
    }
}
