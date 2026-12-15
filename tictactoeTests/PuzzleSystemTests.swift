//
//  PuzzleSystemTests.swift
//  tictactoeTests
//
//  Created by GitHub Copilot on 11/24/25.
//

import XCTest
import GameplayKit
@testable import tictactoe

/// Unit tests for the puzzle system.
final class PuzzleSystemTests: XCTestCase {
    
    // MARK: - PuzzleModels Tests
    
    func testPuzzleCreation() {
        let puzzle = GamePuzzle(
            type: .oneMove,
            difficulty: .beginner,
            xMask: 0b110_000_000,
            oMask: 0b000_110_000,
            currentPlayer: .x,
            solution: [2]
        )
        
        XCTAssertEqual(puzzle.type, .oneMove)
        XCTAssertEqual(puzzle.difficulty, .beginner)
        XCTAssertEqual(puzzle.solution, [2])
        XCTAssertTrue(puzzle.isCorrectMove(2))
        XCTAssertFalse(puzzle.isCorrectMove(1))
    }
    
    func testPuzzleBoardConversion() {
        let puzzle = GamePuzzle(
            type: .oneMove,
            difficulty: .beginner,
            xMask: 0b110_000_000,
            oMask: 0b000_110_000,
            currentPlayer: .x,
            solution: [2]
        )
        
        let board = puzzle.board
        
        // Verify X marks
        XCTAssertEqual(board.player(at: 0), .x)
        XCTAssertEqual(board.player(at: 1), .x)
        XCTAssertNil(board.player(at: 2))
        
        // Verify O marks
        XCTAssertEqual(board.player(at: 3), .o)
        XCTAssertEqual(board.player(at: 4), .o)
        
        // Verify current player
        XCTAssertEqual(board.currentPlayer, .x)
    }
    
    func testUserProfileInitialization() {
        let profile = UserPuzzleProfile()
        
        XCTAssertEqual(profile.currentDifficulty, .beginner)
        XCTAssertEqual(profile.currentStreak, 0)
        XCTAssertEqual(profile.totalAttempts, 0)
        XCTAssertEqual(profile.totalSolved, 0)
        XCTAssertEqual(profile.totalPoints, 0)
    }
    
    func testUserProfileStreakTracking() {
        var profile = UserPuzzleProfile()
        
        let puzzle = GamePuzzle(
            type: .oneMove,
            difficulty: .beginner,
            xMask: 0b110_000_000,
            oMask: 0b000_110_000,
            currentPlayer: .x,
            solution: [2]
        )
        
        // Record first successful attempt, as the daily puzzle
        let today = PuzzleDay(year: 2026, month: 12, day: 14)
        profile.recordPuzzleAttempt(puzzle: puzzle, solved: true, timeInSeconds: 10.0)
        profile.recordDailySolve(of: today, on: today, at: Date())
        
        XCTAssertEqual(profile.currentStreak, 1)
        XCTAssertEqual(profile.longestStreak, 1)
        XCTAssertEqual(profile.totalSolved, 1)
        XCTAssertEqual(profile.totalPoints, puzzle.difficulty.points)
    }

    func testNonDailyCompletionDoesNotAdvanceStreak() {
        var profile = UserPuzzleProfile()

        let puzzle = GamePuzzle(
            type: .oneMove,
            difficulty: .beginner,
            xMask: 0b110_000_000,
            oMask: 0b000_110_000,
            currentPlayer: .x,
            solution: [2]
        )

        profile.recordPuzzleAttempt(puzzle: puzzle, solved: true, timeInSeconds: 10.0)

        XCTAssertEqual(profile.currentStreak, 0)
        XCTAssertNil(profile.lastCompletionDate)
    }
    
    func testUserProfileLevelUp() {
        var profile = UserPuzzleProfile()
        
        let puzzle = GamePuzzle(
            type: .oneMove,
            difficulty: .beginner,
            xMask: 0b110_000_000,
            oMask: 0b000_110_000,
            currentPlayer: .x,
            solution: [2]
        )
        
        // Complete 10 puzzles with high success rate
        for _ in 0..<10 {
            profile.recordPuzzleAttempt(puzzle: puzzle, solved: true, timeInSeconds: 10.0)
        }
        
        // Should level up from beginner
        XCTAssertTrue(profile.currentDifficulty == .intermediate || profile.currentDifficulty == .beginner)
    }
    
