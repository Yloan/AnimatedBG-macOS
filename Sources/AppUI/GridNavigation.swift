import Foundation

/// Column count of the library grid and arrow-key moves in it.
enum GridNavigation {
    static let minTileWidth: CGFloat = 180
    static let spacing: CGFloat = 16

    enum Move { case left, right, up, down }

    static func columns(width: CGFloat) -> Int {
        max(1, Int((width + spacing) / (minTileWidth + spacing)))
    }

    /// Returns `index` unchanged when the move would leave the grid.
    static func index(after move: Move, from index: Int, columns: Int, count: Int) -> Int {
        let next = switch move {
        case .left: index - 1
        case .right: index + 1
        case .up: index - columns
        case .down: index + columns
        }
        return (0..<count).contains(next) ? next : index
    }
}
