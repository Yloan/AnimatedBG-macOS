import AnimatedBGCore

/// What the menu says about playback, all displays considered.
enum PlaybackStatus: Equatable {
    case noWallpaper
    case playing
    case partlyPlaying(count: Int, total: Int)
    case paused(Set<PauseReason>)

    /// `displays`: the pause reasons of each display that has a wallpaper.
    init(displays: [Set<PauseReason>]) {
        let playing = displays.count(where: \.isEmpty)
        if displays.isEmpty {
            self = .noWallpaper
        } else if playing == displays.count {
            self = .playing
        } else if playing > 0 {
            self = .partlyPlaying(count: playing, total: displays.count)
        } else {
            self = .paused(displays.reduce(into: []) { $0.formUnion($1) })
        }
    }

    @MainActor
    init(model: AppModel) {
        self.init(displays: model.displays
            .filter { model.wallpaper(for: $0.id) != nil }
            .map { model.pauseReasons[$0.id] ?? [] })
    }

    var text: String {
        switch self {
        case .noWallpaper: "Aucun fond animé"
        case .playing: "Lecture en cours"
        case .partlyPlaying(let count, let total): "Lecture en cours sur \(count) écran\(count > 1 ? "s" : "") sur \(total)"
        case .paused(let reasons):
            "En pause : " + PauseReason.allCases.filter(reasons.contains).map(\.text).joined(separator: ", ")
        }
    }

    var symbolName: String {
        switch self {
        case .noWallpaper: "play.rectangle"
        case .playing, .partlyPlaying: "play.rectangle.fill"
        case .paused: "pause.rectangle.fill"
        }
    }
}

extension PauseReason {
    var text: String {
        switch self {
        case .user: "à votre demande"
        case .battery: "Mac sur batterie"
        case .lowPowerMode: "mode économie d'énergie"
        case .displayAsleep: "écran en veille"
        case .sessionLocked: "session verrouillée"
        case .covered: "bureau masqué par une fenêtre"
        }
    }
}
