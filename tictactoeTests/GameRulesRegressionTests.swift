//
//  GameRulesRegressionTests.swift
//  tictactoeTests
//
//  Regression tests for bugs found by fuzzing the game and puzzle logic.
//

import XCTest
@testable import tictactoe

final class GameRulesRegressionTests: XCTestCase {

    // MARK: - Offline AI

    /// Plays every human move against every move the hard AI may choose and
    /// checks that the human never wins.
    @MainActor
    func testHardAINeverLoses() {
        var humanWins = 0
        var games = 0

        func play(_ board: GameBoard) {
            if let winner = board.winner {
                games += 1
                if winner == .x { humanWins += 1 }
                return
            }
            if board.isDraw {
                games += 1
                return
            }
            let moves = board.currentPlayer == .o
                ? TicTacToeSolver.optimalMoves(for: board)
                : TicTacToeSolver.emptyCells(of: board)
            for move in moves {
                var next = board
                next.makeMove(at: move)
                play(next)
            }
        }

        play(GameBoard())
        XCTAssertGreaterThan(games, 0)
        XCTAssertEqual(humanWins, 0)
    }

    @MainActor
    func testHardAIBlocksAFork() {
        // X . .
        // . O .
        // . . X   O to move: a corner loses to a fork, an edge holds the draw.
        var board = GameBoard()
        board.makeMove(at: 0)
        board.makeMove(at: 4)
        board.makeMove(at: 8)

        let moves = Set(TicTacToeSolver.optimalMoves(for: board))
        XCTAssertEqual(moves, [1, 3, 5, 7])
    }

    @MainActor
    func testAIMovesAreAlwaysLegal() {
        var board = GameBoard()
        let strengths: [TicTacToeSolver.Strength] = [.casual, .strong(blunderChance: 0.2), .perfect]
        for strength in strengths {
            board.reset()
            while !board.isGameOver {
                guard let move = TicTacToeSolver.move(for: board, strength: strength) else {
                    return XCTFail("No move on an open board")
                }
                XCTAssertTrue(board.makeMove(at: move))
            }
            XCTAssertNil(TicTacToeSolver.move(for: board, strength: strength))
        }
    }

    @MainActor
    func testStaleAIMoveIsDetected() {
        var computedFor = GameBoard()
        computedFor.makeMove(at: 0)

        var current = computedFor
        XCTAssertTrue(current.hasSamePosition(as: computedFor))

        current.reset()
        XCTAssertFalse(current.hasSamePosition(as: computedFor))
    }

    // MARK: - Puzzle rules

    @MainActor
    func testValidationRejectsImpossibleTurnOrder() {
        // Two X and two O with O to move cannot happen: X always moves first.
        let puzzle = GamePuzzle(
            type: .oneMove,
            difficulty: .beginner,
            xMask: 0b100_100_000,
            oMask: 0b001_001_000,
            currentPlayer: .o,
            solution: [8]
        )

        XCTAssertFalse(PuzzleRules.hasLegalTurnOrder(puzzle))
        XCTAssertFalse(PuzzleStrategist().validatePuzzle(puzzle))
    }

    @MainActor
    func testOpponentMarkAfterWrongMoveIsNotASolve() {
        // X X -
        // O O -
        // - - -   X to move; the winning cell is 2.
        let puzzle = GamePuzzle(
            type: .oneMove,
            difficulty: .beginner,
            xMask: 0b110_000_000,
            oMask: 0b000_110_000,
            currentPlayer: .x,
            solution: [2]
        )

        var board = puzzle.board
        XCTAssertEqual(PuzzleRules.judge(move: 5, on: board, puzzle: puzzle, playerMovesSoFar: 0), .incorrect)
        board.makeMove(at: 5)

        // A fast second tap would place O on the solution cell.
        XCTAssertEqual(PuzzleRules.judge(move: 2, on: board, puzzle: puzzle, playerMovesSoFar: 1), .incorrect)
    }

