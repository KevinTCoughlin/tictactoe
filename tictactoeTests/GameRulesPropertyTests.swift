//
//  GameRulesPropertyTests.swift
//  tictactoeTests
//
//  Exhaustive and randomized checks of the game rules, the offline AI, the
//  daily streak and saved profiles, each against an oracle written here
//  rather than taken from the app code.
//

import XCTest
@testable import tictactoe

/// A small seeded generator (SplitMix64), so randomized tests replay exactly.
struct SeededGenerator: RandomNumberGenerator {
    private var state: UInt64

    init(seed: UInt64) {
        state = seed
    }

    mutating func next() -> UInt64 {
        state &+= 0x9E37_79B9_7F4A_7C15
        var value = state
        value = (value ^ (value >> 30)) &* 0xBF58_476D_1CE4_E5B9
        value = (value ^ (value >> 27)) &* 0x94D0_49BB_1331_11EB
        return value ^ (value >> 31)
    }
}

/// A position as nine cells, with its own win and draw rules.
struct OraclePosition: Hashable {
    var cells: [Player?] = Array(repeating: nil, count: 9)
    var toMove: Player = .x
    var moves: [Int] = []

    static let lines: [[Int]] = {
        var lines: [[Int]] = []
        for index in 0..<3 {
            lines.append([index * 3, index * 3 + 1, index * 3 + 2])
            lines.append([index, index + 3, index + 6])
        }
        lines.append([0, 4, 8])
        lines.append([2, 4, 6])
        return lines
    }()

    var winner: Player? {
        for line in Self.lines {
            if let first = cells[line[0]], cells[line[1]] == first, cells[line[2]] == first {
                return first
            }
        }
        return nil
    }

    var isFull: Bool { !cells.contains(nil) }

    var isOver: Bool { winner != nil || isFull }

    var empty: [Int] { (0..<9).filter { cells[$0] == nil } }

    func playing(_ cell: Int) -> OraclePosition {
        var next = self
        next.cells[cell] = toMove
        next.toMove = toMove == .x ? .o : .x
        next.moves.append(cell)
        return next
    }

    static func == (lhs: OraclePosition, rhs: OraclePosition) -> Bool {
        lhs.cells == rhs.cells
    }

    func hash(into hasher: inout Hasher) {
        hasher.combine(cells)
    }

    /// Every position that can occur in a game, from the empty board, with
    /// play stopping at a win or a full board.
    static func allReachable() -> [OraclePosition] {
        var seen: Set<OraclePosition> = []
        var order: [OraclePosition] = []
        var stack = [OraclePosition()]
        while let position = stack.popLast() {
            guard seen.insert(position).inserted else { continue }
            order.append(position)
            if !position.isOver {
                stack.append(contentsOf: position.empty.map(position.playing))
            }
        }
        return order
    }

    /// The result with best play for the side to move: 1 win, 0 draw, -1 loss.
    static func value(_ position: OraclePosition, memo: inout [OraclePosition: Int]) -> Int {
        if let known = memo[position] { return known }
        let result: Int
        if position.winner != nil {
            result = -1 // The side that just moved completed a line.
        } else if position.isFull {
            result = 0
        } else {
            result = position.empty.map { -value(position.playing($0), memo: &memo) }.max() ?? 0
        }
        memo[position] = result
        return result
    }
}

final class GameRulesPropertyTests: XCTestCase {

    // MARK: - Board rules

    /// Replays the oracle's moves on a `GameBoard`.
    @MainActor
    private func board(for position: OraclePosition) -> GameBoard? {
        var board = GameBoard()
        for move in position.moves where !board.makeMove(at: move) {
            return nil
        }
        return board
    }

