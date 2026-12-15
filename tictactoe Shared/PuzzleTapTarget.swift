//
//  PuzzleTapTarget.swift
//  tictactoe Shared
//
//  Where a tap in the puzzle scene goes. Kept apart from PuzzleScene so the
//  routing can be tested without SpriteKit.
//

import Foundation

/// Where a tap in the puzzle scene goes.
///
/// Only a visible button takes a tap. A tap on any other label, such as the
/// feedback shown over the centre cell or a placed mark, or on a button that
/// is faded out, goes on to the board.
nonisolated enum PuzzleTapTarget: Equatable {
    case hint
    case reset
    case next
    case board

    /// Node names of the scene's buttons.
    static let hintButtonName = "hintButton"
    static let resetButtonName = "resetButton"
    static let nextButtonName = "nextPuzzleButton"

    /// A node under the tap, as the scene sees it.
    nonisolated struct Node {
        let name: String?
        let alpha: CGFloat
        let isHidden: Bool
    }

    /// - Parameter nodes: Every node under the tap, in any order.
    init(nodesUnderTap nodes: [Node]) {
        for node in nodes where !node.isHidden && node.alpha > 0 {
            switch node.name {
            case Self.hintButtonName:
                self = .hint
                return
            case Self.resetButtonName:
                self = .reset
                return
            case Self.nextButtonName:
                self = .next
                return
            default:
                continue
            }
        }
        self = .board
    }
}
