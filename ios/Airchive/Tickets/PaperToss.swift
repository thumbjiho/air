import UIKit

/// 티켓을 버리는 두 가지 방식. 웹앱 toss.js의 paperPlane, paperHalves를 Core Animation으로 옮긴 것이다.
/// 변환 행렬은 CSS와 같은 순서로 쌓고, 매 프레임 경과 시간에서 자세를 직접 계산해 써 넣는다.
enum PaperToss {
    /// 검증용: 1보다 크면 그만큼 느리게 재생한다
    static var slowdown: Double = 1

    /// 클래식 다트 종이비행기 순서로 접어 오른쪽 위로 날린다.
    /// 1) 위쪽 두 모서리를 가운데 선으로  2) 비스듬한 변을 다시 가운데 선으로  3) 가운데 선에서 반으로
    /// 4) 날개를 바깥으로 내려 접고  5) 수평으로 편 뒤  6) 앞코 방향으로 날아간다
    static func plane(in host: UIView, frame: CGRect, image: UIImage, paper: UIColor, completion: @escaping () -> Void) {
        let W = frame.width, H = frame.height, a = W / 2
        guard W > 0, H > 0 else { DispatchQueue.main.async(execute: completion); return }
        let size = frame.size
        let art = printed(image)
        let paperColor = paper.cgColor
        let blank = shaded(paper, 0.035)
        // 두 번째로 접는 선은 앞코에서 22.5도로 내려간다. 비스듬한 변(45도)이 가운데 선에 딱 포개지는 각도다
        let y2 = min(H, a / tan(.pi / 8)), yc = a * CGFloat(2).squareRoot()
        // 날개를 접는 선: 앞코에서 시작해 꼬리에서 가운데 선과 KEEL만큼 떨어진다
        let KEEL: CGFloat = 50

        let wrap = makeStage(in: host, frame: frame, perspective: 1300)
        let craft = group()
        wrap.addSublayer(craft)

        // 접기는 FOLD를 기준으로 한 비율로 시각을 정하고, 날아가는 데에는 FLY만큼 더 쓴다 (단위 ms)
        let fold = TossCurve(0.45, 0, 0.2, 1)
        let FOLD: CGFloat = 3900, FLY: CGFloat = 780, dur = FOLD * 0.8 + FLY
        let at: (CGFloat) -> CGFloat = { FOLD * $0 }
        let on: (CGFloat) -> CGFloat = { $0 * FOLD / dur }

        struct Move { let layer: CALayer; let from: CGFloat; let len: CGFloat; let pose: (CGFloat) -> CATransform3D }
        struct Show { let layer: CALayer; let from: CGFloat; let to: CGFloat }
        var moves: [Move] = []
        var shows: [Show] = []

        // 다각형을 날개 접는 선으로 잘라 몸통 쪽이나 날개 쪽만 남긴다 (왼쪽 기준 좌표)
        let cutBy: ([CGPoint], Bool) -> [CGPoint] = { pts, keel in
            let val: (CGPoint) -> CGFloat = { p in ((p.x - a) + KEEL * p.y / H) * (keel ? 1 : -1) }
            var out: [CGPoint] = []
            for (i, A) in pts.enumerated() {
                let B = pts[(i + 1) % pts.count], sa = val(A), sb = val(B)
                if sa >= 0 { out.append(A) }
                if (sa >= 0) != (sb >= 0) {
                    let t = sa / (sa - sb)
                    out.append(CGPoint(x: A.x + (B.x - A.x) * t, y: A.y + (B.y - A.y) * t))
                }
            }
            return out
        }
        // 두 번째 접는 선에 대한 대칭: 접혀 넘어가기 전의 자리를 구한다
        let dl = hypot(a, y2), ux2 = -a / dl, uy2 = y2 / dl
        let flipped: (CGPoint) -> CGPoint = { p in
            let px = p.x - a, d = px * ux2 + p.y * uy2
            return CGPoint(x: a + 2 * d * ux2 - px, y: 2 * d * uy2 - p.y)
        }
        // 조각마다 바깥으로 0.7pt씩 넓혀 서로 살짝 겹치게 한다. 딱 맞닿게 자르면 이음매가 선으로 비친다
        let grow: ([CGPoint]) -> [CGPoint] = { pts in
            let n = CGFloat(pts.count)
            let cx = pts.reduce(0) { $0 + $1.x } / n, cy = pts.reduce(0) { $0 + $1.y } / n
            return pts.map { p in
                let h = hypot(p.x - cx, p.y - cy)
                let d = h == 0 ? 1 : h
                return CGPoint(x: p.x + (p.x - cx) / d * 0.7, y: p.y + (p.y - cy) / d * 0.7)
            }
        }
        let nose = CGPoint(x: a, y: 0), middle = CGPoint(x: a, y: H / 2)

        for side: CGFloat in [-1, 1] {
            // 왼쪽(-1)을 기준으로 좌표를 잡고, 오른쪽은 가운데 선에 대해 뒤집는다
            let m: (CGPoint) -> CGPoint = { side < 0 ? $0 : CGPoint(x: W - $0.x, y: $0.y) }
            let poly: ([CGPoint], Bool) -> [CGPoint] = { pts, mirror in
                grow(pts).map { q in mirror ? CGPoint(x: W - m(q).x, y: q.y) : m(q) }
            }
            // 앞코를 지나는 접는 선(ux, uy)을 축으로 돌린다. 오른쪽은 축의 x와 각도의 부호가 반대다
            let turn: (CGFloat, CGFloat, CGFloat) -> CATransform3D = { ux, uy, deg in
                spin(about: nose, axis: CGPoint(x: -side * ux, y: uy), deg: -side * deg)
            }
            // 앞면은 인쇄된 티켓, 뒷면은 빈 종이. 뒷면은 접는 선에 대해 미리 뒤집어 두어, 조각이 넘어간 뒤에 제자리에서 보인다
            let front: ([CGPoint], CGFloat) -> CALayer = { pts, z in
                leaf(poly(pts, false), in: size, art: art, color: paperColor, css: CATransform3DMakeTranslation(0, 0, z))
            }
            let back: ([CGPoint], CGFloat, CGFloat, CGFloat) -> CALayer = { pts, ux, uy, z in
                leaf(poly(pts, false), in: size, art: nil, color: blank, css: CATransform3DTranslate(turn(ux, uy, 180), 0, 0, -z))
            }
            // 종이의 아랫면: 반으로 접으면 몸통 바깥과 날개 밑으로 드러난다
            let under: ([CGPoint]) -> CALayer = { pts in
                let flip = spin(about: middle, axis: CGPoint(x: 0, y: 1), deg: 180)
                return leaf(poly(pts, true), in: size, art: nil, color: blank, css: CATransform3DTranslate(flip, 0, 0, 0.2))
            }
            let flat: ([CGPoint], CGFloat) -> CALayer = { pts, z in
                let l = leaf(poly(pts, false), in: size, art: nil, color: blank, css: CATransform3DMakeTranslation(0, 0, z))
                l.isHidden = true
                return l
            }

            let half = group(), wing = group()
            let body = [CGPoint(x: a, y: 0), CGPoint(x: 0, y: y2), CGPoint(x: 0, y: H), CGPoint(x: a, y: H)]
            let landing = [CGPoint(x: a, y: 0), CGPoint(x: a, y: yc), CGPoint(x: 0, y: y2)]
            for (holder, keel) in [(half, true), (wing, false)] {
                let part = cutBy(body, keel), land = cutBy(landing, keel), second = group()
                if part.count > 2 {
                    holder.addSublayer(front(part, 0))
                    holder.addSublayer(under(part))
                }
                // 두 번째로 접히는 조각도 몸통 몫과 날개 몫으로 나눠 둔다. 접히는 동안에는 똑같이 움직이고, 날개를 접을 때 갈라진다
                if land.count > 2 {
                    second.addSublayer(front(land.map(flipped), -0.6))
                    second.addSublayer(back(land, a, -y2, -0.6))
                }
                if !keel {
                    // 첫 번째 모서리 조각과, 두 번째로 접을 때 함께 꺾이는 그 조각의 바깥쪽
                    let q = a * (1 - a / y2), first = group()
                    let moving = flat([CGPoint(x: a, y: 0), CGPoint(x: 0, y: a), CGPoint(x: q, y: a)], -0.45)
                    let staying = flat([CGPoint(x: a, y: 0), CGPoint(x: q, y: a), CGPoint(x: a, y: a)], 0.2)
                    first.addSublayer(front([CGPoint(x: 0, y: 0), CGPoint(x: a, y: 0), CGPoint(x: 0, y: a)], -0.3))
                    first.addSublayer(back([CGPoint(x: a, y: 0), CGPoint(x: 0, y: a), CGPoint(x: a, y: a)], 1, -1, -0.3))
                    second.addSublayer(moving)
                    second.addSublayer(first)
                    half.addSublayer(staying)
                    moves.append(Move(layer: first, from: 0.02, len: 0.15) { e in turn(1, -1, 180 * e) })
                    // 첫 조각은 다 넘어간 뒤 두 번째 접는 선으로 갈라진 두 조각에게 자리를 넘긴다
                    shows.append(Show(layer: first, from: -1, to: at(0.185)))
                    shows.append(Show(layer: moving, from: at(0.185), to: .infinity))
                    shows.append(Show(layer: staying, from: at(0.185), to: at(0.385)))
                }
                holder.addSublayer(second)
                moves.append(Move(layer: second, from: 0.19, len: 0.17) { e in turn(a, -y2, 180 * e) })
            }
            half.addSublayer(wing)
            craft.addSublayer(half)
            // 반으로 접기: 양쪽이 가운데 선을 축으로 일어나 맞붙는다
            moves.append(Move(layer: half, from: 0.4, len: 0.12) { e in
                spin(about: middle, axis: CGPoint(x: 0, y: 1), deg: -side * 88 * e)
            })
            // 날개: 접는 선에서 바깥으로 끝까지 내려 접었다가 수평으로 편다
            moves.append(Move(layer: wing, from: 0.54, len: 0.2) { e in
                let deg: CGFloat = e < 0.56 ? -174 * fold(e / 0.56) : -174 + 86 * fold((e - 0.56) / 0.44)
                return turn(-KEEL, H, deg)
            })
        }

        // 접는 동안에는 크기를 그대로 두고 비스듬히 눕혀 입체만 드러낸다. 다 접히면 뒤로 살짝 당겼다가 오른쪽 위로 호를 그리며 날아간다
        struct Key { let offset: CGFloat; let v: [CGFloat]; let ease: TossCurve? }
        let cx = frame.minX + W / 2, cy = frame.minY + H / 2
        let dx = host.bounds.width - cx + 140, dy = -cy - 140, kx = dx * 0.4, ky = dy * 0.06 + 40
        let N = 48
        // 값의 순서: x, y, rotateZ, rotateX, rotateY, scale
        var keys: [Key] = [
            Key(offset: 0, v: [0, 0, 0, 0, 0, 1], ease: fold),
            Key(offset: on(0.38), v: [0, 0, 0, 0, 0, 1], ease: fold),
            Key(offset: on(0.52), v: [0, 0, 12, 34, 24, 1], ease: fold),
            Key(offset: on(0.74), v: [0, 6, 30, 56, 16, 1], ease: TossCurve(0.4, 0, 0.3, 1)),
            Key(offset: on(0.8), v: [-30, 34, 46, 58, 10, 1], ease: TossCurve(0.3, 0, 0.7, 1)),
        ]
        for k in 1...N {
            let s = CGFloat(k) / CGFloat(N)
            let t = 1 - pow(1 - s, 2.4), r = 1 - t
            let x = 2 * r * t * kx + t * t * dx - 30 * r * r
            let y = 2 * r * t * ky + t * t * dy + 34 * r * r
            let tx = 2 * (1 - 2 * t) * kx + 2 * t * dx
            let ty = 2 * (1 - 2 * t) * ky + 2 * t * dy
            let heading = atan2(tx, -ty) * 180 / .pi
            let sc = pow(r, 1.5) + 0.012
            keys.append(Key(offset: on(0.8) + (1 - on(0.8)) * s, v: [x, y, heading, 58, 10 * r, sc], ease: nil))
        }
        let pivot = CGPoint(x: W * 0.5, y: H * 0.45)
        let easeIn = TossCurve(0.42, 0, 1, 1)

        let step: (CGFloat) -> Bool = { ms in
            let t = min(max(ms, 0), dur)
            for mv in moves {
                let p = min(max((t - at(mv.from)) / at(mv.len), 0), 1)
                mv.layer.transform = mv.pose(fold(p))
            }
            for s in shows { s.layer.isHidden = !(t >= s.from && t < s.to) }
            // 자세: 키프레임마다 따로 가감속을 주고, 전체 시간축은 건드리지 않는다
            let P = t / dur
            var i = 0
            while i < keys.count - 2 && P >= keys[i + 1].offset { i += 1 }
            let k0 = keys[i], k1 = keys[i + 1], span = k1.offset - k0.offset
            var u = span > 0 ? min(max((P - k0.offset) / span, 0), 1) : 1
            if let ease = k0.ease { u = ease(u) }
            var v: [CGFloat] = []
            for j in 0..<6 { v.append(k0.v[j] + (k1.v[j] - k0.v[j]) * u) }
            var tr = CATransform3DIdentity
            tr = CATransform3DTranslate(tr, pivot.x, pivot.y, 0)
            tr = CATransform3DTranslate(tr, v[0], v[1], 0)
            tr = CATransform3DRotate(tr, rad(v[2]), 0, 0, 1)
            tr = CATransform3DRotate(tr, rad(v[3]), 1, 0, 0)
            tr = CATransform3DRotate(tr, rad(v[4]), 0, 1, 0)
            tr = CATransform3DScale(tr, v[5], v[5], 1)
            tr = CATransform3DTranslate(tr, -pivot.x, -pivot.y, 0)
            craft.transform = tr
            // 맨 끝에서만 사라진다
            let q = easeIn(P)
            wrap.opacity = q < 0.975 ? 1 : Float(1 - easeIn((q - 0.975) / 0.025))
            return ms >= dur
        }
        Ticker.run(step: step) {
            wrap.removeFromSuperlayer()
            completion()
        }
    }

