//
//  DailyStreak.swift
//  tictactoe Shared
//
//  Calendar-day rules for the daily puzzle and its streak. Pure Foundation,
//  with the clock and time zone injected, so the rules can be tested on
//  their own.
//
//  Day boundaries: a "day" is the user's local calendar date, meaning the
//  Gregorian date in the device's current time zone, whatever calendar the
//  user's locale prefers. The day changes at local midnight. Days are
//  compared as calendar dates, never as 24-hour spans, so 23- and 25-hour
//  daylight-saving days count as one day each. Each solve is stamped with
//  the time zone in effect when it happens. Flying west can repeat a date,
//  which earns nothing extra. Flying east across the date line can skip a
//  date, which counts as a missed day.
//

import Foundation

// MARK: - PuzzleDay

/// A calendar date (year, month, day) with no time or time zone attached.
public nonisolated struct PuzzleDay: Codable, Hashable, Comparable, Sendable, CustomStringConvertible {

    public let year: Int
    public let month: Int
    public let day: Int

    /// The first day of the daily puzzle rotation.
    public static let rotationStart = PuzzleDay(year: 2025, month: 1, day: 1)

    public init(year: Int, month: Int, day: Int) {
        self.year = year
        self.month = month
        self.day = day
    }

    private enum CodingKeys: String, CodingKey {
        case year, month, day
    }

    /// Decodes a saved day, rejecting one outside the calendar. A damaged
    /// save could otherwise hold a year so large that `dayNumber` overflows,
    /// which would crash every launch.
    public init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        let year = try container.decode(Int.self, forKey: .year)
        let month = try container.decode(Int.self, forKey: .month)
        let day = try container.decode(Int.self, forKey: .day)
        guard (1...9999).contains(year), (1...12).contains(month),
              (1...Self.daysInMonth(month, year: year)).contains(day) else {
            throw DecodingError.dataCorrupted(DecodingError.Context(
                codingPath: decoder.codingPath,
                debugDescription: "No such day: \(year)-\(month)-\(day)"
            ))
        }
        self.init(year: year, month: month, day: day)
    }

    private static func daysInMonth(_ month: Int, year: Int) -> Int {
        switch month {
        case 2:
            let isLeapYear = (year % 4 == 0 && year % 100 != 0) || year % 400 == 0
            return isLeapYear ? 29 : 28
        case 4, 6, 9, 11:
            return 30
        default:
            return 31
        }
    }

    /// The Gregorian date of `date` in `timeZone`.
    public init(_ date: Date, in timeZone: TimeZone) {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = timeZone
        let components = calendar.dateComponents([.year, .month, .day], from: date)
        self.init(
            year: components.year ?? 1970,
            month: components.month ?? 1,
            day: components.day ?? 1
        )
    }

    /// Days since 1970-01-01 in the proleptic Gregorian calendar.
    ///
    /// Plain integer arithmetic (Howard Hinnant's `days_from_civil`), so it
    /// doesn't depend on time zones or daylight saving.
    public var dayNumber: Int {
        let shiftedYear = month <= 2 ? year - 1 : year
        let era = (shiftedYear >= 0 ? shiftedYear : shiftedYear - 399) / 400
        let yearOfEra = shiftedYear - era * 400
        let monthFromMarch = (month + 9) % 12
        let dayOfYear = (153 * monthFromMarch + 2) / 5 + day - 1
        let dayOfEra = yearOfEra * 365 + yearOfEra / 4 - yearOfEra / 100 + dayOfYear
        return era * 146_097 + dayOfEra - 719_468
    }

    /// Whole calendar days from `other` to this day (negative if `other` is later).
    public func days(since other: PuzzleDay) -> Int {
        dayNumber - other.dayNumber
    }

    /// Index of this day's puzzle in a library of `count` puzzles.
    ///
    /// Every user gets the same puzzle on the same local date, and the
    /// puzzles rotate in order, one per day.
    public func dailyPuzzleIndex(count: Int) -> Int {
        guard count > 0 else { return 0 }
        let offset = days(since: Self.rotationStart) % count
        return offset < 0 ? offset + count : offset
    }

    public static func < (lhs: PuzzleDay, rhs: PuzzleDay) -> Bool {
        lhs.dayNumber < rhs.dayNumber
    }

    public var description: String {
        String(format: "%04d-%02d-%02d", year, month, day)
    }
}

// MARK: - PuzzleClock

