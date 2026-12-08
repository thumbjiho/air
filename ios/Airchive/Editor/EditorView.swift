import SwiftUI

/// 티켓 편집: 항공 정보와 꾸미기. 발권하기 전에는 목록에 반영되지 않는다
struct EditorView: View {
    enum Tab: Hashable { case info, look }
    enum Side: Hashable { case from, to }
    enum Popup: Hashable { case depDate, depTime, arrDate, arrTime, dur }
    /// 크게 띄워 넣는 글자 칸. 편명 → 항공사, 출발 → 도착 공항 차례로 이어 넣는다
    enum Key: Hashable {
        case no, airline, from, to
        var side: Side? { self == .from ? .from : self == .to ? .to : nil }
    }

    @Environment(AppModel.self) private var app
    @State private var tab: Tab = .info
    @State private var fromText = ""
    @State private var toText = ""
    @State private var popup: Popup?
    @FocusState private var focus: Key?
    /// 마지막으로 크게 넣던 칸. 닫히는 동안에도 그 칸을 그대로 보인다
    @State private var lastKey: Key = .no
    /// 크게 넣는 화면에 보이는 칸. 칸을 오갈 때(편명 → 항공사 같은)만 밀어 넘기는 애니메이션을 준다
    @State private var shownKey: Key = .no
    /// 크게 넣는 화면이 글자 칸(편명·공항)인지, 날짜·비행시간인지. 닫히며 흐려지는 동안에도 마지막 모습을 유지해, 다른 쪽이 비쳐 보이지 않는다
    @State private var textMode = false

    private static let utc: Calendar = {
        var c = Calendar(identifier: .gregorian)
        c.timeZone = TimeZone(identifier: "UTC") ?? .gmt
        c.locale = Locale(identifier: "ko_KR")
        return c
    }()

    /// 출발·도착 일시와 비행시간, 편명·항공사·공항을 넣는 동안에는 나머지를 모두 감추고, 넣는 값만 자판(또는 달력) 위 빈 곳에 크게 띄운다
    private var focusMode: Bool { popup != nil || focus != nil }
    private var arrPicking: Bool { popup == .arrDate || popup == .arrTime }
    private var depPicking: Bool { popup == .depDate || popup == .depTime }

