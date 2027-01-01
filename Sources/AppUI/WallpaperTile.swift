import AnimatedBGCore
import SwiftUI

struct WallpaperTile: View {
    let wallpaper: Wallpaper
    let thumbnailURL: URL?
    let isSelected: Bool
    let isOnLockScreen: Bool
    /// The tile that the keyboard acts on.
    let hasKeyboardFocus: Bool

    var body: some View {
        VStack(spacing: 6) {
            Thumbnail(url: thumbnailURL)
                .aspectRatio(16 / 10, contentMode: .fit)
                .clipShape(shape)
                .overlay { shape.strokeBorder(.separator) }
                .overlay(alignment: .topTrailing) { if isSelected { badge("checkmark.circle.fill") } }
                .overlay(alignment: .topLeading) { if isOnLockScreen { badge("lock.circle.fill") } }
                .padding(4)
                .overlay {
                    if isSelected {
                        RoundedRectangle(cornerRadius: 12).strokeBorder(Color.accentColor, lineWidth: 3)
                    }
                }
            Text(wallpaper.name)
                .lineLimit(1)
                .truncationMode(.middle)
                .fontWeight(isSelected ? .semibold : .regular)
                .padding(.horizontal, 6)
        }
        .padding(4)
        .background {
            if hasKeyboardFocus {
                RoundedRectangle(cornerRadius: 14).fill(.selection.opacity(0.35))
            }
        }
        .contentShape(Rectangle())
        .help(wallpaper.name)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(wallpaper.name)
        .accessibilityValue((wallpaper.kind == .gif ? "GIF" : "Vidéo") + (isOnLockScreen ? ", sur l'écran de verrouillage" : ""))
        .accessibilityAddTraits(isSelected ? [.isButton, .isSelected] : .isButton)
    }

    private var shape: RoundedRectangle { RoundedRectangle(cornerRadius: 8) }

    private func badge(_ symbol: String) -> some View {
        Image(systemName: symbol)
            .font(.title2)
            .symbolRenderingMode(.palette)
            .foregroundStyle(.white, Color.accentColor)
            .shadow(radius: 2)
            .padding(6)
    }
}

private struct Thumbnail: View {
    let url: URL?
    @State private var image: NSImage?

    var body: some View {
        Color(nsColor: .quaternarySystemFill)
            .overlay {
                if let image = image ?? url.flatMap(ThumbnailCache.shared.cached) {
                    Image(nsImage: image).resizable().scaledToFill()
                } else {
                    Image(systemName: "film").font(.title).foregroundStyle(.secondary)
                }
            }
            .task(id: url) {
                guard let url else { return image = nil }
                image = await ThumbnailCache.shared.load(url)
            }
    }
}
