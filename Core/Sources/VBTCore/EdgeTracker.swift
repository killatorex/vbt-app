import Foundation

/// Immagine in scala di grigi, valida solo durante la chiamata che la riceve.
public struct Luma {
    let base: UnsafePointer<UInt8>
    let width: Int
    let height: Int
    let bytesPerRow: Int

    public init(base: UnsafePointer<UInt8>, width: Int, height: Int, bytesPerRow: Int) {
        self.base = base
        self.width = width
        self.height = height
        self.bytesPerRow = bytesPerRow
    }
}

/// Posizione del disco in un fotogramma, in pixel dell'immagine.
public struct DiscFix: Equatable {
    public let x: Double
    public let y: Double
    /// Parte dell'arco cercato in cui il bordo coincide con il cerchio, da 0 a 1.
    public let arc: Double
    /// Raggio del cerchio, in pixel.
    public let radius: Double
    /// Vero se il raggio è misurato in questo fotogramma e non ripreso dai precedenti.
    public let hasRadius: Bool
    /// Spostamento del centro per ogni pixel di raggio in più: si vede solo la metà inferiore, quindi i due sono legati.
    let slopeX: Double
    let slopeY: Double

    init(x: Double, y: Double, arc: Double, radius: Double = 0, hasRadius: Bool = false, slopeX: Double = 0, slopeY: Double = 0) {
        self.x = x
        self.y = y
        self.arc = arc
        self.radius = radius
        self.hasRadius = hasRadius
        self.slopeX = slopeX
        self.slopeY = slopeY
    }

    public var found: Bool { arc >= EdgeTracker.minimumArc }
}

/// Segue il bordo esterno del disco, solo nella metà inferiore: in alto può spuntare il disco dietro.
/// Il raggio viene misurato nei primi fotogrammi, a bilanciere fermo. Poi segue la lunghezza focale e il disco che si
/// avvicina o si allontana, per esempio nel passo indietro dello squat.
public struct EdgeTracker {
    public static let minimumArc = 0.25
    static let calibrationFrames = 20
    /// Raggi provati all'inizio, rispetto a quello atteso: la distanza LiDAR può essere imprecisa.
    private static let guesses = [1, 0.96, 1.04, 0.92, 1.08]
    /// Oltre questo scarto il cerchio trovato non è il bordo del disco. Soglia stimata.
    private static let largestDeviation = 0.1
    /// Arco minimo per agganciare il disco. Soglia stimata: a bilanciere fermo l'arco reale è tra 0,65 e 0,85.
    private static let firstArc = 0.5
    private static let safeArc = 0.6
    /// Arco minimo per riprendere un disco perso. Soglia stimata: i falsi agganci del 2/1 avevano arco tra 0,25 e 0,31.
    private static let reacquireArc = 0.4
    /// Nel primo secondo la ricerca si ripete: se all'inizio il disco era coperto, il cerchio agganciato può essere sbagliato.
    private static let searchFrames = 60
    private static let searchInterval = 6

    /// Il raggio segue il disco solo se si vede abbastanza bordo: con meno, il cerchio si allarga sul disco dietro.
    /// Soglia scelta sul video di panca, dove succede con arco 0,5.
    private static let radiusArc = 0.6
    /// Variazione massima del raggio tra un fotogramma e l'altro: oltre, il cerchio non è quello del disco.
    private static let radiusStep = 0.04
    /// Variazione massima rispetto all'inizio: da 1,5 m il disco può arrivare a 0,9 m o a 2,5 m.
    private static let radiusRange = 0.6...1.67

    /// Raggio diviso per la lunghezza focale.
    private var radiusPerFx: Double
    private let expectedPerFx: Double
    /// Raggio misurato a bilanciere fermo, diviso per la lunghezza focale.
    private var startPerFx: Double?
    private var samples: [Double] = []
    private var seen = 0
    private var acquired = false
    private let tapX: Double
    private let tapY: Double
    private var lost = 0
    private var x: Double
    private var y: Double
    private var vx = 0.0
    private var vy = 0.0
    private let cosines: [Double]
    private let sines: [Double]

