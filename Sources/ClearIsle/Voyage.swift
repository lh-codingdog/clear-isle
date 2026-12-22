import Foundation
import Observation

/// World coordinates are fractions of the painted scene, independent of window scale.
@Observable @MainActor
final class Voyage {
    var submerged = false
    var hidden = false
    let initialPan: Double
    var pan: Double
    init(initialPan: Double = 0.5) {
        self.initialPan = initialPan
        pan = initialPan
    }
    var boat: CGPoint?
    var balloon: CGPoint?
    var foundPearl = false
    var sailing = true
    var departed = Date.now

    var moved: Bool { boat != nil || balloon != nil || pan != initialPan || !sailing }

    func reset() {
        boat = nil
        balloon = nil
        pan = initialPan
        sailing = true
        departed = .now
    }

    func boatPosition(at time: Double, moving: Bool) -> CGPoint {
        let start = boat ?? CGPoint(x: 0.364, y: 0.681)
        guard moving && sailing else { return start }
        // Tack between the open sea and the headland without crossing onto land.
        let span = Self.easternLimit(at: start.y) - 0.149
        let phase = (start.x - 0.149 + max(0, time) * 0.016).truncatingRemainder(dividingBy: span * 2)
        return CGPoint(x: 0.149 + min(phase, span * 2 - phase), y: start.y + 0.003 * sin(time * 2.4))
    }

    static func easternLimit(at y: Double) -> Double {
        min(0.705, 0.414 + max(0, y - 0.64) * 1.36)
    }

    static func berth(_ p: CGPoint) -> CGPoint {
        let y = min(0.757, max(0.642, p.y))
        return CGPoint(x: min(easternLimit(at: y), max(0.149, p.x)), y: y)
    }

    static func flight(_ p: CGPoint) -> CGPoint {
        CGPoint(x: min(0.803, max(0.197, p.x)), y: min(0.486, max(0.271, p.y)))
    }

    static func dive(from below: Bool, translation: Double, predicted: Double, height: Double) -> Bool {
        let distance = below ? translation : -translation
        let momentum = below ? predicted : -predicted
        return distance > height * 0.23 || (distance > 28 && momentum > height * 0.32) ? !below : below
    }
}
