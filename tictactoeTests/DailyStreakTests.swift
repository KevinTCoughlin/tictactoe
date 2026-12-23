//
//  DailyStreakTests.swift
//  tictactoeTests
//
//  Tests for the daily puzzle calendar-day rules and streak.
//

import XCTest
@testable import tictactoe

/// A clock whose time tests can move.
final class TestPuzzleClock: @unchecked Sendable {
    var now: Date
    var timeZone: TimeZone

    init(_ now: Date, timeZone: TimeZone) {
        self.now = now
        self.timeZone = timeZone
    }

    var clock: PuzzleClock {
        PuzzleClock(now: { self.now }, timeZone: { self.timeZone })
    }
}

/// A moment in `timeZone`, built from its wall-clock time.
func wallClock(
    _ year: Int, _ month: Int, _ day: Int,
    _ hour: Int = 12, _ minute: Int = 0,
    in timeZone: TimeZone
) -> Date {
    var calendar = Calendar(identifier: .gregorian)
    calendar.timeZone = timeZone
    let components = DateComponents(year: year, month: month, day: day, hour: hour, minute: minute)
    guard let date = calendar.date(from: components) else {
        fatalError("Invalid test date \(components)")
    }
    return date
}

final class DailyStreakTests: XCTestCase {

    private let newYork = TimeZone(identifier: "America/New_York")!
    private let tokyo = TimeZone(identifier: "Asia/Tokyo")!
    private let losAngeles = TimeZone(identifier: "America/Los_Angeles")!

    private func day(_ year: Int, _ month: Int, _ day: Int) -> PuzzleDay {
        PuzzleDay(year: year, month: month, day: day)
    }

    /// Records a daily solve made at `date`, for the puzzle served on the same local day.
    @discardableResult
    private func solve(_ streak: inout DailyStreak, at date: Date, in timeZone: TimeZone) -> DailyStreak.Outcome {
        let today = PuzzleDay(date, in: timeZone)
        return streak.recordSolve(of: today, on: today)
    }

    // MARK: - PuzzleDay

    func testPuzzleDayChangesAtLocalMidnight() {
        XCTAssertEqual(PuzzleDay(wallClock(2026, 12, 14, 23, 59, in: newYork), in: newYork), day(2026, 12, 14))
        XCTAssertEqual(PuzzleDay(wallClock(2026, 12, 15, 0, 0, in: newYork), in: newYork), day(2026, 12, 15))

        // The same moment is a different date in another time zone
        let lateEvening = wallClock(2026, 12, 14, 22, 0, in: newYork)
        XCTAssertEqual(PuzzleDay(lateEvening, in: tokyo), day(2026, 12, 15))
    }

    func testDayNumberMatchesFoundation() {
        var utcCalendar = Calendar(identifier: .gregorian)
        utcCalendar.timeZone = TimeZone(identifier: "UTC")!
        let epoch = Date(timeIntervalSince1970: 0)

        // Every 7th day from 1900 to 2100, covering leap years and century rules
        for offset in stride(from: -25_567, through: 47_482, by: 7) {
            let date = epoch.addingTimeInterval(TimeInterval(offset) * 86_400)
            let puzzleDay = PuzzleDay(date, in: utcCalendar.timeZone)
            let expected = utcCalendar.dateComponents([.day], from: epoch, to: date).day
            XCTAssertEqual(puzzleDay.dayNumber, expected, "\(puzzleDay)")
        }

        XCTAssertEqual(day(1970, 1, 1).dayNumber, 0)
        XCTAssertEqual(day(2024, 3, 1).days(since: day(2024, 2, 28)), 2)
        XCTAssertEqual(day(2025, 3, 1).days(since: day(2025, 2, 28)), 1)
        XCTAssertEqual(day(2027, 1, 1).days(since: day(2026, 12, 31)), 1)
    }

