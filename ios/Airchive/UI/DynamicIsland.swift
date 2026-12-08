import UIKit

/// 다이내믹 아일랜드가 화면에서 차지하는 자리(세로 화면, pt).
/// 아일랜드의 자리를 알려 주는 공개 API가 없어, 기기마다 시스템이 그리는 아일랜드를 재서 적어 둔다.
/// 발권구는 이 자리에 똑같은 크기로 겹쳐 그려야 두 겹으로 보이지 않는다.
/// 다른 앱의 활동(음악, 타이머)이 떠 있으면 아일랜드가 양옆으로 넓어지지만, 높이와 세로 자리는 그대로다
enum DynamicIsland {
    private struct Spec { let top: CGFloat; let width: CGFloat; let height: CGFloat }

    // 아일랜드는 늘 화면 가로 가운데에 있다. 시뮬레이터(iOS 27.2)에서 3배율 픽셀로 잰 값이다
    private static let classic = Spec(top: 34 / 3, width: 376 / 3, height: 110 / 3)   // 14 Pro 이후 6.1, 6.7인치
    private static let narrow = Spec(top: 34 / 3, width: 375 / 3, height: 110 / 3)    // 393pt 화면은 가로 픽셀이 홀수다
    private static let thin = Spec(top: 42 / 3, width: 376 / 3, height: 110 / 3)      // 16 Pro 이후 테두리가 얇아진 화면
    private static let air = Spec(top: 60 / 3, width: 376 / 3, height: 110 / 3)
    private static let small = Spec(top: 42 / 3, width: 284 / 3, height: 110 / 3)     // 18 Pro 이후 작아진 아일랜드

    private static let specs: [String: Spec] = [
        "iPhone15,2": narrow, "iPhone15,4": narrow, "iPhone16,1": narrow, "iPhone17,3": narrow, // 14 Pro, 15, 15 Pro, 16
        "iPhone15,3": classic, "iPhone15,5": classic, "iPhone16,2": classic, "iPhone17,4": classic, // 14 Pro Max, 15 Plus, 15 Pro Max, 16 Plus
        "iPhone17,1": thin, "iPhone17,2": thin, // 16 Pro, 16 Pro Max
        "iPhone18,1": thin, "iPhone18,2": thin, "iPhone18,3": thin, // 17 Pro, 17 Pro Max, 17
        "iPhone18,4": air, // iPhone Air
        "iPhone19,2": small, "iPhone19,3": small, "iPhone19,7": small, // 18 Pro, 18 Pro Max
    ]

    /// 기기 모델 이름(iPhone18,4 같은 것). 시뮬레이터에서는 흉내 내는 기기의 이름이다
    private static let model: String = {
        if let sim = ProcessInfo.processInfo.environment["SIMULATOR_MODEL_IDENTIFIER"] { return sim }
        var u = utsname()
        uname(&u)
        return withUnsafeBytes(of: u.machine) { String(decoding: $0.prefix { $0 != 0 }, as: UTF8.self) }
    }()

    /// 화면 폭이 width인 세로 화면에서 아일랜드의 자리. 아일랜드가 없는 기기(노치, 홈 버튼)면 nil
    static func frame(screenWidth width: CGFloat, safeTop: CGFloat) -> CGRect? {
        let spec: Spec
        if let known = specs[model] {
            spec = known
        } else if safeTop >= 55 {
            // 표에 없는 새 기기: 아일랜드 아래 48pt에서 안전 영역이 시작한다(59 → 11, 62 → 14, 68 → 20)
            spec = Spec(top: safeTop - 48, width: thin.width, height: thin.height)
        } else {
            return nil
        }
        return CGRect(x: (width - spec.width) / 2, y: spec.top, width: spec.width, height: spec.height)
    }
}
