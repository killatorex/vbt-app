import SwiftUI
import VBTCore

/// Risultati di una serie, uguali a fine serie e nello storico: perdita di velocità, carico e RPE, ripetizioni.
/// Carico e RPE stanno prima delle ripetizioni: tra una serie e l'altra si devono raggiungere senza scorrere.
struct ResultsSections: View {
    let saved: SavedSet
    /// Nil se la serie non è nello storico.
    var history: HistoryStore?
    var canSwapLift = false
    @ScaledMetric(relativeTo: .largeTitle) private var heroSize = 80.0

    var body: some View {
        headline
        if let history { EntrySection(saved: saved, history: history, canSwapLift: canSwapLift && saved.canSwapLift) }
        if !saved.reps.isEmpty { repetitions }
    }

    private var headline: some View {
        Section {
            VStack(alignment: .leading, spacing: 8) {
                if saved.reps.isEmpty {
                    Text("Nessuna ripetizione riconosciuta").font(.title2.weight(.semibold))
                    if let visible { Text(visible).foregroundStyle(Theme.mutedText) }
                } else if !saved.reps.allSatisfy(\.reliable) {
                    Text("Perdita di velocità non calcolata").font(.title2.weight(.semibold))
                    Text("Almeno una ripetizione non è valida.").foregroundStyle(Theme.mutedText)
                } else if let loss = saved.loss {
                    VStack(alignment: .leading, spacing: 0) {
                        Text("Perdita di velocità").font(.headline)
                        Text(verbatim: "\(loss.text(0))%")
                            .font(.system(size: heroSize, weight: .semibold).width(.condensed))
                            .lineLimit(1)
                            .minimumScaleFactor(0.5)
                        Text("Dalla ripetizione più veloce all'ultima").font(.subheadline).foregroundStyle(Theme.mutedText)
                    }
                    .accessibilityElement(children: .combine)
                }
                if let scaleWarning { WarningText(scaleWarning).font(.subheadline) }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .listRowInsets(EdgeInsets(top: 0, leading: 16, bottom: 8, trailing: 16))
            .listRowBackground(Color.clear)
        }
    }

    private var scaleWarning: String? {
        guard let ratio = saved.radiusRatio else {
            return "Bordo del disco non misurato all'inizio: scala non verificata."
        }
        return abs(ratio - 1) > 0.05 ? "Scala incerta: l'errore sulla velocità può superare il 5%." : nil
    }

    private var repetitions: some View {
        Section {
            ForEach(Array(saved.reps.enumerated()), id: \.offset) { index, rep in
                RepRow(number: index + 1, rep: rep, fastest: saved.bestMCV ?? 0)
            }
        } header: {
            sectionTitle("Velocità media concentrica")
        } footer: {
            if let visible { Text(verbatim: "\(visible) Dati in prova.").foregroundStyle(Theme.mutedText) }
        }
    }

    private var visible: String? { saved.visible.map { "Disco visibile nel \(Int($0 * 100))% dei fotogrammi." } }
}

/// Una ripetizione: la barra confronta la velocità con quella della più veloce, in arancione.
private struct RepRow: View {
    let number: Int
    let rep: Rep
    let fastest: Double

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            // Con i caratteri grandi i valori vanno uno sotto l'altro.
            ViewThatFits(in: .horizontal) {
                HStack(alignment: .firstTextBaseline, spacing: 12) {
                    name
                    values
                    Spacer(minLength: 0)
                    rom
                }
                .lineLimit(1)
                VStack(alignment: .leading, spacing: 4) {
                    name
                    values
                    rom
                }
            }
            .monospacedDigit()
            if rep.reliable {
                GeometryReader { space in
                    ZStack(alignment: .leading) {
                        RoundedRectangle(cornerRadius: 4).fill(Theme.raised)
                        RoundedRectangle(cornerRadius: 4).fill(rep.mcv == fastest ? Theme.accent : Theme.bar).frame(width: space.size.width * rep.mcv / fastest)
                    }
                }
                .frame(height: 8)
                .accessibilityHidden(true)
            }
        }
        .padding(.vertical, 4)
        .alignmentGuide(.listRowSeparatorLeading) { $0[.leading] }
        .accessibilityElement(children: .combine)
    }

    private var name: some View {
        Text("Rep \(number)").font(.subheadline).foregroundStyle(Theme.mutedText)
    }

    @ViewBuilder private var values: some View {
        if rep.reliable {
            Text("\(rep.mcv.text(2)) m/s").font(.system(.title2).weight(.semibold).width(.condensed))
            if rep.mcv == fastest {
                Text("più veloce").font(.footnote).foregroundStyle(Theme.mutedText)
            }
        } else {
            WarningText("Non valida: non vista per intero").font(.subheadline)
        }
    }

    @ViewBuilder private var rom: some View {
        if rep.reliable {
            Text("ROM \(rep.romMetres.text(2)) m").font(.subheadline).foregroundStyle(Theme.mutedText)
        }
    }
}