    /// - Parameter down: direzione del basso nell'immagine, in radianti. 0 = verso destra, cioè il sensore dell'iPhone in verticale.
    public init(x: Double, y: Double, radius: Double, fx: Double, down: Double = 0) {
        self.x = x
        self.y = y
        tapX = x
        tapY = y
        expectedPerFx = radius / fx
        radiusPerFx = expectedPerFx
        let angles = stride(from: -105.0, through: 105, by: 2).map { down + $0 * .pi / 180 }
        cosines = angles.map { cos($0) }
        sines = angles.map { sin($0) }
    }

    public func radius(fx: Double) -> Double { radiusPerFx * fx }

    /// Raggio misurato diviso per quello atteso dal LiDAR; nil finché la misura non è completa.
    public var radiusRatio: Double? {
        startPerFx.map { $0 / expectedPerFx }
    }

    /// Raggio a bilanciere fermo diviso per la lunghezza focale: corrisponde alla distanza LiDAR iniziale.
    public var referencePerFx: Double { startPerFx ?? radiusPerFx }

    public mutating func add(_ image: Luma, fx: Double) -> DiscFix {
        seen += 1
        var fit = acquired || seen > Self.searchFrames ? track(image, fx: fx) : nil
        // La ricerca è lenta: con un arco già ampio non serve.
        if seen <= Self.searchFrames, seen % Self.searchInterval == 1, fit?.arc ?? 0 < Self.safeArc,
           let found = search(image, fx: fx), found.arc >= Self.firstArc, found.arc > (fit?.arc ?? 0) + 0.1 {
            fit = found
            acquired = false
            samples = []
        }
        guard let fit, fit.arc >= Self.minimumArc else { return miss() }

        if isCalibrating, abs(fit.radius / fx / expectedPerFx - 1) <= Self.largestDeviation {
            samples.append(fit.radius / fx)
            radiusPerFx = samples.sorted()[samples.count / 2]
            if samples.count == Self.calibrationFrames { startPerFx = radiusPerFx }
        } else if !isCalibrating, fit.hasRadius, Self.radiusRange.contains(fit.radius / fx / referencePerFx) {
            // Appena ritrovato il disco vale il raggio nuovo; poi si attenua il rumore.
            radiusPerFx += (lost > 0 ? 1 : 0.5) * (fit.radius / fx - radiusPerFx)
        }
        if acquired && lost == 0 {
            let limit = 0.3 * radiusPerFx * fx
            vx = min(max(fit.x - x, -limit), limit)
            vy = min(max(fit.y - y, -limit), limit)
        }
        acquired = true
        lost = 0
        x = fit.x
        y = fit.y
        return DiscFix(x: x, y: y, arc: fit.arc, radius: fit.radius, hasRadius: fit.hasRadius, slopeX: fit.slopeX, slopeY: fit.slopeY)
    }

    private var isCalibrating: Bool {
        samples.count < Self.calibrationFrames && seen <= Self.searchFrames + 2 * Self.calibrationFrames
    }