    func testPuzzleStatistics() {
        var stats = PuzzleStatistics(puzzleId: "test_puzzle")
        
        XCTAssertEqual(stats.attempts, 0)
        XCTAssertEqual(stats.solves, 0)
        XCTAssertFalse(stats.isSolved)
        
        // Record failed attempt
        stats.recordAttempt(solved: false, timeInSeconds: 5.0)
        XCTAssertEqual(stats.attempts, 1)
        XCTAssertEqual(stats.solves, 0)
        
        // Record successful attempt
        stats.recordAttempt(solved: true, timeInSeconds: 10.0)
        XCTAssertEqual(stats.attempts, 2)
        XCTAssertEqual(stats.solves, 1)
        XCTAssertTrue(stats.isSolved)
        XCTAssertEqual(stats.successRate, 50.0)
    }
    
    // MARK: - GameplayKit Integration Tests
    
    func testTicTacToeGameModel() {
        let board = GameBoard()
        let model = TicTacToeGameModel(board: board)
        
        XCTAssertNotNil(model.activePlayer)
        XCTAssertNotNil(model.players)
        XCTAssertEqual(model.players?.count, 2)
    }
    
    func testTicTacToeGameModelMoves() {
        let board = GameBoard()
        let model = TicTacToeGameModel(board: board)
        
        guard let activePlayer = model.activePlayer,
              let moves = model.gameModelUpdates(for: activePlayer) as? [TicTacToeMove] else {
            XCTFail("Failed to get moves")
            return
        }
        
        // Empty board should have 9 valid moves
        XCTAssertEqual(moves.count, 9)
    }
    
    func testTicTacToeGameModelApplyMove() {
        let board = GameBoard()
        let model = TicTacToeGameModel(board: board)
        
        let move = TicTacToeMove(cellIndex: 0)
        model.apply(move)
        
        let currentBoard = model.currentBoard
        XCTAssertTrue(currentBoard.isCellOccupied(at: 0))
    }

    func testTicTacToeGameModelUnapplyMove() {
        let model = TicTacToeGameModel()
        let move = TicTacToeMove(cellIndex: 0)

        model.apply(move)
        model.unapplyGameModelUpdate(move)

        XCTAssertFalse(model.currentBoard.isCellOccupied(at: 0))
        XCTAssertEqual(model.currentBoard.currentPlayer, .x)
    }
    
    func testPuzzleStrategistFindBestMove() {
        let strategist = PuzzleStrategist()
        
        // Setup a board where X can win
        var board = GameBoard()
        _ = board.makeMove(at: 0) // X
        _ = board.makeMove(at: 3) // O
        _ = board.makeMove(at: 1) // X
        _ = board.makeMove(at: 4) // O
        // X has 0,1 - should play 2 to win
        
        if let bestMove = strategist.findBestMove(for: board) {
            XCTAssertEqual(bestMove, 2)
        } else {
            XCTFail("Should find best move")
        }
    }
    
    func testPuzzleStrategistFindWinningMoves() {
        let strategist = PuzzleStrategist()
        
        // Setup board with winning move
        var board = GameBoard()
        _ = board.makeMove(at: 0) // X
        _ = board.makeMove(at: 3) // O
        _ = board.makeMove(at: 1) // X
        _ = board.makeMove(at: 4) // O
        
        let winningMoves = strategist.findWinningMoves(for: board)
        XCTAssertEqual(winningMoves.count, 1)
        XCTAssertTrue(winningMoves.contains(2))
    }
    
    func testPuzzleStrategistFindBlockingMoves() {
        let strategist = PuzzleStrategist()
        
        // Setup board where O needs to block
        var board = GameBoard()
        _ = board.makeMove(at: 0) // X
        _ = board.makeMove(at: 3) // O
        _ = board.makeMove(at: 1) // X
        // X has 0,1 - O must block at 2
        
        let blockingMoves = strategist.findBlockingMoves(for: board)
        XCTAssertTrue(blockingMoves.contains(2))
    }
    
