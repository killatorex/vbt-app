import Foundation

/// Panca e squat partono dall'alto, lo stacco da terra.
public enum Lift: String, CaseIterable, Codable, Sendable {
    case bench, deadlift, squat
}

public struct Rep: Equatable, Codable {
    /// Inizio e fine della concentrica, in secondi dall'inizio della serie.
    public let start: Double
    public let end: Double
    public let romMetres: Double
    /// Velocità media concentrica.
    public let mcv: Double
    /// Falso se la registrazione finisce mentre il bilanciere sale ancora, o se il disco non era visibile per più di 0,1 s in totale, da 0,25 s prima a 0,25 s dopo la ripetizione.
    public let reliable: Bool

    public init(start: Double, end: Double, romMetres: Double, mcv: Double, reliable: Bool) {
        self.start = start
        self.end = end
        self.romMetres = romMetres
        self.mcv = mcv
        self.reliable = reliable
    }
}

/// Altezza del disco nel tempo. I campioni senza disco visibile non contano nella curva.
public struct HeightTrack {
    private var times: [Double] = []
    private var heights: [Double] = []
    private var missing: [Double] = []

    public init() {}

    /// Vero finché il disco non è stato visto.
    public var isEmpty: Bool { heights.isEmpty }

    /// - Parameter heightMM: altezza in mm, positiva verso l'alto; nil se il disco non è visibile.
    public mutating func add(time: Double, heightMM: Double?) {
        guard let heightMM else { return missing.append(time) }
        times.append(time)
        heights.append(heightMM)
    }

    public func reps(_ lift: Lift) -> [Rep] {
        guard let first = times.first, let last = times.last, last - first > 1 else { return [] }
        let rate = 60.0
        let raw = resample(rate: rate, first: first, last: last)
        // Finestra di 150 ms, come negli script di riferimento.
        let h = quadraticSmooth(medianFilter(raw, window: 5), window: 9)
        let n = h.count
        let v = h.indices.map { i -> Double in
            let a = max(i - 1, 0), b = min(i + 1, n - 1)
            return (h[b] - h[a]) / Double(b - a) * rate / 1000
        }
        let segments = lift == .deadlift ? fromFloor(h, v, rate: rate) : fromTop(h, v, rate: rate)
        return segments.compactMap { s in
            let duration = Double(s.end - s.start) / rate
            let rom = (h[s.end] - h[s.bottom]) / 1000
            guard duration > 0.1, rom > 0 else { return nil }
            let from = first + Double(min(s.bottom, s.start)) / rate, to = first + Double(s.end) / rate
            // Se il disco sparisce a metà salita la ripetizione finisce lì e sembra corta: conta anche appena prima e appena dopo.
            let gap = Double(missing.filter { $0 >= from - margin && $0 <= to + margin }.count) / rate
            return Rep(start: Double(s.start) / rate, end: Double(s.end) / rate, romMetres: rom,
                       mcv: rom / duration, reliable: gap <= 0.1 && s.end < n - 1)
        }
    }

    private func resample(rate: Double, first: Double, last: Double) -> [Double] {
        var result: [Double] = []
        var k = 0
        for i in 0..<Int(((last - first) * rate).rounded(.up)) {
            let t = first + Double(i) / rate
            while k < times.count - 2 && times[k + 1] < t { k += 1 }
            let f = (t - times[k]) / (times[k + 1] - times[k])
            result.append(heights[k] + (heights[k + 1] - heights[k]) * f)
        }
        return result
    }
}

/// Tempo in cui il disco deve vedersi prima e dopo la ripetizione, in secondi. Soglia stimata.
private let margin = 0.25
/// Soglia di inizio e fine concentrica, in m/s.
private let threshold = 0.03
private typealias Segment = (bottom: Int, start: Int, end: Int)

/// Panca e squat: prima la discesa, poi la salita. La sosta al petto o in buca è esclusa dal tempo.
private func fromTop(_ h: [Double], _ v: [Double], rate: Double) -> [Segment] {
    peaks(h.map { -$0 }, distance: Int(1.5 * rate), prominence: 150).map { bottom in
        let top = h[bottom..<min(h.count, bottom + Int(5 * rate))].max()!
        var end = bottom
        while h[end] < h[bottom] + 0.9 * (top - h[bottom]) { end += 1 }
        while end < v.count - 1 && v[end] > threshold { end += 1 }
        var start = bottom
        while start < end && v[start] <= threshold { start += 1 }
        return (bottom, start, end)
    }
}

