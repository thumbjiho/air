import UIKit

/// 티켓 카드를 그린다. 월렛 패스 비율(343x430)이고, 양옆 절취 홈과 점선 아래로 세로 시계가 놓인다
enum TicketRenderer {
    static let W: CGFloat = 343
    static let H: CGFloat = 430
    /// 절취선의 높이와 홈의 반지름
    static let ny: CGFloat = 168
    static let notch: CGFloat = 6
    /// 보관한 조각이 온전한 티켓 자리 안에서 놓이는 높이
    static let keptTop: CGFloat = ((H - ny) / 2).rounded()
    static let faint: CGFloat = 0.25

    enum Anchor { case start, middle, end }

    // MARK: 서체

    static func font(_ f: TicketFont, size: CGFloat, weight: UIFont.Weight, tabular: Bool = false) -> UIFont {
        let bold = weight.rawValue >= UIFont.Weight.semibold.rawValue
        func named(_ n: String) -> UIFont { UIFont(name: n, size: size) ?? .systemFont(ofSize: size, weight: weight) }
        switch f {
        case .system:
            return tabular ? .monospacedDigitSystemFont(ofSize: size, weight: weight) : .systemFont(ofSize: size, weight: weight)
        case .rounded:
            let base = UIFont.systemFont(ofSize: size, weight: weight)
            return base.fontDescriptor.withDesign(.rounded).map { UIFont(descriptor: $0, size: size) } ?? base
        case .futura: return named(bold ? "Futura-Bold" : "Futura-Medium")
        case .didot: return named(bold ? "Didot-Bold" : "Didot")
        case .typer: return named(weight.rawValue >= UIFont.Weight.bold.rawValue ? "AmericanTypewriter-Bold" : bold ? "AmericanTypewriter-Semibold" : "AmericanTypewriter")
        case .din: return named("DINCondensed-Bold")
        case .marker: return named(bold ? "MarkerFelt-Wide" : "MarkerFelt-Thin")
        case .mono: return .monospacedSystemFont(ofSize: size, weight: weight)
        }
    }

    /// 한 장을 그리는 동안 쓰는 값들
    struct Pen {
        let g: CGContext
        let c: TicketTheme
        /// 본문 서체와 공항 코드 서체
        let body: TicketFont
        let title: TicketFont

        func attr(_ text: String, size: CGFloat, weight: UIFont.Weight, color: UIColor, alpha: CGFloat = 1, title: Bool = false, tabular: Bool = false) -> NSAttributedString {
            NSAttributedString(string: text, attributes: [
                .font: TicketRenderer.font(title ? self.title : body, size: size, weight: weight, tabular: tabular),
                .foregroundColor: color.withAlphaComponent(alpha),
            ])
        }

        func width(_ text: String, size: CGFloat, weight: UIFont.Weight = .regular, title: Bool = false) -> CGFloat {
            ceil(attr(text, size: size, weight: weight, color: .black, title: title).size().width * 100) / 100
        }

        /// 폭을 넘는 글자는 끝을 줄임표로 자른다
        func fit(_ text: String, size: CGFloat, max: CGFloat, weight: UIFont.Weight = .regular) -> String {
            if width(text, size: size, weight: weight) <= max { return text }
            var t = text
            while t.count > 1, width(t + "…", size: size, weight: weight) > max { t.removeLast() }
            return t.trimmingCharacters(in: .whitespaces) + "…"
        }

        /// 글자가 실제로 칠해지는 범위의 세로 중심(기준선에서 위로 얼마인지)
        func inkCenter(_ text: String, size: CGFloat) -> CGFloat {
            let line = CTLineCreateWithAttributedString(attr(text, size: size, weight: .regular, color: .black))
            let r = CTLineGetBoundsWithOptions(line, .useGlyphPathBounds)
            return r.midY
        }

        /// y는 글자의 기준선이다
        func text(_ s: NSAttributedString, x: CGFloat, y: CGFloat, anchor: Anchor = .start) {
            let line = CTLineCreateWithAttributedString(s)
            var ascent: CGFloat = 0, descent: CGFloat = 0, leading: CGFloat = 0
            let w = CGFloat(CTLineGetTypographicBounds(line, &ascent, &descent, &leading))
            let left = anchor == .start ? x : anchor == .middle ? x - w / 2 : x - w
            g.saveGState()
            g.textMatrix = .identity
            g.translateBy(x: left, y: y)
            g.scaleBy(x: 1, y: -1)
            g.textPosition = .zero
            CTLineDraw(line, g)
            g.restoreGState()
        }

