import Charts
import SwiftUI
import VBTCore

/// Diario delle serie, con il grafico della velocità allo stesso carico.
struct HistoryView: View {
    @ObservedObject var history: HistoryStore
    @Environment(\.dismiss) private var dismiss
    @State private var lift = HistoryStore.filterAtLaunch
    @State private var load: Double?
    @State private var path: [UUID]
    @State private var toDelete: SavedSet?

    init(history: HistoryStore) {
        self.history = history
        _path = State(initialValue: history.openedAtLaunch)
    }

    private var filters: [(value: Lift?, name: String)] {
        [(value: nil, name: "Tutte")] + Lift.allCases.map { (value: $0, name: $0.name) }
    }

    private var shown: [SavedSet] { lift.map { lift in history.sets.filter { $0.lift == lift } } ?? history.sets }

    var body: some View {
        NavigationStack(path: $path) {
            List {
                Group {
                    HistoryProblem(history: history)
                    if let notice = history.notice { Section { WarningText(notice).font(.subheadline) } }
                    Section {
                        SegmentBar(options: filters, selection: $lift, background: Theme.card)
                            .listRowInsets(EdgeInsets())
                            .listRowBackground(Color.clear)
                    }
                    if let lift, !shown.isEmpty { trendSection(lift) }
                    ForEach(days, id: \.date) { day in
                        Section {
                            ForEach(day.sets) { set in
                                NavigationLink(value: set.id) { SetRow(saved: set) }
                                    .swipeActions {
                                        // Senza ruolo "destructive": la riga sparirebbe prima della conferma.
                                        Button("Elimina") { toDelete = set }.tint(Theme.stop)
                                    }
                            }
                        } header: {
                            sectionTitle(day.date.dayText)
                        }
                    }
                }
                .listRowBackground(Theme.card)
                .listRowSeparatorTint(Theme.raised)
            }
            .appList()
            .overlay { if shown.isEmpty { empty.allowsHitTesting(false) } }
            .navigationTitle("Storico")
            .navigationDestination(for: UUID.self) { SetDetailView(id: $0, history: history) }
            .toolbar {
                ToolbarItem(placement: .confirmationAction) {
                    Button("Fine") { dismiss() }.fontWeight(.semibold).tint(Theme.accent)
                }
            }
            .deletionDialog($toDelete) { history.remove($0.id) }
        }
    }

    private var days: [(date: Date, sets: [SavedSet])] {
        var result: [(date: Date, sets: [SavedSet])] = []
        for set in shown {
            let day = Calendar.current.startOfDay(for: set.date)
            if result.last?.date == day { result[result.count - 1].sets.append(set) } else { result.append((day, [set])) }
        }
        return result
    }

    private var empty: some View {
        ContentUnavailableView {
            Label(lift.map { "Nessuna serie di \($0.name.lowercased())" } ?? "Nessuna serie", systemImage: "list.bullet")
        } description: {
            Text("Ogni serie registrata compare qui da sola, quando premi Stop.")
        }
    }

    @ViewBuilder private func trendSection(_ lift: Lift) -> some View {
        let loads = comparableLoads(history.sets, lift: lift)
        // Il carico scelto può non esistere più, dopo una modifica o un cambio di alzata.
        if let shownLoad = load.flatMap({ loads.contains($0) ? $0 : nil }) ?? loads.first {
            Section {
                TrendChart(points: trend(history.sets, lift: lift, loadKG: shownLoad))
                if loads.count > 1 {
                    Picker("Carico", selection: Binding(get: { shownLoad }, set: { load = $0 })) {
                        ForEach(loads, id: \.self) { Text("\($0.loadText) kg").tag($0) }
                    }
                    .tint(Theme.text)
                }
            } header: {
                sectionTitle("\(lift.name) a \(shownLoad.loadText) kg")
            }
        } else {
            Section {
                Text("Il grafico compare con almeno due serie allo stesso carico.").font(.subheadline).foregroundStyle(Theme.mutedText)
            }
        }
    }
}

/// Velocità della ripetizione più veloce, una serie per punto.
private struct TrendChart: View {
    /// Dalla meno recente, tutte con una velocità.
    let points: [SavedSet]

    private var speeds: [Double] { points.compactMap(\.bestMCV) }

