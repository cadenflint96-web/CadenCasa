#if os(iOS) && targetEnvironment(simulator)
import CadenCasaCore
import SwiftUI
import UIKit

/// The simulator has no LiDAR, so it walks through the made-up house instead. Never part of the app on the iPhone.
final class PretendCamera: RoomCamera {
    let view: UIView = {
        let v = UIView(), l = CAGradientLayer()
        l.colors = [UIColor(white: 0.5, alpha: 1).cgColor, UIColor(white: 0.36, alpha: 1).cgColor, UIColor(white: 0.28, alpha: 1).cgColor]
        l.frame = CGRect(x: 0, y: 0, width: 1000, height: 2000)
        v.layer.addSublayer(l)
        v.clipsToBounds = true
        return v
    }()
    var onEvent: ((CameraEvent) -> Void)?

    private let next: () -> ScannedRoom
    private var walk: Task<Void, Never>?
    private var room: ScannedRoom?
    private var needsPlace: Bool

    init(hasRooms: Bool, next: @escaping () -> ScannedRoom) {
        needsPlace = hasRooms
        self.next = next
    }

    func scan() {
        let r = next()
        room = r
        walk?.cancel()
        walk = Task { [weak self] in
            if self?.needsPlace == true { self?.onEvent?(.finding); try? await Task.sleep(for: .seconds(2)) }
            if Task.isCancelled { return }
            self?.needsPlace = false
            self?.onEvent?(.scanning)
            for n in 1...4 {
                try? await Task.sleep(for: .seconds(0.7))
                if Task.isCancelled { return }
                let o = r.outline
                self?.onEvent?(.sees(RoomPieces(walls: (0..<n).map { .init(a: o[$0], b: o[($0 + 1) % o.count], height: r.ceiling) }, saw: r.saw)))
            }
        }
    }

    func finish() {
        walk?.cancel()
        let r = room
        Task { try? await Task.sleep(for: .seconds(0.8)); onEvent?(.finished(r, note: "")) }
    }

    func drop() { walk?.cancel() }
    func end() { walk?.cancel(); onEvent = nil }
}
#endif
