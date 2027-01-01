import AnimatedBGCore
import SwiftUI

struct LibraryView: View {
    let model: AppModel

    @State private var chosenTarget = WallpaperTarget.allDisplays
    @State private var isChoosingFiles = false
    @State private var isDropTargeted = false
    @State private var rejectionMessage: String?
    @State private var renamed: Wallpaper?
    @State private var newName = ""
    @State private var deleted: Wallpaper?

    private var target: WallpaperTarget { chosenTarget.resolved(among: model.displays) }

    var body: some View {
        content
            .frame(minWidth: 560, maxWidth: .infinity, minHeight: 320, maxHeight: .infinity)
            .safeAreaInset(edge: .bottom, spacing: 0) { progress }
            .overlay { if isDropTargeted { dropHighlight } }
            .dropDestination(for: URL.self) { urls, _ in
                guard !model.isImporting else { return false }
                importFiles(urls)
                return true
            } isTargeted: { isDropTargeted = $0 }
            .toolbar { toolbar }
            .fileImporter(
                isPresented: $isChoosingFiles,
                allowedContentTypes: ImportFiles.contentTypes,
                allowsMultipleSelection: true
            ) { result in
                switch result {
                case .success(let urls): importFiles(urls)
                case .failure(let error): rejectionMessage = error.localizedDescription
                }
            }
            .modifier(RenameAlert(wallpaper: $renamed, name: $newName, model: model))
            .modifier(DeleteDialog(wallpaper: $deleted, model: model))
            .alert(
                "Fichiers non importés", isPresented: isShowingRejection, presenting: rejectionMessage
            ) { _ in
                Button("OK") {}
            } message: { Text($0) }
            .lockScreenAlert(model)
            .errorAlert(model)
    }

    @ViewBuilder private var content: some View {
        if model.wallpapers.isEmpty {
            ContentUnavailableView {
                Label("Aucun fond d'écran", systemImage: "photo.on.rectangle.angled")
            } description: {
                Text("Glissez une vidéo ou un GIF ici, ou choisissez un fichier.\nFormats acceptés : MP4, MOV, M4V et GIF.")
            } actions: {
                Button("Importer…") { isChoosingFiles = true }
                    .buttonStyle(.borderedProminent)
                    .disabled(model.isImporting)
            }
        } else {
            WallpaperGrid(
                model: model,
                selectedID: target.selectedID(settings: model.settings, displays: model.displays),
                onApply: { model.select($0.id, for: target.displayID) },
                onRename: {
                    newName = $0.name
                    renamed = $0
                },
                onDelete: { deleted = $0 }
            )
        }
    }

    @ToolbarContentBuilder private var toolbar: some ToolbarContent {
        ToolbarItem(placement: .primaryAction) {
            LockScreenMenu(model: model)
                .labelStyle(.titleAndIcon)
                .help("Vidéo affichée quand le Mac est verrouillé")
        }
        ToolbarItemGroup(placement: .primaryAction) {
            if model.displays.count > 1 {
                Picker("Appliquer à", selection: Binding { target } set: { chosenTarget = $0 }) {
                    Text("Tous les écrans").tag(WallpaperTarget.allDisplays)
                    Divider()
                    ForEach(model.displays) { Text($0.name).tag(WallpaperTarget.display($0.id)) }
                }
                .pickerStyle(.menu)
                .help("Écran sur lequel appliquer le fond choisi")
            }
            let clearTitle = target.clearTitle(settings: model.settings)
            Button(clearTitle, systemImage: "rectangle.slash") { model.select(nil, for: target.displayID) }
                .help(clearTitle)
                .disabled(!target.canClear(settings: model.settings))
            Button("Importer…", systemImage: "plus") { isChoosingFiles = true }
                .help("Importer des vidéos ou des GIF")
                .disabled(model.isImporting)
        }
    }

    @ViewBuilder private var progress: some View {
        if model.isImporting {
            progressBar("Import en cours…")
        } else if model.isPreparingLockScreen {
            progressBar("Préparation de la vidéo pour l'écran de verrouillage. Cela prend souvent moins d'une minute…")
        } else if model.isReducingVideos {
            progressBar("Vérification des vidéos plus grandes que l'écran…")
        }
    }

    private func progressBar(_ text: String) -> some View {
        HStack(spacing: 8) {
            ProgressView().controlSize(.small)
            Text(text)
        }
        .padding(8)
        .frame(maxWidth: .infinity)
        .background(.bar)
        .accessibilityElement(children: .combine)
    }

    private var dropHighlight: some View {
        RoundedRectangle(cornerRadius: 10)
            .strokeBorder(Color.accentColor, lineWidth: 3)
            .padding(4)
            .allowsHitTesting(false)
    }

    /// Waits for the model's own error alert: SwiftUI drops one of two alerts shown at once.
    private var isShowingRejection: Binding<Bool> {
        Binding { rejectionMessage != nil && model.errorMessage == nil } set: { if !$0 { rejectionMessage = nil } }
    }

    private func importFiles(_ urls: [URL]) {
        let files = ImportFiles(urls)
        Task {
            if !files.accepted.isEmpty { await model.importFiles(files.accepted) }
            rejectionMessage = files.rejectionMessage
        }
    }
}

private struct RenameAlert: ViewModifier {
    @Binding var wallpaper: Wallpaper?
    @Binding var name: String
    let model: AppModel

    func body(content: Content) -> some View {
        content.alert("Renommer le fond d'écran", isPresented: isPresent($wallpaper), presenting: wallpaper) { item in
            TextField("Nom", text: $name)
            Button("Renommer") { model.renameWallpaper(item.id, to: trimmedName) }
                .disabled(trimmedName.isEmpty)
            Button("Annuler", role: .cancel) {}
        }
    }

    private var trimmedName: String { name.trimmingCharacters(in: .whitespacesAndNewlines) }
}

private struct DeleteDialog: ViewModifier {
    @Binding var wallpaper: Wallpaper?
    let model: AppModel

    func body(content: Content) -> some View {
        content.confirmationDialog(
            "Supprimer « \(wallpaper?.name ?? "") » de la bibliothèque ?",
            isPresented: isPresent($wallpaper), presenting: wallpaper
        ) { item in
            Button("Supprimer", role: .destructive) { model.removeWallpaper(item.id) }
            Button("Annuler", role: .cancel) {}
        } message: { _ in
            Text("Seule la copie de la bibliothèque est supprimée. Votre fichier d'origine n'est pas touché.")
        }
    }
}

@MainActor
private func isPresent<Value: Sendable>(_ value: Binding<Value?>) -> Binding<Bool> {
    Binding { value.wrappedValue != nil } set: { if !$0 { value.wrappedValue = nil } }
}
