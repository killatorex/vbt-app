import SwiftUI
import VBTCore

/// Risultati a fine serie: prima la perdita di velocità, poi le ripetizioni, in fondo i dati di controllo.
struct SummaryView: View {
    let summary: SetSummary
    @Environment(\.dismiss) private var dismiss
    @ScaledMetric(relativeTo: .largeTitle) private var heroSize = 80.0

    var body: some View {
        NavigationStack {
            List {
                Group {
                    headline
                    if !summary.reps.isEmpty { repetitions }
                    lidar
                    video
                    file
                }
                .listRowBackground(Theme.card)
                .listRowSeparatorTint(Theme.raised)
            }
            .listSectionSpacing(16)
            .contentMargins(.top, 8, for: .scrollContent)
            .scrollContentBackground(.hidden)
            .background(Theme.background)
            .foregroundStyle(Theme.text)
            .navigationTitle("Serie salvata")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .confirmationAction) {
                    Button("Fine") { dismiss() }.fontWeight(.semibold).tint(Theme.accent)
                }
            }
        }
    }

    // MARK: Risultati

    private var fastest: Double { summary.reps.filter(\.reliable).map(\.mcv).max() ?? 0 }

    private var headline: some View {
        Section {
            VStack(alignment: .leading, spacing: 8) {
                if summary.reps.isEmpty {
                    Text("Nessuna ripetizione riconosciuta").font(.title2.weight(.semibold))
                    Text(verbatim: "Disco visibile nel \(visible)% dei fotogrammi.").foregroundStyle(Theme.mutedText)
                } else if !summary.reps.allSatisfy(\.reliable) {
                    Text("Perdita di velocità non calcolata").font(.title2.weight(.semibold))
                    Text("Almeno una ripetizione non è valida.").foregroundStyle(Theme.mutedText)
                } else if let loss = velocityLoss(summary.reps) {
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
                if let scaleWarning {
                    WarningText(scaleWarning).font(.subheadline)
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .listRowInsets(EdgeInsets(top: 0, leading: 16, bottom: 8, trailing: 16))
            .listRowBackground(Color.clear)
        }
    }

    private var scaleWarning: String? {
        guard let ratio = summary.radiusRatio else {
            return "Bordo del disco non misurato all'inizio: scala non verificata."
        }
        return abs(ratio - 1) > 0.05 ? "Scala incerta: l'errore sulla velocità può superare il 5%." : nil
    }

    private var repetitions: some View {
        Section {
            ForEach(Array(summary.reps.enumerated()), id: \.offset) { index, rep in
                RepRow(number: index + 1, rep: rep, fastest: fastest)
            }
        } header: {
            header("Velocità media concentrica")
        } footer: {
            Text(verbatim: "Disco visibile nel \(visible)% dei fotogrammi. Dati in prova.").foregroundStyle(Theme.mutedText)
        }
    }

    private var visible: Int { Int(summary.visible * 100) }

    // MARK: Dati di controllo

    private var lidar: some View {
        Section {
            row("Distanza del disco", summary.disc.map { "\(($0.distanceMM / 1000).text(3)) m" } ?? "nessuna misura")
            row("Scala", summary.scale.map { "\($0.text(3)) mm/px" } ?? "nessuna misura")
            row("Diametro misurato", summary.radiusRatio.map { "\((450 * $0).text(0)) mm su 450" } ?? "nessuna misura")
            if let range = summary.distances {
                row("Distanza nella serie", "\((range.lowerBound / 1000).text(2))–\((range.upperBound / 1000).text(2)) m")
            }
        } header: {
            header("LiDAR")
        }
    }

    private var video: some View {
        Section {
            row("Formato", "\(summary.resolution), \(summary.nominalFPS) fps")
            row("Fps effettivi", summary.effectiveFPS.text(1))
            row("Fotogrammi salvati", "\(summary.written)")
            row("Persi dalla fotocamera", "\(summary.missedByCamera)")
            row("Persi nel salvataggio", "\(summary.skippedByWriter)")
            row("Intervallo massimo", "\(summary.longestGapMS.text(1)) ms")
        } header: {
            header("Video")
        }
    }

    private var file: some View {
        Section {
            row("Cartella", summary.folder)
            row("Versione", "build-\(Bundle.main.object(forInfoDictionaryKey: "CFBundleVersion") as? String ?? "?")")
        } header: {
            header("File")
        } footer: {
            Text("In File › Sul mio iPhone › VBT.").foregroundStyle(Theme.mutedText)
        }
    }

    private func header(_ title: String) -> some View {
        Text(title).font(.headline).foregroundStyle(Theme.text).textCase(nil)
    }

    private func row(_ title: String, _ value: String) -> some View {
        LabeledContent {
            Text(value).foregroundStyle(Theme.text).monospacedDigit()
        } label: {
            Text(title).foregroundStyle(Theme.mutedText)
        }
        .font(.subheadline)
    }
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
            WarningText("Non valida: disco non visibile").font(.subheadline)
        }
    }

    @ViewBuilder private var rom: some View {
        if rep.reliable {
            Text("ROM \(rep.romMetres.text(2)) m").font(.subheadline).foregroundStyle(Theme.mutedText)
        }
    }
}

private struct WarningText: View {
    let text: String

    init(_ text: String) { self.text = text }

    var body: some View {
        HStack(alignment: .firstTextBaseline, spacing: 8) {
            Image(systemName: "exclamationmark.triangle").foregroundStyle(Theme.bad).accessibilityHidden(true)
            Text(text)
        }
    }
}
