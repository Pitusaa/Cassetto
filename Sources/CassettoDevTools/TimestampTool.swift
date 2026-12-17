import CassettoCore
import Foundation

// MARK: - Input / Output

public struct TimestampToolInput: ToolInput {
    public let input: String?
    public let timezone: String?

    public init(input: String? = nil, timezone: String? = nil) {
        self.input = input
        self.timezone = timezone
    }

    public static let schema = ToolSchema(parameters: [
        ToolParameter(
            name: "input",
            title: "Input",
            description:
                "'now', Unix seconds, Unix milliseconds, ISO-8601 (with or without fractional seconds), "
                + "or RFC 2822. ISO dates without an offset are read in the selected time zone.",
            kind: .string,
            isRequired: false,
            defaultValue: .string("now")
        ),
        ToolParameter(
            name: "timezone",
            title: "Time Zone",
            description: "IANA time zone identifier (e.g. Europe/Madrid), 'UTC', or 'local'.",
            kind: .string,
            isRequired: false,
            defaultValue: .string("UTC")
        ),
    ])
}

public struct TimestampToolOutput: ToolOutput, Equatable {
    public let inputFormat: String
    public let unixSeconds: Int64
    public let unixMilliseconds: Int64
    public let iso8601UTC: String
    public let formattedInTimezone: String
    public let timezone: String
    public let relativeToNow: String

    public var summary: String {
        "\(iso8601UTC) (\(unixSeconds)) — \(formattedInTimezone) [\(timezone)], \(relativeToNow)."
    }
}

// MARK: - Tool

public struct TimestampTool: CassettoTool {
    public enum InputFormat: String, Sendable {
        case now
        case unixSeconds
        case unixMilliseconds
        case iso8601
        case rfc2822
    }

    /// Numeric inputs whose absolute value is at least this are treated as milliseconds.
    /// 1e11 seconds is year 5138, while 1e11 milliseconds is March 1973.
    static let millisecondsThreshold: Int64 = 100_000_000_000

    /// Supported range: 0001-01-01T00:00:00Z ... 9999-12-31T23:59:59Z.
    static let minimumUnixSeconds: Int64 = -62_135_596_800
    static let maximumUnixSeconds: Int64 = 253_402_300_799

    public static let descriptor = ToolDescriptor(
        id: "dev.timestamp",
        category: .developer,
        name: "Timestamp Converter",
        summary: "Convert between Unix timestamps, ISO-8601, and RFC 2822 dates in any time zone.",
        keywords: ["timestamp", "unix", "epoch", "date", "time", "iso8601", "rfc2822", "timezone"],
        inputSchema: TimestampToolInput.schema
    )

    private let now: @Sendable () -> Date
    private let localTimeZone: @Sendable () -> TimeZone

    /// - Parameters:
    ///   - now: Clock used for `"now"` and `relativeToNow`. Injectable for deterministic tests.
    ///   - localTimeZone: Time zone used for `"local"`.
    public init(
        now: @escaping @Sendable () -> Date = { Date() },
        localTimeZone: @escaping @Sendable () -> TimeZone = { TimeZone.current }
    ) {
        self.now = now
        self.localTimeZone = localTimeZone
    }

