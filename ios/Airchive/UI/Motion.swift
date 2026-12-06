import CoreMotion
import Observation

/// 기기를 기울인 정도. 켠 순간의 자세를 기준으로 좌우·앞뒤 -1...1로 알려 준다
@Observable
final class Motion {
    static let shared = Motion()

    var x = 0.0
    var y = 0.0

    @ObservationIgnored private let manager = CMMotionManager()
    @ObservationIgnored private var base: (roll: Double, pitch: Double)?
    @ObservationIgnored private var users = 0

    func start() {
        users += 1
        guard users == 1, manager.isDeviceMotionAvailable else { return }
        base = nil
        manager.deviceMotionUpdateInterval = 1.0 / 60
        manager.startDeviceMotionUpdates(to: .main) { [weak self] m, _ in
            guard let self, let a = m?.attitude else { return }
            let b = self.base ?? (a.roll, a.pitch)
            self.base = b
            // 기준 자세에서 30도쯤 기울이면 끝까지 간다. 목표를 향해 조금씩 따라가 떨림을 누른다
            let tx = max(-1, min(1, (a.roll - b.roll) / 0.5)), ty = max(-1, min(1, (a.pitch - b.pitch) / 0.5))
            let nx = self.x + (tx - self.x) * 0.16, ny = self.y + (ty - self.y) * 0.16
            if abs(nx - self.x) > 0.002 || abs(ny - self.y) > 0.002 { self.x = nx; self.y = ny }
        }
    }

    func stop() {
        users = max(0, users - 1)
        guard users == 0 else { return }
        manager.stopDeviceMotionUpdates()
        x = 0
        y = 0
    }
}
