import XCTest
@testable import VBTCore

final class HistoryTests: XCTestCase {
    private var folder = URL(fileURLWithPath: "/")
    private var utc: Calendar { var c = Calendar(identifier: .gregorian); c.timeZone = TimeZone(identifier: "UTC")!; return c }
    private var file: HistoryFile { HistoryFile(url: folder.appendingPathComponent("Dati/Storico.json")) }

    override func setUpWithError() throws {
        folder = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
    }

    override func tearDownWithError() throws { try FileManager.default.removeItem(at: folder) }

    private func set(lift: Lift = .deadlift, day: Double = 0, load: Double? = nil, _ speeds: [Double], invalid: [Int] = []) -> SavedSet {
        let reps = speeds.enumerated().map { Rep(start: 0, end: 1, romMetres: 0.5, mcv: $1, reliable: !invalid.contains($0)) }
        var set = SavedSet(date: Date(timeIntervalSince1970: 1_800_000_000 + day * 86400), lift: lift, reps: reps, loadKG: load)
        set.radiusRatio = 0.97
        return set
    }

    // MARK: File

    func testSavesAndReadsEverything() throws {
        var saved = set(load: 102.5, [0.5, 0.4], invalid: [1])
        saved.rpe = 8.5
        saved.visible = 0.98
        saved.radiusRatio = 0.96
        saved.folder = "Serie_x"
        saved.build = "22"
        try file.save([saved])
        XCTAssertEqual(try file.load().sets, [saved])
    }

    /// File scritto dalla prima versione: se un campo cambia nome o formato, gli storici già sui telefoni si perdono.
    func testReadsFileWrittenByFirstVersion() throws {
        let text = """
        {"version":1,"sets":[{"id":"0B6F1C1E-3B1B-4C39-9B52-0D1C7A0F4E11","date":1800000000,"lift":"deadlift","loadKG":102.5,"rpe":8.5,
        "visible":0.98,"radiusRatio":0.97,"folder":"Serie_x","build":"22",
        "reps":[{"start":1,"end":2,"romMetres":0.5,"mcv":0.52,"reliable":true},{"start":4,"end":5,"romMetres":0.5,"mcv":"nan","reliable":false}]},
        {"id":"0B6F1C1E-3B1B-4C39-9B52-0D1C7A0F4E12","date":1800000100.5,"lift":"bench","reps":[]}]}
        """
        try FileManager.default.createDirectory(at: file.url.deletingLastPathComponent(), withIntermediateDirectories: true)
        try Data(text.utf8).write(to: file.url)
        let loaded = try file.load()
        XCTAssertNil(loaded.damaged)
        XCTAssertEqual(loaded.sets.count, 2)
        let first = loaded.sets[0]
        XCTAssertEqual(first.id.uuidString, "0B6F1C1E-3B1B-4C39-9B52-0D1C7A0F4E11")
        XCTAssertEqual(first.date.timeIntervalSince1970, 1_800_000_000)
        XCTAssertEqual(first.lift, .deadlift)
        XCTAssertEqual([first.loadKG, first.rpe, first.visible, first.radiusRatio], [102.5, 8.5, 0.98, 0.97])
        XCTAssertEqual([first.folder, first.build], ["Serie_x", "22"])
        XCTAssertEqual(first.reps[0], Rep(start: 1, end: 2, romMetres: 0.5, mcv: 0.52, reliable: true))
        XCTAssertTrue(first.reps[1].mcv.isNaN)
        XCTAssertEqual(loaded.sets[1].lift, .bench)
    }

    /// Quello che l'app scrive oggi deve avere gli stessi nomi del file qui sopra.
    func testWritesSameNamesAsFirstVersion() throws {
        var one = set(load: 60, [0.5])
        one.rpe = 7
        one.visible = 1
        one.folder = "x"
        one.build = "1"
        try file.save([one])
        let root = try XCTUnwrap(JSONSerialization.jsonObject(with: Data(contentsOf: file.url)) as? [String: Any])
        XCTAssertEqual(root["version"] as? Int, 1)
        let written = try XCTUnwrap((root["sets"] as? [[String: Any]])?.first)
        XCTAssertEqual(Set(written.keys), ["id", "date", "lift", "reps", "loadKG", "rpe", "visible", "radiusRatio", "folder", "build"])
        XCTAssertEqual(written["date"] as? Double, 1_800_000_000)
        XCTAssertEqual(Set(try XCTUnwrap((written["reps"] as? [[String: Any]])?.first).keys), ["start", "end", "romMetres", "mcv", "reliable"])
    }