    public func run(_ input: TimestampToolInput, context: ToolContext) async throws -> TimestampToolOutput {
        try context.checkCancellation()

        let (timeZone, timeZoneName) = try resolveTimeZone(input.timezone)
        let reference = now()
        let raw = input.input?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""

        let format: InputFormat
        let milliseconds: Int64
        if raw.isEmpty || raw.lowercased() == "now" {
            format = .now
            milliseconds = try Self.milliseconds(from: reference)
        } else if let numeric = try Self.parseNumeric(raw) {
            (format, milliseconds) = numeric
        } else if let date = Self.parseISO8601(raw, timeZone: timeZone) {
            format = .iso8601
            milliseconds = try Self.milliseconds(from: date)
        } else if let date = Self.parseRFC2822(raw) {
            format = .rfc2822
            milliseconds = try Self.milliseconds(from: date)
        } else {
            throw ToolError.invalidInput(
                "Could not parse '\(raw)'. Use 'now', Unix seconds or milliseconds, ISO-8601 "
                    + "(e.g. 2024-01-15T10:30:00Z), or RFC 2822 (e.g. Mon, 15 Jan 2024 10:30:00 +0000).")
        }

        let seconds = Self.floorDivide(milliseconds, by: 1000)
        guard (Self.minimumUnixSeconds...Self.maximumUnixSeconds).contains(seconds) else {
            throw ToolError.invalidInput("Timestamp is outside the supported range (years 0001-9999).")
        }

        let date = Date(timeIntervalSince1970: Double(milliseconds) / 1000)
        let hasFraction = milliseconds % 1000 != 0

        return TimestampToolOutput(
            inputFormat: format.rawValue,
            unixSeconds: seconds,
            unixMilliseconds: milliseconds,
            iso8601UTC: Self.iso8601(date, timeZone: TimeZone(identifier: "UTC")!, fractional: hasFraction),
            formattedInTimezone: Self.iso8601(date, timeZone: timeZone, fractional: hasFraction),
            timezone: timeZoneName,
            relativeToNow: Self.relativeDescription(from: reference, to: date)
        )
    }

    // MARK: Time zone

    /// Returns the zone and the name to report (Foundation reports UTC as "GMT").
    private func resolveTimeZone(_ raw: String?) throws -> (TimeZone, String) {
        let name = raw?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
        if name.isEmpty || name.uppercased() == "UTC" {
            return (TimeZone(identifier: "UTC")!, "UTC")
        }
        if name.lowercased() == "local" {
            let zone = localTimeZone()
            return (zone, zone.identifier)
        }
        if let exact = TimeZone(identifier: name) {
            return (exact, exact.identifier)
        }
        if let match = TimeZone.knownTimeZoneIdentifiers.first(where: {
            $0.caseInsensitiveCompare(name) == .orderedSame
        }), let zone = TimeZone(identifier: match) {
            return (zone, zone.identifier)
        }
        throw ToolError.invalidInput(
            "Unknown time zone '\(name)'. Use an IANA identifier such as 'Europe/Madrid', 'UTC', or 'local'.")
    }

    // MARK: Parsing

    private static func parseNumeric(_ raw: String) throws -> (InputFormat, Int64)? {
        let digits = raw.hasPrefix("-") || raw.hasPrefix("+") ? raw.dropFirst() : Substring(raw)
        guard !digits.isEmpty else { return nil }

        let parts = digits.split(separator: ".", omittingEmptySubsequences: false)
        guard parts.count <= 2,
            parts.allSatisfy({ !$0.isEmpty && $0.allSatisfy { $0.isASCII && $0.isNumber } })
        else {
            return nil
        }

        let negative = raw.hasPrefix("-")
        guard let integer = Int64(parts[0]) else {
            throw ToolError.invalidInput("Numeric timestamp '\(raw)' is out of range.")
        }

        if parts.count == 2 {
            // Fractional values are interpreted as seconds with sub-second precision.
            let fraction = String(parts[1].prefix(3)).padding(toLength: 3, withPad: "0", startingAt: 0)
            let (millis, overflow) = integer.multipliedReportingOverflow(by: 1000)
            guard !overflow, let fractionMillis = Int64(fraction) else {
                throw ToolError.invalidInput("Numeric timestamp '\(raw)' is out of range.")
            }
            let total = millis + fractionMillis
            return (.unixSeconds, negative ? -total : total)
        }

        let value = negative ? -integer : integer
        if integer >= millisecondsThreshold {
            return (.unixMilliseconds, value)
        }
        return (.unixSeconds, value * 1000)
    }