    var body: some View {
        let speeds = speeds, best = speeds.max() ?? 0, last = speeds.count - 1
        let margin = max(0.03, (best - (speeds.min() ?? 0)) * 0.35)
        VStack(alignment: .leading, spacing: 12) {
            Text("Ripetizione più veloce di ogni serie, in m/s").font(.subheadline).foregroundStyle(Theme.mutedText)
            Chart {
                ForEach(Array(speeds.enumerated()), id: \.offset) { index, speed in
                    LineMark(x: .value("Serie", Double(index)), y: .value("Velocità", speed))
                        .foregroundStyle(Theme.bar)
                        .lineStyle(StrokeStyle(lineWidth: 2))
                }
                ForEach(Array(speeds.enumerated()), id: \.offset) { index, speed in
                    PointMark(x: .value("Serie", Double(index)), y: .value("Velocità", speed))
                        .symbolSize(80)
                        .foregroundStyle(speed == best ? Theme.accent : Theme.bar)
                        .annotation(position: .top, spacing: 4) {
                            if speed == best || index == last {
                                Text(speed.text(2)).font(.footnote.weight(.semibold)).foregroundStyle(Theme.text).monospacedDigit()
                            }
                        }
                        .accessibilityLabel(points[index].date.shortText)
                        .accessibilityValue("\(speed.text(2)) metri al secondo")
                }
            }
            .chartXScale(domain: -0.4...(Double(last) + 0.4))
            .chartYScale(domain: max(0, (speeds.min() ?? 0) - margin)...(best + margin))
            .chartXAxis {
                AxisMarks(values: [0, Double(last)]) { value in
                    AxisValueLabel {
                        if let index = value.as(Double.self) {
                            Text(points[Int(index)].date.shortText).font(.footnote).foregroundStyle(Theme.mutedText)
                        }
                    }
                }
            }
            .chartYAxis {
                AxisMarks(values: .automatic(desiredCount: 3)) { value in
                    AxisGridLine().foregroundStyle(Theme.raised)
                    AxisValueLabel {
                        if let speed = value.as(Double.self) {
                            Text(speed.text(2)).font(.footnote).foregroundStyle(Theme.mutedText).monospacedDigit()
                        }
                    }
                }
            }
            .frame(height: 180)
            Text("Differenze sotto il 5% possono dipendere dalla misura (stima).").font(.footnote).foregroundStyle(Theme.mutedText)
        }
        .padding(.vertical, 8)
    }
}

private struct SetRow: View {
    let saved: SavedSet

    var body: some View {
        VStack(alignment: .leading, spacing: 4) {
            ViewThatFits(in: .horizontal) {
                HStack(alignment: .firstTextBaseline, spacing: 8) { title; Spacer(minLength: 8); speed }.lineLimit(1)
                VStack(alignment: .leading, spacing: 4) { title; speed }
            }
            Text(details).font(.subheadline).foregroundStyle(Theme.mutedText)
        }
        .monospacedDigit()
        .padding(.vertical, 4)
        .accessibilityElement(children: .combine)
    }

    private var title: some View {
        HStack(alignment: .firstTextBaseline, spacing: 8) {
            Text(saved.lift.name).font(.headline)
            if let load = saved.loadKG { Text("\(load.loadText) kg").font(.headline) }
        }
    }

    @ViewBuilder private var speed: some View {
        if let best = saved.bestMCV {
            Text("\(best.text(2)) m/s").font(.system(.title3).weight(.semibold).width(.condensed))
        } else {
            WarningText("Non valida").font(.subheadline)
        }
    }

    private var details: String {
        let invalid = saved.reps.filter { !$0.reliable }.count
        return [
            saved.date.formatted(.dateTime.hour().minute().locale(italian)),
            "\(saved.reps.count) rip",
            invalid == 0 ? nil : invalid == 1 ? "1 non valida" : "\(invalid) non valide",
            saved.loss.map { "perdita \($0.text(0))%" },
            saved.rpe.map { "RPE \($0.loadText)" },
        ].compactMap { $0 }.joined(separator: " · ")
    }
}

/// Una serie dello storico.
private struct SetDetailView: View {
    let id: UUID
    @ObservedObject var history: HistoryStore
    @Environment(\.dismiss) private var dismiss
    @State private var toDelete: SavedSet?

    var body: some View {
        List {
            if let set = history[id] {
                Group {
                    HistoryProblem(history: history)
                    ResultsSections(saved: set)
                    EntrySection(saved: set, history: history)
                    Section {
                        LabeledContent("Registrata", value: "\(set.date.dayText), \(set.date.formatted(.dateTime.hour().minute().locale(italian)))")
                        if let folder = set.folder { LabeledContent("Cartella in File", value: folder) }
                        if let build = set.build { LabeledContent("Calcolata con", value: "build-\(build)") }
                    }
                    .font(.subheadline)
                    Section {
                        Button("Elimina serie") { toDelete = set }
                            .foregroundStyle(Theme.bad)
                            .frame(maxWidth: .infinity, minHeight: 44)
                    }
                }
                .listRowBackground(Theme.card)
                .listRowSeparatorTint(Theme.raised)
            }
        }
        .appList()
        .scrollDismissesKeyboard(.interactively)
        .navigationTitle(history[id].map { [$0.lift.name, $0.loadKG.map { "\($0.loadText) kg" }].compactMap { $0 }.joined(separator: ", ") } ?? "")
        .deletionDialog($toDelete) {
            dismiss()
            history.remove($0.id)
        }
    }
}