/// Stacco: una ripetizione è una salita di almeno 250 mm, seguita da una discesa di almeno 250 mm o dalla fine.
/// Parte dall'ultimo istante in cui il bilanciere è fermo vicino a terra e finisce in alto: un rallentamento a metà
/// salita fa parte della ripetizione.
private func fromFloor(_ h: [Double], _ v: [Double], rate: Double) -> [Segment] {
    let travel = 250.0, nearFloor = 60.0
    var segments: [Segment] = []
    var low = 0, i = 0
    while i < h.count {
        if h[i] < h[low] { low = i }
        guard h[i] - h[low] > travel else { i += 1; continue }
        let floor = h[low], crossing = i
        var high = i
        while i < h.count && h[high] - h[i] < travel {
            if h[i] > h[high] { high = i }
            i += 1
        }
        var start = crossing
        while start > low && !(v[start] <= threshold && h[start] < floor + nearFloor) { start -= 1 }
        var end = crossing
        while h[end] < floor + 0.9 * (h[high] - floor) { end += 1 }
        while end < v.count - 1 && v[end] > threshold { end += 1 }
        segments.append((start, start, end))
        if i < h.count { low = i }
    }
    return segments
}

/// Perdita di velocità tra la ripetizione più veloce e l'ultima, in percento.
public func velocityLoss(_ reps: [Rep]) -> Double? {
    guard reps.count > 1, let last = reps.last, let fastest = reps.map(\.mcv).max() else { return nil }
    return (1 - last.mcv / fastest) * 100
}

func medianFilter(_ x: [Double], window: Int) -> [Double] {
    let half = window / 2, n = x.count
    guard n > window else { return x }
    // Agli estremi ripete i campioni a specchio, come scipy.
    let padded = x[..<half].reversed() + x + x[(n - half)...].reversed()
    return x.indices.map { i -> Double in padded[i..<(i + window)].sorted()[half] }
}

/// Savitzky-Golay di ordine 2. Agli estremi usa la parabola della prima o dell'ultima finestra.
func quadraticSmooth(_ x: [Double], window: Int) -> [Double] {
    let half = window / 2, n = x.count
    guard n >= window else { return x }
    let offsets = (-half...half).map(Double.init)
    let s0 = Double(window), s2 = offsets.reduce(0) { $0 + $1 * $1 }, s4 = offsets.reduce(0) { $0 + pow($1, 4) }
    return x.indices.map { i in
        let centre = min(max(i, half), n - 1 - half)
        var y0 = 0.0, y1 = 0.0, y2 = 0.0
        for (k, u) in offsets.enumerated() {
            let y = x[centre - half + k]
            y0 += y
            y1 += y * u
            y2 += y * u * u
        }
        let curve = (s0 * y2 - s2 * y0) / (s0 * s4 - s2 * s2)
        let u = Double(i - centre)
        return (y0 - curve * s2) / s0 + y1 / s2 * u + curve * u * u
    }
}

/// Massimi locali, prima separati di almeno `distance` campioni e poi filtrati per prominenza, come scipy.
func peaks(_ x: [Double], distance: Int, prominence: Double) -> [Int] {
    var found: [Int] = []
    var i = 1
    while i < x.count - 1 {
        if x[i - 1] < x[i] {
            var j = i
            while j < x.count - 1 && x[j + 1] == x[i] { j += 1 }
            if j < x.count - 1 && x[j + 1] < x[i] { found.append((i + j) / 2) }
            i = j + 1
        } else {
            i += 1
        }
    }
    var kept: [Int] = []
    for p in found.sorted(by: { x[$0] > x[$1] }) where kept.allSatisfy({ abs($0 - p) >= distance }) { kept.append(p) }
    return kept.sorted().filter { p in
        var low = x[p], k = p
        while k >= 0 && x[k] <= x[p] { low = min(low, x[k]); k -= 1 }
        var lowRight = x[p]
        k = p
        while k < x.count && x[k] <= x[p] { lowRight = min(lowRight, x[k]); k += 1 }
        return x[p] - max(low, lowRight) >= prominence
    }
}