    /// 반으로 접고, 또 반으로 접고, 다섯 번이나 여섯 번을 접어 작은 뭉치가 되면 툭 떨어진다.
    /// 종이를 여러 겹으로 관리하면서, 접을 때마다 모든 겹을 접는 선에서 잘라 한쪽을 선을 축으로 넘긴다.
    static func halves(in host: UIView, frame: CGRect, image: UIImage, paper: UIColor, band: ClosedRange<CGFloat>?, completion: @escaping () -> Void) {
        guard frame.width > 0, frame.height > 0 else { DispatchQueue.main.async(execute: completion); return }
        let run = Halves(host: host, frame: frame, image: image, paper: paper, band: band)
        Ticker.run(step: { run.step($0) }, finish: completion)
    }
}

// MARK: - 반 접기

private final class Halves {
    /// 조각 하나: 앞면(인쇄)과 뒷면(빈 종이)을 등을 맞대어 둔다. M은 종이 위의 자리를 지금 놓인 자리로 옮기는 변환이다
    private final class Piece {
        let poly: [CGPoint]
        var M: CATransform3D
        var front = CALayer(), back = CALayer()
        init(poly: [CGPoint], M: CATransform3D) { self.poly = poly; self.M = M }
    }
    private enum Next { case fold, settle, fall }
    private enum Stage {
        case wait(until: CGFloat, then: Next)
        case folding(start: CGFloat, dur: CGFloat)
        case falling(start: CGFloat)
    }
    private struct Key { let offset: CGFloat; let x: CGFloat; let y: CGFloat; let rot: CGFloat; let ease: TossCurve? }