    var body: some View {
        ZStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 18) {
                    Text(title).ui(26, 32, .bold, .ink).lineLimit(1).minimumScaleFactor(0.7)
                    PillSegment(items: [(Tab.info, "항공 정보"), (Tab.look, "꾸미기")], selection: $tab, fill: true)
                    if tab == .info { info } else { look }
                }
                .padding(.horizontal, 16)
                .padding(.top, 12)
                .padding(.bottom, 120)
                .frame(maxWidth: .infinity, minHeight: 600, alignment: .top)
                // 빈 곳을 누르면 자판과 펼친 달력이 닫힌다
                .background { Color.appBg.onTapGesture { hideKeyboard(); close() } }
            }
            .scrollIndicators(.hidden)
            .scrollDismissesKeyboard(.immediately)
            .opacity(focusMode ? 0 : 1)
            .allowsHitTesting(!focusMode)

            focusLayer
        }
        .animation(.easeOut(duration: 0.25), value: focusMode)
        // 아래 버튼 줄은 달력 자리와 겹치므로 크게 넣는 동안에는 감춘다
        .onChange(of: focusMode) { _, on in withAnimation(.easeOut(duration: 0.2)) { app.dockOff = on } }
        .onDisappear { if focusMode { app.dockOff = false } }
        .onChange(of: popup) { _, p in if p != nil { textMode = false } }
        // 숫자 자판에는 닫는 키가 없다. 자판 위에 따로 자리를 잡아야 입력 칸을 가리지 않는다
        .safeAreaInset(edge: .bottom, spacing: 0) {
            if focus != nil {
                HStack {
                    Spacer()
                    Button { if let f = focus, let n = Self.next(f) { focus = n } else { hideKeyboard() } } label: {
                        Text(focus.flatMap(Self.next) != nil ? "다음" : "완료").ui(16, 22, .semibold, .ink).padding(.horizontal, 16).frame(height: 44)
                    }
                    .buttonStyle(.plain)
                }
                .padding(.horizontal, 8)
                .background(Color.appBg)
            }
        }
        .onAppear { fromText = app.draft.from.code; toText = app.draft.to.code }
        // 무작위로 채우면 입력 칸의 글자도 따라 바뀐다
        .onChange(of: app.draft.from.code) { _, v in if focus != .from { fromText = v } }
        .onChange(of: app.draft.to.code) { _, v in if focus != .to { toText = v } }
        .onChange(of: focus) { old, v in
            guard let v else { return }
            textMode = true
            lastKey = v
            close()
            // 처음 열 때는 그 칸이 바로 보이고, 크게 넣는 중에 다른 칸으로 넘어갈 때만 옆으로 밀려 바뀐다
            if old != nil { withAnimation(Bezier.out.animation(0.38)) { shownKey = v } } else { shownKey = v }
        }
    }

    private var title: String {
        let a = app.draft.from.code.uppercased(), b = app.draft.to.code.uppercased()
        if a.isEmpty && b.isEmpty { return app.draftIsNew ? "새 티켓" : "티켓 편집" }
        return "\(a.isEmpty ? "출발" : a) \u{2192} \(b.isEmpty ? "도착" : b)"
    }

    private func change(_ edit: (inout Flight) -> Void) {
        var f = app.draft
        edit(&f)
        TimeCalc.syncTimes(&f)
        app.draft = f
    }

    private func hideKeyboard() {
        focus = nil
        UIApplication.shared.sendAction(#selector(UIResponder.resignFirstResponder), to: nil, from: nil, for: nil)
    }

    private func close() {
        guard popup != nil else { return }
        withAnimation(Bezier.out.animation(0.3)) { popup = nil }
    }

    // MARK: 항공 정보

    @ViewBuilder
    private var info: some View {
        let f = app.draft
        Group {
        VStack(alignment: .leading, spacing: 8) {
            HStack(alignment: .top, spacing: 10) {
                labeled("출발 공항", required: true) { airportField(.from) }
                labeled("도착 공항", required: true) { airportField(.to) }
            }
        }
        if custom(.from) { customFields(.from) }
        if custom(.to) { customFields(.to) }

        labeled("출발 일시 (현지)", required: true) {
            dateRow(f.dep, date: .depDate, time: .depTime, locked: false)
        }
        }

        // 비행시간과 도착 일시는 한 줄에 둔다. 어느 쪽을 누르느냐가 곧 무엇을 기준으로 넣을지다
        labeled("비행시간 및 도착 일시", required: true) {
            HStack(spacing: 10) {
                slot("\(f.durH)시간 \(f.durM)분", on: popup == .dur) { startDuration() }
                slot(f.arr.map { "\(dateText($0)) (\(TimeCalc.weekday($0))) \(timeText($0))" }, on: arrPicking) { startArrival() }
            }
        }
        .zIndex(1)

        // 편명과 항공사는 넣지 않아도 발권할 수 있어 맨 아래에 둔다
        HStack(alignment: .top, spacing: 10) {
            labeled("편명 (선택)") { textSlot(f.no, key: .no) }
            labeled("항공사 (선택)") { textSlot(f.airline, key: .airline) }
        }
    }

    private func labeled<V: View>(_ title: String, required: Bool = false, @ViewBuilder _ content: () -> V) -> some View {
        VStack(alignment: .leading, spacing: 6) {
            HStack(alignment: .top, spacing: 3) {
                Text(title).ui(13, 18, .medium, .muted)
                if required { Circle().fill(Color.danger).frame(width: 5, height: 5).padding(.top, 3) }
            }
            content()
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    private func field(text: Binding<String>, placeholder: String, caps: Bool = false) -> some View {
        TextField("", text: text, prompt: Text(placeholder).foregroundStyle(Color.placeholder))
            .ui(16, 22, .medium, .ink)
            .textInputAutocapitalization(caps ? .characters : .never)
            .autocorrectionDisabled()
            .padding(.horizontal, 14)
            .frame(height: 50)
            .background(RoundedRectangle(cornerRadius: 14, style: .continuous).fill(Color.field))
    }

    // MARK: 크게 넣기

    private var focusLayer: some View {
        let f = app.draft
        return GeometryReader { geo in
            ZStack(alignment: .top) {
                // 빈 곳을 누르면 닫힌다
                Color.appBg.contentShape(Rectangle()).onTapGesture { hideKeyboard(); close() }
                textBig
                    .padding(.top, geo.size.height * 0.12)
                    .opacity(textMode ? 1 : 0)
                    .allowsHitTesting(focus != nil)
                // 큰 숫자는 자판이든 달력이든 아래가 바뀌어도 늘 같은 높이에 둔다
                ZStack(alignment: .top) {
                    if depPicking {
                        VStack(spacing: 30) {
                            // 세그먼트와 같은 높이를 차지해 큰 숫자가 도착 화면과 같은 자리에 온다
                            Text("출발 일시 (현지)").ui(15, 20, .semibold, .muted).frame(height: 44)
                            departureBig(f)
                        }
                        .transition(.opacity)
                    } else {
                        VStack(spacing: 30) {
                            PillSegment(items: [(ArrivalMode.dur, "비행시간"), (ArrivalMode.arr, "도착 일시")],
                                        selection: Binding(get: { arrPicking ? .arr : .dur }, set: { switchFocus($0) }), fill: true)
                                .frame(width: 236)
                            ZStack {
                                if arrPicking { arrivalBig(f).transition(.opacity) } else { durationBig(f).transition(.opacity) }
                            }
                            .animation(.easeOut(duration: 0.2), value: arrPicking)
                        }
                        .transition(.opacity)
                    }
                }
                .animation(.easeOut(duration: 0.2), value: depPicking)
                .padding(.top, geo.size.height * 0.17)
                .opacity(textMode ? 0 : 1)
            }
            .overlay(alignment: .bottom) {
                if focusMode && focus == nil {
                    VStack(spacing: 0) {
                        HStack {
                            Spacer()
                            // 출발 일시는 날짜 → 시각 → 비행시간(또는 도착 일시) 차례로 이어 넣는다
                            Button { depPicking ? next() : close() } label: {
                                Text(depPicking ? "다음" : "완료").ui(16, 22, .semibold, .ink).padding(.horizontal, 16).frame(height: 44)
                                    .contentTransition(.opacity)
                            }
                            .buttonStyle(.plain)
                        }
                        .padding(.horizontal, 8)
                        // 비행시간은 시간·분 휠, 출발·도착 일시는 달력이나 시각 휠
                        Group {
                            if popup == .dur {
                                DurationWheel(minutes: Binding(get: { f.durH * 60 + f.durM },
                                                               set: { m in change { $0.durH = m / 60; $0.durM = m % 60 } }))
                                    .frame(height: 216)
                            } else {
                                picker(for: depPicking ? .dep : .arr, docked: true)
                            }
                        }
                        .padding(.bottom, 8)
                    }
                    .background(UnevenRoundedRectangle(topLeadingRadius: 22, topTrailingRadius: 22, style: .continuous).fill(Color.field).ignoresSafeArea(edges: .bottom))
                    .transition(.move(edge: .bottom))
                }
            }
        }
        // 자판이 올라와도 큰 숫자를 밀어 올리지 않는다
        .ignoresSafeArea(.keyboard)
        .opacity(focusMode ? 1 : 0)
        .allowsHitTesting(focusMode)
    }

    // 비행시간과 도착 일시의 큰 화면은 같은 틀을 쓴다: 같은 크기의 큰 숫자 줄(높이 고정), 같은 간격, 같은 보조 줄.
    // 그래야 세그먼트로 오갈 때 숫자와 보조 줄이 같은 자리에 머문다
    private static let bigSize: CGFloat = 52, bigRow: CGFloat = 64, bigGap: CGFloat = 18

    private func bigLayout<Row: View>(_ sub: String, @ViewBuilder row: () -> Row) -> some View {
        VStack(spacing: Self.bigGap) {
            row().frame(height: Self.bigRow)
            Text(sub).ui(15, 20, .medium, .muted, tabular: true)
        }
    }

    private func durationBig(_ f: Flight) -> some View {
        bigLayout(f.arr.map { "도착 \(dateText($0)) (\(TimeCalc.weekday($0))) \(timeText($0))" } ?? " ") {
            HStack(alignment: .firstTextBaseline, spacing: 6) {
                Text("\(f.durH)").ui(Self.bigSize, 60, .semibold, .ink, tabular: true).kerning(-1)
                Text("시간").ui(18, 24, .semibold, .muted).padding(.trailing, 14)
                Text(TimeCalc.pad(f.durM)).ui(Self.bigSize, 60, .semibold, .ink, tabular: true).kerning(-1)
                Text("분").ui(18, 24, .semibold, .muted)
            }
            .contentTransition(.numericText())
            .animation(.easeOut(duration: 0.2), value: f.durH * 60 + f.durM)
        }
    }

    /// 비행시간을 크게 넣기 시작한다
    private func startDuration() {
        hideKeyboard()
        change { $0.mode = .dur }
        withAnimation(Bezier.out.animation(0.3)) { popup = .dur }
    }

    /// 도착 일시를 크게 넣기 시작한다
    private func startArrival() {
        hideKeyboard()
        change { g in
            if g.arr == nil { g.arr = g.dep }
            g.mode = .arr
        }
        withAnimation(Bezier.out.animation(0.3)) { popup = .arrDate }
    }

    private func departureBig(_ f: Flight) -> some View {
        let w = f.dep
        let place = [f.from.code, f.from.place].filter { !$0.isEmpty }.joined(separator: " ")
        return bigLayout("\(TimeCalc.weekday(w))요일" + (place.isEmpty ? "" : " · \(place) 출발")) {
            HStack(alignment: .firstTextBaseline, spacing: 22) {
                bigChoice(dateText(w), on: popup == .depDate) { pick(.depDate) }
                bigChoice(timeText(w), on: popup == .depTime) { pick(.depTime) }
            }
            .padding(.horizontal, 16)
        }
    }

    /// 출발 일시의 "다음": 날짜 다음은 시각, 시각 다음은 비행시간이나 도착 일시(지금 기준으로 삼은 쪽)
    private func next() {
        if popup == .depDate { pick(.depTime); return }
        if app.draft.mode == .arr { startArrival() } else { startDuration() }
    }

    private func arrivalBig(_ f: Flight) -> some View {
        let w = f.arr ?? f.dep
        return bigLayout("\(TimeCalc.weekday(w))요일 · 비행시간 \(f.durH)시간 \(f.durM)분") {
            HStack(alignment: .firstTextBaseline, spacing: 22) {
                bigChoice(dateText(w), on: popup == .arrDate) { pick(.arrDate) }
                bigChoice(timeText(w), on: popup == .arrTime) { pick(.arrTime) }
            }
            .padding(.horizontal, 16)
        }
    }

    private func bigChoice(_ text: String, on: Bool, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Text(text)
                .ui(Self.bigSize, 60, .semibold, on ? .ink : .muted, tabular: true)
                .kerning(-1)
                .lineLimit(1)
                .minimumScaleFactor(0.5)
                .overlay(alignment: .bottom) { underline(on).offset(y: 4) }
        }
        .buttonStyle(PressStyle(scale: 0.97))
    }

    private func underline(_ on: Bool) -> some View {
        Capsule().fill(Color.ink).frame(height: 3).opacity(on ? 1 : 0).animation(.easeOut(duration: 0.2), value: on)
    }

    /// 크게 넣는 중에 기준을 바꾸면, 비행시간은 자판을 올리고 도착 일시는 달력을 올린다
    private func switchFocus(_ m: ArrivalMode) {
        guard m != (arrPicking ? ArrivalMode.arr : .dur) else { return }
        if m == .arr { startArrival() } else { startDuration() }
    }

    private func pick(_ p: Popup) {
        guard popup != p else { return }
        withAnimation(Bezier.out.animation(0.25)) { popup = p }
    }

    private func dateText(_ w: WallTime) -> String { "\(w.m)월 \(w.d)일" }
    private func timeText(_ w: WallTime) -> String { "\(TimeCalc.pad(w.h)):\(TimeCalc.pad(w.mi))" }

    // MARK: 공항

    private func airport(_ side: Side) -> Airport { side == .from ? app.draft.from : app.draft.to }

    /// 목록에 없는 코드를 넣으면 도시와 타임존을 직접 적는다
    private func custom(_ side: Side) -> Bool {
        let code = airport(side).code
        return code.count >= 3 && Airports.known(code) == nil
    }

    private func airportField(_ side: Side) -> some View {
        let a = airport(side)
        return Button { focus = side == .from ? .from : .to } label: {
            HStack(spacing: 6) {
                if a.code.isEmpty {
                    Text(Self.example(side == .from ? .from : .to)).ui(16, 22, .medium, .placeholder)
                } else {
                    Text(a.code).ui(16, 22, .medium, .ink)
                    if !a.city.isEmpty { Text(a.city).ui(13, 18, .regular, .muted).lineLimit(1) }
                }
                Spacer(minLength: 0)
            }
            .padding(.horizontal, 14)
            .frame(height: 50)
            .background(RoundedRectangle(cornerRadius: 14, style: .continuous).fill(Color.field))
            .contentShape(Rectangle())
        }
        .buttonStyle(PressStyle(scale: 0.98))
    }

    // MARK: 글자 크게 넣기

    private static func example(_ k: Key) -> String {
        switch k {
        case .no: "예: KE081"
        case .airline: "예: 대한항공"
        case .from: "예: ICN, 서울"
        case .to: "예: JFK, 뉴욕"
        }
    }

    /// "다음"으로 이어지는 칸. 편명 다음은 항공사, 출발 공항 다음은 도착 공항
    private static func next(_ k: Key) -> Key? {
        switch k {
        case .no: .airline
        case .from: .to
        default: nil
        }
    }

    private static func label(_ k: Key) -> String {
        switch k {
        case .no: "편명"
        case .airline: "항공사"
        case .from: "출발 공항"
        case .to: "도착 공항"
        }
    }

    /// 목록에 놓이는 작은 칸. 누르면 그 칸만 크게 띄워 넣는다
    private func textSlot(_ value: String, key: Key) -> some View {
        Button { focus = key } label: {
            Text(value.isEmpty ? Self.example(key) : value)
                .ui(16, 22, .medium, value.isEmpty ? .placeholder : .ink)
                .lineLimit(1)
                .frame(maxWidth: .infinity, alignment: .leading)
                .padding(.horizontal, 14)
                .frame(height: 50)
                .background(RoundedRectangle(cornerRadius: 14, style: .continuous).fill(Color.field))
                .contentShape(Rectangle())
        }
        .buttonStyle(PressStyle(scale: 0.98))
    }

    private func binding(_ k: Key) -> Binding<String> {
        switch k {
        case .no: Binding(get: { app.draft.no }, set: { v in change { $0.no = String(v.uppercased().filter { $0.isLetter || $0.isNumber }.prefix(7)) } })
        case .airline: Binding(get: { app.draft.airline }, set: { v in change { $0.airline = String(v.prefix(20)) } })
        case .from: $fromText
        case .to: $toText
        }
    }

    /// 크게 넣는 화면: 짝지은 두 칸을 오가는 세그먼트, 큰 입력 칸, 그 아래 보조 줄(공항이면 찾은 공항 목록)
    private var textBig: some View {
        let key = focus ?? lastKey
        return VStack(spacing: 26) {
            // 제목만 두고, 편명 → 항공사, 출발 공항 → 도착 공항은 "다음"으로 넘어간다
            ZStack {
                ForEach([Key.no, .airline, .from, .to], id: \.self) { k in
                    Text(Self.label(k)).ui(15, 20, .semibold, .muted).modifier(Slide(k, shownKey))
                }
            }
            .frame(width: 236, height: 44)
            ZStack {
                // 네 칸을 모두 두어야 세그먼트로 바꿀 때 바로 그 칸에 자판이 붙는다. 보이는 건 지금 칸 하나다
                ForEach([Key.no, .airline, .from, .to], id: \.self) { k in
                    TextField("", text: binding(k), prompt: Text(Self.example(k)).foregroundStyle(Color.placeholder))
                        .font(.system(size: k == .airline ? 34 : 44, weight: .semibold))
                        .foregroundStyle(Color.ink)
                        .multilineTextAlignment(.center)
                        .textInputAutocapitalization(k == .airline ? .never : .characters)
                        // 편명과 공항 코드는 영문으로 넣으므로 처음부터 영문 자판을 띄운다. 항공사는 한글로 쓸 수 있다
                        .keyboardType(k == .airline ? .default : .asciiCapable)
                        .autocorrectionDisabled()
                        .submitLabel(k == .no || k == .from ? .next : .done)
                        .onSubmit { if let n = Self.next(k) { focus = n } }
                        .focused($focus, equals: k)
                        .onChange(of: fromText) { _, v in if k == .from { typed(.from, v) } }
                        .onChange(of: toText) { _, v in if k == .to { typed(.to, v) } }
                        .modifier(Slide(k, shownKey, distance: 90))
                        .allowsHitTesting(k == key)
                }
            }
            .frame(height: 64)
            .padding(.horizontal, 24)
            if let side = key.side {
                suggestions(side).frame(maxWidth: 360).padding(.horizontal, 16)
            } else {
                ZStack {
                    ForEach([Key.no, .airline], id: \.self) { k in
                        Text(k == .no ? "영문과 숫자만, 7자까지" : "20자까지").ui(15, 20, .medium, .muted).modifier(Slide(k, shownKey))
                    }
                }
            }
        }
    }

    /// 크게 넣는 칸을 오갈 때, 앞 칸은 왼쪽으로 흐려지며 빠지고 다음 칸은 오른쪽에서 흐려진 채 들어온다
    private struct Slide: ViewModifier {
        let k: Key, shown: Key
        var distance: CGFloat = 40
        init(_ k: Key, _ shown: Key, distance: CGFloat = 40) { self.k = k; self.shown = shown; self.distance = distance }
        private static let order: [Key] = [.no, .airline, .from, .to]
        func body(content: Content) -> some View {
            let i = Self.order.firstIndex(of: k) ?? 0, j = Self.order.firstIndex(of: shown) ?? 0
            content
                .opacity(i == j ? 1 : 0)
                .offset(x: i == j ? 0 : (i < j ? -distance : distance))
                .blur(radius: i == j ? 0 : 6)
        }
    }

    private func typed(_ side: Side, _ raw: String) {
        guard focus?.side == side else { return }
        let v = raw.trimmingCharacters(in: .whitespaces)
        let ascii = !v.isEmpty && v.allSatisfy { $0.isASCII && $0.isLetter }
        change { f in
            let old = side == .from ? f.from : f.to
            var next = old
            if let hit = Airports.known(v) { next = hit }
            else if ascii && v.count == 3 { if old.code != v.uppercased() { next = Airport(code: v.uppercased()) } }
            else if v.isEmpty { next = Airport() }
            if side == .from { f.from = next } else { f.to = next }
        }
    }

    private func suggestions(_ side: Side) -> some View {
        // 자판 위 빈 곳에 다섯 줄까지 보이고, 더 있으면 그때만 목록 안에서 스크롤해 다음 공항들을 본다. 반대편에 이미 고른 공항은 뺀다
        let other = airport(side == .from ? .to : .from).code
        let found = Airports.find(side == .from ? fromText : toText).filter { $0.code != other }
        let rows = CGFloat(min(found.count, 5))
        return ScrollView {
            LazyVStack(spacing: 0) {
            ForEach(found, id: \.code) { a in
                Button {
                    if side == .from { fromText = a.code } else { toText = a.code }
                    change { if side == .from { $0.from = a } else { $0.to = a } }
                    // 출발 공항을 고르면 이어서 도착 공항을 넣는다
                    focus = side == .from && app.draft.to.code.isEmpty ? .to : nil
                } label: {
                    HStack(spacing: 10) {
                        Text(a.code).ui(15, 20, .bold, .ink).frame(width: 42, alignment: .leading)
                        Text(a.place).ui(14, 20, .regular, .muted).lineLimit(1)
                        Spacer(minLength: 0)
                    }
                    .padding(.horizontal, 14)
                    .frame(height: 44)
                    .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
            }
            }
            .padding(.vertical, found.isEmpty ? 0 : 4)
        }
        // 다섯 줄 안에 다 들어가면 스크롤하지 않는다
        .scrollBounceBehavior(.basedOnSize)
        .frame(height: rows * 44 + (found.isEmpty ? 0 : 8))
        .background(RoundedRectangle(cornerRadius: 14, style: .continuous).fill(Color.field))
        .clipShape(RoundedRectangle(cornerRadius: 14, style: .continuous))
    }

    private func customFields(_ side: Side) -> some View {
        let a = airport(side), name = side == .from ? "출발" : "도착"
        return HStack(alignment: .top, spacing: 10) {
            labeled("\(name) 도시") {
                field(text: Binding(get: { a.city }, set: { v in change { if side == .from { $0.from.city = String(v.prefix(20)) } else { $0.to.city = String(v.prefix(20)) } } }), placeholder: "")
            }
            labeled("\(name) 타임존", required: true) {
                field(text: Binding(get: { a.tz }, set: { v in change { if side == .from { $0.from.tz = v } else { $0.to.tz = v } } }),
                      placeholder: side == .from ? "예: Asia/Seoul" : "예: America/New_York")
            }
        }
    }

    // MARK: 날짜와 시각

    /// faded: 흐리게 보일지. 정하지 않으면 잠긴 줄을 흐리게 한다(비행시간을 넣는 동안에는 계산된 도착 일시를 또렷이 보인다)
    private func dateRow(_ w: WallTime?, date: Popup, time: Popup, locked: Bool) -> some View {
        HStack(spacing: 10) {
            slot(w.map { "\($0.m)월 \($0.d)일 (\(TimeCalc.weekday($0)))" }, on: popup == date) { toggle(date) }
            slot(w.map { "\(TimeCalc.pad($0.h)):\(TimeCalc.pad($0.mi))" }, on: popup == time) { toggle(time) }
        }
        .opacity(locked ? 0.45 : 1)
        .disabled(locked)
    }

    private func slot(_ text: String?, on: Bool, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Text(text ?? "\u{2014}")
                .ui(16, 22, .medium, text == nil ? .placeholder : .ink, tabular: true)
                .lineLimit(1)
                // 반 칸에 "12월 31일 (수) 23:45"처럼 긴 날짜가 들어와도 잘리지 않게 조금 줄여 넣는다
                .minimumScaleFactor(0.85)
                .frame(maxWidth: .infinity, alignment: .leading)
                .padding(.horizontal, 14)
                .frame(height: 50)
                .background(RoundedRectangle(cornerRadius: 14, style: .continuous).fill(Color.field))
                .overlay(RoundedRectangle(cornerRadius: 14, style: .continuous).strokeBorder(Color.ink, lineWidth: on ? 1.5 : 0))
                .contentShape(Rectangle())
        }
        .buttonStyle(PressStyle(scale: 0.98))
    }

    private func toggle(_ p: Popup) {
        hideKeyboard()
        withAnimation(Bezier.out.animation(0.32)) { popup = popup == p ? nil : p }
    }

    private enum Which { case dep, arr }

    private func picker(for which: Which, anchor: UnitPoint = .top, docked: Bool = false) -> some View {
        let w = which == .dep ? app.draft.dep : (app.draft.arr ?? app.draft.dep)
        let comps = DateComponents(year: w.y, month: w.m, day: w.d, hour: w.h, minute: w.mi)
        let value = Binding<Date>(get: { Self.utc.date(from: comps) ?? Date() }, set: { d in
            let c = Self.utc.dateComponents([.year, .month, .day, .hour, .minute], from: d)
            let next = WallTime(y: c.year ?? w.y, m: c.month ?? w.m, d: c.day ?? w.d, h: c.hour ?? w.h, mi: c.minute ?? w.mi)
            change { if which == .dep { $0.dep = next } else { $0.arr = next } }
        })
        let isDate = popup == .depDate || popup == .arrDate
        return Group {
            if isDate {
                DatePicker("", selection: value, displayedComponents: .date).datePickerStyle(.graphical)
            } else {
                DatePicker("", selection: value, displayedComponents: .hourAndMinute).datePickerStyle(.wheel).frame(height: 150)
            }
        }
        .labelsHidden()
        .tint(Color.ink)
        .environment(\.timeZone, Self.utc.timeZone)
        .environment(\.calendar, Self.utc)
        // 시간 바퀴는 앱의 다른 시각 표기와 같이 24시간제로 보인다
        .environment(\.locale, Locale(identifier: isDate ? "ko_KR" : "ko_KR@hours=h23"))
        .padding(.horizontal, isDate ? 10 : 0)
        .frame(maxWidth: .infinity)
        .background(RoundedRectangle(cornerRadius: 18, style: .continuous).fill(docked ? Color.clear : Color.field))
        .transition(.opacity.combined(with: .scale(scale: 0.96, anchor: anchor)))
    }

    // MARK: 꾸미기

    @ViewBuilder
    private var look: some View {
        let f = app.draft
        Image(uiImage: TicketRenderer.image(f, .look))
            .resizable()
            // 꾸미기 견본은 티켓이 아니라 220×140 가로 조각이다
            .aspectRatio(220 / 140, contentMode: .fit)
            .frame(width: 220)
            .shadow(color: Color(hex: 0x0F1115, alpha: 0.14), radius: 14, y: 10)
            .frame(maxWidth: .infinity)
            .padding(.vertical, 6)

        labeled("티켓 색") {
            HStack(spacing: 0) {
                ForEach(TicketColor.allCases, id: \.self) { c in
                    let on = f.color == c
                    Button {
                        Haptics.tap()
                        withAnimation(Bezier.pop.animation(0.3)) { change { $0.color = c } }
                    } label: {
                        Circle()
                            .fill(Color(uiColor: TicketTheme.of(c).card))
                            .overlay(Circle().strokeBorder(Color(hex: 0x0F1115, alpha: 0.1), lineWidth: 1))
                            .frame(width: 30, height: 30)
                            .padding(4)
                            .overlay(Circle().strokeBorder(Color.ink, lineWidth: on ? 2 : 0))
                            .scaleEffect(on ? 1 : 0.92)
                            .frame(maxWidth: .infinity)
                            .contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)
                }
            }
        }
        labeled("무늬") {
            chips(TicketPattern.allCases.map { ($0, $0.label) }, selected: f.pattern) { v in change { $0.pattern = v } }
        }
        labeled("모서리") {
            PillSegment(items: TicketCorner.allCases.map { ($0, $0.label) },
                        selection: Binding(get: { f.corner }, set: { v in change { $0.corner = v } }), fill: true)
        }
        labeled("서체") {
            chips(TicketFont.allCases.map { ($0, $0.label) }, selected: f.font) { v in change { $0.font = v } }
        }
        HStack(alignment: .top, spacing: 10) {
            labeled("광택") {
                PillSegment(items: [(false, "무광"), (true, "유광")],
                            selection: Binding(get: { f.gloss }, set: { v in change { $0.gloss = v } }), fill: true)
            }
            labeled("서체를 쓰는 곳") {
                PillSegment(items: [(FontScope.title, "공항 코드만"), (FontScope.all, "전체")],
                            selection: Binding(get: { f.fontScope }, set: { v in change { $0.fontScope = v } }), fill: true)
            }
        }
    }

    private func chips<T: Hashable>(_ items: [(T, String)], selected: T, pick: @escaping (T) -> Void) -> some View {
        ScrollView(.horizontal) {
            HStack(spacing: 6) {
                ForEach(items, id: \.0) { item in
                    let on = item.0 == selected
                    Button {
                        Haptics.tap()
                        withAnimation(.easeOut(duration: 0.2)) { pick(item.0) }
                    } label: {
                        Text(item.1)
                            .ui(14, 20, on ? .semibold : .medium, on ? .white : .ink)
                            .padding(.horizontal, 16)
                            .frame(height: 44)
                            .background(Capsule().fill(on ? Color.ink : Color.field))
                            .contentShape(Capsule())
                    }
                    .buttonStyle(PressStyle())
                }
            }
        }
        .scrollIndicators(.hidden)
        .scrollClipDisabled()
    }
}

/// 비행시간 휠(시간·분). 시계 앱 타이머처럼 숫자만 굴러가고 "시간", "분" 글자는 가운데 줄에 멈춰 있다.
/// iOS 기본 타이머 휠은 숫자와 단위가 붙어 있어 간격을 바꿀 수 없어 직접 만든다. 0시간 0분은 고를 수 없다
private struct DurationWheel: UIViewRepresentable {
    @Binding var minutes: Int
    static let hours = 24
    /// 칸 하나의 너비와, 칸 안에서 숫자의 오른쪽 끝. 단위 글자는 그 오른쪽에 붙는다
    static let column: CGFloat = 116, numberRight: CGFloat = 54, rowHeight: CGFloat = 36

    func makeUIView(context: Context) -> Host {
        let h = Host()
        h.picker.dataSource = context.coordinator
        h.picker.delegate = context.coordinator
        context.coordinator.select(h.picker, minutes, animated: false)
        DispatchQueue.main.async { h.setNeedsLayout() }
        return h
    }

    func updateUIView(_ h: Host, context: Context) {
        context.coordinator.parent = self
        let shown = h.picker.selectedRow(inComponent: 0) * 60 + h.picker.selectedRow(inComponent: 1)
        if shown != minutes { context.coordinator.select(h.picker, minutes, animated: true) }
    }

    func makeCoordinator() -> Coordinator { Coordinator(self) }

    final class Host: UIView {
        let picker = UIPickerView()
        let units = [UILabel(), UILabel()]

        override init(frame: CGRect) {
            super.init(frame: frame)
            addSubview(picker)
            for (l, t) in zip(units, ["시간", "분"]) {
                l.text = t
                l.font = .systemFont(ofSize: 17, weight: .semibold)
                l.textColor = .label
                addSubview(l)
            }
        }

        required init?(coder: NSCoder) { fatalError() }

        override func layoutSubviews() {
            super.layoutSubviews()
            picker.frame = bounds
            picker.layoutIfNeeded()
            // 칸의 가로 자리는 휠이 정하므로, 가운데 줄에 있는 숫자 칸의 자리를 재서 단위 글자를 붙인다
            for k in 0..<2 {
                guard let row = picker.view(forRow: picker.selectedRow(inComponent: k), forComponent: k) else { continue }
                let r = row.convert(row.bounds, to: self)
                units[k].sizeToFit()
                units[k].frame.origin = CGPoint(x: r.minX + DurationWheel.numberRight + 7, y: bounds.midY - units[k].bounds.height / 2)
            }
        }
    }

    final class Coordinator: NSObject, UIPickerViewDataSource, UIPickerViewDelegate {
        var parent: DurationWheel
        init(_ parent: DurationWheel) { self.parent = parent }

        func select(_ p: UIPickerView, _ m: Int, animated: Bool) {
            p.selectRow(min(m / 60, DurationWheel.hours - 1), inComponent: 0, animated: animated)
            p.selectRow(m % 60, inComponent: 1, animated: animated)
        }

        func numberOfComponents(in p: UIPickerView) -> Int { 2 }
        func pickerView(_ p: UIPickerView, numberOfRowsInComponent c: Int) -> Int { c == 0 ? DurationWheel.hours : 60 }
        func pickerView(_ p: UIPickerView, widthForComponent c: Int) -> CGFloat { DurationWheel.column }
        func pickerView(_ p: UIPickerView, rowHeightForComponent c: Int) -> CGFloat { DurationWheel.rowHeight }

        func pickerView(_ p: UIPickerView, viewForRow row: Int, forComponent c: Int, reusing view: UIView?) -> UIView {
            let v = view ?? {
                let v = UIView()
                let l = UILabel()
                l.tag = 1
                l.font = .systemFont(ofSize: 23)
                l.textAlignment = .right
                l.frame = CGRect(x: 0, y: 0, width: DurationWheel.numberRight, height: DurationWheel.rowHeight)
                v.addSubview(l)
                return v
            }()
            (v.viewWithTag(1) as? UILabel)?.text = "\(row)"
            return v
        }

        func pickerView(_ p: UIPickerView, didSelectRow row: Int, inComponent c: Int) {
            var m = p.selectedRow(inComponent: 0) * 60 + p.selectedRow(inComponent: 1)
            if m == 0 {
                m = 1
                p.selectRow(1, inComponent: 1, animated: true)
            }
            parent.minutes = m
        }
    }
}