    func testDecodingRejectsImpossibleCalendarDates() {
        let decoder = JSONDecoder()
        for (year, month, day) in [(2026, 2, 29), (2026, 2, 31), (2026, 4, 31), (2100, 2, 29)] {
            let data = Data("{\"year\":\(year),\"month\":\(month),\"day\":\(day)}".utf8)
            XCTAssertThrowsError(try decoder.decode(PuzzleDay.self, from: data), "\(year)-\(month)-\(day)")
        }
        for (year, month, day) in [(2024, 2, 29), (2000, 2, 29), (2026, 1, 31), (2026, 4, 30)] {
            let data = Data("{\"year\":\(year),\"month\":\(month),\"day\":\(day)}".utf8)
            XCTAssertNoThrow(try decoder.decode(PuzzleDay.self, from: data), "\(year)-\(month)-\(day)")
        }
    }

    func testDailyPuzzleIndexIsDeterministicPerDate() {
        let count = 15
        let today = day(2026, 12, 14)

        XCTAssertEqual(PuzzleDay.rotationStart.dailyPuzzleIndex(count: count), 0)
        XCTAssertEqual(today.dailyPuzzleIndex(count: count), today.dailyPuzzleIndex(count: count))

        // Different times on the same local date give the same puzzle
        let morning = PuzzleDay(wallClock(2026, 12, 14, 0, 1, in: newYork), in: newYork)
        let night = PuzzleDay(wallClock(2026, 12, 14, 23, 59, in: newYork), in: newYork)
        XCTAssertEqual(morning.dailyPuzzleIndex(count: count), night.dailyPuzzleIndex(count: count))

        // The same local date gives the same puzzle in every time zone
        let inTokyo = PuzzleDay(wallClock(2026, 12, 14, 9, 0, in: tokyo), in: tokyo)
        let inLosAngeles = PuzzleDay(wallClock(2026, 12, 14, 21, 0, in: losAngeles), in: losAngeles)
        XCTAssertEqual(inTokyo, inLosAngeles)
        XCTAssertEqual(inTokyo.dailyPuzzleIndex(count: count), inLosAngeles.dailyPuzzleIndex(count: count))

        // One puzzle per day, rotating in order, with indexes always in range
        let tomorrow = day(2026, 12, 15)
        XCTAssertEqual(tomorrow.dailyPuzzleIndex(count: count), (today.dailyPuzzleIndex(count: count) + 1) % count)
        for offset in -40...40 {
            let index = PuzzleDay(
                Date(timeIntervalSince1970: TimeInterval(PuzzleDay.rotationStart.dayNumber + offset) * 86_400),
                in: TimeZone(identifier: "UTC")!
            ).dailyPuzzleIndex(count: count)
            XCTAssertTrue((0..<count).contains(index))
        }
    }

    // MARK: - Streak Rules

    func testFirstSolveStartsStreak() {
        var streak = DailyStreak()
        XCTAssertEqual(streak.currentStreak(on: day(2026, 12, 14)), 0)
        XCTAssertFalse(streak.isSolved(on: day(2026, 12, 14)))

        XCTAssertEqual(streak.recordSolve(of: day(2026, 12, 14), on: day(2026, 12, 14)), .counted)

        XCTAssertEqual(streak.currentStreak(on: day(2026, 12, 14)), 1)
        XCTAssertEqual(streak.longest, 1)
        XCTAssertTrue(streak.isSolved(on: day(2026, 12, 14)))
        XCTAssertFalse(streak.isSolved(on: day(2026, 12, 15)))
    }

    func testConsecutiveDaysExtendStreak() {
        var streak = DailyStreak()
        for date in 28...31 {
            XCTAssertEqual(streak.recordSolve(of: day(2026, 12, date), on: day(2026, 12, date)), .counted)
        }
        // Across a year boundary
        XCTAssertEqual(streak.recordSolve(of: day(2027, 1, 1), on: day(2027, 1, 1)), .counted)

        XCTAssertEqual(streak.currentStreak(on: day(2027, 1, 1)), 5)
        // Still shown the next day, before that day's puzzle is solved
        XCTAssertEqual(streak.currentStreak(on: day(2027, 1, 2)), 5)
        XCTAssertEqual(streak.longest, 5)
    }