        func text(_ s: String, x: CGFloat, y: CGFloat, size: CGFloat, weight: UIFont.Weight = .regular, color: UIColor, alpha: CGFloat = 1,
                  anchor: Anchor = .start, title: Bool = false, tabular: Bool = false) {
            text(attr(s, size: size, weight: weight, color: color, alpha: alpha, title: title, tabular: tabular), x: x, y: y, anchor: anchor)
        }

        func plane(x: CGFloat, y: CGFloat, scale: CGFloat, rotate: CGFloat = 0, color: UIColor) {
            g.saveGState()
            g.translateBy(x: x, y: y)
            g.rotate(by: rotate)
            g.scaleBy(x: scale, y: scale)
            g.addPath(PlaneGlyph.path().cgPath)
            g.setFillColor(color.cgColor)
            g.fillPath()
            g.restoreGState()
        }

        func bar(x: CGFloat, y: CGFloat, w: CGFloat, h: CGFloat, right: Bool = false) {
            let r = CGRect(x: right ? x - w : x, y: y, width: w, height: h)
            g.addPath(UIBezierPath(roundedRect: r, cornerRadius: min(4, h / 2)).cgPath)
            g.setFillColor(c.line.withAlphaComponent(0.45).cgColor)
            g.fillPath()
        }
    }

    // MARK: 외형

    /// 티켓 외형: 둥근 모서리와 양옆 절취 홈
    static func shellPath(corner r: CGFloat) -> UIBezierPath {
        let n = notch, p = UIBezierPath(), q = CGFloat.pi / 2
        p.move(to: CGPoint(x: r, y: 0))
        p.addLine(to: CGPoint(x: W - r, y: 0))
        p.addArc(withCenter: CGPoint(x: W - r, y: r), radius: r, startAngle: -q, endAngle: 0, clockwise: true)
        p.addLine(to: CGPoint(x: W, y: ny - n))
        p.addArc(withCenter: CGPoint(x: W, y: ny), radius: n, startAngle: -q, endAngle: q, clockwise: false)
        p.addLine(to: CGPoint(x: W, y: H - r))
        p.addArc(withCenter: CGPoint(x: W - r, y: H - r), radius: r, startAngle: 0, endAngle: q, clockwise: true)
        p.addLine(to: CGPoint(x: r, y: H))
        p.addArc(withCenter: CGPoint(x: r, y: H - r), radius: r, startAngle: q, endAngle: .pi, clockwise: true)
        p.addLine(to: CGPoint(x: 0, y: ny + n))
        p.addArc(withCenter: CGPoint(x: 0, y: ny), radius: n, startAngle: q, endAngle: -q, clockwise: false)
        p.addLine(to: CGPoint(x: 0, y: r))
        p.addArc(withCenter: CGPoint(x: r, y: r), radius: r, startAngle: .pi, endAngle: .pi * 1.5, clockwise: true)
        p.close()
        return p
    }