/// Carico e RPE, salvati mentre si scrive.
struct EntrySection: View {
    let saved: SavedSet
    let history: HistoryStore
    @State private var text: String
    @FocusState private var isEditing: Bool

    private static let efforts: [Double] = [1, 2, 3, 4] + Array(stride(from: 5, through: 10, by: 0.5))

    init(saved: SavedSet, history: HistoryStore) {
        self.saved = saved
        self.history = history
        _text = State(initialValue: saved.loadKG?.loadText ?? "")
    }

    var body: some View {
        Section {
            LabeledContent {
                HStack(spacing: 4) {
                    TextField("nessuno", text: $text)
                        .keyboardType(.decimalPad)
                        .multilineTextAlignment(.trailing)
                        .focused($isEditing)
                        // Qui e non sulla sezione: lì si ripeterebbero per ogni riga.
                        .onChange(of: text) { _, text in
                            let load: Double? = if case .value(let value) = parseLoad(text) { value } else { nil }
                            history.update(saved.id) { $0.loadKG = load }
                        }
                        .toolbar {
                            ToolbarItemGroup(placement: .keyboard) {
                                Spacer()
                                Button("Fatto") { isEditing = false }.fontWeight(.semibold)
                            }
                        }
                        .accessibilityLabel("Carico in chilogrammi")
                    Text("kg").foregroundStyle(Theme.mutedText).accessibilityHidden(true)
                }
                .font(.title3.weight(.semibold))
                .monospacedDigit()
            } label: {
                Text("Carico").foregroundStyle(Theme.mutedText)
            }
            .frame(minHeight: 44)
            if parseLoad(text) == .invalid {
                WarningText("Carico non salvato: scrivi un numero da 0,01 a 999, con al massimo due decimali.").font(.subheadline)
            } else if text.isEmpty, let last = lastLoad(history.sets, lift: saved.lift, excluding: saved.id) {
                Button("Usa \(last.loadText) kg, come l'ultima volta") { text = last.loadText }
                    .foregroundStyle(Theme.accent)
                    .frame(minHeight: 44)
            }
            Picker(selection: Binding(get: { saved.rpe }, set: { value in history.update(saved.id) { $0.rpe = value } })) {
                Text("nessuno").tag(Double?.none)
                ForEach(Self.efforts.reversed(), id: \.self) { Text($0.loadText).tag(Double?.some($0)) }
            } label: {
                Text("RPE").foregroundStyle(Theme.mutedText)
            }
            .tint(Theme.text)
            .frame(minHeight: 44)
        } header: {
            sectionTitle("Carico e sforzo")
        } footer: {
            Text("Facoltativi. Si salvano da soli.").foregroundStyle(Theme.mutedText)
        }
    }
}

/// Avviso quando lo storico non si riesce a scrivere.
struct HistoryProblem: View {
    @ObservedObject var history: HistoryStore

    var body: some View {
        if let problem = history.problem {
            Section {
                WarningText("Storico non salvato. Chiudendo l'app perdi le ultime modifiche. \(problem)").font(.subheadline)
                Button("Riprova") { history.retry() }.foregroundStyle(Theme.accent).frame(minHeight: 44)
            }
        }
    }
}

private let italian = Locale(identifier: "it_IT")

private extension Date {
    /// "sabato 2 gennaio", con l'anno se non è quello corrente.
    var dayText: String {
        let style = Date.FormatStyle.dateTime.weekday(.wide).day().month(.wide).locale(italian)
        return formatted(Calendar.current.isDate(self, equalTo: .now, toGranularity: .year) ? style : style.year())
    }

    var shortText: String { formatted(.dateTime.day().month(.abbreviated).locale(italian)) }
}

private extension View {
    func deletionDialog(_ set: Binding<SavedSet?>, delete: @escaping (SavedSet) -> Void) -> some View {
        confirmationDialog("Eliminare la serie dallo storico?",
                           isPresented: Binding(get: { set.wrappedValue != nil }, set: { if !$0 { set.wrappedValue = nil } }),
                           titleVisibility: .visible, presenting: set.wrappedValue) { chosen in
            Button("Elimina serie", role: .destructive) { delete(chosen) }
            Button("Annulla", role: .cancel) {}
        } message: { chosen in
            Text("\(chosen.lift.name) del \(chosen.date.shortText), \(chosen.reps.count) rip. Non si può annullare. Il video e i CSV in File restano.")
        }
    }
}