    @MainActor
    func testTwoMovePuzzleAcceptsEveryForcingFirstMove() {
        // - X -
        // O O X
        // - X -   O to move: both 0 and 6 force a win.
        let puzzle = GamePuzzle(
            type: .twoMove,
            difficulty: .advanced,
            xMask: 0b010_001_010,
            oMask: 0b000_110_000,
            currentPlayer: .o,
            solution: [0, 8]
        )
        let board = puzzle.board

        XCTAssertEqual(PuzzleRules.judge(move: 0, on: board, puzzle: puzzle, playerMovesSoFar: 0), .awaitOpponent)
        XCTAssertEqual(PuzzleRules.judge(move: 6, on: board, puzzle: puzzle, playerMovesSoFar: 0), .awaitOpponent)
        XCTAssertEqual(PuzzleRules.judge(move: 2, on: board, puzzle: puzzle, playerMovesSoFar: 0), .incorrect)

        // After 0 and X blocking 8, the only win is 6, which is not in the stored solution.
        var afterReply = board
        afterReply.makeMove(at: 0)
        afterReply.makeMove(at: 8)
        XCTAssertEqual(PuzzleRules.judge(move: 6, on: afterReply, puzzle: puzzle, playerMovesSoFar: 1), .solved)
        XCTAssertEqual(PuzzleRules.judge(move: 2, on: afterReply, puzzle: puzzle, playerMovesSoFar: 1), .incorrect)
    }

    // MARK: - Difficulty progression

    @MainActor
    func testLevelUpNeedsTenAttemptsAtEachLevel() {
        var profile = UserPuzzleProfile()
        let puzzle = GamePuzzle(
            type: .oneMove,
            difficulty: .beginner,
            xMask: 0b110_000_000,
            oMask: 0b000_110_000,
            currentPlayer: .x,
            solution: [2]
        )

        for _ in 0..<10 {
            profile.recordPuzzleAttempt(puzzle: puzzle, solved: true, timeInSeconds: 5)
        }
        XCTAssertEqual(profile.currentDifficulty, .intermediate)
        XCTAssertEqual(profile.attemptsAtCurrentLevel, 0)

        for _ in 0..<9 {
            profile.recordPuzzleAttempt(puzzle: puzzle, solved: true, timeInSeconds: 5)
        }
        XCTAssertEqual(profile.currentDifficulty, .intermediate)

        profile.recordPuzzleAttempt(puzzle: puzzle, solved: true, timeInSeconds: 5)
        XCTAssertEqual(profile.currentDifficulty, .advanced)
    }

    @MainActor
    func testLevelUpUsesSuccessRateAtCurrentLevel() {
        var profile = UserPuzzleProfile()
        let puzzle = GamePuzzle(
            type: .oneMove,
            difficulty: .beginner,
            xMask: 0b110_000_000,
            oMask: 0b000_110_000,
            currentPlayer: .x,
            solution: [2]
        )

        // 7 of 10 is below the 80% bar.
        for attempt in 0..<10 {
            profile.recordPuzzleAttempt(puzzle: puzzle, solved: attempt < 7, timeInSeconds: 5)
        }
        XCTAssertEqual(profile.currentDifficulty, .beginner)
    }

    @MainActor
    func testProfileSavedBeforeLevelCountsStillDecodes() throws {
        // Encode a profile that has levelled up, then drop the per-level fields
        // to match what older builds saved.
        var saved = UserPuzzleProfile()
        let puzzle = GamePuzzle(
            type: .oneMove,
            difficulty: .beginner,
            xMask: 0b110_000_000,
            oMask: 0b000_110_000,
            currentPlayer: .x,
            solution: [2]
        )
        for _ in 0..<12 {
            saved.recordPuzzleAttempt(puzzle: puzzle, solved: true, timeInSeconds: 5)
        }
        let data = try JSONEncoder().encode(saved)
        var object = try XCTUnwrap(JSONSerialization.jsonObject(with: data) as? [String: Any])
        object.removeValue(forKey: "levelAttempts")
        object.removeValue(forKey: "levelSolves")
        let oldFormat = try JSONSerialization.data(withJSONObject: object)

        let profile = try JSONDecoder().decode(UserPuzzleProfile.self, from: oldFormat)
        XCTAssertEqual(profile.currentDifficulty, .intermediate)
        XCTAssertEqual(profile.totalAttempts, 12)
        XCTAssertEqual(profile.attemptsAtCurrentLevel, 0)
    }
}