    private let W: CGFloat, H: CGFloat, size: CGSize
    private let wrap: CALayer, sheet = group()
    private let art: CGImage?, paperColor: CGColor, blank: CGColor
    private let cx0: CGFloat, cy0: CGFloat, fallDistance: CGFloat
    private let count: Int
    private var pieces: [Piece] = []
    private var stage: Stage = .wait(until: 90, then: .fold)
    private var k = 0

    // 지금 접는 중인 한 번
    private var flap = group()
    private var moved: [Piece] = []
    private var c = CGPoint.zero, d = CGPoint.zero, top: CGFloat = 0, turn: CGFloat = 0
    private let foldEase = TossCurve(0.5, 0, 0.2, 1)

    // 접힌 뭉치를 가운데로 옮기는 이동
    private var shiftFrom = CGPoint.zero, shiftTo = CGPoint.zero, shiftStart: CGFloat = -.infinity
    private let shiftEase = TossCurve(0.4, 0, 0.2, 1)

    // 떨어지기
    private var pivot = CGPoint.zero
    private var keys: [Key] = []
    private var total: CGFloat = 1
    private var pose: (x: CGFloat, y: CGFloat, rot: CGFloat) = (0, 0, 0)

    init(host: UIView, frame: CGRect, image: UIImage, paper: UIColor, band: ClosedRange<CGFloat>?) {
        W = frame.width; H = frame.height; size = frame.size
        art = printed(image)
        paperColor = paper.cgColor
        blank = shaded(paper, 0.05)
        wrap = makeStage(in: host, frame: frame, perspective: 1200)
        // 보관한 티켓은 위 조각만 그려져 있으므로 그 띠를 종이로 본다
        let y0 = (band?.lowerBound ?? 0) * H, y1 = (band?.upperBound ?? 1) * H
        cx0 = W / 2; cy0 = (y0 + y1) / 2
        fallDistance = host.bounds.height - (frame.minY + cy0) + 180
        count = 5 + (CGFloat.random(in: 0..<1) < 0.4 ? 1 : 0)
        wrap.addSublayer(sheet)
        let whole = Piece(poly: [CGPoint(x: 0, y: y0), CGPoint(x: W, y: y0), CGPoint(x: W, y: y1), CGPoint(x: 0, y: y1)], M: CATransform3DIdentity)
        make(whole, in: sheet)
        pieces = [whole]
    }