    /// 무늬와 광택. 같은 모양 위에 겹쳐 칠한다
    static func surface(_ g: CGContext, theme c: TicketTheme, pattern: TicketPattern, gloss: Bool, shape: CGPath) {
        let box = shape.boundingBoxOfPath
        if pattern != .none {
            g.saveGState()
            g.addPath(shape)
            g.clip()
            g.setAlpha(0.07)
            g.beginTransparencyLayer(auxiliaryInfo: nil)
            g.setFillColor(c.text.cgColor)
            g.setStrokeColor(c.text.cgColor)
            g.setLineCap(.butt)
            var y = floor(box.minY / 12) * 12
            while y < box.maxY {
                var x = floor(box.minX / 12) * 12
                while x < box.maxX {
                    g.saveGState()
                    g.translateBy(x: x, y: y)
                    g.clip(to: CGRect(x: 0, y: 0, width: 12, height: 12))
                    switch pattern {
                    case .dots:
                        g.fillEllipse(in: CGRect(x: 6 - 1.3, y: 6 - 1.3, width: 2.6, height: 2.6))
                    case .lines:
                        g.setLineWidth(1.2)
                        for (a, b) in [(CGPoint(x: -3, y: 3), CGPoint(x: 3, y: -3)), (CGPoint(x: 0, y: 12), CGPoint(x: 12, y: 0)), (CGPoint(x: 9, y: 15), CGPoint(x: 15, y: 9))] {
                            g.move(to: a); g.addLine(to: b)
                        }
                        g.strokePath()
                    case .grid:
                        g.setLineWidth(0.9)
                        g.move(to: CGPoint(x: 12, y: 0)); g.addLine(to: CGPoint(x: 0, y: 0)); g.addLine(to: CGPoint(x: 0, y: 12))
                        g.strokePath()
                    case .waves:
                        g.setLineWidth(1.1)
                        g.move(to: CGPoint(x: 0, y: 6))
                        g.addQuadCurve(to: CGPoint(x: 6, y: 6), control: CGPoint(x: 3, y: 2))
                        g.addQuadCurve(to: CGPoint(x: 12, y: 6), control: CGPoint(x: 9, y: 10))
                        g.strokePath()
                    case .none: break
                    }
                    g.restoreGState()
                    x += 12
                }
                y += 12
            }
            g.endTransparencyLayer()
            g.restoreGState()
        }
        if gloss {
            g.saveGState()
            g.addPath(shape)
            g.clip()
            let stops: [(CGFloat, UIColor)] = [
                (0, UIColor(white: 1, alpha: 0.42)), (0.3, UIColor(white: 1, alpha: 0.1)), (0.46, UIColor(white: 1, alpha: 0)),
                (0.62, UIColor(white: 1, alpha: 0.16)), (0.74, UIColor(white: 1, alpha: 0)), (1, UIColor(white: 0, alpha: 0.12)),
            ]
            // 흰색에서 검정으로 넘어가는 마지막 구간에서 색이 탁해지지 않게, 투명한 흰색과 투명한 검정을 같은 자리에 둔다
            var colors: [CGColor] = [], locs: [CGFloat] = []
            for (k, s) in stops.enumerated() {
                if k == stops.count - 1 { colors.append(UIColor(white: 0, alpha: 0).cgColor); locs.append(0.74) }
                colors.append(s.1.cgColor); locs.append(s.0)
            }
            if let grad = CGGradient(colorsSpace: CGColorSpaceCreateDeviceRGB(), colors: colors as CFArray, locations: locs) {
                // SVG의 objectBoundingBox 그라데이션: 상자를 단위 정사각형으로 보고 대각선으로 흐른다
                g.translateBy(x: box.minX, y: box.minY)
                g.scaleBy(x: box.width, y: box.height)
                g.drawLinearGradient(grad, start: .zero, end: CGPoint(x: 1, y: 1), options: [])
            }
            g.restoreGState()
        }
    }

    private static func shell(_ pen: Pen, _ f: Flight, plain: Bool = false) {
        let g = pen.g, path = shellPath(corner: f.corner.radius).cgPath
        g.addPath(path)
        g.setFillColor(pen.c.card.cgColor)
        g.fillPath()
        if plain { return }
        surface(g, theme: pen.c, pattern: f.pattern, gloss: f.gloss, shape: path)
        g.saveGState()
        g.move(to: CGPoint(x: notch + 8, y: ny))
        g.addLine(to: CGPoint(x: W - notch - 8, y: ny))
        g.setStrokeColor(pen.c.line.cgColor)
        g.setLineWidth(1.5)
        g.setLineCap(.round)
        g.setLineDash(phase: 0, lengths: [1, 6])
        g.strokePath()
        g.restoreGState()
    }

    // MARK: 완성된 티켓

    private static func header(_ pen: Pen, _ f: Flight) {
        let c = pen.c, cx = W / 2
        let no = f.no.trimmingCharacters(in: .whitespaces).uppercased(), airline = f.airline.trimmingCharacters(in: .whitespaces)
        // 항공사 · 편명. 비어 있으면 자리를 지키도록 '없음'을 적는다
        let s = NSMutableAttributedString()
        s.append(pen.attr(pen.fit(airline.isEmpty ? "항공사 없음" : airline, size: 13, max: 190) + " · ", size: 13, weight: .regular, color: c.muted))
        if no.isEmpty { s.append(pen.attr("편명 없음", size: 13, weight: .regular, color: c.muted)) }
        else { s.append(pen.attr(pen.fit(no, size: 13, max: 80, weight: .semibold), size: 13, weight: .semibold, color: c.text)) }
        pen.text(s, x: cx, y: 32, anchor: .middle)
    }

