//
//  TicTacToeSolver.swift
//  tictactoe Shared
//
//  Exact game-tree search for the 3×3 board. Used by the offline AI opponent
//  and by puzzle validation, and kept free of GameplayKit so it can be tested
//  on its own.
//

import Foundation

enum TicTacToeSolver {

    /// How strongly the offline AI plays.
    enum Strength {
        /// Win/block/center/corner heuristic. Beatable with a fork.
        case casual
        /// Plays perfectly except that, with the given probability, it falls
        /// back to the casual heuristic for one move.
        case strong(blunderChance: Double)
        /// Plays perfectly: never loses.
        case perfect
    }

    // MARK: - Search

    /// The value of `board` for the side to move: positive when it can force a win,
    /// zero for a draw with best play, negative when it loses against best play.
    /// Faster wins and slower losses score further from zero.
    static func score(of board: GameBoard) -> Int {
        var cache: [Int: Int] = [:]
        return negamax(board, cache: &cache)
    }

    /// Every empty cell whose move keeps the best achievable score for the side to move.
    /// In a lost position, only the cells that block one of the opponent's wins.
    static func optimalMoves(for board: GameBoard) -> [Int] {
        guard !board.isGameOver else { return [] }
        var cache: [Int: Int] = [:]
        var best = Int.min
        var moves: [Int] = []
        for move in emptyCells(of: board) {
            var child = board
            child.makeMove(at: move)
            let value = -negamax(child, cache: &cache)
            if value > best {
                best = value
                moves = [move]
            } else if value == best {
                moves.append(move)
            }
        }
        // When every move loses, the opponent has two winning cells. All moves
        // score the same, but block one of them rather than look as if the AI
        // gave up.
        if best < 0 {
            let threats = winningMoves(for: board.settingCurrentPlayer(board.currentPlayer.opponent))
            let blocks = moves.filter(threats.contains)
            if !blocks.isEmpty { return blocks }
        }
        return moves
    }

    /// Cells that win immediately for the side to move.
    static func winningMoves(for board: GameBoard) -> [Int] {
        guard !board.isGameOver else { return [] }
        return emptyCells(of: board).filter { move in
            var child = board
            child.makeMove(at: move)
            return child.winner == board.currentPlayer
        }
    }

    /// Whether playing `move` wins at once, or leaves a position where every
    /// opponent reply can be answered with an immediate win.
    static func forcesWinInTwo(from board: GameBoard, move: Int) -> Bool {
        let player = board.currentPlayer
        var afterMove = board
        guard !board.isGameOver, afterMove.makeMove(at: move) else { return false }
        if afterMove.winner == player { return true }
        guard !afterMove.isGameOver else { return false }
        return emptyCells(of: afterMove).allSatisfy { reply in
            var afterReply = afterMove
            afterReply.makeMove(at: reply)
            return !afterReply.isGameOver && !winningMoves(for: afterReply).isEmpty
        }
    }

    // MARK: - AI

    /// Chooses a move for the side to move, or nil when the game is over.
    static func move<R: RandomNumberGenerator>(
        for board: GameBoard,
        strength: Strength,
        using generator: inout R
    ) -> Int? {
        guard !board.isGameOver else { return nil }
        switch strength {
        case .casual:
            return casualMove(for: board, using: &generator)
        case .strong(let blunderChance):
            if Double.random(in: 0..<1, using: &generator) < blunderChance {
                return casualMove(for: board, using: &generator)
            }
            return optimalMoves(for: board).randomElement(using: &generator)
        case .perfect:
            return optimalMoves(for: board).randomElement(using: &generator)
        }
    }

    static func move(for board: GameBoard, strength: Strength) -> Int? {
        var generator = SystemRandomNumberGenerator()
        return move(for: board, strength: strength, using: &generator)
    }

    /// Win if possible, otherwise block, otherwise take the center, then a corner, then anything.
    static func casualMove<R: RandomNumberGenerator>(for board: GameBoard, using generator: inout R) -> Int? {
        let available = emptyCells(of: board)
        guard !available.isEmpty, !board.isGameOver else { return nil }
        if let win = winningMoves(for: board).first {
            return win
        }
        if let block = winningMoves(for: board.settingCurrentPlayer(board.currentPlayer.opponent)).first {
            return block
        }
        if available.contains(4) {
            return 4
        }
        if let corner = [0, 2, 6, 8].filter(available.contains).randomElement(using: &generator) {
            return corner
        }
        return available.randomElement(using: &generator)
    }

    // MARK: - Helpers

    static func emptyCells(of board: GameBoard) -> [Int] {
        (0..<9).filter { !board.isCellOccupied(at: $0) }
    }

    private static func negamax(_ board: GameBoard, cache: inout [Int: Int]) -> Int {
        let key = (board.xMask << 10) | (board.oMask << 1) | (board.currentPlayer == .x ? 0 : 1)
        if let cached = cache[key] { return cached }

        let empties = 9 - board.moveCount
        let value: Int
        if board.winner != nil {
            // Only the player who just moved can have completed a line.
            value = -(1 + empties)
        } else if empties == 0 {
            value = 0
        } else {
            var best = Int.min
            for move in emptyCells(of: board) {
                var child = board
                child.makeMove(at: move)
                best = max(best, -negamax(child, cache: &cache))
            }
            value = best
        }
        cache[key] = value
        return value
    }
}

extension GameBoard {
    /// Whether both boards have the same marks and the same player to move.
    func hasSamePosition(as other: GameBoard) -> Bool {
        xMask == other.xMask && oMask == other.oMask && currentPlayer == other.currentPlayer
    }
}