    @MainActor
    func testWinAndDrawDetectionOnEveryLegalPosition() {
        let positions = OraclePosition.allReachable()
        XCTAssertEqual(positions.count, 5_478)

        var xWins = 0, oWins = 0, draws = 0
        for position in positions {
            guard let board = board(for: position) else {
                return XCTFail("A legal move was refused on the way to \(position.cells)")
            }
            XCTAssertEqual(board.winner, position.winner, "\(board)")
            XCTAssertEqual(board.isDraw, position.isFull && position.winner == nil, "\(board)")
            XCTAssertEqual(board.isGameOver, position.isOver, "\(board)")
            XCTAssertEqual(board.moveCount, position.moves.count)
            XCTAssertEqual(board.currentPlayer, position.toMove)
            XCTAssertEqual(board.winningLine == nil, position.winner == nil)
            for cell in 0..<9 {
                XCTAssertEqual(board.player(at: cell), position.cells[cell])
            }

            // Occupied cells, out-of-range cells and finished games refuse a move.
            for cell in [-1, 9, Int.min, Int.max] + (0..<9).filter({ position.cells[$0] != nil }) {
                var copy = board
                XCTAssertFalse(copy.makeMove(at: cell))
                XCTAssertTrue(copy.hasSamePosition(as: board))
            }
            if position.isOver {
                for cell in position.empty {
                    var copy = board
                    XCTAssertFalse(copy.makeMove(at: cell), "move after the game ended")
                }
            }

            switch position.winner {
            case .x?: xWins += 1
            case .o?: oWins += 1
            case nil where position.isFull: draws += 1
            case nil: break
            }
        }
        // The well-known counts of finished positions.
        XCTAssertEqual(xWins, 626)
        XCTAssertEqual(oWins, 316)
        XCTAssertEqual(draws, 16)
    }

    // MARK: - Offline AI

    /// Every move the solver calls optimal keeps the best result with perfect play.
    @MainActor
    func testSolverMovesKeepTheBestResultEverywhere() {
        var memo: [OraclePosition: Int] = [:]
        for position in OraclePosition.allReachable() where !position.isOver {
            guard let board = board(for: position) else { return XCTFail("unreachable") }
            let best = OraclePosition.value(position, memo: &memo)
            let moves = TicTacToeSolver.optimalMoves(for: board)
            XCTAssertFalse(moves.isEmpty)
            for move in moves {
                let after = -OraclePosition.value(position.playing(move), memo: &memo)
                XCTAssertEqual(after, best, "\(board) move \(move)")
            }
            XCTAssertEqual(
                TicTacToeSolver.score(of: board).signum(),
                best,
                "\(board)"
            )
        }
    }

    /// The hard AI never loses, playing either side, against every line of
    /// human play and every move the AI may choose.
    @MainActor
    func testHardAINeverLosesFromEitherSide() {
        for aiSide in [Player.x, Player.o] {
            var finished = 0
            var losses = 0

            func play(_ board: GameBoard) {
                if board.isGameOver {
                    finished += 1
                    if let winner = board.winner, winner != aiSide { losses += 1 }
                    return
                }
                let moves = board.currentPlayer == aiSide
                    ? TicTacToeSolver.optimalMoves(for: board)
                    : TicTacToeSolver.emptyCells(of: board)
                for move in moves {
                    var next = board
                    XCTAssertTrue(next.makeMove(at: move))
                    play(next)
                }
            }

            play(GameBoard())
            XCTAssertGreaterThan(finished, 0)
            XCTAssertEqual(losses, 0, "hard AI as \(aiSide.symbol) lost")
        }
    }

    /// On every reachable position each strength picks an empty cell, and on
    /// a finished board it picks nothing.
    @MainActor
    func testEveryAIMoveIsLegalOnEveryPosition() {
        let strengths: [TicTacToeSolver.Strength] = [
            .casual, .strong(blunderChance: 0.2), .strong(blunderChance: 1), .perfect
        ]
        var generator = SeededGenerator(seed: 0x7A11)
        for position in OraclePosition.allReachable() {
            guard let board = board(for: position) else { return XCTFail("unreachable") }
            for strength in strengths {
                for _ in 0..<3 {
                    let move = TicTacToeSolver.move(for: board, strength: strength, using: &generator)
                    if position.isOver {
                        XCTAssertNil(move)
                    } else if let move {
                        XCTAssertTrue(position.empty.contains(move), "\(board) \(strength) chose \(move)")
                    } else {
                        XCTFail("no move on an open board \(board)")
                    }
                }
            }
        }
    }

