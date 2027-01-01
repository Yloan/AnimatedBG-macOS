import AnimatedBGCore
import SwiftUI

/// Grid of thumbnails. The grid itself takes the keyboard focus: arrows move, Return or Space
/// applies, Delete asks for deletion. (Focus on lazy tiles would be lost when they scroll away.)
struct WallpaperGrid: View {
    let model: AppModel
    let selectedID: UUID?
    let onApply: (Wallpaper) -> Void
    let onRename: (Wallpaper) -> Void
    let onDelete: (Wallpaper) -> Void

    @State private var cursorID: UUID?
    @FocusState private var isFocused: Bool

    var body: some View {
        GeometryReader { geometry in
            let padding = GridNavigation.spacing
            let columns = GridNavigation.columns(width: geometry.size.width - 2 * padding)
            ScrollViewReader { scroll in
                ScrollView {
                    LazyVGrid(
                        columns: Array(repeating: GridItem(.flexible(), spacing: padding), count: columns),
                        spacing: padding
                    ) {
                        ForEach(model.wallpapers) { tile($0) }
                    }
                    .padding(padding)
                }
                .focusable()
                .focusEffectDisabled()
                .focused($isFocused)
                .onMoveCommand { move($0, columns: columns, scroll: scroll) }
                .onKeyPress(.return) { applyCursor() }
                .onKeyPress(.space) { applyCursor() }
                .onDeleteCommand { if let cursor { onDelete(cursor) } }
                .accessibilityLabel("Fonds d'écran")
            }
        }
        .defaultFocus($isFocused, true)
    }

    private var cursor: Wallpaper? {
        model.wallpapers.first { $0.id == cursorID }
    }

    private func tile(_ wallpaper: Wallpaper) -> some View {
        WallpaperTile(
            wallpaper: wallpaper,
            thumbnailURL: model.thumbnailURL(for: wallpaper),
            isSelected: wallpaper.id == selectedID,
            isOnLockScreen: wallpaper.id == model.lockScreenWallpaperID,
            hasKeyboardFocus: isFocused && wallpaper.id == cursorID
        )
        .onTapGesture {
            cursorID = wallpaper.id
            isFocused = true
            onApply(wallpaper)
        }
        .accessibilityAction { onApply(wallpaper) }
        .contextMenu {
            Button("Mettre sur le bureau") { onApply(wallpaper) }
            Button("Mettre sur l'écran de verrouillage") { Task { await model.showOnLockScreen(wallpaper) } }
                .disabled(model.isPreparingLockScreen)
            Divider()
            Button("Renommer…") { onRename(wallpaper) }
            Button("Supprimer…", role: .destructive) { onDelete(wallpaper) }
        }
    }

    private func applyCursor() -> KeyPress.Result {
        guard let cursor else { return .ignored }
        onApply(cursor)
        return .handled
    }

    private func move(_ direction: MoveCommandDirection, columns: Int, scroll: ScrollViewProxy) {
        let wallpapers = model.wallpapers
        guard !wallpapers.isEmpty else { return }
        let move: GridNavigation.Move
        switch direction {
        case .left: move = .left
        case .right: move = .right
        case .up: move = .up
        case .down: move = .down
        @unknown default: return
        }
        var index = wallpapers.firstIndex { $0.id == selectedID } ?? 0
        if let current = wallpapers.firstIndex(where: { $0.id == cursorID }) {
            index = GridNavigation.index(after: move, from: current, columns: columns, count: wallpapers.count)
        }
        cursorID = wallpapers[index].id
        scroll.scrollTo(wallpapers[index].id)
    }
}