    func testMissedDayResetsStreak() {
        var streak = DailyStreak()
        streak.recordSolve(of: day(2026, 12, 14), on: day(2026, 12, 14))
        streak.recordSolve(of: day(2026, 12, 15), on: day(2026, 12, 15))

        // Dec 16 missed
        XCTAssertEqual(streak.currentStreak(on: day(2026, 12, 17)), 0)

        XCTAssertEqual(streak.recordSolve(of: day(2026, 12, 17), on: day(2026, 12, 17)), .counted)
        XCTAssertEqual(streak.currentStreak(on: day(2026, 12, 17)), 1)
        XCTAssertEqual(streak.longest, 2)
    }

    func testMissedCalendarDayResetsEvenWithinFortyEightHours() {
        // 23:59 Monday to 00:01 Wednesday is barely over 24 hours, but Tuesday was missed
        var streak = DailyStreak()
        solve(&streak, at: wallClock(2026, 12, 14, 23, 59, in: newYork), in: newYork)
        solve(&streak, at: wallClock(2026, 12, 16, 0, 1, in: newYork), in: newYork)
        XCTAssertEqual(streak.runLength, 1)
    }

    func testResolvingSameDayDoesNotCountTwice() {
        var streak = DailyStreak()
        XCTAssertEqual(solve(&streak, at: wallClock(2026, 12, 14, 0, 5, in: newYork), in: newYork), .counted)
        XCTAssertEqual(solve(&streak, at: wallClock(2026, 12, 14, 9, 0, in: newYork), in: newYork), .alreadyCounted)
        XCTAssertEqual(solve(&streak, at: wallClock(2026, 12, 14, 23, 59, in: newYork), in: newYork), .alreadyCounted)

        XCTAssertEqual(streak.currentStreak(on: day(2026, 12, 14)), 1)
        XCTAssertEqual(streak.longest, 1)
    }

    func testClockSetBackwardsDoesNotInflateStreak() {
        var streak = DailyStreak()
        streak.recordSolve(of: day(2026, 12, 13), on: day(2026, 12, 13))
        streak.recordSolve(of: day(2026, 12, 14), on: day(2026, 12, 14))

        // Clock moved back to Dec 10: nothing left to earn, and solves there don't count
        let earlier = day(2026, 12, 10)
        XCTAssertTrue(streak.isSolved(on: earlier))
        XCTAssertEqual(streak.currentStreak(on: earlier), 2)
        XCTAssertEqual(streak.recordSolve(of: earlier, on: earlier), .clockBehind)
        XCTAssertEqual(streak.recordSolve(of: day(2026, 12, 11), on: day(2026, 12, 11)), .clockBehind)
        XCTAssertEqual(streak.lastSolvedDay, day(2026, 12, 14))

        // Back to the real date: still already counted
        XCTAssertEqual(streak.recordSolve(of: day(2026, 12, 14), on: day(2026, 12, 14)), .alreadyCounted)

        // The real next day continues normally
        XCTAssertEqual(streak.recordSolve(of: day(2026, 12, 15), on: day(2026, 12, 15)), .counted)
        XCTAssertEqual(streak.runLength, 3)
        XCTAssertEqual(streak.longest, 3)
    }

    func testClockSetBackwardsWhilePuzzleIsOpenDoesNotCount() {
        var streak = DailyStreak()
        // Served on Dec 15, but the clock reads Dec 14 when it is solved
        XCTAssertEqual(streak.recordSolve(of: day(2026, 12, 15), on: day(2026, 12, 14)), .clockBehind)
        XCTAssertEqual(streak.runLength, 0)
        XCTAssertNil(streak.lastSolvedDay)
    }

    func testMidnightCrossingCountsForServedDay() {
        var streak = DailyStreak()
        streak.recordSolve(of: day(2026, 12, 13), on: day(2026, 12, 13))

        // Dec 14's puzzle opened at 23:58 and solved at 00:01 on Dec 15
        let served = PuzzleDay(wallClock(2026, 12, 14, 23, 58, in: newYork), in: newYork)
        let solved = PuzzleDay(wallClock(2026, 12, 15, 0, 1, in: newYork), in: newYork)
        XCTAssertEqual(streak.recordSolve(of: served, on: solved), .counted)
        XCTAssertEqual(streak.runLength, 2)
        XCTAssertEqual(streak.lastSolvedDay, day(2026, 12, 14))

        // Dec 15's own puzzle is still open to solve
        XCTAssertFalse(streak.isSolved(on: solved))
        XCTAssertEqual(streak.recordSolve(of: solved, on: solved), .counted)
        XCTAssertEqual(streak.runLength, 3)
    }