    // MARK: - Daily streak

    private static let zones: [TimeZone] = [
        "America/New_York", "America/Los_Angeles", "Europe/London", "Australia/Lord_Howe",
        "Pacific/Kiritimati", "Pacific/Pago_Pago", "Asia/Kathmandu", "America/Santiago",
        "America/St_Johns", "UTC"
    ].compactMap(TimeZone.init(identifier:))

    /// A user who opens and solves dailies at random times, travels between
    /// time zones and sometimes sets the clock back, checked against a model
    /// that keeps the set of days counted.
    @MainActor
    func testStreakMatchesACalendarModelAcrossZonesAndClockChanges() throws {
        var generator = SeededGenerator(seed: 0xDA11)
        for run in 0..<200 {
            let suite = "GameRulesPropertyTests.streak.\(run)"
            let defaults = try XCTUnwrap(UserDefaults(suiteName: suite))
            defaults.removePersistentDomain(forName: suite)
            defer { defaults.removePersistentDomain(forName: suite) }

            let start = Date(timeIntervalSince1970: 1_735_000_000 + Double.random(in: 0..<60_000_000, using: &generator))
            let test = TestPuzzleClock(start, timeZone: Self.zones[0])
            var manager = PuzzleManager(defaults: defaults, clock: test.clock)
            var served: ServedPuzzle?
            var counted: Set<PuzzleDay> = []
            var last: PuzzleDay?
            var longest = 0

            func modelRun(endingOn day: PuzzleDay) -> Int {
                var length = 0
                var cursor = day.dayNumber
                while counted.contains(where: { $0.dayNumber == cursor }) {
                    length += 1
                    cursor -= 1
                }
                return length
            }

            for _ in 0..<60 {
                switch Int.random(in: 0..<100, using: &generator) {
                case 0..<45:
                    // Time passes: minutes to a few days.
                    test.now += Double.random(in: 60...(3 * 86_400), using: &generator)
                case 45..<52:
                    test.timeZone = Self.zones.randomElement(using: &generator) ?? test.timeZone
                case 52..<55:
                    test.now -= Double.random(in: 60...(2 * 86_400), using: &generator)
                case 55..<60:
                    // Relaunch: a new manager reads the saved profile.
                    manager = PuzzleManager(defaults: defaults, clock: test.clock)
                case 60..<80:
                    let next = manager.nextPuzzle()
                    served = next
                    let today = test.clock.today
                    let owed = last.map { $0 < today } ?? true
                    XCTAssertEqual(next.isDaily, owed, "daily served on \(today), last \(String(describing: last))")
                    if let day = next.dailyDay {
                        XCTAssertEqual(day, today)
                    }
                default:
                    guard let puzzle = served else { continue }
                    let today = test.clock.today
                    let outcome = manager.recordPuzzleCompletion(
                        puzzle: puzzle.puzzle,
                        solved: true,
                        timeInSeconds: 5,
                        dailyPuzzleDay: puzzle.dailyDay
                    )
                    if let day = puzzle.dailyDay {
                        let late = today.dayNumber - day.dayNumber
                        let expected: DailyStreak.Outcome
                        if late < 0 {
                            expected = .clockBehind
                        } else if late > 1 {
                            expected = .tooLate
                        } else if let last, last == day {
                            expected = .alreadyCounted
                        } else if let last, day < last {
                            expected = .clockBehind
                        } else {
                            expected = .counted
                        }
                        XCTAssertEqual(outcome, expected, "solve of \(day) on \(today)")
                        if expected == .counted {
                            counted.insert(day)
                            last = day
                            longest = max(longest, modelRun(endingOn: day))
                        }
                    } else {
                        XCTAssertNil(outcome)
                    }
                    served = nil
                }

                let today = test.clock.today
                let expected = last.map { today.dayNumber - $0.dayNumber <= 1 ? modelRun(endingOn: $0) : 0 } ?? 0
                XCTAssertEqual(manager.currentStreak, expected, "streak on \(today), last \(String(describing: last))")
                XCTAssertEqual(manager.userProfile.longestStreak, longest)
                XCTAssertEqual(manager.isDailyPuzzleCompleted, last.map { $0 >= today } ?? false)
            }
        }
    }

