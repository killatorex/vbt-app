import XCTest
@testable import VBTCore

final class HistoryTests: XCTestCase {
    private var folder = URL(fileURLWithPath: "/")
    private var file: HistoryFile { HistoryFile(url: folder.appendingPathComponent("Dati/Storico.json")) }

    override func setUpWithError() throws {
        folder = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
    }

    override func tearDownWithError() throws { try FileManager.default.removeItem(at: folder) }

    private func set(lift: Lift = .deadlift, day: Double = 0, load: Double? = nil, _ speeds: [Double], invalid: [Int] = []) -> SavedSet {
        let reps = speeds.enumerated().map { Rep(start: 0, end: 1, romMetres: 0.5, mcv: $1, reliable: !invalid.contains($0)) }
        return SavedSet(date: Date(timeIntervalSince1970: 1_800_000_000 + day * 86400), lift: lift, reps: reps, loadKG: load)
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

    func testDamagedFileIsPutAsideAndNotLost() throws {
        try file.save([set([0.5])])
        let broken = Data("{\"version\":1,\"sets\":[{".utf8)
        try broken.write(to: file.url)
        let loaded = try file.load()
        XCTAssertTrue(loaded.sets.isEmpty)
        let aside = try XCTUnwrap(loaded.damaged)
        XCTAssertEqual(try Data(contentsOf: aside), broken)
        XCTAssertFalse(FileManager.default.fileExists(atPath: file.url.path))
        // Un secondo danno non cancella il primo.
        try broken.write(to: file.url)
        XCTAssertNotEqual(try file.load().damaged, aside)
        XCTAssertTrue(FileManager.default.fileExists(atPath: aside.path))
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
        log.add(new)
        log.add(old)
        XCTAssertEqual(log.sets.map(\.id), [new.id, old.id])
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
        let sets = [set(day: 5, load: 100, [0.55]), set(day: 4, load: 100, [0.5], invalid: [0]), set(day: 3, load: 80, [0.7]),
                    set(lift: .squat, day: 2, load: 100, [0.6]), set(day: 1, load: 100, [0.5]), set(day: 0, [0.9])]
        XCTAssertEqual(comparableLoads(sets, lift: .deadlift), [100])
        XCTAssertEqual(trend(sets, lift: .deadlift, loadKG: 100).map(\.bestMCV), [0.5, 0.55])
        XCTAssertTrue(comparableLoads(sets, lift: .squat).isEmpty)
        XCTAssertTrue(comparableLoads(sets, lift: .bench).isEmpty)
    }

    func testLoadsStartFromMostRecentAndTrendKeepsLastSets() {
        var sets = (0..<15).map { set(day: Double($0), load: 60, [0.1 * Double($0 + 1)]) }
        sets += [set(day: 20, load: 40, [1]), set(day: 21, load: 40, [1])]
        sets.sort { $0.date > $1.date }
        XCTAssertEqual(comparableLoads(sets, lift: .deadlift), [40, 60])
        let points = trend(sets, lift: .deadlift, loadKG: 60)
        XCTAssertEqual(points.count, 12)
        XCTAssertEqual(points.last!.bestMCV!, 1.5, accuracy: 1e-9)
    }

    func testLastLoadIsProposedForSameLift() {
        let sets = [set(day: 3, [0.5]), set(lift: .bench, day: 2, load: 60, [0.4]), set(day: 1, load: 100, [0.5])]
        XCTAssertEqual(lastLoad(sets, lift: .deadlift, excluding: sets[2].id), nil)
        XCTAssertEqual(lastLoad(sets, lift: .deadlift, excluding: sets[0].id), 100)
        XCTAssertNil(lastLoad(sets, lift: .squat, excluding: UUID()))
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