    func testDailyLeftOpenTooLongDoesNotCount() {
        var streak = DailyStreak()
        streak.recordSolve(of: day(2026, 12, 13), on: day(2026, 12, 13))

        XCTAssertEqual(streak.recordSolve(of: day(2026, 12, 14), on: day(2026, 12, 16)), .tooLate)
        XCTAssertEqual(streak.lastSolvedDay, day(2026, 12, 13))
        XCTAssertEqual(streak.currentStreak(on: day(2026, 12, 16)), 0)
    }

    // MARK: - Daylight Saving Time

    func testSpringForwardDayCountsAsOneDay() {
        // In New York, Mar 8 2026 is 23 hours long
        let springForward = wallClock(2026, 3, 8, 12, 0, in: newYork)
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = newYork
        XCTAssertEqual(calendar.dateInterval(of: .day, for: springForward)?.duration, 23 * 3600)

        var streak = DailyStreak()
        XCTAssertEqual(solve(&streak, at: wallClock(2026, 3, 7, 23, 30, in: newYork), in: newYork), .counted)
        // 00:30 and 03:30 on Mar 8 are two hours apart but the same day
        XCTAssertEqual(solve(&streak, at: wallClock(2026, 3, 8, 0, 30, in: newYork), in: newYork), .counted)
        XCTAssertEqual(solve(&streak, at: wallClock(2026, 3, 8, 3, 30, in: newYork), in: newYork), .alreadyCounted)
        // 23:59 Mar 9 is the next day
        XCTAssertEqual(solve(&streak, at: wallClock(2026, 3, 9, 23, 59, in: newYork), in: newYork), .counted)

        XCTAssertEqual(streak.runLength, 3)
    }

    func testFallBackDayCountsAsOneDay() {
        // In New York, Nov 1 2026 is 25 hours long
        let fallBack = wallClock(2026, 11, 1, 12, 0, in: newYork)
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = newYork
        XCTAssertEqual(calendar.dateInterval(of: .day, for: fallBack)?.duration, 25 * 3600)

        var streak = DailyStreak()
        let saturdayMorning = wallClock(2026, 10, 31, 0, 1, in: newYork)
        let sundayNight = wallClock(2026, 11, 1, 23, 59, in: newYork)
        // Over 48 hours apart, but on consecutive days
        XCTAssertGreaterThan(sundayNight.timeIntervalSince(saturdayMorning), 48 * 3600)
        XCTAssertEqual(solve(&streak, at: saturdayMorning, in: newYork), .counted)
        XCTAssertEqual(solve(&streak, at: sundayNight, in: newYork), .counted)
        XCTAssertEqual(streak.runLength, 2)

        // 01:30 happens twice on Nov 1: both are the same day
        let firstOneThirty = wallClock(2026, 11, 1, 1, 30, in: newYork)
        let secondOneThirty = firstOneThirty.addingTimeInterval(3600)
        XCTAssertEqual(PuzzleDay(firstOneThirty, in: newYork), PuzzleDay(secondOneThirty, in: newYork))
        XCTAssertEqual(solve(&streak, at: secondOneThirty, in: newYork), .alreadyCounted)
    }

    // MARK: - Time Zone Changes

    func testTravellingWestDoesNotCountADayTwice() {
        var streak = DailyStreak()
        // Solved at 08:00 Dec 15 in Tokyo, which is still Dec 14 in Los Angeles
        let tokyoMorning = wallClock(2026, 12, 15, 8, 0, in: tokyo)
        XCTAssertEqual(solve(&streak, at: tokyoMorning, in: tokyo), .counted)

        // Landed in Los Angeles: it is Dec 14 again, then Dec 15
        XCTAssertEqual(solve(&streak, at: tokyoMorning.addingTimeInterval(3600), in: losAngeles), .clockBehind)
        XCTAssertEqual(solve(&streak, at: wallClock(2026, 12, 15, 9, 0, in: losAngeles), in: losAngeles), .alreadyCounted)
        XCTAssertEqual(solve(&streak, at: wallClock(2026, 12, 16, 9, 0, in: losAngeles), in: losAngeles), .counted)
        XCTAssertEqual(streak.runLength, 2)
    }

