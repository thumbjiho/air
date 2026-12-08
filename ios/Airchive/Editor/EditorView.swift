import SwiftUI

/// 티켓 편집: 항공 정보와 꾸미기. 발권하기 전에는 목록에 반영되지 않는다
struct EditorView: View {
    enum Tab: Hashable { case info, look }
    enum Side: Hashable { case from, to }
    enum Popup: Hashable { case dep, arr }

    @Environment(AppModel.self) private var app
    @State private var tab: Tab = .info
    @State private var fromText = ""
    @State private var toText = ""
    @State private var popup: Popup?
    @FocusState private var focus: Side?
    /// 공항 목록이 열려 있는 쪽. 목록을 넘기느라 자판이 내려가도 목록은 남는다
    @State private var picking: Side?
    /// 비행시간 칸(0 시간, 1 분)
    @FocusState private var unitFocus: Int?

    private static let utc: Calendar = {
        var c = Calendar(identifier: .gregorian)
        c.timeZone = TimeZone(identifier: "UTC") ?? .gmt
        c.locale = Locale(identifier: "ko_KR")
        return c
    }()

    var body: some View {
      ScrollViewReader { page in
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
            // 빈 곳을 누르면 자판이 내려간다
            .background { Color.appBg.onTapGesture { hideKeyboard() } }
        }
        .scrollIndicators(.hidden)
        .scrollDismissesKeyboard(.immediately)
        // 숫자 자판에는 닫는 키가 없다. 자판 위에 따로 자리를 잡아야 입력 칸을 가리지 않는다
        .safeAreaInset(edge: .bottom, spacing: 0) {
            if focus != nil || unitFocus != nil {
                HStack {
                    Spacer()
                    Button { hideKeyboard() } label: {
                        Text("완료").ui(16, 22, .semibold, .ink).padding(.horizontal, 16).frame(height: 44)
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
        .onChange(of: focus) { _, v in
            guard let v else { return }
            close()
            withAnimation(Bezier.out.animation(0.3)) {
                picking = v
                // 목록이 자판 위에 다 보이도록 공항 칸을 화면 위로 올린다
                page.scrollTo("route", anchor: .top)
            }
        }
        .onChange(of: unitFocus) { _, v in if v != nil { close(); closeList() } }
      }
    }

    private func closeList() {
        guard picking != nil else { return }
        withAnimation(Bezier.out.animation(0.26)) { picking = nil }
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
        unitFocus = nil
        closeList()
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
        HStack(alignment: .top, spacing: 10) {
            labeled("편명") {
                field(text: Binding(get: { f.no }, set: { v in change { $0.no = String(v.uppercased().filter { $0.isLetter || $0.isNumber }.prefix(7)) } }), placeholder: "KE081", caps: true)
            }
            labeled("항공사") {
                field(text: Binding(get: { f.airline }, set: { v in change { $0.airline = String(v.prefix(20)) } }), placeholder: "대한항공")
            }
        }
        VStack(alignment: .leading, spacing: 8) {
            labeled("출발 \u{2192} 도착 공항", required: true) { route }
            if let side = picking { suggestions(side).transition(.opacity.combined(with: .scale(scale: 0.97, anchor: .top))) }
        }
        .id("route")
        if custom(.from) { customFields(.from) }
        if custom(.to) { customFields(.to) }

        labeled("출발 일시 (현지)", required: true) {
            dateRow(f.dep, .dep, locked: false)
        }
        if popup == .dep { picker(for: .dep) }

        VStack(alignment: .leading, spacing: 10) {
            PillSegment(items: [(ArrivalMode.dur, "비행시간"), (ArrivalMode.arr, "도착 일시 (현지)")],
                        selection: Binding(get: { f.mode }, set: { v in close(); change { g in
                            // 기준을 바꾸면 지금 값에서 이어 간다
                            if v == .arr, g.arr == nil { g.arr = g.dep }
                            g.mode = v
                        } }), fill: true)
                .overlay(alignment: .topTrailing) { Circle().fill(Color.danger).frame(width: 5, height: 5).offset(x: 1, y: -3) }
            HStack(spacing: 10) {
                number(Binding(get: { f.durH }, set: { v in change { $0.durH = min(29, v) } }), unit: "시간", id: 0)
                number(Binding(get: { f.durM }, set: { v in change { $0.durM = min(59, v) } }), unit: "분", id: 1)
            }
            .opacity(f.mode == .dur ? 1 : 0.45)
            .disabled(f.mode != .dur)
            dateRow(f.arr, .arr, locked: f.mode != .arr)
            if popup == .arr { picker(for: .arr) }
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

    private func number(_ value: Binding<Int>, unit: String, id: Int) -> some View {
        HStack(spacing: 4) {
            TextField("", text: Binding(get: { value.wrappedValue == 0 ? "" : "\(value.wrappedValue)" },
                                        set: { value.wrappedValue = Int($0.filter(\.isNumber).prefix(2)) ?? 0 }),
                      prompt: Text("0").foregroundStyle(Color.placeholder))
                .ui(16, 22, .medium, .ink, tabular: true)
                .keyboardType(.numberPad)
                .focused($unitFocus, equals: id)
            Text(unit).ui(14, 20, .medium, .muted)
        }
        .padding(.horizontal, 14)
        .frame(height: 50)
        .background(RoundedRectangle(cornerRadius: 14, style: .continuous).fill(Color.field))
        // 칸 어디를 눌러도 입력이 시작된다
        .contentShape(Rectangle())
        .onTapGesture { unitFocus = id }
    }

    // MARK: 공항

    private func airport(_ side: Side) -> Airport { side == .from ? app.draft.from : app.draft.to }

    /// 목록에 없는 코드를 넣으면 도시와 타임존을 직접 적는다
    private func custom(_ side: Side) -> Bool {
        let code = airport(side).code
        return code.count >= 3 && Airports.known(code) == nil
    }

    /// 출발과 도착은 고르는 선택지가 아니라 차례가 있는 한 쌍이다. 한 칸 안에 화살표로 이어 적는다
    private var route: some View {
        HStack(spacing: 0) {
            airportSide(.from)
            Image(systemName: "arrow.right")
                .font(.system(size: 14, weight: .semibold))
                .foregroundStyle(Color.muted)
                .frame(width: 34)
            airportSide(.to)
        }
        .padding(.horizontal, 14)
        .frame(height: 64)
        .background(RoundedRectangle(cornerRadius: 14, style: .continuous).fill(Color.field))
    }

    private func airportSide(_ side: Side) -> some View {
        let text = side == .from ? $fromText : $toText, a = airport(side)
        let note = !a.city.isEmpty && picking != side ? a.city : (side == .from ? "출발" : "도착")
        return VStack(alignment: .leading, spacing: 1) {
            TextField("", text: text, prompt: Text(side == .from ? "ICN" : "JFK").foregroundStyle(Color.placeholder))
                .ui(18, 24, .bold, .ink)
                .textInputAutocapitalization(.characters)
                .autocorrectionDisabled()
                .focused($focus, equals: side)
                .submitLabel(.done)
                .onChange(of: text.wrappedValue) { _, v in typed(side, v) }
            Text(note).ui(12, 16, .regular, .muted).lineLimit(1)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        // 칸 어디를 눌러도 입력이 시작된다
        .contentShape(Rectangle())
        .onTapGesture { focus = side }
    }

    private func typed(_ side: Side, _ raw: String) {
        guard focus == side else { return }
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

    /// 아무것도 적지 않아도 모든 공항을 넘겨 볼 수 있다. 적으면 그만큼 좁혀진다
    private func suggestions(_ side: Side) -> some View {
        let found = Airports.find(side == .from ? fromText : toText)
        return ScrollView {
            LazyVStack(spacing: 0) {
                ForEach(found, id: \.code) { a in
                    Button {
                        Haptics.tap()
                        if side == .from { fromText = a.code } else { toText = a.code }
                        change { if side == .from { $0.from = a } else { $0.to = a } }
                        focus = nil
                        closeList()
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
            .padding(.vertical, 4)
        }
        .scrollIndicators(.hidden)
        .frame(height: found.isEmpty ? 0 : min(CGFloat(found.count) * 44 + 8, 250))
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
                      placeholder: side == .from ? "Asia/Seoul" : "America/New_York")
            }
        }
    }

    // MARK: 날짜와 시각

    /// 출발과 도착이 같은 줄, 같은 휠을 쓴다. 날짜 칸이든 시각 칸이든 누르면 같은 휠이 열린다
    private func dateRow(_ w: WallTime?, _ which: Popup, locked: Bool) -> some View {
        HStack(spacing: 10) {
            slot(w.map { "\($0.m)월 \($0.d)일 (\(TimeCalc.weekday($0)))" }, on: popup == which) { toggle(which) }
            slot(w.map { "\(TimeCalc.pad($0.h)):\(TimeCalc.pad($0.mi))" }, on: popup == which) { toggle(which) }
        }
        .opacity(locked ? 0.45 : 1)
        .disabled(locked)
    }

    private func slot(_ text: String?, on: Bool, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Text(text ?? "\u{2014}")
                .ui(16, 22, .medium, text == nil ? .placeholder : .ink, tabular: true)
                .lineLimit(1)
                .contentTransition(.numericText())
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

    /// 휠을 돌리는 동안 값이 바로바로 바뀌어, 비행시간과 도착 일시가 손을 떼기 전에 따라온다
    private func picker(for which: Popup) -> some View {
        WheelDateTime(value: Binding(
            get: { which == .dep ? app.draft.dep : (app.draft.arr ?? app.draft.dep) },
            set: { next in change { if which == .dep { $0.dep = next } else { $0.arr = next } } }))
            .transition(.opacity.combined(with: .scale(scale: 0.96, anchor: .top)))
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
                            .frame(height: 40)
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