    private static func pass(_ pen: Pen, _ f: Flight, _ time: FlightTime) {
        let c = pen.c, L: CGFloat = 20, R = W - 20, cx = W / 2
        shell(pen, f)
        header(pen, f)
        // 도시, 공항 코드 순
        pen.text(pen.fit(f.from.place, size: 13, max: 146), x: L, y: 62, size: 13, color: c.muted)
        pen.text(pen.fit(f.to.place, size: 13, max: 146), x: R, y: 62, size: 13, color: c.muted, anchor: .end)
        pen.text(f.from.code.uppercased(), x: L, y: 102, size: 40, weight: .bold, color: c.text, title: true)
        pen.text(f.to.code.uppercased(), x: R, y: 102, size: 40, weight: .bold, color: c.text, anchor: .end, title: true)
        pen.plane(x: cx, y: 91, scale: 1.3, color: c.text)
        pen.text(TimeCalc.spanText(time.min), x: cx, y: 128, size: 13, weight: .semibold, color: c.text, anchor: .middle)

        // 탑승권 시각: 출발지 기준 출발, 도착지 기준 도착
        let d1 = TimeCalc.parts(time.dep, f.from.tz), a2 = TimeCalc.parts(time.arr, f.to.tz)
        pen.text(d1.dateLong, x: L, y: 128, size: 13, weight: .semibold, color: c.text)
        pen.text(d1.ampm, x: L, y: 146, size: 13, color: c.muted)
        pen.text(a2.dateLong, x: R, y: 128, size: 13, weight: .semibold, color: c.text, anchor: .end)
        pen.text(a2.ampm, x: R, y: 146, size: 13, color: c.muted, anchor: .end)

        columns(pen, f, time, L: L, R: R, y0: 216, y1: 410, size: 13, minGap: 22)
    }