/// Where the puzzle system reads the time and the user's time zone.
public nonisolated struct PuzzleClock: Sendable {

    public var now: @Sendable () -> Date
    public var timeZone: @Sendable () -> TimeZone

    public init(
        now: @escaping @Sendable () -> Date,
        timeZone: @escaping @Sendable () -> TimeZone
    ) {
        self.now = now
        self.timeZone = timeZone
    }

    /// The device clock and the device's current time zone, which follows
    /// time zone changes while the app runs.
    public static let system = PuzzleClock(
        now: { Date() },
        timeZone: { TimeZone.autoupdatingCurrent }
    )

    /// The local calendar day of `date`.
    public func day(of date: Date) -> PuzzleDay {
        PuzzleDay(date, in: timeZone())
    }

    /// Today's local calendar day.
    public var today: PuzzleDay {
        day(of: now())
    }

    /// How long to wait before reminding the user that today's daily would
    /// extend their streak: `preferred`, but no later than `lead` before
    /// local midnight, when the streak is lost. Nil when less than a minute
    /// is left before that point.
    public func streakReminderDelay(
        preferred: TimeInterval,
        lead: TimeInterval = 60 * 60
    ) -> TimeInterval? {
        let now = now()
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = timeZone()
        // The start of tomorrow. Where daylight saving skips midnight it is
        // 01:00, so step a day from now, not from the start of today.
        guard let tomorrow = calendar.date(byAdding: .day, value: 1, to: now) else { return nil }
        let midnight = calendar.startOfDay(for: tomorrow)
        let delay = min(preferred, midnight.addingTimeInterval(-lead).timeIntervalSince(now))
        return delay >= 60 ? delay : nil
    }
}

// MARK: - DailyStreak

/// Counts consecutive days on which the daily puzzle was solved.
///
/// Rules:
/// - The first counted solve starts a streak of 1.
/// - Solving the next day's daily adds 1. Solving after a missed day starts
///   again at 1.
/// - Each day's daily counts once. Solving it again changes nothing.
/// - A solve counts for the day the puzzle was *served* for, so a daily
///   opened before midnight and solved just after still counts for its own
///   day. It must be solved by the end of the following day.
/// - A day before the last counted day (clock or time zone moved back)
///   changes nothing, so moving the clock back and forth can't inflate the
///   streak.
public nonisolated struct DailyStreak: Equatable, Sendable {

    /// What happened when a daily solve was recorded.
    public enum Outcome: Equatable, Sendable {
        /// The solve counted. The streak went up by 1, or restarted at 1.
        case counted
        /// That day's daily was already counted.
        case alreadyCounted
        /// The day is earlier than the last counted day, or earlier than
        /// the day the puzzle was served for. The clock or time zone moved
        /// back.
        case clockBehind
        /// The puzzle was solved more than a day after it was served.
        case tooLate
    }

    /// Days after its own day on which a daily can still be solved for credit.
    public static let graceDays = 1

    /// Length of the run of daily solves ending on `lastSolvedDay`. For the
    /// streak to show the user, use `currentStreak(on:)`, which drops to 0
    /// once a day is missed.
    public private(set) var runLength: Int

    /// The longest run ever counted.
    public private(set) var longest: Int

    /// The day of the most recent counted daily solve.
    public private(set) var lastSolvedDay: PuzzleDay?

    public init(runLength: Int = 0, longest: Int = 0, lastSolvedDay: PuzzleDay? = nil) {
        // A run needs a day to end on. Profiles saved before days were
        // stored have none, so their run starts over.
        let run = lastSolvedDay == nil ? 0 : max(0, runLength)
        self.runLength = run
        self.longest = max(longest, run)
        self.lastSolvedDay = lastSolvedDay
    }

    /// The streak as of `today`: the run if it ended today or yesterday,
    /// otherwise 0. If `today` is before the last counted day (the clock
    /// moved back), the run is shown unchanged.
    public func currentStreak(on today: PuzzleDay) -> Int {
        guard let last = lastSolvedDay else { return 0 }
        return today.days(since: last) <= 1 ? runLength : 0
    }

    /// Whether there is no daily solve left to count on `day`: that day's
    /// daily was counted, or a later day's was (the clock moved back).
    public func isSolved(on day: PuzzleDay) -> Bool {
        guard let last = lastSolvedDay else { return false }
        return last >= day
    }

    /// Records a solve of the daily puzzle served for `puzzleDay`, made on `today`.
    @discardableResult
    public mutating func recordSolve(of puzzleDay: PuzzleDay, on today: PuzzleDay) -> Outcome {
        let lateness = today.days(since: puzzleDay)
        guard lateness >= 0 else { return .clockBehind }
        guard lateness <= Self.graceDays else { return .tooLate }

        if let last = lastSolvedDay {
            let gap = puzzleDay.days(since: last)
            guard gap != 0 else { return .alreadyCounted }
            guard gap > 0 else { return .clockBehind }
            runLength = gap == 1 ? runLength + 1 : 1
        } else {
            runLength = 1
        }

        lastSolvedDay = puzzleDay
        longest = max(longest, runLength)
        return .counted
    }
}