    func testMissingFileIsEmptyHistory() throws {
        let loaded = try file.load()
        XCTAssertTrue(loaded.sets.isEmpty)
        XCTAssertNil(loaded.damaged)
    }

    /// Un valore non finito non deve impedire il salvataggio di tutto lo storico.
    func testSavesNonFiniteNumbers() throws {
        try file.save([set([.nan, 0.5]), set([.infinity])])
        XCTAssertEqual(try file.load().sets.count, 2)
    }

    func testDamagedFileIsCopiedAside() throws {
        try file.save([set([0.5])])
        let broken = Data("{\"version\":1,\"sets\":[{".utf8)
        try broken.write(to: file.url)
        let loaded = try file.load()
        XCTAssertTrue(loaded.sets.isEmpty)
        XCTAssertEqual(try Data(contentsOf: XCTUnwrap(loaded.damaged)), broken)
    }

    func testOneUnreadableSetDoesNotHideTheOthers() throws {
        try file.save([set(day: 0, [0.5]), set(lift: .squat, day: 1, [0.4]), set(day: 2, [0.3])])
        let text = try String(contentsOf: file.url, encoding: .utf8).replacingOccurrences(of: "squat", with: "trazioni")
        try Data(text.utf8).write(to: file.url)
        let visible = folder.appendingPathComponent("Documenti")
        try FileManager.default.createDirectory(at: visible, withIntermediateDirectories: true)
        let guarded = HistoryFile(url: file.url, asideFolder: visible)
        let log = HistoryLog(file: guarded)
        XCTAssertEqual(log.sets.count, 2)
        XCTAssertNotNil(log.notice)
        let copies = try FileManager.default.contentsOfDirectory(at: visible, includingPropertiesForKeys: nil)
        XCTAssertEqual(copies.count, 1)
        XCTAssertEqual(try String(contentsOf: copies[0], encoding: .utf8), text)
        // Al secondo avvio il file è sano: nessuna nuova copia, ma l'avviso resta finché l'utente non elimina la copia.
        let second = HistoryLog(file: guarded)
        XCTAssertEqual(second.sets.count, 2)
        XCTAssertNotNil(second.notice)
        XCTAssertEqual(try FileManager.default.contentsOfDirectory(atPath: visible.path).count, 1)
        try FileManager.default.removeItem(at: copies[0])
        XCTAssertNil(HistoryLog(file: guarded).notice)
    }

    /// Senza una copia al sicuro l'originale non va toccato.
    func testDamagedFileStaysIfCopyFails() throws {
        try file.save([])
        let broken = Data("x".utf8)
        try broken.write(to: file.url)
        let log = HistoryLog(file: HistoryFile(url: file.url, asideFolder: folder.appendingPathComponent("non-esiste")))
        log.add(set([0.5]))
        XCTAssertNotNil(log.problem)
        XCTAssertEqual(try Data(contentsOf: file.url), broken)
    }

    /// Chi reinstalla una build vecchia non deve perdere i dati della nuova.
    func testNewerVersionIsNotTouched() throws {
        try FileManager.default.createDirectory(at: file.url.deletingLastPathComponent(), withIntermediateDirectories: true)
        let newer = Data("{\"version\":99,\"altro\":true}".utf8)
        try newer.write(to: file.url)
        XCTAssertThrowsError(try file.load())
        XCTAssertEqual(try Data(contentsOf: file.url), newer)
    }

    // MARK: Registro

    func testLogKeepsSetsInOrderAndOnDisk() throws {
        let log = HistoryLog(file: file)
        let old = set(day: 0, [0.5]), new = set(day: 3, [0.4])
        log.add(old)
        log.add(new)
        XCTAssertEqual(log.sets.map(\.id), [new.id, old.id])
        let between = set(day: 1, [0.3])
        log.add(between)
        XCTAssertEqual(log.sets.map(\.id), [new.id, between.id, old.id])
        log.remove(between.id)
        XCTAssertNil(log.problem)
        XCTAssertEqual(HistoryLog(file: file).sets, log.sets)

        log.update(old.id) { $0.loadKG = 80; $0.rpe = 7 }
        XCTAssertEqual(HistoryLog(file: file).sets.last?.loadKG, 80)
        log.remove(new.id)
        XCTAssertEqual(HistoryLog(file: file).sets.map(\.id), [old.id])
    }

