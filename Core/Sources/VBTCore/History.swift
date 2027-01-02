import Foundation

/// Una serie nello storico. I valori sono quelli calcolati a fine serie, e non cambiano se cambia il metodo di calcolo.
public struct SavedSet: Codable, Equatable, Identifiable {
    public var id = UUID()
    public let date: Date
    public let lift: Lift
    public let reps: [Rep]
    /// Inseriti a mano, facoltativi.
    public var loadKG: Double?
    public var rpe: Double?
    /// Parte dei fotogrammi in cui il disco è stato visto, da 0 a 1.
    public var visible: Double?
    /// Raggio del bordo diviso per quello atteso dal LiDAR.
    public var radiusRatio: Double?
    /// Cartella di video e CSV, che può essere stata cancellata.
    public var folder: String?
    /// Versione dell'app che ha fatto il calcolo.
    public var build: String?

    public init(date: Date, lift: Lift, reps: [Rep], loadKG: Double? = nil) {
        self.date = date
        self.lift = lift
        self.reps = reps
        self.loadKG = loadKG
    }

    /// Velocità della ripetizione valida più veloce: è quella che rappresenta la serie.
    public var bestMCV: Double? { reps.filter { $0.reliable && $0.mcv.isFinite }.map(\.mcv).max() }

    /// Perdita di velocità in percento; nil se una ripetizione non è valida.
    public var loss: Double? { reps.allSatisfy(\.reliable) ? velocityLoss(reps) : nil }
}

/// Carichi con almeno due serie confrontabili, dal più recente.
/// - Parameter sets: dalla serie più recente.
public func comparableLoads(_ sets: [SavedSet], lift: Lift) -> [Double] {
    var loads: [Double] = [], counts: [Double: Int] = [:]
    for set in sets where set.lift == lift && set.bestMCV != nil {
        guard let load = set.loadKG else { continue }
        if counts[load] == nil { loads.append(load) }
        counts[load, default: 0] += 1
    }
    return loads.filter { counts[$0]! >= 2 }
}

/// Ultime serie con la stessa alzata e lo stesso carico, dalla meno recente.
public func trend(_ sets: [SavedSet], lift: Lift, loadKG: Double, limit: Int = 12) -> [SavedSet] {
    sets.filter { $0.lift == lift && $0.loadKG == loadKG && $0.bestMCV != nil }.prefix(limit).reversed()
}

/// Ultimo carico inserito per la stessa alzata, da proporre senza salvarlo.
public func lastLoad(_ sets: [SavedSet], lift: Lift, excluding id: UUID) -> Double? {
    sets.first { $0.lift == lift && $0.id != id && $0.loadKG != nil }?.loadKG
}

public enum LoadEntry: Equatable {
    case empty, invalid, value(Double)
}

/// Carico scritto a mano, con virgola o punto. Al massimo due decimali e 999 kg.
public func parseLoad(_ text: String) -> LoadEntry {
    let text = text.trimmingCharacters(in: .whitespaces)
    if text.isEmpty { return .empty }
    let parts = text.replacingOccurrences(of: ".", with: ",").split(separator: ",", omittingEmptySubsequences: false)
    guard parts.count <= 2, (1...3).contains(parts[0].count), parts.count == 1 || parts[1].count <= 2,
          parts.allSatisfy({ $0.allSatisfy { "0123456789".contains($0) } }),
          let value = Double(parts.joined(separator: ".") + (parts.last == "" ? "0" : "")), value > 0 else { return .invalid }
    return .value(value)
}

/// File dello storico. Non sovrascrive mai un file che non sa leggere.
public struct HistoryFile {
    public struct NewerVersion: LocalizedError {
        public var errorDescription: String? { "Lo storico viene da una versione più recente dell'app." }
    }

    private struct Version: Decodable { let version: Int }
    private struct Content: Codable {
        var version = 1
        let sets: [SavedSet]
    }

    public let url: URL

    public init(url: URL) { self.url = url }

    /// - Returns: le serie salvate. Se il file è danneggiato, nessuna serie e il file messo da parte.
    public func load() throws -> (sets: [SavedSet], damaged: URL?) {
        guard FileManager.default.fileExists(atPath: url.path) else { return ([], nil) }
        let data = try Data(contentsOf: url)
        let decoder = JSONDecoder()
        decoder.dateDecodingStrategy = .secondsSince1970
        decoder.nonConformingFloatDecodingStrategy = .convertFromString(positiveInfinity: "inf", negativeInfinity: "-inf", nan: "nan")
        do {
            guard try decoder.decode(Version.self, from: data).version <= 1 else { throw NewerVersion() }
            return (try decoder.decode(Content.self, from: data).sets, nil)
        } catch is DecodingError {
            let aside = url.deletingLastPathComponent().appendingPathComponent("Storico-danneggiato-\(UUID().uuidString).json")
            try FileManager.default.moveItem(at: url, to: aside)
            return ([], aside)
        }
    }

    public func save(_ sets: [SavedSet]) throws {
        let encoder = JSONEncoder()
        encoder.dateEncodingStrategy = .secondsSince1970
        encoder.nonConformingFloatEncodingStrategy = .convertToString(positiveInfinity: "inf", negativeInfinity: "-inf", nan: "nan")
        try FileManager.default.createDirectory(at: url.deletingLastPathComponent(), withIntermediateDirectories: true)
        try encoder.encode(Content(sets: sets)).write(to: url, options: .atomic)
    }
}

/// Storico in memoria, scritto su disco a ogni modifica.
public final class HistoryLog {
    /// Dalla serie più recente.
    public private(set) var sets: [SavedSet] = []
    /// L'ultima lettura o scrittura non è riuscita: le serie nuove sono solo in memoria.
    public private(set) var problem: String?
    /// Il file era danneggiato ed è stato messo da parte.
    public private(set) var notice: String?

    private let file: HistoryFile
    /// Falso finché il file non è stato letto: prima di allora non va sovrascritto.
    private var isLoaded = false

    public init(file: HistoryFile) {
        self.file = file
        try? read()
    }

    public func add(_ set: SavedSet) {
        change { sets in
            sets.removeAll { $0.id == set.id }
            sets.append(set)
        }
    }

    public func update(_ id: UUID, _ edit: (inout SavedSet) -> Void) {
        change { sets in
            guard let index = sets.firstIndex(where: { $0.id == id }) else { return }
            edit(&sets[index])
        }
    }

    public func remove(_ id: UUID) {
        change { $0.removeAll { $0.id == id } }
    }

    /// Riprova a scrivere dopo un errore.
    public func retry() { change { _ in } }

    private func change(_ edit: (inout [SavedSet]) -> Void) {
        edit(&sets)
        sets.sort { $0.date > $1.date }
        do {
            try read()
            try file.save(sets)
            problem = nil
        } catch {
            problem = error.localizedDescription
        }
    }

    /// Legge il file una volta sola e lo unisce alle serie già in memoria.
    private func read() throws {
        guard !isLoaded else { return }
        do {
            let (saved, damaged) = try file.load()
            let known = Set(sets.map(\.id))
            sets = (sets + saved.filter { !known.contains($0.id) }).sorted { $0.date > $1.date }
            if damaged != nil { notice = "Lo storico precedente era illeggibile. È stato conservato a parte e ne è iniziato uno nuovo." }
            isLoaded = true
        } catch {
            problem = error.localizedDescription
            throw error
        }
    }
}