    // MARK: - Persistence

    func testStreakWithoutLastDayStartsOver() {
        // Profiles saved before the day was stored have a count but no day
        let legacy = DailyStreak(runLength: 5, longest: 7, lastSolvedDay: nil)
        XCTAssertEqual(legacy.runLength, 0)
        XCTAssertEqual(legacy.longest, 7)
        XCTAssertEqual(legacy.currentStreak(on: day(2026, 12, 14)), 0)
    }

    @MainActor
    func testProfileStreakSurvivesPersistenceRoundTrip() throws {
        var profile = UserPuzzleProfile()
        let solvedAt = wallClock(2026, 12, 14, 20, 0, in: newYork)
        XCTAssertEqual(profile.recordDailySolve(of: day(2026, 12, 13), on: day(2026, 12, 13), at: solvedAt), .counted)
        XCTAssertEqual(profile.recordDailySolve(of: day(2026, 12, 14), on: day(2026, 12, 14), at: solvedAt), .counted)

        let data = try JSONEncoder().encode(profile)
        var restored = try JSONDecoder().decode(UserPuzzleProfile.self, from: data)

        XCTAssertEqual(restored.dailyStreak, profile.dailyStreak)
        XCTAssertEqual(restored.currentStreak, 2)
        XCTAssertEqual(restored.longestStreak, 2)
        XCTAssertEqual(restored.lastCompletionDate, solvedAt)
        XCTAssertEqual(restored.dailyStreak.lastSolvedDay, day(2026, 12, 14))

        // The restored profile keeps the same rules
        XCTAssertEqual(restored.recordDailySolve(of: day(2026, 12, 14), on: day(2026, 12, 14), at: solvedAt), .alreadyCounted)
        XCTAssertEqual(restored.recordDailySolve(of: day(2026, 12, 15), on: day(2026, 12, 15), at: solvedAt), .counted)
        XCTAssertEqual(restored.dailyStreak.currentStreak(on: day(2026, 12, 15)), 3)
    }

    @MainActor
    func testProfileSavedBeforeDailyDaysStillDecodes() throws {
        var profile = UserPuzzleProfile()
        profile.recordDailySolve(of: day(2026, 12, 14), on: day(2026, 12, 14), at: Date())
        let data = try JSONEncoder().encode(profile)

        // Remove the new field, as in a profile saved by an older build
        var json = try XCTUnwrap(JSONSerialization.jsonObject(with: data) as? [String: Any])
        XCTAssertNotNil(json.removeValue(forKey: "lastDailySolveDay"))
        let legacyData = try JSONSerialization.data(withJSONObject: json)

        let restored = try JSONDecoder().decode(UserPuzzleProfile.self, from: legacyData)
        XCTAssertNil(restored.dailyStreak.lastSolvedDay)
        XCTAssertEqual(restored.dailyStreak.currentStreak(on: day(2026, 12, 14)), 0)
        XCTAssertEqual(restored.longestStreak, 1)
    }

    @MainActor
    func testFailedOrPracticeAttemptsDoNotTouchStreak() {
        var profile = UserPuzzleProfile()
        let puzzle = GamePuzzle(
            type: .oneMove,
            difficulty: .beginner,
            xMask: 0b110_000_000,
            oMask: 0b000_110_000,
            currentPlayer: .x,
            solution: [2]
        )
        profile.recordPuzzleAttempt(puzzle: puzzle, solved: false, timeInSeconds: 3)
        profile.recordPuzzleAttempt(puzzle: puzzle, solved: true, timeInSeconds: 3)

        XCTAssertEqual(profile.currentStreak, 0)
        XCTAssertNil(profile.lastCompletionDate)
        XCTAssertNil(profile.dailyStreak.lastSolvedDay)
    }
}