    private func make(_ piece: Piece, in parent: CALayer) {
        piece.front = leaf(piece.poly, in: size, art: art, color: paperColor, css: CATransform3DIdentity)
        piece.back = leaf(piece.poly.map { CGPoint(x: W - $0.x, y: $0.y) }, in: size, art: nil, color: blank, css: CATransform3DIdentity)
        place(piece)
        parent.addSublayer(piece.front)
        parent.addSublayer(piece.back)
    }

    private func place(_ piece: Piece) {
        setCSS(piece.front, piece.M)
        // 뒷면은 종이 가운데 세로축으로 반 바퀴 돌린 뒤(먼저 적용) M으로 옮긴다
        let flip = spin(about: CGPoint(x: W / 2, y: H / 2), axis: CGPoint(x: 0, y: 1), deg: 180)
        setCSS(piece.back, CATransform3DConcat(flip, piece.M))
    }

    private func world(_ piece: Piece, _ p: CGPoint) -> (x: CGFloat, y: CGFloat, z: CGFloat) {
        let m = piece.M
        return (p.x * m.m11 + p.y * m.m21 + m.m41, p.x * m.m12 + p.y * m.m22 + m.m42, p.x * m.m13 + p.y * m.m23 + m.m43)
    }

    private func bounds() -> CGRect {
        var x0 = CGFloat.infinity, y0 = CGFloat.infinity, x1 = -CGFloat.infinity, y1 = -CGFloat.infinity
        for q in pieces {
            for v in q.poly {
                let w = world(q, v)
                x0 = min(x0, w.x); y0 = min(y0, w.y); x1 = max(x1, w.x); y1 = max(y1, w.y)
            }
        }
        return CGRect(x: x0, y: y0, width: x1 - x0, height: y1 - y0)
    }