    /// Cerca il disco attorno alla posizione prevista.
    private func track(_ image: Luma, fx: Double) -> Fit? {
        let radius = radiusPerFx * fx
        // Se il disco è perso la ricerca si allarga.
        let reach = max(6, min(0.5, 0.1 * Double(1 + lost / 5)) * radius)
        let px = x + vx, py = y + vy
        guard let patch = Patch(image, x: px, y: py, half: (lost >= 5 ? 1.16 : 1) * radius + reach + abs(vx) + abs(vy) + 20) else { return nil }
        var start = coarse(patch, x: px, y: py, radius: radius, reach: reach, step: max(2, radius / 32))
        // Quando il disco tocca terra si ferma di colpo: prova anche la posizione precedente.
        if vx * vx + vy * vy > 16 {
            let still = coarse(patch, x: x, y: y, radius: radius, reach: reach, step: max(2, radius / 32))
            if still.score > start.score { start = still }
        }
        if isCalibrating { return refine(patch, x: start.x, y: start.y, radius: radius, freeRadius: true) }
        let fixed = refine(patch, x: start.x, y: start.y, radius: radius, freeRadius: false)
        if let free = refine(patch, x: fixed?.x ?? start.x, y: fixed?.y ?? start.y, radius: radius, freeRadius: true),
           free.arc >= Self.radiusArc, free.arc >= (fixed?.arc ?? 0) - 0.05, abs(free.radius / radius - 1) <= Self.radiusStep {
            return free
        }
        // Mentre era coperto il disco può essersi avvicinato o allontanato: prova altri raggi, un fotogramma su tre.
        if lost >= 5, fixed?.arc ?? 0 < Self.safeArc {
            guard lost % 3 == 0 else { return nil }
            let others = [0.94, 1.06, 0.88, 1.12].compactMap { guess -> Fit? in
                let other = coarse(patch, x: px, y: py, radius: guess * radius, reach: reach, step: max(2, radius / 32))
                return refine(patch, x: other.x, y: other.y, radius: guess * radius, freeRadius: true)
            }
            if let best = others.max(by: { $0.arc < $1.arc }), best.arc >= Self.firstArc, best.arc > (fixed?.arc ?? 0) + 0.1,
               abs(best.radius / radius - 1) <= 0.16, Self.radiusRange.contains(best.radius / fx / referencePerFx) { return best }
            // Con poco bordo può essere un cerchio qualsiasi: il 2/1 restava agganciato a un punto fisso mentre il disco saliva.
            // Se rientra da fuori inquadratura il bordo visibile è poco per forza: conta la parte dentro l'immagine.
            if let found = fixed, found.arc < Self.reacquireArc * share(ofCircleAt: found, in: image) { return nil }
        }
        return fixed
    }

    /// Parte dell'arco cercato che cade dentro l'immagine, da 0 a 1.
    private func share(ofCircleAt fit: Fit, in image: Luma) -> Double {
        let inside = cosines.indices.filter { a in
            let u = fit.x + fit.radius * cosines[a], v = fit.y + fit.radius * sines[a]
            return u >= 0 && v >= 0 && u < Double(image.width) && v < Double(image.height)
        }
        return Double(inside.count) / Double(cosines.count)
    }

    /// Cerca il disco attorno al punto toccato, con raggi diversi: il tocco e la distanza LiDAR possono essere imprecisi.
    private func search(_ image: Luma, fx: Double) -> Fit? {
        let expected = expectedPerFx * fx, reach = 0.35 * expected
        guard let patch = Patch(image, x: tapX, y: tapY, half: (1 + Self.largestDeviation) * expected + reach + 20) else { return nil }
        var best: Fit?
        for guess in Self.guesses {
            let radius = guess * expected
            let start = coarse(patch, x: tapX, y: tapY, radius: radius, reach: reach, step: max(2, radius / 32))
            guard let found = refine(patch, x: start.x, y: start.y, radius: radius, freeRadius: true),
                  abs(found.radius / expected - 1) <= Self.largestDeviation,
                  hypot(found.x - tapX, found.y - tapY) <= 1.2 * reach else { continue }
            if found.arc > best?.arc ?? 0 { best = found }
        }
        return best
    }

    /// Le tolleranze sono nate con un raggio di 125 px. Da vicino il disco è più grande, e lo sono anche lo spessore
    /// dell'orlo e lo schiacciamento dovuto all'inclinazione.
    private static func unit(_ radius: Double) -> Double { max(1, radius / 125) }

    private mutating func miss() -> DiscFix {
        lost += 1
        vx = 0
        vy = 0
        return DiscFix(x: x, y: y, arc: 0, radius: 0)
    }

    /// Posizione con il maggior contrasto tra fuori e dentro il bordo. Il contrasto è limitato:
    /// poche zone molto chiare non devono prevalere.
    private func coarse(_ patch: Patch, x: Double, y: Double, radius: Double, reach: Double,
                        step: Double) -> (x: Double, y: Double, score: Double) {
        var best = (x: x, y: y, score: -Double.infinity)
        let gap = 2 * Self.unit(radius)
        let steps = Int((reach / step).rounded(.up))
        for i in -steps...steps {
            for j in -steps...steps {
                let cx = x + Double(i) * step, cy = y + Double(j) * step
                var sum = 0.0
                for a in cosines.indices {
                    let outside = patch.value(cx + (radius + gap) * cosines[a], cy + (radius + gap) * sines[a])
                    let inside = patch.value(cx + (radius - gap) * cosines[a], cy + (radius - gap) * sines[a])
                    sum += min(max(outside - inside, -5), 25)
                }
                let score = sum / Double(cosines.count) - 0.02 * hypot(cx - x, cy - y)
                if score > best.score { best = (cx, cy, score) }
            }
        }
        return best
    }

