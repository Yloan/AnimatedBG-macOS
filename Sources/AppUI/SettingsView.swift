import AnimatedBGCore
import SwiftUI

struct SettingsView: View {
    let model: AppModel

    var body: some View {
        Form {
            Section("Général") {
                Toggle("Ouvrir au démarrage de la session", isOn: model.binding(\.launchAtLogin))
            }
            Section("Affichage") {
                Picker(selection: model.binding(\.scaling)) {
                    ForEach(ScalingMode.allCases, id: \.self) { Text($0.title).tag($0) }
                } label: {
                    Text("Ajustement à l'écran")
                    Text(model.settings.scaling.explanation)
                }
            }
            Section("Son") {
                Toggle("Couper le son", isOn: model.binding(\.isMuted))
                LabeledContent("Volume") {
                    HStack {
                        Slider(value: volume, in: 0...1) { Text("Volume") }
                            .labelsHidden()
                        Text(model.settings.volume, format: .percent.precision(.fractionLength(0)))
                            .monospacedDigit()
                            .foregroundStyle(.secondary)
                            .frame(width: 48, alignment: .trailing)
                    }
                    .frame(width: 240)
                }
                .disabled(model.settings.isMuted)
            }
            Section("Pause automatique") {
                Toggle(isOn: model.binding(\.pauseOnBattery)) {
                    Text("Sur batterie")
                    Text("Reprend quand le Mac est branché.")
                }
                Toggle(isOn: model.binding(\.pauseInLowPowerMode)) {
                    Text("En mode économie d'énergie")
                    Text("Suit le réglage Batterie de macOS.")
                }
                Toggle(isOn: model.binding(\.pauseWhenCovered)) {
                    Text("Quand le bureau est masqué")
                    Text("Par exemple derrière une app en plein écran.")
                }
            }
        }
        .formStyle(.grouped)
        .frame(width: 480)
        .fixedSize(horizontal: false, vertical: true)
        .errorAlert(model)
    }

    /// Rounded to 5 %: each new value is saved to disk while the slider moves.
    private var volume: Binding<Double> {
        let stored = model.binding(\.volume)
        return Binding { stored.wrappedValue } set: { stored.wrappedValue = ($0 * 20).rounded() / 20 }
    }
}

extension ScalingMode {
    var title: String {
        switch self {
        case .fill: "Remplir"
        case .fit: "Adapter"
        case .stretch: "Étirer"
        }
    }

    var explanation: String {
        switch self {
        case .fill: "Couvre tout l'écran, quitte à rogner les bords."
        case .fit: "Montre toute l'image, avec des bandes noires si besoin."
        case .stretch: "Déforme l'image aux dimensions de l'écran."
        }
    }
}