    private func beginFold() {
        let rnd: () -> CGFloat = { CGFloat.random(in: 0..<1) }
        let any: (CGFloat) -> CGFloat = { (rnd() * 2 - 1) * $0 }
        let B = bounds(), tall = B.height >= B.width
        let tilt = (2.5 + rnd() * 3.5) * (rnd() < 0.5 ? -1 : 1) * .pi / 180
        // 긴 쪽을 반으로 접되, 접는 선이 조금 기울고 한가운데에서 살짝 벗어난다
        c = CGPoint(x: B.minX + B.width * (tall ? 0.5 : 0.5 + any(0.035)), y: B.minY + B.height * (tall ? 0.5 + any(0.035) : 0.5))
        d = tall ? CGPoint(x: cos(tilt), y: sin(tilt)) : CGPoint(x: sin(tilt), y: cos(tilt))
        let way: CGFloat = tall ? -1 : 1
        // 축은 지금까지 쌓인 겹 바로 위에 있어서, 넘어간 겹이 맨 위에 얹힌다
        top = (pieces.map { world($0, $0.poly[0]).z }.max() ?? 0) + 0.3
        turn = way * 180
        flap = group()
        moved = []
        var next: [Piece] = []
        for q in pieces {
            // 접는 선의 어느 쪽인지는 놓인 자리에서 따지고, 자르기는 종이 위의 좌표로 한다
            let side: (CGPoint) -> CGFloat = { v in
                let w = self.world(q, v)
                return (self.d.x * (w.y - self.c.y) - self.d.y * (w.x - self.c.x)) * way
            }
            var stay: [CGPoint] = [], go: [CGPoint] = []
            for (i, A) in q.poly.enumerated() {
                let Bp = q.poly[(i + 1) % q.poly.count], sa = side(A), sb = side(Bp)
                if sa > 0 { go.append(A) } else { stay.append(A) }
                if (sa > 0) != (sb > 0) {
                    let t = sa / (sa - sb)
                    let X = CGPoint(x: A.x + (Bp.x - A.x) * t, y: A.y + (Bp.y - A.y) * t)
                    go.append(X); stay.append(X)
                }
            }
            q.front.removeFromSuperlayer()
            q.back.removeFromSuperlayer()
            if stay.count > 2 { let n = Piece(poly: stay, M: q.M); make(n, in: sheet); next.append(n) }
            if go.count > 2 { let n = Piece(poly: go, M: q.M); make(n, in: flap); next.append(n); moved.append(n) }
        }
        sheet.addSublayer(flap)
        pieces = next
    }