    /// Minimi quadrati pesati: i punti lontani dal cerchio contano poco.
    private func refine(_ patch: Patch, x: Double, y: Double, radius: Double,
                        freeRadius: Bool) -> Fit? {
        let unit = Self.unit(radius), window = 6 * unit, spacing = 0.5 * unit
        let count = Int(2 * window / spacing) + 1
        var cx = x, cy = y, r = radius
        var profile = [Double](repeating: 0, count: count)
        var arc = 0.0, slopeX = 0.0, slopeY = 0.0
        for _ in 0..<(freeRadius ? 20 : 8) {
            var normal = [Double](repeating: 0, count: 9)
            var right = [0.0, 0.0, 0.0]
            var edges: [(angle: Int, error: Double)] = []
            for a in cosines.indices {
                for k in 0..<count {
                    let distance = r - window + Double(k) * spacing
                    profile[k] = patch.value(cx + distance * cosines[a], cy + distance * sines[a])
                }
                // Le differenze centrali escludono gli estremi della finestra.
                func slope(_ k: Int) -> Double {
                    if k == 0 { return (profile[1] - profile[0]) / spacing }
                    if k == count - 1 { return (profile[k] - profile[k - 1]) / spacing }
                    return (profile[k + 1] - profile[k - 1]) / (2 * spacing)
                }
                var top = 0, steepest = -Double.infinity
                for k in 0..<count where slope(k) > steepest { top = k; steepest = slope(k) }
                guard steepest * unit > 1, top > 0, top < count - 1 else { continue }
                let before = slope(top - 1), after = slope(top + 1)
                let bend = before - 2 * steepest + after
                let shift = abs(bend) > 1e-6 ? 0.5 * spacing * (before - after) / bend : 0
                let error = -window + Double(top) * spacing + shift
                edges.append((a, error))
                let scaled = error / (1.5 * unit), weight = 1 / (1 + scaled * scaled)
                let row = [cosines[a], sines[a], 1.0]
                for m in 0..<3 {
                    right[m] += weight * weight * row[m] * error
                    for n in 0..<3 { normal[3 * m + n] += weight * weight * row[m] * row[n] }
                }
            }
            guard edges.count >= 8 else { return nil }
            let flat = normal[0] * normal[4] - normal[1] * normal[3]
            if flat > 1e-9 {
                slopeX = (normal[1] * normal[5] - normal[4] * normal[2]) / flat
                slopeY = (normal[3] * normal[2] - normal[0] * normal[5]) / flat
            }
            if !freeRadius { normal[2] = 0; normal[5] = 0; normal[6] = 0; normal[7] = 0; normal[8] = 1; right[2] = 0 }
            guard let move = solve3(normal, right) else { return nil }
            let dx = min(max(move[0], -4 * unit), 4 * unit), dy = min(max(move[1], -4 * unit), 4 * unit), dr = min(max(move[2], -2 * unit), 2 * unit)
            cx += dx
            cy += dy
            r += dr
            let close = edges.filter { abs($0.error - move[0] * cosines[$0.angle] - move[1] * sines[$0.angle] - move[2]) < 1.5 * unit }
            arc = Double(close.count) / Double(cosines.count)
            if hypot(dx, dy) < 0.01 && abs(dr) < 0.01 { break }
        }
        return Fit(x: cx, y: cy, radius: r, arc: arc, hasRadius: freeRadius, slopeX: slopeX, slopeY: slopeY)
    }
}

private struct Fit {
    let x: Double
    let y: Double
    let radius: Double
    let arc: Double
    let hasRadius: Bool
    let slopeX: Double
    let slopeY: Double
}

