//
//  PuzzleLibraryPropertyTests.swift
//  tictactoeTests
//
//  Every puzzle in the library, every cell, checked against an oracle written
//  here: the position can arise in a game, the stated answer solves it, the
//  judge accepts exactly the solving moves, and the answer is unique where the
//  puzzle type promises one.
//

import XCTest
@testable import tictactoe

final class PuzzleLibraryPropertyTests: XCTestCase {

    /// The whole static library, read through the daily rotation, which
    /// serves each puzzle once per cycle.
    @MainActor
    private func library() -> [GamePuzzle] {
        let generator = PuzzleGenerator()
        var puzzles: [GamePuzzle] = []
        var seen: Set<String> = []
        for offset in 0..<200 {
            let day = PuzzleDay(year: 2025, month: 1, day: 1).adding(days: offset)
            let puzzle = generator.generateDailyPuzzle(for: day)
            if seen.insert(puzzle.id).inserted {
                puzzles.append(puzzle)
            }
        }
        return puzzles
    }

    /// The puzzle as an oracle position: X first, turn order from the marks.
    @MainActor
    private func position(of puzzle: GamePuzzle) -> OraclePosition {
        var position = OraclePosition()
        for cell in 0..<9 {
            let bit = 1 << (8 - cell)
            if puzzle.xMask & bit != 0 { position.cells[cell] = .x }
            if puzzle.oMask & bit != 0 { position.cells[cell] = .o }
        }
        position.toMove = puzzle.currentPlayer
        return position
    }

    /// Cells where `player` completes a line at once.
    private func wins(for player: Player, in position: OraclePosition) -> [Int] {
        position.empty.filter { cell in
            var next = position
            next.cells[cell] = player
            return next.winner == player
        }
    }

    /// Moves after which every reply leaves the player an immediate win (or
    /// that win at once): the forced wins in two.
    private func forcedWinsInTwo(_ position: OraclePosition) -> Set<Int> {
        let player = position.toMove
        return Set(position.empty.filter { move in
            let after = position.playing(move)
            if after.winner == player { return true }
            if after.isOver { return false }
            return after.empty.allSatisfy { reply in
                let answered = after.playing(reply)
                return !answered.isOver && !wins(for: player, in: answered).isEmpty
            }
        })
    }

    /// Validation turns away puzzles whose label promises something the
    /// position does not give.
    @MainActor
    func testValidationRejectsMislabelledPuzzles() {
        // X - -
        // - X -
        // O O -   X to move. Labelled a win in two, but 8 wins at once.
        // This was advanced_twomove_1.
        XCTAssertFalse(PuzzleRules.isValid(GamePuzzle(
            type: .twoMove, difficulty: .advanced,
            xMask: 0b100_010_000, oMask: 0b000_000_110,
            currentPlayer: .x, solution: [8, 2]
        )))
        // X X -
        // O O -
        // X - -   O to move. "Defend" 2, but O wins at 5.
        XCTAssertFalse(PuzzleRules.isValid(GamePuzzle(
            type: .defensive, difficulty: .beginner,
            xMask: 0b110_000_100, oMask: 0b000_110_000,
            currentPlayer: .o, solution: [2]
        )))
        // O - O
        // - - X
        // O X X   X to move. Threats at 1, 3 and 4: no block saves the game.
        XCTAssertFalse(PuzzleRules.isValid(GamePuzzle(
            type: .defensive, difficulty: .beginner,
            xMask: 0b000_001_011, oMask: 0b101_000_100,
            currentPlayer: .x, solution: [1]
        )))
        // O O -
        // X - -
        // - - X   X to move. One threat and no win of X's own: a fine
        // defence puzzle (beginner_block_1).
        XCTAssertTrue(PuzzleRules.isValid(GamePuzzle(
            type: .defensive, difficulty: .beginner,
            xMask: 0b000_100_001, oMask: 0b110_000_000,
            currentPlayer: .x, solution: [2]
        )))
    }

    @MainActor
    func testTheLibraryIsReadInFull() {
        let puzzles = library()
        XCTAssertEqual(puzzles.count, 15)
        XCTAssertEqual(Set(puzzles.map(\.id)).count, puzzles.count)
        for type in PuzzleType.allCases {
            XCTAssertTrue(puzzles.contains { $0.type == type }, "no \(type) puzzle")
        }
    }

    /// Each puzzle is a position from a real game: reachable from the empty
    /// board with alternate moves, nobody has won yet, and it is the stated
    /// player's turn.
    @MainActor
    func testEveryPuzzleIsAReachableOpenPosition() {
        let reachable = Set(OraclePosition.allReachable().filter { !$0.isOver }.map(\.cells))
        for puzzle in library() {
            let position = position(of: puzzle)
            XCTAssertTrue(reachable.contains(position.cells), "\(puzzle.id) cannot arise in a game")
            let xs = position.cells.filter { $0 == .x }.count
            let os = position.cells.filter { $0 == .o }.count
            XCTAssertEqual(puzzle.currentPlayer, xs == os ? .x : .o, puzzle.id)
            XCTAssertTrue(PuzzleRules.isValid(puzzle), puzzle.id)
            XCTAssertTrue(puzzle.solution.allSatisfy(position.empty.contains), "\(puzzle.id) answers an occupied cell")
        }
    }