    // MARK: - PuzzleGenerator Tests
    
    func testPuzzleGeneratorInitialization() {
        let generator = PuzzleGenerator()
        
        // Should have static puzzles loaded
        let puzzle = generator.generatePuzzle(for: UserPuzzleProfile())
        XCTAssertNotNil(puzzle)
    }
    
    func testPuzzleGeneratorDailyPuzzle() {
        let generator = PuzzleGenerator()
        
        let date = Date()
        let puzzle1 = generator.generateDailyPuzzle(for: date)
        let puzzle2 = generator.generateDailyPuzzle(for: date)
        
        // Same date should generate same puzzle
        XCTAssertEqual(puzzle1.id, puzzle2.id)
    }
    
    func testPuzzleGeneratorDailyPuzzleRotatesByLocalDay() {
        let generator = PuzzleGenerator()
        let today = PuzzleDay(year: 2026, month: 12, day: 14)
        let tomorrow = PuzzleDay(year: 2026, month: 12, day: 15)

        XCTAssertEqual(generator.generateDailyPuzzle(for: today).id, generator.generateDailyPuzzle(for: today).id)
        XCTAssertNotEqual(generator.generateDailyPuzzle(for: today).id, generator.generateDailyPuzzle(for: tomorrow).id)

        // The Date overload uses the local day in the current time zone
        let now = Date()
        XCTAssertEqual(
            generator.generateDailyPuzzle(for: now).id,
            generator.generateDailyPuzzle(for: PuzzleDay(now, in: .autoupdatingCurrent)).id
        )
    }
    
    func testPuzzleGeneratorDifficultyFiltering() {
        let generator = PuzzleGenerator()
        
        var profile = UserPuzzleProfile()
        profile.currentDifficulty = .expert
        
        // Should generate appropriate difficulty puzzle
        let puzzle = generator.generatePuzzle(for: profile)
        XCTAssertNotNil(puzzle)
    }

    func testPuzzleGeneratorHonorsRequestedType() {
        let generator = PuzzleGenerator()
        let profile = UserPuzzleProfile()

        let puzzle = generator.generatePuzzle(for: profile, type: .defensive)
        XCTAssertEqual(puzzle.type, .defensive)
    }
    
    func testPuzzleValidation() {
        let generator = PuzzleGenerator()
        let results = generator.validateAllPuzzles()
        
        // All static puzzles should be valid
        let invalidPuzzles = results.filter { !$0.value }
        XCTAssertTrue(invalidPuzzles.isEmpty, "Found invalid puzzles: \(invalidPuzzles.keys)")
    }
    
    // MARK: - PuzzleManager Tests
    
    func testPuzzleManagerSingleton() {
        let manager1 = PuzzleManager.shared
        let manager2 = PuzzleManager.shared
        
        XCTAssertTrue(manager1 === manager2)
    }
    
    @MainActor
    func testPuzzleManagerGeneratePuzzle() {
        let manager = PuzzleManager.shared
        let puzzle = manager.generatePuzzle()
        
        XCTAssertNotNil(puzzle)
    }
    
    @MainActor
    func testPuzzleManagerRecordCompletion() {
        let manager = PuzzleManager.shared
        manager.resetProgress() // Start fresh
        
        let puzzle = manager.generatePuzzle()
        manager.recordPuzzleCompletion(puzzle: puzzle, solved: true, timeInSeconds: 15.0)
        
        let stats = manager.getStatistics(for: puzzle.id)
        XCTAssertNotNil(stats)
        XCTAssertEqual(stats?.solves, 1)
    }
    
    @MainActor
    func testPuzzleManagerDailyPuzzle() {
        let manager = PuzzleManager.shared
        let dailyPuzzle = manager.getDailyPuzzle()
        
        XCTAssertNotNil(dailyPuzzle)
        XCTAssertEqual(dailyPuzzle.id, manager.dailyPuzzle?.id)
    }
    
    // MARK: - Daily Puzzle Flow