    func testAddingTwiceKeepsOneCopy() {
        let log = HistoryLog(file: file), one = set([0.5])
        log.add(one)
        log.add(one)
        XCTAssertEqual(log.sets.count, 1)
    }

    /// Lo storico di una versione futura resta intatto anche dopo una nuova serie, che rimane in memoria con un avviso.
    func testLogNeverOverwritesUnreadableFile() throws {
        try file.save([set([0.5])])
        let newer = Data("{\"version\":99}".utf8)
        try newer.write(to: file.url)
        let log = HistoryLog(file: file)
        XCTAssertNotNil(log.problem)
        log.add(set([0.4]))
        XCTAssertEqual(log.sets.count, 1)
        XCTAssertNotNil(log.problem)
        XCTAssertEqual(try Data(contentsOf: file.url), newer)
    }

    /// Un errore momentaneo non deve far perdere né le serie su disco né quelle nuove.
    func testLogRecoversAfterTemporaryFailure() throws {
        let earlier = set(day: 0, [0.5]), later = set(day: 1, [0.4])
        try file.save([earlier])
        let good = try Data(contentsOf: file.url)
        try Data("{\"version\":99}".utf8).write(to: file.url)
        let log = HistoryLog(file: file)
        log.add(later)
        try good.write(to: file.url)
        log.update(later.id) { $0.loadKG = 90 }
        XCTAssertNil(log.problem)
        XCTAssertEqual(log.sets.map(\.id), [later.id, earlier.id])
        XCTAssertEqual(HistoryLog(file: file).sets.count, 2)
    }

    /// Una serie eliminata mentre il disco non risponde non deve ricomparire.
    func testRemovalSurvivesTemporaryFailure() throws {
        let log = HistoryLog(file: file), one = set(day: 0, [0.5]), two = set(day: 1, [0.4])
        log.add(one)
        log.add(two)
        let parent = file.url.deletingLastPathComponent(), moved = folder.appendingPathComponent("altrove")
        try FileManager.default.moveItem(at: parent, to: moved)
        try Data().write(to: parent) // Un file al posto della cartella: la scrittura fallisce.
        log.remove(one.id)
        XCTAssertNotNil(log.problem)
        XCTAssertEqual(log.sets.map(\.id), [two.id])
        try FileManager.default.removeItem(at: parent)
        try FileManager.default.moveItem(at: moved, to: parent)
        log.update(two.id) { $0.rpe = 8 }
        XCTAssertNil(log.problem)
        XCTAssertEqual(HistoryLog(file: file).sets.map(\.id), [two.id])
    }

    func testRetryWritesPendingSets() throws {
        try file.save([])
        let good = try Data(contentsOf: file.url)
        try Data("{\"version\":99}".utf8).write(to: file.url)
        let log = HistoryLog(file: file)
        log.add(set([0.5]))
        XCTAssertNotNil(log.problem)
        try good.write(to: file.url)
        log.retry()
        XCTAssertNil(log.problem)
        XCTAssertEqual(HistoryLog(file: file).sets.count, 1)
    }

    func testDamagedFileIsReported() throws {
        try file.save([])
        try Data("x".utf8).write(to: file.url)
        let log = HistoryLog(file: file)
        XCTAssertNotNil(log.notice)
        log.add(set([0.5]))
        XCTAssertNil(log.problem)
        XCTAssertEqual(HistoryLog(file: file).sets.count, 1)
    }

    // MARK: Calcoli

    func testSetSpeedIsFastestValidRep() {
        XCTAssertEqual(set([0.5, 0.9, 0.6], invalid: [1]).bestMCV, 0.6)
        XCTAssertNil(set([0.5], invalid: [0]).bestMCV)
        XCTAssertNil(set([]).bestMCV)
        XCTAssertEqual(set([.nan, 0.4]).bestMCV, 0.4)
    }

    func testLossNeedsAllRepsValid() {
        XCTAssertEqual(set([0.5, 0.4]).loss!, 20, accuracy: 0.001)
        XCTAssertNil(set([0.5, 0.4, 0.3], invalid: [1]).loss)
        XCTAssertNil(set([0.5]).loss)
    }