    private func endFold(at time: CGFloat) {
        // 넘어간 겹의 자리를 확정한다: 원래 변환(M) 다음에 접기(F)
        let F = spin(about: c, z: top, axis: d, deg: turn)
        for n in moved {
            n.M = CATransform3DConcat(n.M, F)
            place(n)
            sheet.addSublayer(n.front)
            sheet.addSublayer(n.back)
        }
        flap.removeFromSuperlayer()
        moved = []
        // 접힌 뭉치가 늘 가운데에 오도록 조금씩 옮긴다
        let N = bounds()
        shiftFrom = shiftTo
        shiftTo = CGPoint(x: cx0 - N.midX, y: cy0 - N.midY)
        shiftStart = time
    }

    private func beginFall() {
        // 살짝 들썩인 뒤, 내려간 거리가 시간의 제곱으로 늘어나며 떨어진다
        let fall = max(fallDistance, 0), hop: CGFloat = 180, drop = (190 + fall.squareRoot() * 9).rounded()
        total = hop + drop
        keys = [
            Key(offset: 0, x: 0, y: 0, rot: 0, ease: TossCurve(0.3, 0, 0.4, 1)),
            Key(offset: hop / total, x: 0, y: -9, rot: -7, ease: nil),
        ]
        for i in 1...24 {
            let t = CGFloat(i) / 24
            keys.append(Key(offset: (hop + drop * t) / total, x: 10 * t, y: -9 + (fall + 9) * t * t, rot: -7 + 35 * t, ease: nil))
        }
    }

    /// 경과 시간(ms)에 맞는 장면을 그린다. 끝났으면 true
    func step(_ t: CGFloat) -> Bool {
        var finished = false
        loop: while true {
            switch stage {
            case .wait(let until, let then):
                guard t >= until else { break loop }
                switch then {
                case .fold:
                    beginFold()
                    stage = .folding(start: until, dur: 470 * pow(0.87, CGFloat(k)))
                case .settle:
                    // 다 접힌 뭉치는 잠깐 멈칫한다. 도는 중심은 뭉치의 가운데
                    let E = bounds()
                    pivot = CGPoint(x: E.midX, y: E.midY)
                    stage = .wait(until: until + 160, then: .fall)
                case .fall:
                    beginFall()
                    stage = .falling(start: until)
                }
            case .folding(let start, let dur):
                let p = (t - start) / dur
                if p < 1 {
                    // 넘어가는 쪽이 보는 사람 쪽으로 들리며 반 바퀴 돈다
                    flap.transform = spin(about: c, z: top, axis: d, deg: turn * foldEase(max(p, 0)))
                    break loop
                }
                endFold(at: start + dur)
                k += 1
                stage = .wait(until: start + dur + 55, then: k < count ? .fold : .settle)
            case .falling(let start):
                let P = min(max((t - start) / total, 0), 1)
                var i = 0
                while i < keys.count - 2 && P >= keys[i + 1].offset { i += 1 }
                let k0 = keys[i], k1 = keys[i + 1], span = k1.offset - k0.offset
                var u = span > 0 ? min(max((P - k0.offset) / span, 0), 1) : 1
                if let ease = k0.ease { u = ease(u) }
                pose = (k0.x + (k1.x - k0.x) * u, k0.y + (k1.y - k0.y) * u, k0.rot + (k1.rot - k0.rot) * u)
                finished = t - start >= total
                break loop
            }
        }
        // 가운데로 옮기는 이동과 떨어지는 자세를 함께 얹는다 (CSS의 translate 다음 transform)
        let s = shiftEase(min(max((t - shiftStart) / 260, 0), 1))
        let shift = CGPoint(x: shiftFrom.x + (shiftTo.x - shiftFrom.x) * s, y: shiftFrom.y + (shiftTo.y - shiftFrom.y) * s)
        var tr = CATransform3DIdentity
        tr = CATransform3DTranslate(tr, shift.x, shift.y, 0)
        tr = CATransform3DTranslate(tr, pivot.x, pivot.y, 0)
        tr = CATransform3DTranslate(tr, pose.x, pose.y, 0)
        tr = CATransform3DRotate(tr, rad(pose.rot), 0, 0, 1)
        tr = CATransform3DTranslate(tr, -pivot.x, -pivot.y, 0)
        sheet.transform = tr
        if finished { wrap.removeFromSuperlayer() }
        return finished
    }
}