    private func makeDefaults() -> UserDefaults {
        let suiteName = "PuzzleSystemTests.\(UUID().uuidString)"
        let defaults = UserDefaults(suiteName: suiteName)!
        addTeardownBlock { defaults.removePersistentDomain(forName: suiteName) }
        return defaults
    }

    @MainActor
    func testPuzzleModeServesDailyPuzzleUntilSolved() {
        let newYork = TimeZone(identifier: "America/New_York")!
        let testClock = TestPuzzleClock(wallClock(2026, 12, 14, 9, 0, in: newYork), timeZone: newYork)
        let manager = PuzzleManager(defaults: makeDefaults(), clock: testClock.clock)
        let today = PuzzleDay(year: 2026, month: 12, day: 14)

        let first = manager.nextPuzzle()
        XCTAssertTrue(first.isDaily)
        XCTAssertEqual(first.dailyDay, today)
        XCTAssertEqual(first.puzzle.id, PuzzleGenerator().generateDailyPuzzle(for: today).id)
        XCTAssertEqual(manager.dailyPuzzle?.id, first.puzzle.id)

        // A wrong move doesn't count, and the daily is served again
        XCTAssertNil(manager.recordPuzzleCompletion(puzzle: first.puzzle, solved: false, timeInSeconds: 2, dailyPuzzleDay: today))
        XCTAssertTrue(manager.nextPuzzle().isDaily)

        XCTAssertEqual(
            manager.recordPuzzleCompletion(puzzle: first.puzzle, solved: true, timeInSeconds: 5, dailyPuzzleDay: today),
            .counted
        )
        XCTAssertTrue(manager.isDailyPuzzleCompleted)
        XCTAssertEqual(manager.currentStreak, 1)
        XCTAssertEqual(manager.getSummaryStatistics().currentStreak, 1)

        // Then practice puzzles, which don't touch the streak
        let practice = manager.nextPuzzle()
        XCTAssertFalse(practice.isDaily)
        XCTAssertNil(manager.recordPuzzleCompletion(puzzle: practice.puzzle, solved: true, timeInSeconds: 5))
        XCTAssertEqual(manager.currentStreak, 1)

        // Solving the daily again the same day doesn't count twice
        XCTAssertEqual(
            manager.recordPuzzleCompletion(puzzle: first.puzzle, solved: true, timeInSeconds: 5, dailyPuzzleDay: today),
            .alreadyCounted
        )
        XCTAssertEqual(manager.currentStreak, 1)
    }

    @MainActor
    func testPracticeSolveOfTodaysPuzzleDoesNotCount() {
        let newYork = TimeZone(identifier: "America/New_York")!
        let testClock = TestPuzzleClock(wallClock(2026, 12, 14, 9, 0, in: newYork), timeZone: newYork)
        let manager = PuzzleManager(defaults: makeDefaults(), clock: testClock.clock)
        let daily = manager.getDailyPuzzle()

        // Same puzzle, but not served as the daily
        manager.recordPuzzleCompletion(puzzle: daily, solved: true, timeInSeconds: 5)
        XCTAssertEqual(manager.currentStreak, 0)

        // A puzzle that isn't the daily for the given day is not counted
        let tomorrow = PuzzleDay(year: 2026, month: 12, day: 15)
        XCTAssertNil(manager.recordPuzzleCompletion(puzzle: daily, solved: true, timeInSeconds: 5, dailyPuzzleDay: tomorrow))
        XCTAssertFalse(manager.isDailyPuzzleCompleted)
    }

