import SwiftUI
import VBTCore

/// Colori dell'app: grigi da gomma e acciaio, un solo accento. L'arancione viene dalla palette "Fitness/Gym" di UI UX Pro Max
/// e segna il disco, il pulsante Registra e la ripetizione più veloce.
enum Theme {
    static let background = Color(hex: 0x0F0F10)
    static let card = Color(hex: 0x19191B)
    static let raised = Color(hex: 0x2C2C2F)
    static let text = Color(hex: 0xEDEDED)
    static let mutedText = Color(hex: 0xB4B4BA)
    static let accent = Color(hex: 0xF97316)
    static let onAccent = Color(hex: 0x171717)
    /// Ripetizioni diverse dalla più veloce.
    static let bar = Color(hex: 0x85858B)
    static let good = Color(hex: 0x4CC38A)
    static let bad = Color(hex: 0xF2777B)
    static let stop = Color(hex: 0xDC2626)
    /// Sopra l'immagine della fotocamera: abbastanza scuro da leggere anche con una parete bianca dietro.
    static let panel = Color(hex: 0x0F0F10, opacity: 0.86)
    /// Cerchio disegnato sul disco.
    static let ring = UIColor(accent)
}

private extension Color {
    init(hex: UInt32, opacity: Double = 1) {
        self.init(.sRGB, red: Double(hex >> 16 & 0xFF) / 255, green: Double(hex >> 8 & 0xFF) / 255,
                  blue: Double(hex & 0xFF) / 255, opacity: opacity)
    }
}

/// Risposta visiva al tocco. Nessuna vibrazione: farebbe oscillare il telefono sul treppiede.
struct PressStyle: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .opacity(configuration.isPressed ? 0.7 : 1)
            .animation(.easeOut(duration: 0.12), value: configuration.isPressed)
    }
}

extension Double {
    /// Numero con la virgola e un numero fisso di decimali.
    func text(_ decimals: Int) -> String {
        formatted(.number.precision(.fractionLength(decimals)).grouping(.never).locale(Locale(identifier: "it_IT")))
    }
}

extension Lift {
    var name: String {
        switch self {
        case .bench: "Panca"
        case .deadlift: "Stacco"
        case .squat: "Squat"
        }
    }
}

extension Double {
    /// Carico senza decimali inutili: 100, 102,5.
    var loadText: String {
        formatted(.number.precision(.fractionLength(0...2)).grouping(.never).locale(Locale(identifier: "it_IT")))
    }
}

/// Selettore più alto di quello di sistema: si tocca bene anche con le mani sudate.
struct SegmentBar<Option: Hashable>: View {
    let options: [(value: Option, name: String)]
    @Binding var selection: Option
    var background = Theme.panel
    @Environment(\.isEnabled) private var isEnabled

    var body: some View {
        HStack(spacing: 4) {
            ForEach(options, id: \.value) { option in
                let selected = option.value == selection
                Button { selection = option.value } label: {
                    Text(option.name)
                        .font(.headline)
                        .lineLimit(1)
                        .minimumScaleFactor(0.6)
                        .foregroundStyle(selected ? Theme.background : Theme.text)
                        .frame(maxWidth: .infinity, minHeight: 44)
                        .background(selected ? Theme.text : .clear, in: RoundedRectangle(cornerRadius: 12))
                        .contentShape(Rectangle())
                }
                .buttonStyle(PressStyle())
                .accessibilityAddTraits(selected ? .isSelected : [])
            }
        }
        // Oltre questa misura i nomi si rimpicciolirebbero ognuno in modo diverso.
        .dynamicTypeSize(...DynamicTypeSize.xxxLarge)
        .opacity(isEnabled ? 1 : 0.5)
        .padding(4)
        .background(background, in: RoundedRectangle(cornerRadius: 16))
    }
}

/// Testo con il simbolo di avviso.
struct WarningText: View {
    let text: String

    init(_ text: String) { self.text = text }

    var body: some View {
        HStack(alignment: .firstTextBaseline, spacing: 8) {
            Image(systemName: "exclamationmark.triangle").foregroundStyle(Theme.bad).accessibilityHidden(true)
            Text(text)
        }
    }
}

extension View {
    /// Aspetto comune degli elenchi.
    func appList() -> some View {
        listSectionSpacing(16)
            .contentMargins(.top, 8, for: .scrollContent)
            .scrollContentBackground(.hidden)
            .background(Theme.background)
            .foregroundStyle(Theme.text)
            .navigationBarTitleDisplayMode(.inline)
    }
}

/// Titolo di una sezione.
func sectionTitle(_ title: String) -> some View {
    Text(title).font(.headline).foregroundStyle(Theme.text).textCase(nil)
}