    /// The judge's verdict on every empty cell of every puzzle matches the
    /// oracle, and each answer is the only one where the type promises that.
    @MainActor
    func testEveryCellOfEveryPuzzleIsJudgedLikeTheOracle() {
        for puzzle in library() {
            let position = position(of: puzzle)
            let board = puzzle.board
            let player = puzzle.currentPlayer
            let ownWins = wins(for: player, in: position)
            let threats = wins(for: player.opponent, in: position)

            switch puzzle.type {
            case .oneMove:
                // "Find the winning move": exactly one, and it is the answer.
                XCTAssertEqual(ownWins, [puzzle.solution[0]], "\(puzzle.id) winning cells")
                for cell in position.empty {
                    let verdict = PuzzleRules.judge(move: cell, on: board, puzzle: puzzle, playerMovesSoFar: 0)
                    XCTAssertEqual(verdict == .solved, ownWins.contains(cell), "\(puzzle.id) cell \(cell)")
                    XCTAssertNotEqual(verdict, .awaitOpponent)
                }

            case .defensive:
                // "Block your opponent's winning move": one threat to block,
                // and no win of your own that would make blocking wrong.
                XCTAssertTrue(ownWins.isEmpty, "\(puzzle.id) can win instead of blocking: \(ownWins)")
                XCTAssertEqual(threats, puzzle.solution, "\(puzzle.id) threats")
                XCTAssertEqual(threats.count, 1, "\(puzzle.id) cannot block every threat")
                var memo: [OraclePosition: Int] = [:]
                for cell in position.empty {
                    let verdict = PuzzleRules.judge(move: cell, on: board, puzzle: puzzle, playerMovesSoFar: 0)
                    XCTAssertEqual(verdict == .solved, threats.contains(cell), "\(puzzle.id) cell \(cell)")
                    // Any other move loses on the spot.
                    if !threats.contains(cell) {
                        XCTAssertEqual(-OraclePosition.value(position.playing(cell), memo: &memo), -1, "\(puzzle.id) cell \(cell)")
                    }
                }

            case .twoMove:
                // A win in two, not one, and the first answer forces it.
                XCTAssertTrue(ownWins.isEmpty, "\(puzzle.id) is a win in one: \(ownWins)")
                let forcing = forcedWinsInTwo(position)
                XCTAssertTrue(forcing.contains(puzzle.solution[0]), "\(puzzle.id) first answer does not force a win")
                for cell in position.empty {
                    let verdict = PuzzleRules.judge(move: cell, on: board, puzzle: puzzle, playerMovesSoFar: 0)
                    XCTAssertEqual(verdict == .awaitOpponent, forcing.contains(cell), "\(puzzle.id) cell \(cell)")
                    XCTAssertNotEqual(verdict, .solved, "\(puzzle.id) cell \(cell)")
                }
                // After any forcing move and any reply, the second move is
                // judged solved exactly when it wins.
                for first in forcing where !ownWins.contains(first) {
                    var afterFirst = board
                    XCTAssertTrue(afterFirst.makeMove(at: first))
                    for reply in TicTacToeSolver.emptyCells(of: afterFirst) {
                        var afterReply = afterFirst
                        XCTAssertTrue(afterReply.makeMove(at: reply))
                        let winning = Set(wins(for: player, in: position.playing(first).playing(reply)))
                        XCTAssertFalse(winning.isEmpty)
                        for cell in TicTacToeSolver.emptyCells(of: afterReply) {
                            let verdict = PuzzleRules.judge(move: cell, on: afterReply, puzzle: puzzle, playerMovesSoFar: 1)
                            XCTAssertEqual(verdict == .solved, winning.contains(cell), "\(puzzle.id) \(first),\(reply),\(cell)")
                        }
                    }
                }
                // The second answer wins after at least one reply to the first.
                let afterAnswer = position.playing(puzzle.solution[0])
                XCTAssertTrue(afterAnswer.empty.contains { reply in
                    wins(for: player, in: afterAnswer.playing(reply)).contains(puzzle.solution[1])
                }, "\(puzzle.id) second answer never wins")
            }

            // The hint highlights a cell that the judge accepts.
            if let hint = puzzle.firstMove {
                let verdict = PuzzleRules.judge(move: hint, on: board, puzzle: puzzle, playerMovesSoFar: 0)
                XCTAssertNotEqual(verdict, .incorrect, "\(puzzle.id) hint is a wrong move")
            }

            // Nobody but the puzzle's player earns credit.
            let wrongSide = board.settingCurrentPlayer(player.opponent)
            for cell in position.empty {
                XCTAssertEqual(PuzzleRules.judge(move: cell, on: wrongSide, puzzle: puzzle, playerMovesSoFar: 0), .incorrect)
            }
        }
    }
}

private extension PuzzleDay {
    /// The day `days` after this one.
    func adding(days: Int) -> PuzzleDay {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = TimeZone(identifier: "UTC")!
        let start = calendar.date(from: DateComponents(year: year, month: month, day: day, hour: 12))!
        return PuzzleDay(calendar.date(byAdding: .day, value: days, to: start)!, in: calendar.timeZone)
    }
}