// MARK: - 공통 도구

/// CSS cubic-bezier(x1, y1, x2, y2)
private struct TossCurve {
    let x1: CGFloat, y1: CGFloat, x2: CGFloat, y2: CGFloat
    init(_ x1: CGFloat, _ y1: CGFloat, _ x2: CGFloat, _ y2: CGFloat) { self.x1 = x1; self.y1 = y1; self.x2 = x2; self.y2 = y2 }

    func callAsFunction(_ x: CGFloat) -> CGFloat {
        if x <= 0 { return 0 }
        if x >= 1 { return 1 }
        // x는 매개변수에 대해 단조 증가하므로 이분법으로 푼다
        var lo: CGFloat = 0, hi: CGFloat = 1, s = x
        for _ in 0..<40 {
            let v = TossCurve.curve(s, x1, x2)
            if abs(v - x) < 1e-7 { break }
            if v < x { lo = s } else { hi = s }
            s = (lo + hi) / 2
        }
        return TossCurve.curve(s, y1, y2)
    }

    private static func curve(_ s: CGFloat, _ p1: CGFloat, _ p2: CGFloat) -> CGFloat {
        let r = 1 - s
        return 3 * r * r * s * p1 + 3 * r * s * s * p2 + s * s * s
    }
}

/// 매 프레임 경과 시간(ms)을 넘겨 장면을 직접 그리게 한다. step이 true를 돌려주면 멈추고 finish를 부른다
private final class Ticker: NSObject {
    private var link: CADisplayLink?
    private var began: CFTimeInterval?
    private let step: (CGFloat) -> Bool
    private let finish: () -> Void

    private init(step: @escaping (CGFloat) -> Bool, finish: @escaping () -> Void) {
        self.step = step
        self.finish = finish
    }