    /// 세로로 세운 두 줄 시계: 왼쪽 열은 출발지, 오른쪽 열은 도착지. 시간은 위에서 아래로 흐르고, 줄은 같은 간격으로 놓는다
    private static func columns(_ pen: Pen, _ f: Flight, _ time: FlightTime, L: CGFloat, R: CGFloat, y0: CGFloat, y1: CGFloat, size: CGFloat, minGap: CGFloat) {
        let g = pen.g, c = pen.c, dep = time.dep, arr = time.arr
        // 숫자 간격: 짧은 비행은 15분·30분, 긴 비행은 1시간의 배수
        let perMin = (y1 - y0) / CGFloat(time.min)
        let every = [15, 30].first { CGFloat($0) * perMin >= minGap } ?? 60
        let step = every < 60 ? 1 : max(1, Int(ceil(minGap / (60 * perMin))))
        let mid = (L + R) / 2, ya = y0 - size * 0.36, yb = y1 - size * 0.36, ym = (ya + yb) / 2, inner: CGFloat = 28

        // 시차가 없으면 시간대 대신 가운데에 '시차 없음'만 적는다
        let noDiff = TimeCalc.offset(dep, f.from.tz) == TimeCalc.offset(dep, f.to.tz) && TimeCalc.offset(arr, f.from.tz) == TimeCalc.offset(arr, f.to.tz)
        let ly = y0 - 20
        if noDiff {
            pen.text("시차 없음", x: mid, y: ly, size: size, color: c.text, alpha: faint, anchor: .middle)
        } else {
            // 왼쪽 끝에 출발지 시간대, 가운데 시차, 오른쪽 끝에 도착지 시간대
            func zone(_ tz: String) -> String {
                let m = Int((Double(TimeCalc.offset(dep, tz)) / 60000).rounded()), a = abs(m)
                return "UTC\(m < 0 ? "\u{2212}" : "+")\(a / 60):\(TimeCalc.pad(a % 60))"
            }
            pen.text(zone(f.from.tz), x: L, y: ly, size: size, color: c.text, alpha: faint)
            pen.text(zone(f.to.tz), x: R, y: ly, size: size, color: c.text, alpha: faint, anchor: .end)
            pen.text(TimeCalc.diffShort(f, time), x: mid, y: ly, size: size, color: c.text, alpha: faint, anchor: .middle)
        }

        // 줄은 출발지 시계의 정시에 맞춰 고르고, 두 열이 같은 줄에서 같은 순간을 보여 준다. 출발·도착과 10분 안쪽으로 붙는 것은 뺀다
        let instants = TimeCalc.ticks(dep: dep, arr: arr, tz: f.from.tz, every: every).filter { k in
            k.t - dep >= 600_000 && arr - k.t >= 600_000 && (every < 60 || Int(ceil(Double(k.t - dep) / 3_600_000)) % step == 0)
        }.map(\.t)
        let rowGap = (y1 - y0) / CGFloat(instants.count + 1)

        // 가운데 비행선: 출발 순간에서 도착 순간까지
        g.saveGState()
        g.setStrokeColor(c.line.cgColor)
        g.setLineWidth(1.5)
        g.setLineCap(.round)
        g.move(to: CGPoint(x: mid, y: ya)); g.addLine(to: CGPoint(x: mid, y: ym - 16))
        g.move(to: CGPoint(x: mid, y: ym + 16)); g.addLine(to: CGPoint(x: mid, y: yb))
        g.strokePath()
        g.restoreGState()
        pen.plane(x: mid, y: ym, scale: 0.85, rotate: .pi / 2, color: c.text)
        g.setFillColor(c.text.cgColor)
        g.fillEllipse(in: CGRect(x: mid - 2.5, y: ya - 2.5, width: 5, height: 5))
        g.fillEllipse(in: CGRect(x: mid - 2.5, y: yb - 2.5, width: 5, height: 5))

        let stops = [dep] + instants + [arr]
        let timeW = pen.width("00:00", size: size)
        let nudge = pen.inkCenter("00:00", size: size) - pen.inkCenter("12월 31일", size: size)
        for left in [true, false] {
            let tz = left ? f.from.tz : f.to.tz
            let rows = stops.enumerated().map { (i, t) in (p: TimeCalc.parts(t, tz), y: y0 + CGFloat(i) * rowGap) }
            guard let first = rows.first, let last = rows.last else { continue }
            // 탑승권에 찍히는 쪽(왼쪽 열은 위, 오른쪽 열은 아래)이 가장 진하다
            func fade(_ y: CGFloat) -> CGFloat {
                let k = (y - y0) / (y1 - y0)
                return 1 - (1 - faint) * (left ? k : 1 - k)
            }
            func weight(_ y: CGFloat) -> UIFont.Weight { fade(y) > 0.99 ? .semibold : .regular }
            // 날짜는 카드 바깥쪽 끝, 시각은 비행선 옆
            let tx = left ? mid - inner - timeW : mid + inner, dx = left ? L : R
            func put(_ y: CGFloat, _ s: String) {
                pen.text(s, x: left ? tx + timeW : tx, y: y, size: size, weight: weight(y), color: c.text, alpha: fade(y), anchor: left ? .end : .start, tabular: true)
            }
            // 한글이 섞인 날짜는 숫자보다 위아래로 넓게 칠해진다. 칠해진 범위의 가운데가 시각과 같은 높이에 오도록 옮긴다
            func date(_ y: CGFloat, _ p: ClockParts) {
                pen.text(p.dateLong, x: dx, y: y - nudge, size: size, weight: weight(y), color: c.text, alpha: fade(y), anchor: left ? .start : .end)
            }
            // 옅은 쪽 날짜(왼쪽 열 아래, 오른쪽 열 위)는 같은 열의 진한 날짜와 다를 때만 쓴다
            let sameDay = first.p.dateLong == last.p.dateLong && first.p.y == last.p.y
            put(y0, first.p.hm); if left || !sameDay { date(y0, first.p) }
            put(y1, last.p.hm); if !left || !sameDay { date(y1, last.p) }
            for r in rows.dropFirst().dropLast() { put(r.y, r.p.hm) }
            // 날짜가 바뀌는 자리: 카드 바깥쪽으로 뻗는 점선. 00:00 줄이 있으면 그 줄에, 없으면 날짜가 달라지는 두 줄 사이에 긋는다
            for n in rows.indices.dropFirst() where rows[n].p.d != rows[n - 1].p.d {
                let r = rows[n], onRow = r.p.h == 0 && r.p.mi == 0, y = onRow ? r.y : (r.y + rows[n - 1].y) / 2
                let stop = (y == y1 && (!left || !sameDay)) ? pen.width(last.p.dateLong, size: size) + 7 : 0
                let a = left ? L + stop : tx + timeW + 7, b = left ? tx - 7 : R - stop
                if b - a < 6 { continue }
                g.saveGState()
                g.setStrokeColor(c.text.withAlphaComponent(fade(y)).cgColor)
                g.setLineWidth(1.5)
                g.setLineCap(.round)
                g.setLineDash(phase: 0, lengths: [0.1, 4.5])
                g.move(to: CGPoint(x: a, y: y - size * 0.36)); g.addLine(to: CGPoint(x: b, y: y - size * 0.36))
                g.strokePath()
                g.restoreGState()
            }
        }
    }

