//
//  PuzzleRules.swift
//  tictactoe Shared
//
//  Puzzle validation and move judging. Uses TicTacToeSolver rather than
//  GameplayKit so the rules can be tested on their own.
//

import Foundation

enum PuzzleRules {

    /// What the scene should do after the player taps a cell.
    enum Verdict: Equatable {
        /// The puzzle is solved.
        case solved
        /// A good first move in a two-move puzzle: let the opponent reply.
        case awaitOpponent
        /// Not a solving move.
        case incorrect
    }

    /// Whether the position could arise in a real game: X moves first, so X has
    /// either as many marks as O (X to move) or one more (O to move).
    static func hasLegalTurnOrder(_ puzzle: GamePuzzle) -> Bool {
        let fullBoard = 0b111_111_111
        guard puzzle.xMask & ~fullBoard == 0,
              puzzle.oMask & ~fullBoard == 0,
              puzzle.xMask & puzzle.oMask == 0 else { return false }
        let xCount = puzzle.xMask.nonzeroBitCount
        let oCount = puzzle.oMask.nonzeroBitCount
        switch puzzle.currentPlayer {
        case .x: return xCount == oCount
        case .o: return xCount == oCount + 1
        }
    }

    /// Whether the puzzle is legal and its stored solution actually solves it.
    static func isValid(_ puzzle: GamePuzzle) -> Bool {
        guard hasLegalTurnOrder(puzzle) else { return false }
        let board = puzzle.board
        guard !board.isGameOver else { return false }

        switch puzzle.type {
        case .oneMove:
            let winningMoves = TicTacToeSolver.winningMoves(for: board)
            return winningMoves.count == 1 && puzzle.isCorrectMove(winningMoves[0])

        case .twoMove:
            guard puzzle.solution.count == 2,
                  TicTacToeSolver.forcesWinInTwo(from: board, move: puzzle.solution[0]) else { return false }
            // The second solution move must be a real win after at least one reply.
            var afterFirst = board
            afterFirst.makeMove(at: puzzle.solution[0])
            if afterFirst.winner == puzzle.currentPlayer { return true }
            return TicTacToeSolver.emptyCells(of: afterFirst).contains { reply in
                var afterReply = afterFirst
                afterReply.makeMove(at: reply)
                return TicTacToeSolver.winningMoves(for: afterReply).contains(puzzle.solution[1])
            }

        case .defensive:
            let threats = TicTacToeSolver.winningMoves(for: board.settingCurrentPlayer(board.currentPlayer.opponent))
            return !threats.isEmpty && puzzle.solution.allSatisfy(threats.contains)
        }
    }

    /// Judges the player's move on `board` (the position before the move).
    ///
    /// - Parameter playerMovesSoFar: how many moves the player has already made in this attempt.
    static func judge(
        move: Int,
        on board: GameBoard,
        puzzle: GamePuzzle,
        playerMovesSoFar: Int
    ) -> Verdict {
        // Only the puzzle's own player can earn credit.
        guard board.currentPlayer == puzzle.currentPlayer, !board.isGameOver else { return .incorrect }
        var after = board
        guard after.makeMove(at: move) else { return .incorrect }

        switch puzzle.type {
        case .oneMove:
            return after.winner == puzzle.currentPlayer ? .solved : .incorrect

        case .defensive:
            return puzzle.isCorrectMove(move) ? .solved : .incorrect

        case .twoMove:
            if after.winner == puzzle.currentPlayer { return .solved }
            if playerMovesSoFar == 0 && TicTacToeSolver.forcesWinInTwo(from: board, move: move) {
                return .awaitOpponent
            }
            return .incorrect
        }
    }
}