    static func run(step: @escaping (CGFloat) -> Bool, finish: @escaping () -> Void) {
        let ticker = Ticker(step: step, finish: finish)
        // 첫 장면은 바로 그려 둔다
        CATransaction.begin()
        CATransaction.setDisableActions(true)
        _ = step(0)
        CATransaction.commit()
        // 디스플레이 링크가 대상을 붙잡고 있으므로 끝날 때까지 살아 있다
        let link = CADisplayLink(target: ticker, selector: #selector(fire(_:)))
        // 120Hz 화면에서는 120프레임으로 접는다
        link.preferredFrameRateRange = CAFrameRateRange(minimum: 60, maximum: 120, preferred: 120)
        link.add(to: .main, forMode: .common)
        ticker.link = link
    }

    @objc private func fire(_ link: CADisplayLink) {
        let now = link.targetTimestamp
        let start = began ?? now
        began = start
        let ms = (now - start) * 1000 / max(PaperToss.slowdown, 0.001)
        CATransaction.begin()
        CATransaction.setDisableActions(true)
        let done = step(CGFloat(ms))
        CATransaction.commit()
        guard done else { return }
        link.invalidate()
        self.link = nil
        finish()
    }
}

private func rad(_ deg: CGFloat) -> CGFloat { deg * .pi / 180 }

/// CSS의 `transform-origin: o.x o.y z; transform: rotate3d(axis.x, axis.y, 0, deg)`
private func spin(about o: CGPoint, z: CGFloat = 0, axis: CGPoint, deg: CGFloat) -> CATransform3D {
    var t = CATransform3DIdentity
    t = CATransform3DTranslate(t, o.x, o.y, z)
    t = CATransform3DRotate(t, rad(deg), axis.x, axis.y, 0)
    t = CATransform3DTranslate(t, -o.x, -o.y, -z)
    return t
}

/// preserve-3d 묶음. 기준점은 왼쪽 위이고, 원점 이동은 변환 행렬에 직접 넣는다
private func group() -> CATransformLayer {
    let g = CATransformLayer()
    g.anchorPoint = .zero
    g.position = .zero
    return g
}

/// 티켓 자리에 놓이는 무대. 원근의 중심은 자리의 한가운데다
private func makeStage(in host: UIView, frame: CGRect, perspective: CGFloat) -> CALayer {
    let wrap = CALayer()
    wrap.frame = frame
    var p = CATransform3DIdentity
    p.m34 = -1 / perspective
    wrap.sublayerTransform = p
    CATransaction.begin()
    CATransaction.setDisableActions(true)
    host.layer.addSublayer(wrap)
    CATransaction.commit()
    return wrap
}

/// 종이 좌표(왼쪽 위 기준)로 쓴 변환을 레이어에 넣는다. 레이어가 놓인 자리만큼 앞뒤로 옮겨 맞춘다
private func setCSS(_ layer: CALayer, _ m: CATransform3D) {
    let p = layer.position
    let into = CATransform3DMakeTranslation(p.x, p.y, 0), out = CATransform3DMakeTranslation(-p.x, -p.y, 0)
    layer.transform = CATransform3DConcat(CATransform3DConcat(into, m), out)
}

/// 다각형 모양의 한쪽 면. 레이어는 다각형을 둘러싼 크기로만 잡아 깊이 정렬이 조각의 실제 자리를 따르게 한다
private func leaf(_ pts: [CGPoint], in size: CGSize, art: CGImage?, color: CGColor, css: CATransform3D) -> CALayer {
    var x0 = CGFloat.infinity, y0 = CGFloat.infinity, x1 = -CGFloat.infinity, y1 = -CGFloat.infinity
    for p in pts { x0 = min(x0, p.x); y0 = min(y0, p.y); x1 = max(x1, p.x); y1 = max(y1, p.y) }
    // 종이 밖으로는 그리지 않는다
    x0 = max(x0, 0); y0 = max(y0, 0); x1 = min(x1, size.width); y1 = min(y1, size.height)
    let box = x1 > x0 && y1 > y0 ? CGRect(x: x0, y: y0, width: x1 - x0, height: y1 - y0) : .zero

    let layer = CALayer()
    layer.anchorPoint = .zero
    layer.bounds = CGRect(origin: .zero, size: box.size)
    layer.position = box.origin
    layer.isDoubleSided = false
    if let art {
        layer.contents = art
        layer.contentsGravity = .resize
        layer.contentsRect = CGRect(x: box.minX / size.width, y: box.minY / size.height, width: box.width / size.width, height: box.height / size.height)
    } else {
        layer.backgroundColor = color
    }
    let path = CGMutablePath()
    for (i, p) in pts.enumerated() {
        let q = CGPoint(x: p.x - box.minX, y: p.y - box.minY)
        if i == 0 { path.move(to: q) } else { path.addLine(to: q) }
    }
    path.closeSubpath()
    let mask = CAShapeLayer()
    mask.path = path
    layer.mask = mask
    setCSS(layer, css)
    return layer
}

/// 인쇄된 앞면 그림
private func printed(_ image: UIImage) -> CGImage? {
    if let cg = image.cgImage { return cg }
    guard image.size.width > 0, image.size.height > 0 else { return nil }
    return UIGraphicsImageRenderer(size: image.size).image { _ in image.draw(at: .zero) }.cgImage
}

/// 종이 색 위에 rgba(10, 14, 28, k)를 덮은 색
private func shaded(_ paper: UIColor, _ k: CGFloat) -> CGColor {
    var r: CGFloat = 0, g: CGFloat = 0, b: CGFloat = 0, al: CGFloat = 0
    guard paper.getRed(&r, green: &g, blue: &b, alpha: &al) else { return paper.cgColor }
    return UIColor(red: r + (10 / 255 - r) * k, green: g + (14 / 255 - g) * k, blue: b + (28 / 255 - b) * k, alpha: al).cgColor
}
