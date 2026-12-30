import AnimatedBGCore
import SwiftUI

extension AppModel {
    func binding<Value>(_ keyPath: WritableKeyPath<AppSettings, Value> & Sendable) -> Binding<Value> {
        Binding { self.settings[keyPath: keyPath] } set: { value in
            self.updateSettings { $0[keyPath: keyPath] = value }
        }
    }
}

extension View {
    /// Shows `model.errorMessage`, and clears it when the alert is dismissed.
    func errorAlert(_ model: AppModel) -> some View {
        alert(
            "Une erreur est survenue",
            isPresented: Binding { model.errorMessage != nil } set: { if !$0 { model.clearError() } },
            presenting: model.errorMessage
        ) { _ in
            Button("OK") {}
        } message: { Text($0) }
    }
}
