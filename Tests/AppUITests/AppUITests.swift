import AnimatedBGCore
import Foundation
import Testing
@testable import AppUI

@Suite struct PlaybackStatusTests {
    @Test func noDisplayWithWallpaper() {
        #expect(PlaybackStatus(displays: []) == .noWallpaper)
    }

    @Test func playingEverywhere() {
        #expect(PlaybackStatus(displays: [[], []]) == .playing)
    }

    @Test func oneDisplayPaused() {
        let status = PlaybackStatus(displays: [[.covered], [], []])
        #expect(status == .partlyPlaying(count: 2, total: 3))
        #expect(status.text == "Lecture en cours sur 2 écrans sur 3")
        #expect(PlaybackStatus(displays: [[.covered], []]).text == "Lecture en cours sur 1 écran sur 2")
    }

    @Test func pausedListsTheReasonsOfEveryDisplayInAStableOrder() {
        let status = PlaybackStatus(displays: [[.covered], [.battery, .user]])
        #expect(status == .paused([.user, .battery, .covered]))
        #expect(status.text == "En pause : à votre demande, Mac sur batterie, bureau masqué par une fenêtre")
    }

    @Test(arguments: PauseReason.allCases)
    func everyReasonIsExplained(reason: PauseReason) {
        let status = PlaybackStatus(displays: [[reason]])
        #expect(status.text == "En pause : \(reason.text)")
        #expect(status.symbolName == "pause.rectangle.fill")
    }
}

@Suite struct WallpaperTargetTests {
    let first = DisplayInfo(id: DisplayID(rawValue: "A"), name: "Écran A")
    let second = DisplayInfo(id: DisplayID(rawValue: "B"), name: "Écran B")
    let common = UUID(), other = UUID()

    @Test func sharedWallpaperIsSelectedEverywhere() {
        let settings = AppSettings(defaultWallpaperID: common)
        #expect(WallpaperTarget.allDisplays.selectedID(settings: settings, displays: [first, second]) == common)
        #expect(WallpaperTarget.display(second.id).selectedID(settings: settings, displays: [first, second]) == common)
    }

    @Test func differentWallpapersAreSelectedPerDisplayOnly() {
        let settings = AppSettings(defaultWallpaperID: common, perDisplay: ["B": other])
        #expect(WallpaperTarget.allDisplays.selectedID(settings: settings, displays: [first, second]) == nil)
        #expect(WallpaperTarget.display(first.id).selectedID(settings: settings, displays: [first, second]) == common)
        #expect(WallpaperTarget.display(second.id).selectedID(settings: settings, displays: [first, second]) == other)
    }

    @Test func choiceOfAnUnpluggedDisplayIsIgnored() {
        let settings = AppSettings(defaultWallpaperID: common, perDisplay: ["B": other])
        #expect(WallpaperTarget.allDisplays.selectedID(settings: settings, displays: [first]) == common)
        #expect(WallpaperTarget.display(second.id).resolved(among: [first]) == .allDisplays)
        #expect(WallpaperTarget.display(first.id).resolved(among: [first]) == .allDisplays)
        #expect(WallpaperTarget.display(second.id).resolved(among: [first, second]) == .display(second.id))
    }

    @Test func clearing() {
        let shared = AppSettings(defaultWallpaperID: common)
        #expect(WallpaperTarget.allDisplays.canClear(settings: shared))
        #expect(!WallpaperTarget.display(second.id).canClear(settings: shared))
        #expect(!WallpaperTarget.allDisplays.canClear(settings: AppSettings()))

        let mixed = AppSettings(defaultWallpaperID: common, perDisplay: ["B": other])
        #expect(WallpaperTarget.display(second.id).canClear(settings: mixed))
        #expect(WallpaperTarget.display(second.id).clearTitle(settings: mixed) == "Utiliser le fond commun")
        let single = AppSettings(perDisplay: ["B": other])
        #expect(WallpaperTarget.display(second.id).clearTitle(settings: single) == "Retirer le fond animé")
    }
}

@Suite struct ImportFilesTests {
    @Test func sortsFilesByExtension() {
        let accepted = ["a.mp4", "b.MOV", "c.m4v", "d.Gif"].map { URL(filePath: "/tmp/\($0)") }
        let rejected = ["e.png", "f", "g.mkv"].map { URL(filePath: "/tmp/\($0)") }
        let files = ImportFiles([rejected[0]] + accepted + rejected[1...])
        #expect(files.accepted == accepted)
        #expect(files.rejected == rejected)
        #expect(files.rejectionMessage?.contains("e.png, f, g.mkv") == true)
    }

    @Test func webAddressesAreRejected() {
        #expect(ImportFiles([URL(string: "https://example.com/a.mp4")!]).accepted.isEmpty)
    }

    @Test func nothingRejectedMeansNoMessage() {
        #expect(ImportFiles([URL(filePath: "/tmp/a.gif")]).rejectionMessage == nil)
    }

    @Test func everyExtensionHasAKnownContentType() {
        #expect(ImportFiles.contentTypes.count == ImportFiles.extensions.count)
        #expect(ImportFiles.contentTypes.allSatisfy { !$0.isDynamic })
    }
}

@Suite struct GridNavigationTests {
    @Test func columnsFollowTheWidth() {
        #expect(GridNavigation.columns(width: 100) == 1)
        #expect(GridNavigation.columns(width: 375) == 1)
        #expect(GridNavigation.columns(width: 376) == 2)
        #expect(GridNavigation.columns(width: 788) == 4)
    }

    @Test func movesStayInTheGrid() {
        func moved(_ move: GridNavigation.Move, from index: Int) -> Int {
            GridNavigation.index(after: move, from: index, columns: 3, count: 8)
        }
        #expect(moved(.right, from: 0) == 1)
        #expect(moved(.down, from: 1) == 4)
        #expect(moved(.up, from: 4) == 1)
        #expect(moved(.left, from: 0) == 0)
        #expect(moved(.up, from: 2) == 2)
        #expect(moved(.right, from: 7) == 7)
        #expect(moved(.down, from: 5) == 5)
    }
}