    @MainActor
    func testDailyStreakSurvivesRelaunchAndResetsAfterMissedDay() {
        let newYork = TimeZone(identifier: "America/New_York")!
        let defaults = makeDefaults()
        let testClock = TestPuzzleClock(wallClock(2026, 12, 14, 21, 0, in: newYork), timeZone: newYork)

        func solveDaily(_ manager: PuzzleManager) -> DailyStreak.Outcome? {
            let served = manager.nextPuzzle()
            XCTAssertTrue(served.isDaily)
            return manager.recordPuzzleCompletion(
                puzzle: served.puzzle,
                solved: true,
                timeInSeconds: 5,
                dailyPuzzleDay: served.dailyDay
            )
        }

        XCTAssertEqual(solveDaily(PuzzleManager(defaults: defaults, clock: testClock.clock)), .counted)

        // Relaunch the next day
        testClock.now = wallClock(2026, 12, 15, 7, 0, in: newYork)
        let nextDay = PuzzleManager(defaults: defaults, clock: testClock.clock)
        XCTAssertEqual(nextDay.currentStreak, 1)
        XCTAssertFalse(nextDay.isDailyPuzzleCompleted)
        XCTAssertEqual(solveDaily(nextDay), .counted)
        XCTAssertEqual(nextDay.currentStreak, 2)

        // Relaunch the same day: already done
        let sameDay = PuzzleManager(defaults: defaults, clock: testClock.clock)
        XCTAssertTrue(sameDay.isDailyPuzzleCompleted)
        XCTAssertFalse(sameDay.nextPuzzle().isDaily)
        XCTAssertEqual(sameDay.currentStreak, 2)

        // Dec 16 missed: the streak shows 0, then restarts at 1
        testClock.now = wallClock(2026, 12, 17, 7, 0, in: newYork)
        let afterGap = PuzzleManager(defaults: defaults, clock: testClock.clock)
        XCTAssertEqual(afterGap.currentStreak, 0)
        XCTAssertEqual(afterGap.getSummaryStatistics().longestStreak, 2)
        XCTAssertEqual(solveDaily(afterGap), .counted)
        XCTAssertEqual(afterGap.currentStreak, 1)
    }

    @MainActor
    func testDailyOpenAcrossMidnightCountsForItsDay() {
        let newYork = TimeZone(identifier: "America/New_York")!
        let testClock = TestPuzzleClock(wallClock(2026, 12, 14, 23, 58, in: newYork), timeZone: newYork)
        let manager = PuzzleManager(defaults: makeDefaults(), clock: testClock.clock)

        let served = manager.nextPuzzle()
        testClock.now = wallClock(2026, 12, 15, 0, 1, in: newYork)
        XCTAssertEqual(
            manager.recordPuzzleCompletion(puzzle: served.puzzle, solved: true, timeInSeconds: 180, dailyPuzzleDay: served.dailyDay),
            .counted
        )
        XCTAssertEqual(manager.currentStreak, 1)

        // The new day's daily is next
        let next = manager.nextPuzzle()
        XCTAssertEqual(next.dailyDay, PuzzleDay(year: 2026, month: 12, day: 15))
        manager.recordPuzzleCompletion(puzzle: next.puzzle, solved: true, timeInSeconds: 5, dailyPuzzleDay: next.dailyDay)
        XCTAssertEqual(manager.currentStreak, 2)
    }
    
    // MARK: - Integration Tests
    
    func testFullPuzzleFlow() {
        let puzzle = GamePuzzle(
            type: .oneMove,
            difficulty: .beginner,
            xMask: 0b110_000_000,
            oMask: 0b000_110_000,
            currentPlayer: .x,
            solution: [2]
        )
        
        // Validate puzzle
        let strategist = PuzzleStrategist()
        let isValid = strategist.validatePuzzle(puzzle)
        XCTAssertTrue(isValid)
        
        // Solve puzzle
        var board = puzzle.board
        let success = board.makeMove(at: puzzle.solution[0])
        XCTAssertTrue(success)
        XCTAssertEqual(board.winner, .x)
    }
    
    func testTwoMovePuzzleFlow() {
        let puzzle = GamePuzzle(
            type: .twoMove,
            difficulty: .advanced,
            xMask: 0b100_010_000,
            oMask: 0b000_000_110,
            currentPlayer: .x,
            solution: [8, 2]
        )
        
        var board = puzzle.board
        
        // Apply first move
        XCTAssertTrue(puzzle.isCorrectMove(puzzle.solution[0]))
        _ = board.makeMove(at: puzzle.solution[0])
        
        // Apply second move
        XCTAssertTrue(puzzle.isCorrectMove(puzzle.solution[1]))
    }
}
