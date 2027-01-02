import Foundation
import VBTCore

/// Storico per le schermate. Va usato solo dal thread principale.
final class HistoryStore: ObservableObject {
    /// Dalla serie più recente.
    @Published private(set) var sets: [SavedSet] = []
    @Published private(set) var problem: String?
    @Published private(set) var notice: String?
    private let log: HistoryLog

    init() {
        #if targetEnvironment(simulator)
        let folder = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString), aside: URL? = nil
        #else
        // Non in Documenti: lì l'utente cancella i video per liberare spazio.
        let folder = URL.applicationSupportDirectory, aside: URL? = URL.documentsDirectory
        #endif
        log = HistoryLog(file: HistoryFile(url: folder.appendingPathComponent("Storico.json"), asideFolder: aside))
        #if targetEnvironment(simulator)
        addSamples()
        #endif
        refresh()
    }

    subscript(_ id: UUID) -> SavedSet? { sets.first { $0.id == id } }

    func add(_ set: SavedSet) { log.add(set); refresh() }
    func update(_ id: UUID, _ edit: (inout SavedSet) -> Void) { log.update(id, edit); refresh() }
    func remove(_ id: UUID) { log.remove(id); refresh() }
    func retry() { log.retry(); refresh() }

    private func refresh() {
        sets = log.sets
        problem = log.problem
        notice = log.notice
    }
}

#if targetEnvironment(simulator)
private let screen = UserDefaults.standard.string(forKey: "schermata") ?? ""

extension HistoryStore {
    static var opensAtLaunch: Bool { screen.hasPrefix("storico") || screen == "dettaglio" }
    /// Serie aperta all'avvio, per fotografare il dettaglio.
    var openedAtLaunch: [UUID] { screen == "dettaglio" ? sets.prefix(1).map(\.id) : [] }
    static var filterAtLaunch: Lift? { screen == "storico-stacco" ? .deadlift : nil }

    /// Dati inventati, per controllare la grafica.
    private func addSamples() {
        guard screen != "storico-vuoto" else { return }
        func add(_ daysAgo: Double, _ lift: Lift, _ load: Double?, _ rpe: Double?, _ speeds: [Double], invalid: Int? = nil, scale: Double = 1) {
            let reps = speeds.enumerated().map { Rep(start: 0, end: 1, romMetres: 0.5, mcv: $1, reliable: $0 != invalid) }
            var set = SavedSet(date: Date(timeIntervalSinceNow: -daysAgo * 86400 - 3600), lift: lift, reps: reps, loadKG: load)
            set.rpe = rpe
            set.visible = 0.97
            set.radiusRatio = scale
            set.folder = "Serie_2000-01-01_00-00-00"
            set.build = "0"
            log.add(set)
        }
        add(0, .deadlift, 50, 7, [0.61, 0.64, 0.6, 0.57])
        add(0.01, .deadlift, 50, nil, [0.6, 0.62, 0.55], invalid: 2)
        add(0.02, .squat, nil, nil, [0.7, 0.72, 0.66], scale: 0.9)
        add(4, .bench, 42.5, 8, [0.45, 0.41, 0.36])
        add(7, .deadlift, 50, 7.5, [0.58, 0.6, 0.52])
        add(14, .deadlift, 50, 8, [0.56, 0.55, 0.5])
        add(14.01, .deadlift, 40, 6, [0.8, 0.78])
        add(21, .deadlift, 50, 8.5, [0.53, 0.5])
        add(380, .bench, 40, nil, [0.5], invalid: 0)
    }
}
#else
extension HistoryStore {
    static var opensAtLaunch: Bool { false }
    static var filterAtLaunch: Lift? { nil }
    var openedAtLaunch: [UUID] { [] }
}
#endif
