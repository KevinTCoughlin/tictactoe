//
//  BoardAccessibility.swift
//  tictactoe Shared
//
//  What VoiceOver says about the board. Kept free of UIKit and SpriteKit so
//  it can be tested on its own; GameScene builds the accessibility elements.
//

import Foundation

enum BoardAccessibility {

    /// The cell's name as the player sees it on screen.
    ///
    /// The scene lays cell 0 out at the bottom left: SpriteKit's y axis
    /// points up and `GridLayout` puts row 0 at the grid's origin. So cells
    /// 0–2 are the bottom row and 6–8 the top row.
    static func cellName(_ index: Int) -> String {
        guard (0..<9).contains(index) else { return "" }
        let rows = ["Bottom", "Middle", "Top"]
        let columns = ["left", "", "right"]
        let row = rows[index / 3]
        let column = columns[index % 3]
        if index == 4 { return "Center" }
        return column.isEmpty ? "\(row) middle" : "\(row) \(column)"
    }

    /// Cell indices row by row as drawn, top row first.
    static let rowsAsDrawn: [[Int]] = [[6, 7, 8], [3, 4, 5], [0, 1, 2]]

    /// The cell's spoken label: its name and what is in it.
    static func label(forCell index: Int, on board: GameBoard) -> String {
        "\(cellName(index)), \(board.player(at: index)?.symbol ?? "empty")"
    }

    /// The hint for a cell, or nil when it can't be played.
    ///
    /// - Parameter acceptsMoves: false while the AI is thinking or it is
    ///   the AI's turn.
    static func hint(forCell index: Int, on board: GameBoard, acceptsMoves: Bool) -> String? {
        guard acceptsMoves, !board.isGameOver, board.player(at: index) == nil else { return nil }
        return "Double-tap to place \(board.currentPlayer.symbol)"
    }

    /// Whether VoiceOver should offer the cell as playable.
    static func isPlayable(cell index: Int, on board: GameBoard, acceptsMoves: Bool) -> Bool {
        hint(forCell: index, on: board, acceptsMoves: acceptsMoves) != nil
    }

    /// What to announce after `player` marked `index`: the move, then the
    /// result or whose turn it is.
    static func announcement(afterMoveAt index: Int, by player: Player, on board: GameBoard) -> String {
        let move = "\(player.symbol), \(cellName(index))."
        if let winner = board.winner {
            return "\(move) \(winner.symbol) wins."
        }
        if board.isDraw {
            return "\(move) Draw."
        }
        return "\(move) \(board.currentPlayer.symbol) to move."
    }

    /// The hint for the status text once the game is over.
    static let playAgainHint = "Double-tap to play again"
}
