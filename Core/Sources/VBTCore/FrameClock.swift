import Foundation

/// Statistiche sui tempi reali di ripresa, in secondi.
public struct FrameClock {
    public private(set) var frames = 0
    public private(set) var missedFrames = 0
    private let period: Double
    private var first = 0.0
    private var last = 0.0
    private var longestGap = 0.0

    public init(nominalFPS: Double) {
        period = 1 / nominalFPS
    }

    /// Restituisce false, senza contarlo, se il fotogramma non è successivo all'ultimo.
    /// ARKit a volte ne consegna uno in ritardo: scriverlo nel video interrompe la registrazione.
    @discardableResult
    public mutating func add(_ timestamp: Double) -> Bool {
        guard frames == 0 || timestamp > last else { return false }
        if frames == 0 {
            first = timestamp
        } else {
            let gap = timestamp - last
            missedFrames += max(0, Int((gap / period).rounded()) - 1)
            longestGap = max(longestGap, gap)
        }
        last = timestamp
        frames += 1
        return true
    }

    public var effectiveFPS: Double {
        last > first ? Double(frames - 1) / (last - first) : 0
    }

    public var duration: Double { last - first }

    public var longestGapMS: Double { longestGap * 1000 }
}