    func testTrendComparesOnlySameLiftAndLoad() {
        var uncertain = set(day: 6, load: 100, [0.9])
        uncertain.radiusRatio = 0.93
        let sets = [uncertain, set(day: 5, load: 100, [0.55]), set(day: 4, load: 100, [0.5], invalid: [0]), set(day: 3, load: 80, [0.7]),
                    set(lift: .squat, day: 2, load: 100, [0.6]), set(day: 1, load: 100, [0.5]), set(day: 0, [0.9])]
        XCTAssertEqual(comparableLoads(sets, lift: .deadlift, calendar: utc), [100])
        XCTAssertEqual(trend(sets, lift: .deadlift, loadKG: 100, calendar: utc).map(\.bestMCV), [0.5, 0.55])
        XCTAssertTrue(comparableLoads(sets, lift: .squat, calendar: utc).isEmpty)
        XCTAssertTrue(comparableLoads(sets, lift: .bench, calendar: utc).isEmpty)
    }

    /// Una serie non valida non basta per avere un confronto.
    func testInvalidSetDoesNotMakeLoadComparable() {
        let sets = [set(day: 3, load: 100, [0.5], invalid: [0]), set(day: 1, load: 100, [0.5])]
        XCTAssertTrue(comparableLoads(sets, lift: .deadlift, calendar: utc).isEmpty)
    }

    /// Nella stessa seduta la velocità cala per la fatica: conta solo la serie migliore del giorno.
    func testTrendKeepsBestSetOfEachDay() {
        let sets = [set(day: 7.02, load: 100, [0.48]), set(day: 7.01, load: 100, [0.55]), set(day: 7, load: 100, [0.52]), set(day: 0, load: 100, [0.5])]
        XCTAssertEqual(trend(sets, lift: .deadlift, loadKG: 100, calendar: utc).map(\.bestMCV), [0.5, 0.55])
        XCTAssertTrue(comparableLoads(Array(sets.prefix(3)), lift: .deadlift, calendar: utc).isEmpty)
    }

    func testLoadsStartFromMostRecentAndTrendKeepsLastDays() {
        var sets = (0..<15).map { set(day: Double($0), load: 60, [0.1 * Double($0 + 1)]) }
        sets += [set(day: 20, load: 40, [1]), set(day: 21, load: 40, [1])]
        sets.sort { $0.date > $1.date }
        XCTAssertEqual(comparableLoads(sets, lift: .deadlift, calendar: utc), [40, 60])
        let points = trend(sets, lift: .deadlift, loadKG: 60, calendar: utc)
        XCTAssertEqual(points.count, 12)
        XCTAssertEqual(points.last!.bestMCV!, 1.5, accuracy: 1e-9)
    }

    func testScaleIsUncertainWhenEdgeDisagrees() {
        var one = set([0.5])
        for (ratio, uncertain) in [(0.96, false), (1.049, false), (0.94, true), (1.06, true), (.nan, true)] as [(Double, Bool)] {
            one.radiusRatio = ratio
            XCTAssertEqual(one.isScaleUncertain, uncertain, "\(ratio)")
        }
        one.radiusRatio = nil
        XCTAssertTrue(one.isScaleUncertain)
    }

    func testLastLoadComesFromEarlierSetOfSameLift() {
        let sets = [set(day: 20, load: 120, [0.5]), set(day: 3, [0.5]), set(lift: .bench, day: 2, load: 60, [0.4]), set(day: 1, load: 100, [0.5])]
        XCTAssertEqual(lastLoad(sets, before: sets[1]), 100)
        XCTAssertEqual(lastLoad(sets, before: sets[0]), 100)
        XCTAssertNil(lastLoad(sets, before: sets[3]))
        XCTAssertNil(lastLoad(sets, before: sets[2]))
    }

    func testOnlyBenchAndSquatCanBeSwapped() {
        var bench = set(lift: .bench, [0.5]), pull = set(lift: .deadlift, [0.5])
        bench.swapLift(to: .deadlift)
        XCTAssertEqual(bench.lift, .bench)
        bench.swapLift(to: .squat)
        XCTAssertEqual(bench.lift, .squat)
        pull.swapLift(to: .squat)
        XCTAssertEqual(pull.lift, .deadlift)
    }

    func testParsesLoad() {
        for (text, value) in [("100", 100.0), ("102,5", 102.5), ("102.5", 102.5), (" 60 ", 60), ("102,", 102), ("61,25", 61.25)] {
            XCTAssertEqual(parseLoad(text), .value(value), text)
        }
        XCTAssertEqual(parseLoad(""), .empty)
        XCTAssertEqual(parseLoad("  "), .empty)
        for text in ["0", "-20", "abc", "1000", "1,2,3", "1.000,5", "nan", "inf", "1e2", ",", "60,255"] { XCTAssertEqual(parseLoad(text), .invalid, text) }
    }
}