    // MARK: 아직 다 채우지 않은 티켓

    /// 들어온 값만 보여 주고 나머지는 옅은 막대로 자리를 잡아 둔다
    private static func draft(_ pen: Pen, _ f: Flight) {
        let g = pen.g, c = pen.c, L: CGFloat = 20, R = W - 20, cx = W / 2
        shell(pen, f)
        if !f.no.trimmingCharacters(in: .whitespaces).isEmpty || !f.airline.trimmingCharacters(in: .whitespaces).isEmpty { header(pen, f) }
        else { pen.bar(x: cx - 50, y: 22, w: 100, h: 12) }
        for (a, x, right) in [(f.from, L, false), (f.to, R, true)] {
            let anchor: Anchor = right ? .end : .start
            if !a.place.isEmpty { pen.text(pen.fit(a.place, size: 13, max: 146), x: x, y: 62, size: 13, color: c.muted, anchor: anchor) }
            else { pen.bar(x: x, y: 52, w: 56, h: 12, right: right) }
            if !a.code.isEmpty { pen.text(a.code.uppercased(), x: x, y: 102, size: 40, weight: .bold, color: c.text, anchor: anchor, title: true) }
            else { pen.bar(x: x, y: 73, w: 84, h: 30, right: right) }
            pen.bar(x: x, y: 118, w: 62, h: 12, right: right)
            pen.bar(x: x, y: 136, w: 54, h: 12, right: right)
        }
        pen.plane(x: cx, y: 91, scale: 1.3, color: c.line)
        pen.bar(x: cx - 22, y: 118, w: 44, h: 12)
        // 세로 시계 자리
        let y0: CGFloat = 216, y1: CGFloat = 410, ya = y0 - 4.7, yb = y1 - 4.7, ym = (ya + yb) / 2
        g.saveGState()
        g.setStrokeColor(c.line.cgColor); g.setLineWidth(1.5); g.setLineCap(.round)
        g.move(to: CGPoint(x: cx, y: ya)); g.addLine(to: CGPoint(x: cx, y: ym - 16))
        g.move(to: CGPoint(x: cx, y: ym + 16)); g.addLine(to: CGPoint(x: cx, y: yb))
        g.strokePath()
        g.restoreGState()
        pen.plane(x: cx, y: ym, scale: 0.85, rotate: .pi / 2, color: c.line)
        g.setFillColor(c.line.cgColor)
        g.fillEllipse(in: CGRect(x: cx - 2.5, y: ya - 2.5, width: 5, height: 5))
        g.fillEllipse(in: CGRect(x: cx - 2.5, y: yb - 2.5, width: 5, height: 5))
        for i in 0...6 {
            let y = y0 + (y1 - y0) * CGFloat(i) / 6 - 10
            pen.bar(x: cx - 28, y: y, w: 34, h: 11, right: true)
            pen.bar(x: cx + 28, y: y, w: 34, h: 11)
        }
        pen.bar(x: L, y: y0 - 10, w: 52, h: 11)
        pen.bar(x: R, y: y1 - 10, w: 52, h: 11, right: true)
    }

    // MARK: 그리기 진입점