    /// The "remind me later" streak reminder must fire before the streak is
    /// lost at local midnight, in every zone and across DST changes.
    func testStreakReminderFiresBeforeLocalMidnight() {
        var generator = SeededGenerator(seed: 0x5EED)
        for _ in 0..<20_000 {
            let now = Date(timeIntervalSince1970: 1_700_000_000 + Double.random(in: 0..<200_000_000, using: &generator))
            let zone = Self.zones.randomElement(using: &generator) ?? .current
            let clock = PuzzleClock(now: { now }, timeZone: { zone })
            let delay = Double.random(in: 60...(24 * 3_600), using: &generator)

            guard let wait = clock.streakReminderDelay(preferred: delay) else {
                // Only skipped in the last hour or so of the day.
                var calendar = Calendar(identifier: .gregorian)
                calendar.timeZone = zone
                let hour = calendar.component(.hour, from: now)
                XCTAssertGreaterThanOrEqual(hour, 22, "\(now) in \(zone.identifier)")
                continue
            }
            XCTAssertGreaterThanOrEqual(wait, 60)
            XCTAssertLessThanOrEqual(wait, delay)
            XCTAssertEqual(
                clock.day(of: now.addingTimeInterval(wait)),
                clock.today,
                "reminder after \(wait)s from \(now) in \(zone.identifier) lands on another day"
            )
        }
    }

    // MARK: - Saved profile

    @MainActor
    func testProfileSurvivesARoundTripAfterRandomPlay() throws {
        var generator = SeededGenerator(seed: 0x5A7E)
        let library = PuzzleGenerator()
        for _ in 0..<300 {
            var profile = UserPuzzleProfile()
            let utc = TimeZone(identifier: "UTC")!
            var noon = Date(timeIntervalSince1970: 1_767_268_800) // 2026-01-01 12:00 UTC
            for _ in 0..<Int.random(in: 0..<80, using: &generator) {
                let day = PuzzleDay(noon, in: utc)
                let puzzle = library.generateDailyPuzzle(for: day)
                profile.recordPuzzleAttempt(
                    puzzle: puzzle,
                    solved: Bool.random(using: &generator),
                    timeInSeconds: Double.random(in: 0..<120, using: &generator)
                )
                if Bool.random(using: &generator) {
                    profile.recordDailySolve(of: day, on: day, at: Date())
                }
                noon += 86_400 * Double(Int.random(in: 1...3, using: &generator))
            }

            let data = try JSONEncoder().encode(profile)
            let decoded = try JSONDecoder().decode(UserPuzzleProfile.self, from: data)
            XCTAssertEqual(decoded.currentDifficulty, profile.currentDifficulty)
            XCTAssertEqual(decoded.totalAttempts, profile.totalAttempts)
            XCTAssertEqual(decoded.totalSolved, profile.totalSolved)
            XCTAssertEqual(decoded.totalPoints, profile.totalPoints)
            XCTAssertEqual(decoded.attemptsAtCurrentLevel, profile.attemptsAtCurrentLevel)
            XCTAssertEqual(decoded.solvedAtCurrentLevel, profile.solvedAtCurrentLevel)
            XCTAssertEqual(decoded.dailyStreak, profile.dailyStreak)
            XCTAssertEqual(decoded.longestStreak, profile.longestStreak)
            XCTAssertEqual(decoded.typePreferences, profile.typePreferences)
            XCTAssertEqual(decoded.averageSolveTimes, profile.averageSolveTimes)
            XCTAssertEqual(decoded.puzzleStats.count, profile.puzzleStats.count)
            XCTAssertEqual(try JSONEncoder().encode(decoded).count, data.count)
        }
    }