func solve3(_ m: [Double], _ b: [Double]) -> [Double]? {
    func det(_ m: [Double]) -> Double {
        m[0] * (m[4] * m[8] - m[5] * m[7]) - m[1] * (m[3] * m[8] - m[5] * m[6]) + m[2] * (m[3] * m[7] - m[4] * m[6])
    }
    let d = det(m)
    guard abs(d) > 1e-9 else { return nil }
    return (0..<3).map { column in
        var c = m
        for row in 0..<3 { c[3 * row + column] = b[row] }
        return det(c) / d
    }
}

/// Ritaglio dell'immagine attorno al disco, sfocato per ridurre il rumore.
private struct Patch {
    private let left: Int
    private let top: Int
    private let width: Int
    private let height: Int
    private let pixels: [Float]

    init?(_ image: Luma, x: Double, y: Double, half: Double) {
        guard x.isFinite, y.isFinite, half.isFinite else { return nil }
        let x0 = max(0, Int(x - half)), x1 = min(image.width, Int(x + half) + 1)
        let y0 = max(0, Int(y - half)), y1 = min(image.height, Int(y + half) + 1)
        guard x1 - x0 > 8, y1 - y0 > 8 else { return nil }
        left = x0
        top = y0
        let w = x1 - x0, h = y1 - y0
        width = w
        height = h
        // Gaussiana con sigma 1 px.
        let k0: Float = 0.39905, k1: Float = 0.24204, k2: Float = 0.05401, k3: Float = 0.00443
        var rows = [Float](repeating: 0, count: w * h)
        var result = [Float](repeating: 0, count: w * h)
        rows.withUnsafeMutableBufferPointer { rows in
            result.withUnsafeMutableBufferPointer { out in
                for j in 0..<h {
                    let line = image.base + (y0 + j) * image.bytesPerRow + x0
                    let target = rows.baseAddress! + j * w
                    func at(_ i: Int) -> Float { Float(line[min(max(i, 0), w - 1)]) }
                    func sum(_ i: Int) -> Float {
                        k0 * at(i) + k1 * (at(i - 1) + at(i + 1)) + k2 * (at(i - 2) + at(i + 2)) + k3 * (at(i - 3) + at(i + 3))
                    }
                    for i in 0..<3 { target[i] = sum(i); target[w - 1 - i] = sum(w - 1 - i) }
                    for i in 3..<(w - 3) {
                        let a = Float(line[i - 1]) + Float(line[i + 1])
                        let b = Float(line[i - 2]) + Float(line[i + 2])
                        let c = Float(line[i - 3]) + Float(line[i + 3])
                        target[i] = k0 * Float(line[i]) + k1 * a + k2 * b + k3 * c
                    }
                }
                for j in 0..<h {
                    func line(_ d: Int) -> UnsafeMutablePointer<Float> { rows.baseAddress! + min(max(j + d, 0), h - 1) * w }
                    let m0 = line(0), a1 = line(-1), b1 = line(1), a2 = line(-2), b2 = line(2), a3 = line(-3), b3 = line(3)
                    let target = out.baseAddress! + j * w
                    for i in 0..<w {
                        let a = a1[i] + b1[i], b = a2[i] + b2[i], c = a3[i] + b3[i]
                        target[i] = k0 * m0[i] + k1 * a + k2 * b + k3 * c
                    }
                }
            }
        }
        pixels = result
    }

    /// Interpolazione bilineare; fuori dal ritaglio ripete il bordo.
    @inline(__always)
    func value(_ x: Double, _ y: Double) -> Double {
        let u = min(max(x - Double(left), 0), Double(width) - 1.001)
        let v = min(max(y - Double(top), 0), Double(height) - 1.001)
        let i = Int(u), j = Int(v)
        let fu = Float(u - Double(i)), fv = Float(v - Double(j))
        return pixels.withUnsafeBufferPointer { p in
            let k = j * width + i
            let upper = p[k] + (p[k + 1] - p[k]) * fu
            let lower = p[k + width] + (p[k + width + 1] - p[k + width]) * fu
            return Double(upper + (lower - upper) * fv)
        }
    }
}