    private static func pen(_ g: CGContext, _ f: Flight) -> Pen {
        // 범위가 '공항 코드만'이면 코드에만 그 서체를 쓰고, 본문은 읽기 쉬운 기본 서체로 둔다
        Pen(g: g, c: .of(f.color), body: f.fontScope == .all ? f.font : .system, title: f.font)
    }

    /// 온전한 티켓의 앞면. 아직 계산할 수 없는 티켓은 자리만 잡아 그린다
    static func drawFront(_ g: CGContext, _ f: Flight) {
        let p = pen(g, f)
        if let t = try? TimeCalc.compute(f) { pass(p, f, t) } else { draft(p, f) }
    }

    /// 뒷면: 인쇄되지 않은 빈 종이
    static func drawBlank(_ g: CGContext, _ f: Flight) {
        shell(pen(g, f), f, plain: true)
    }

    /// 꾸미기에서 보여 주는 조각(220x140): 고른 색·무늬·광택·모서리·서체만 담는다
    static func drawLook(_ g: CGContext, _ f: Flight) {
        let p = pen(g, f), w: CGFloat = 220, h: CGFloat = 140, k = (f.corner.radius * 1.4).rounded()
        let path = UIBezierPath(roundedRect: CGRect(x: 0, y: 0, width: w, height: h), cornerRadius: k).cgPath
        g.addPath(path)
        g.setFillColor(p.c.card.cgColor)
        g.fillPath()
        surface(g, theme: p.c, pattern: f.pattern, gloss: f.gloss, shape: path)
        // 큰 글자는 공항 코드, 작은 글자는 본문을 대신한다
        p.text("ICN", x: 20, y: 92, size: 52, weight: .bold, color: p.c.text, title: true)
        p.text("12:30", x: w - 20, y: 92, size: 20, weight: .semibold, color: p.c.muted, anchor: .end)
    }

    // MARK: 이미지

    enum Face: Hashable { case front, blank, keptFront, keptBack, look }

    private static let cache = NSCache<NSString, UIImage>()

    private static func key(_ f: Flight, _ face: Face, _ scale: CGFloat, _ parts: KeptParts) -> NSString {
        var g = f
        g.id = ""
        if face != .keptFront && face != .keptBack { g.photo = nil; g.kept = false }
        var h = Hasher()
        h.combine(g); h.combine(face); h.combine(scale); h.combine(parts)
        return "\(h.finalize())" as NSString
    }

    static func image(_ f: Flight, _ face: Face, photo: UIImage? = nil, scale: CGFloat = 3, parts: KeptParts = .all) -> UIImage {
        let k = key(f, face, scale, parts)
        if let hit = cache.object(forKey: k) { return hit }
        let size = face == .look ? CGSize(width: 220, height: 140) : CGSize(width: W, height: H)
        let fmt = UIGraphicsImageRendererFormat()
        fmt.scale = scale
        fmt.opaque = false
        let img = UIGraphicsImageRenderer(size: size, format: fmt).image { ctx in
            let g = ctx.cgContext
            switch face {
            case .front: drawFront(g, f)
            case .blank: drawBlank(g, f)
            case .look: drawLook(g, f)
            case .keptFront: KeptRenderer.drawFront(g, f, parts: parts)
            case .keptBack: KeptRenderer.drawBack(g, f, photo: photo, parts: parts)
            }
        }
        cache.setObject(img, forKey: k)
        return img
    }

    /// 저장용 이미지. 보관한 티켓은 위 조각만 딱 감싼다
    static func exportImage(_ f: Flight) -> UIImage {
        let size = CGSize(width: W, height: f.kept ? ny : H)
        let fmt = UIGraphicsImageRendererFormat()
        fmt.scale = 3
        fmt.opaque = false
        return UIGraphicsImageRenderer(size: size, format: fmt).image { ctx in
            let g = ctx.cgContext
            if f.kept { g.clip(to: CGRect(x: -2, y: -2, width: W + 4, height: ny + 2)) }
            drawFront(g, f)
        }
    }

    static func exportName(_ f: Flight) -> String {
        let date = "\(f.dep.y)-\(TimeCalc.pad(f.dep.m))-\(TimeCalc.pad(f.dep.d))"
        return [f.no, "\(f.from.code)-\(f.to.code)", date, "pass"].filter { !$0.isEmpty }.joined(separator: "_").uppercased() + ".png"
    }
}