    /// Returns `nil` for dates that do not exist, such as February 30, instead of moving them.
    private static func parseISO8601(_ raw: String, timeZone: TimeZone) -> Date? {
        let pattern =
            /(\d{4})-(\d{2})-(\d{2})(?:[T ](\d{2}):(\d{2})(?::(\d{2})(?:[.,](\d+))?)? ?(Z|UTC|GMT|[+-]\d{2}(?::?\d{2})?)?)?/
            .ignoresCase()
        guard let match = raw.wholeMatch(of: pattern)?.output,
            let year = Int(match.1), let month = Int(match.2), let day = Int(match.3)
        else { return nil }
        let hour = match.4.flatMap { Int($0) } ?? 0
        let minute = match.5.flatMap { Int($0) } ?? 0
        let second = match.6.flatMap { Int($0) } ?? 0
        guard hour < 24, minute < 60, second < 60 else { return nil }

        var zone = timeZone
        if let offset = match.8 {
            let digits = offset.filter(\.isNumber)
            let hours = Int(digits.prefix(2)) ?? 0
            let minutes = Int(digits.dropFirst(2)) ?? 0
            guard hours <= 18, minutes < 60,
                let fixed = TimeZone(
                    secondsFromGMT: (offset.hasPrefix("-") ? -1 : 1) * (hours * 3600 + minutes * 60))
            else { return nil }
            zone = fixed
        }

        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = zone
        let components = DateComponents(
            year: year, month: month, day: day, hour: hour, minute: minute, second: second)
        guard let date = calendar.date(from: components) else { return nil }
        let actual = calendar.dateComponents([.year, .month, .day], from: date)
        guard actual.year == year, actual.month == month, actual.day == day else { return nil }
        let fraction = (match.7 ?? "").prefix(3).padding(toLength: 3, withPad: "0", startingAt: 0)
        return date.addingTimeInterval(Double(Int(fraction) ?? 0) / 1000)
    }

    private static func parseRFC2822(_ raw: String) -> Date? {
        let formatter = DateFormatter()
        formatter.locale = Locale(identifier: "en_US_POSIX")
        formatter.timeZone = TimeZone(identifier: "UTC")
        formatter.isLenient = false
        // "yy" reads four-digit years as written and two-digit years as 1950-2049.
        let formats = [
            "EEE, d MMM yy HH:mm:ss Z",
            "EEE, d MMM yy HH:mm:ss zzz",
            "d MMM yy HH:mm:ss Z",
            "d MMM yy HH:mm:ss zzz",
            "EEE, d MMM yy HH:mm Z",
            "EEE, d MMM yy HH:mm zzz",
            "d MMM yy HH:mm Z",
            "d MMM yy HH:mm zzz",
        ]
        // Collapse runs of whitespace, which RFC 2822 permits as folding white space.
        let normalized = raw.split(whereSeparator: \.isWhitespace).joined(separator: " ")
        for format in formats {
            formatter.dateFormat = format
            if let date = formatter.date(from: normalized) {
                return date
            }
        }
        return nil
    }

    // MARK: Formatting

    private static func milliseconds(from date: Date) throws -> Int64 {
        let value = (date.timeIntervalSince1970 * 1000).rounded()
        guard value.isFinite, let millis = Int64(exactly: value) else {
            throw ToolError.invalidInput("Timestamp is outside the supported range (years 0001-9999).")
        }
        return millis
    }

    static func floorDivide(_ value: Int64, by divisor: Int64) -> Int64 {
        let quotient = value / divisor
        return (value % divisor != 0 && (value < 0) != (divisor < 0)) ? quotient - 1 : quotient
    }

    private static func iso8601(_ date: Date, timeZone: TimeZone, fractional: Bool) -> String {
        let formatter = ISO8601DateFormatter()
        formatter.timeZone = timeZone
        formatter.formatOptions =
            fractional ? [.withInternetDateTime, .withFractionalSeconds] : [.withInternetDateTime]
        return formatter.string(from: date)
    }

    /// Locale-independent relative description such as "in 3 hours" or "2 days ago".
    static func relativeDescription(from reference: Date, to date: Date) -> String {
        let delta = date.timeIntervalSince(reference)
        let magnitude = abs(delta)
        if magnitude < 1 {
            return "just now"
        }
        let units: [(name: String, seconds: Double)] = [
            ("year", 31_536_000),
            ("month", 2_592_000),
            ("week", 604_800),
            ("day", 86_400),
            ("hour", 3_600),
            ("minute", 60),
            ("second", 1),
        ]
        let unit = units.first { magnitude >= $0.seconds } ?? ("second", 1)
        let count = Int((magnitude / unit.seconds).rounded(.down))
        let phrase = "\(count) \(unit.name)\(count == 1 ? "" : "s")"
        return delta > 0 ? "in \(phrase)" : "\(phrase) ago"
    }
}