    /// A saved day far outside the calendar used to overflow the day
    /// arithmetic and crash every launch. It is now rejected like any other
    /// damaged save.
    @MainActor
    func testSavedDayOutsideTheCalendarIsRejected() throws {
        for (year, month, day) in [(Int.max, 6, 1), (Int.min, 6, 1), (2026, 13, 1), (2026, 0, 1), (2026, 1, 0), (2026, 1, 32)] {
            let json = Data(#"{"year":\#(year),"month":\#(month),"day":\#(day)}"#.utf8)
            XCTAssertThrowsError(try JSONDecoder().decode(PuzzleDay.self, from: json), "\(year)-\(month)-\(day)")
        }
        let valid = Data(#"{"year":2026,"month":2,"day":28}"#.utf8)
        XCTAssertEqual(try JSONDecoder().decode(PuzzleDay.self, from: valid), PuzzleDay(year: 2026, month: 2, day: 28))

        let suite = "GameRulesPropertyTests.farDay"
        let defaults = try XCTUnwrap(UserDefaults(suiteName: suite))
        defer { defaults.removePersistentDomain(forName: suite) }
        var profile = UserPuzzleProfile()
        let solved = PuzzleDay(year: 2026, month: 3, day: 1)
        profile.recordDailySolve(of: solved, on: solved, at: Date())
        let saved = try XCTUnwrap(String(bytes: JSONEncoder().encode(profile), encoding: .utf8))
            .replacingOccurrences(of: "2026", with: "\(Int.max)")
        defaults.set(Data(saved.utf8), forKey: "puzzle_user_profile")

        let clock = PuzzleClock(now: { Date(timeIntervalSince1970: 1_772_000_000) }, timeZone: { TimeZone(identifier: "UTC")! })
        let manager = PuzzleManager(defaults: defaults, clock: clock)
        XCTAssertEqual(manager.currentStreak, 0)
        XCTAssertTrue(manager.nextPuzzle().isDaily)
    }

    /// A damaged save starts a fresh profile instead of crashing.
    @MainActor
    func testCorruptSavesLoadAFreshProfile() throws {
        let suite = "GameRulesPropertyTests.corrupt"
        let defaults = try XCTUnwrap(UserDefaults(suiteName: suite))
        defer { defaults.removePersistentDomain(forName: suite) }

        var profile = UserPuzzleProfile()
        profile.recordDailySolve(of: PuzzleDay(year: 2026, month: 3, day: 1), on: PuzzleDay(year: 2026, month: 3, day: 1), at: Date())
        let good = try JSONEncoder().encode(profile)

        var generator = SeededGenerator(seed: 0xBAD)
        var saves: [Data] = [Data(), Data("{}".utf8), Data("null".utf8), Data([0xFF, 0xFE, 0x00])]
        for _ in 0..<300 {
            var bytes = [UInt8](good)
            switch Int.random(in: 0..<3, using: &generator) {
            case 0:
                bytes = Array(bytes.prefix(Int.random(in: 0..<bytes.count, using: &generator)))
            case 1:
                for _ in 0..<Int.random(in: 1...4, using: &generator) {
                    bytes[Int.random(in: 0..<bytes.count, using: &generator)] = UInt8.random(in: 0...255, using: &generator)
                }
            default:
                bytes.insert(UInt8.random(in: 0...255, using: &generator), at: Int.random(in: 0...bytes.count, using: &generator))
            }
            saves.append(Data(bytes))
        }

        for save in saves {
            defaults.removePersistentDomain(forName: suite)
            defaults.set(save, forKey: "puzzle_user_profile")
            defaults.set(save, forKey: "puzzle_attempt_history")
            let clock = PuzzleClock(now: { Date(timeIntervalSince1970: 1_772_000_000) }, timeZone: { TimeZone(identifier: "UTC")! })
            let manager = PuzzleManager(defaults: defaults, clock: clock)
            let streak = manager.currentStreak
            XCTAssertGreaterThanOrEqual(streak, 0)
            XCTAssertGreaterThanOrEqual(manager.userProfile.totalAttempts, 0)
            _ = manager.nextPuzzle()
        }
    }
}
