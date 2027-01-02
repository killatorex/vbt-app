import Foundation

/// Una serie nello storico. I valori sono quelli calcolati a fine serie, e non cambiano se cambia il metodo di calcolo.
public struct SavedSet: Codable, Equatable, Identifiable {
    public var id = UUID()
    public let date: Date
    /// Modificabile solo tra panca e squat: lo stesso calcolo vale per tutte e due.
    public private(set) var lift: Lift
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

    /// La scala non è verificata, o il bordo del disco non concorda con il LiDAR entro il 5%.
    public var isScaleUncertain: Bool { radiusRatio.map { !(abs($0 - 1) <= 0.05) } ?? true }

    /// Una serie senza ripetizioni valide o con la scala incerta non va confrontata con le altre.
    public var isComparable: Bool { bestMCV != nil && !isScaleUncertain }

    /// Panca e squat si scambiano senza ricalcolo. Lo stacco no: le ripetizioni si riconoscono in un altro modo.
    public var canSwapLift: Bool { lift != .deadlift }

    public mutating func swapLift(to other: Lift) {
        if canSwapLift && other != .deadlift { lift = other }
    }

    /// Perdita di velocità in percento; nil se una ripetizione non è valida.
    public var loss: Double? { reps.allSatisfy(\.reliable) ? velocityLoss(reps) : nil }
}

/// Carichi confrontabili in almeno due giorni diversi, dal più recente.
/// - Parameter sets: dalla serie più recente.
public func comparableLoads(_ sets: [SavedSet], lift: Lift, calendar: Calendar = .current) -> [Double] {
    var loads: [Double] = []
    for case let load? in sets.filter({ $0.lift == lift }).map(\.loadKG) where !loads.contains(load) { loads.append(load) }
    return loads.filter { trend(sets, lift: lift, loadKG: $0, calendar: calendar).count >= 2 }
}

/// La serie più veloce di ogni giorno, con la stessa alzata e lo stesso carico, dal giorno meno recente.
/// Una serie per giorno: tra la prima e l'ultima della seduta c'è la fatica, non l'andamento.
public func trend(_ sets: [SavedSet], lift: Lift, loadKG: Double, limit: Int = 12, calendar: Calendar = .current) -> [SavedSet] {
    let same = sets.filter { $0.lift == lift && $0.loadKG == loadKG && $0.isComparable }
    let days = Dictionary(grouping: same) { calendar.startOfDay(for: $0.date) }
    return days.values.compactMap { $0.max { $0.bestMCV! < $1.bestMCV! } }.sorted { $0.date < $1.date }.suffix(limit)
}

/// Ultimo carico inserito per la stessa alzata prima di questa serie, da proporre senza salvarlo.
/// - Parameter sets: dalla serie più recente.
public func lastLoad(_ sets: [SavedSet], before set: SavedSet) -> Double? {
    sets.first { $0.lift == set.lift && $0.id != set.id && $0.date <= set.date && $0.loadKG != nil }?.loadKG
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
        public var errorDescription: String? { "Lo storico è stato scritto da una versione più recente dell'app: installala per rivederlo. Le serie già salvate sono ancora lì." }
    }

    /// Alzare la versione a ogni campo nuovo: una build vecchia lo cancellerebbe alla prima scrittura.
    private static let version = 1
    private struct Version: Decodable { let version: Int }
    private struct Written: Encodable {
        let version = HistoryFile.version
        let sets: [SavedSet]
    }
    private struct Stored: Decodable { let sets: [Entry] }
    /// Una serie illeggibile non deve nascondere le altre.
    private struct Entry: Decodable {
        let set: SavedSet?
        init(from decoder: Decoder) throws { set = try? SavedSet(from: decoder) }
    }

    public let url: URL
    /// Dove conservare un file danneggiato: in una cartella che l'utente può aprire.
    private let asideFolder: URL

    public init(url: URL, asideFolder: URL? = nil) {
        self.url = url
        self.asideFolder = asideFolder ?? url.deletingLastPathComponent()
    }

    /// - Returns: le serie leggibili. Se qualcuna non lo è, `damaged` è la copia dell'intero file originale.
    public func load() throws -> (sets: [SavedSet], damaged: URL?) {
        guard FileManager.default.fileExists(atPath: url.path) else { return ([], nil) }
        let data = try Data(contentsOf: url)
        let decoder = JSONDecoder()
        decoder.dateDecodingStrategy = .secondsSince1970
        decoder.nonConformingFloatDecodingStrategy = .convertFromString(positiveInfinity: "inf", negativeInfinity: "-inf", nan: "nan")
        var sets: [SavedSet] = []
        do {
            guard try decoder.decode(Version.self, from: data).version <= Self.version else { throw NewerVersion() }
            let entries = try decoder.decode(Stored.self, from: data).sets
            sets = entries.compactMap(\.set)
            if sets.count == entries.count { return (sets, nil) }
        } catch is DecodingError {}
        // Solo una copia: l'originale viene riscritto quando la copia è al sicuro.
        let aside = asideFolder.appendingPathComponent("\(Self.asideName)-\(UUID().uuidString).json")
        try data.write(to: aside, options: .atomic)
        return (sets, aside)
    }

    private static let asideName = "Storico-danneggiato"

    /// Copie di file danneggiati che l'utente non ha ancora eliminato.
    public var damagedCopies: [URL] {
        let files = (try? FileManager.default.contentsOfDirectory(at: asideFolder, includingPropertiesForKeys: nil)) ?? []
        return files.filter { $0.lastPathComponent.hasPrefix(Self.asideName) }.sorted { $0.path < $1.path }
    }

    public func save(_ sets: [SavedSet]) throws {
        let encoder = JSONEncoder()
        encoder.dateEncodingStrategy = .secondsSince1970
        encoder.nonConformingFloatEncodingStrategy = .convertToString(positiveInfinity: "inf", negativeInfinity: "-inf", nan: "nan")
        try FileManager.default.createDirectory(at: url.deletingLastPathComponent(), withIntermediateDirectories: true)
        try encoder.encode(Written(sets: sets)).write(to: url, options: .atomic)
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
            isLoaded = true
            if let copy = file.damagedCopies.last {
                notice = "Lo storico si è danneggiato: le serie leggibili sono state recuperate, altre possono mancare. L'originale è in File, con il nome \(copy.lastPathComponent). Questo avviso sparisce quando lo elimini."
            }
            // Il file va riscritto subito: altrimenti a ogni avvio se ne farebbe un'altra copia.
            if damaged != nil { try file.save(sets) }
        } catch {
            problem = error.localizedDescription
            throw error
        }
    }
}
