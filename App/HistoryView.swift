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
                    if let lift {
                        if !shown.isEmpty { trendSection(lift) }
                    } else if !shown.isEmpty {
                        Section { hint("Scegli un'alzata per vedere l'andamento.") }
                    }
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
            .overlay { if shown.isEmpty && history.problem == nil { empty.allowsHitTesting(false) } }
            .safeAreaInset(edge: .top, spacing: 0) {
                SegmentBar(options: filters, selection: $lift, background: Theme.card)
                    .padding(.horizontal, 16)
                    .padding(.vertical, 8)
                    .background(Theme.background)
            }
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
            Section { hint("Il grafico compare quando hai fatto lo stesso carico in almeno due giorni, con ripetizioni valide e scala affidabile.") }
        }
    }

    private func hint(_ text: String) -> some View {
        Text(text).font(.subheadline).foregroundStyle(Theme.mutedText)
    }
}

/// Velocità della ripetizione più veloce, un punto per giorno.
private struct TrendChart: View {
    /// Una serie per giorno, dalla meno recente, tutte confrontabili.
    let points: [SavedSet]

    var body: some View {
        let speeds = points.compactMap(\.bestMCV), best = speeds.max() ?? 0, slowest = speeds.min() ?? 0
        let first = points.first?.date ?? .now, last = points.last?.date ?? .now
        let side = max(last.timeIntervalSince(first) * 0.08, 3600), margin = max(0.03, (best - slowest) * 0.35)
        VStack(alignment: .leading, spacing: 12) {
            Text("La ripetizione più veloce di ogni giorno, in m/s").font(.subheadline).foregroundStyle(Theme.mutedText)
            Chart {
                ForEach(points) { point in
                    LineMark(x: .value("Giorno", point.date), y: .value("Velocità", point.bestMCV ?? 0))
                        .foregroundStyle(Theme.bar)
                        .lineStyle(StrokeStyle(lineWidth: 2))
                        .accessibilityHidden(true)
                }
                ForEach(points) { point in
                    let speed = point.bestMCV ?? 0
                    PointMark(x: .value("Giorno", point.date), y: .value("Velocità", speed))
                        .symbolSize(80)
                        .foregroundStyle(speed == best ? Theme.accent : Theme.bar)
                        .annotation(position: speed == best ? .top : .bottom, spacing: 4) {
                            if speed == best || point.id == points.last?.id {
                                Text(speed.text(2)).font(.footnote.weight(.semibold)).foregroundStyle(Theme.text).monospacedDigit()
                            }
                        }
                        .accessibilityLabel(point.date.shortText)
                        .accessibilityValue("\(speed.text(2)) metri al secondo")
                }
            }
            .chartXScale(domain: first.addingTimeInterval(-side)...last.addingTimeInterval(side))
            .chartYScale(domain: max(0, slowest - margin)...(best + margin))
            .chartXAxis(.hidden)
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
            .frame(height: 160)
            .dynamicTypeSize(...DynamicTypeSize.xxxLarge)
            // Fuori dal grafico: nell'asse l'ultima data verrebbe tagliata.
            HStack {
                Text(first.shortText)
                Spacer()
                Text(last.shortText)
            }
            .font(.footnote)
            .foregroundStyle(Theme.mutedText)
            .accessibilityHidden(true)
            Text("Le differenze piccole possono dipendere dalla misura. Escluse le serie con la scala incerta.\(points.count == 12 ? " Ultime 12 sedute." : "")")
                .font(.footnote).foregroundStyle(Theme.mutedText)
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
            saved.isScaleUncertain ? "scala incerta" : nil,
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
                    ResultsSections(saved: set, history: history, canSwapLift: true)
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

/// Carico e RPE, facoltativi, salvati mentre si scrive.
struct EntrySection: View {
    let saved: SavedSet
    let history: HistoryStore
    let canSwapLift: Bool
    @State private var text: String
    @FocusState private var isEditing: Bool
    @Environment(\.dynamicTypeSize) private var typeSize

    private static let efforts: [Double] = [1, 2, 3, 4] + Array(stride(from: 5, through: 10, by: 0.5))

    init(saved: SavedSet, history: HistoryStore, canSwapLift: Bool) {
        self.saved = saved
        self.history = history
        self.canSwapLift = canSwapLift
        _text = State(initialValue: saved.loadKG?.loadText ?? "")
    }

    var body: some View {
        Section {
            let layout = typeSize.isAccessibilitySize ? AnyLayout(VStackLayout(alignment: .leading, spacing: 8)) : AnyLayout(HStackLayout(spacing: 16))
            layout {
                load
                Divider().overlay(Theme.raised)
                effort
            }
            if parseLoad(text) == .invalid {
                WarningText("Carico non valido, la serie resta senza carico. Scrivi un numero fino a 999, con al massimo due decimali.").font(.subheadline)
            } else if text.isEmpty, let last = lastLoad(history.sets, before: saved) {
                Button("Usa \(last.loadText) kg, come l'ultima volta") { text = last.loadText }
                    .foregroundStyle(Theme.accent)
                    .frame(maxWidth: .infinity, minHeight: 44, alignment: .leading)
            }
            if canSwapLift {
                Picker(selection: Binding(get: { saved.lift }, set: { value in history.update(saved.id) { $0.swapLift(to: value) } })) {
                    ForEach([Lift.bench, .squat], id: \.self) { Text($0.name).tag($0) }
                } label: {
                    Text("Alzata").foregroundStyle(Theme.mutedText)
                }
                .tint(Theme.text)
                .frame(minHeight: 44)
            }
        }
    }

    private var load: some View {
        HStack(spacing: 8) {
            Text("Carico").font(.subheadline).foregroundStyle(Theme.mutedText)
            TextField("Carico", text: $text, prompt: Text("–").foregroundStyle(Theme.mutedText))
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
                .accessibilityLabel("Carico in chilogrammi, facoltativo")
            Text("kg").foregroundStyle(Theme.mutedText).accessibilityHidden(true)
        }
        .font(.title3.weight(.semibold))
        .monospacedDigit()
        .lineLimit(1)
        .frame(maxWidth: .infinity, minHeight: 44)
        .contentShape(Rectangle())
        .onTapGesture { isEditing = true }
    }

    /// Menu invece di un elenco a parte: un tocco per aprire, uno per scegliere.
    private var effort: some View {
        Menu {
            Picker("RPE", selection: Binding(get: { saved.rpe }, set: { value in history.update(saved.id) { $0.rpe = value } })) {
                Text("Nessuno").tag(Double?.none)
                ForEach(Self.efforts.reversed(), id: \.self) { Text($0.loadText).tag(Double?.some($0)) }
            }
        } label: {
            HStack(spacing: 8) {
                Text("RPE").font(.subheadline).foregroundStyle(Theme.mutedText)
                Spacer(minLength: 0)
                Text(saved.rpe?.loadText ?? "–").foregroundStyle(saved.rpe == nil ? Theme.mutedText : Theme.text).monospacedDigit()
                Image(systemName: "chevron.up.chevron.down").font(.footnote).foregroundStyle(Theme.mutedText).accessibilityHidden(true)
            }
            .font(.title3.weight(.semibold))
            .lineLimit(1)
            .frame(maxWidth: .infinity, minHeight: 44)
            .contentShape(Rectangle())
        }
        // Nella riga di un elenco, senza uno stile proprio, un tocco sul carico aprirebbe anche il menu.
        .buttonStyle(.borderless)
        .accessibilityLabel("RPE, facoltativo")
        .accessibilityValue(saved.rpe?.loadText ?? "nessuno")
    }
}

/// Avvisi quando lo storico non si riesce a scrivere, o era danneggiato.
struct HistoryProblem: View {
    @ObservedObject var history: HistoryStore

    var body: some View {
        if let problem = history.problem {
            Section {
                WarningText("Storico non salvato. Chiudendo l'app perdi le ultime modifiche. \(problem)").font(.subheadline)
                Button("Riprova") { history.retry() }.foregroundStyle(Theme.accent).frame(minHeight: 44)
            }
        }
        if let notice = history.notice { Section { WarningText(notice).font(.subheadline) } }
    }
}

private let italian = Locale(identifier: "it_IT")

private extension Date {
    /// "sabato 2 gennaio", con l'anno se non è quello corrente.
    var dayText: String {
        let style = Date.FormatStyle.dateTime.weekday(.wide).day().month(.wide).locale(italian)
        return formatted(Calendar.current.isDate(self, equalTo: .now, toGranularity: .year) ? style : style.year())
    }

    /// "2 gen", con l'anno se non è quello corrente.
    var shortText: String {
        let style = Date.FormatStyle.dateTime.day().month(.abbreviated).locale(italian)
        return formatted(Calendar.current.isDate(self, equalTo: .now, toGranularity: .year) ? style : style.year())
    }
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
