import Foundation

/// A spot on Earth, in degrees; north and east are positive.
public struct Place: Codable, Equatable, Sendable {
    public var latitude: Double
    public var longitude: Double

    public init?(latitude: Double, longitude: Double) {
        guard (-90...90).contains(latitude), (-180...180).contains(longitude) else { return nil }
        self.latitude = latitude
        self.longitude = longitude
    }

    /// Reads "-36.85, 174.76".
    public init?(parsing text: String) {
        let parts = text.split(separator: ",").map { Double($0.trimmingCharacters(in: .whitespaces)) }
        guard parts.count == 2, let latitude = parts[0], let longitude = parts[1] else { return nil }
        self.init(latitude: latitude, longitude: longitude)
    }

    /// Near enough for the weather (about 10 km) without saying where someone lives.
    public var rounded: Place {
        var place = self
        place.latitude = (latitude * 10).rounded() / 10
        place.longitude = (longitude * 10).rounded() / 10
        return place
    }

    // MARK: From the time zone

    /// The main city of a time zone, from the system's `zone.tab`. Needs neither the network nor
    /// the Location permission, and is good enough for the sun.
    public static func city(of zone: String, table: String) -> (name: String, place: Place)? {
        let zone = renamed[zone] ?? zone
        for line in table.split(separator: "\n") where !line.hasPrefix("#") {
            let fields = line.split(separator: "\t")
            guard fields.count >= 3, fields[2] == zone, let place = Place(iso6709: String(fields[1])) else { continue }
            let name = zone.split(separator: "/").last.map { $0.replacingOccurrences(of: "_", with: " ") } ?? zone
            return (name, place)
        }
        return nil
    }

    public static func cityOfThisMac(_ zone: TimeZone = .current) -> (name: String, place: Place)? {
        (try? String(contentsOfFile: "/usr/share/zoneinfo/zone.tab", encoding: .utf8)).flatMap { city(of: zone.identifier, table: $0) }
    }

    /// Old names macOS may still give, which the table does not list.
    private static let renamed = ["Asia/Saigon": "Asia/Ho_Chi_Minh", "Asia/Calcutta": "Asia/Kolkata",
                                  "Asia/Katmandu": "Asia/Kathmandu", "Asia/Rangoon": "Asia/Yangon"]

    /// "-3652+17446" or, with seconds, "+404251-0740023".
    init?(iso6709 text: String) {
        guard let split = text.dropFirst().firstIndex(where: { "+-".contains($0) }) else { return nil }
        func degrees(_ part: Substring, digits: Int) -> Double? {
            let numbers = part.dropFirst()
            guard numbers.count >= digits + 2, let whole = Double(numbers.prefix(digits)),
                  let minutes = Double(numbers.dropFirst(digits).prefix(2)) else { return nil }
            let seconds = Double(numbers.dropFirst(digits + 2)) ?? 0
            return (part.hasPrefix("-") ? -1 : 1) * (whole + minutes / 60 + seconds / 3600)
        }
        guard let latitude = degrees(text[..<split], digits: 2), let longitude = degrees(text[split...], digits: 3) else { return nil }
        self.init(latitude: latitude, longitude: longitude)
    }
}

/// Where the sun stands, worked out on this Mac (issue #10).
public enum Sun {
    /// Degrees above the horizon, right to about a third of a degree.
    public static func altitude(at date: Date, place: Place) -> Double {
        func sine(_ degrees: Double) -> Double { sin(degrees * .pi / 180) }
        func cosine(_ degrees: Double) -> Double { cos(degrees * .pi / 180) }
        let days = date.timeIntervalSince1970 / 86400 - 10957.5 // since noon on 1 January 2000
        let anomaly = 357.529 + 0.98560028 * days
        let longitude = 280.459 + 0.98564736 * days + 1.915 * sine(anomaly) + 0.02 * sine(2 * anomaly)
        let tilt = 23.439 - 0.00000036 * days
        let declination = asin(sine(tilt) * sine(longitude)) * 180 / .pi
        let ascension = atan2(cosine(tilt) * sine(longitude), cosine(longitude)) * 180 / .pi
        let sidereal = (18.697374558 + 24.06570982441908 * days).truncatingRemainder(dividingBy: 24) * 15
        let hour = sidereal + place.longitude - ascension
        return asin(sine(place.latitude) * sine(declination)
            + cosine(place.latitude) * cosine(declination) * cosine(hour)) * 180 / .pi
    }

    public enum Part: String, CaseIterable, Sendable {
        case dawn, day, dusk, night

        public var title: String { rawValue.capitalized }
    }

    /// Dawn and dusk are while the sun is within 6 degrees of the horizon.
    public static func part(at date: Date, place: Place) -> Part {
        let now = altitude(at: date, place: place)
        if now < -6 { return .night }
        if now > 6 { return .day }
        return altitude(at: date + 60, place: place) > now ? .dawn : .dusk
    }

    /// The next part and when it starts, to the minute; nil when none starts within a day, as in a polar summer.
    public static func next(after date: Date, place: Place) -> (part: Part, date: Date)? {
        let now = part(at: date, place: place)
        for minute in 1...1440 {
            let then = date + Double(minute) * 60
            let part = part(at: then, place: place)
            if part != now { return (part, then) }
        }
        return nil
    }
}

/// Settings for scenes that follow the real day and weather (issue #10).
public struct DayScenes: Codable, Equatable, Sendable {
    public var isOn: Bool
    /// Nil takes the main city of the Mac's time zone.
    public var place: Place?
    /// Plays a scene's rain variant while it rains there. Asks a weather service, so it is off
    /// until the user turns it on.
    public var followsRain: Bool

    public init(isOn: Bool = false, place: Place? = nil, followsRain: Bool = false) {
        self.isOn = isOn
        self.place = place
        self.followsRain = followsRain
    }

    public static let standard = DayScenes()

    /// Keys added in later versions may be missing.
    public init(from decoder: Decoder) throws {
        let values = try decoder.container(keyedBy: CodingKeys.self)
        isOn = try values.decodeIfPresent(Bool.self, forKey: .isOn) ?? false
        let saved = try values.decodeIfPresent(Place.self, forKey: .place)
        place = saved.flatMap { Place(latitude: $0.latitude, longitude: $0.longitude) }
        followsRain = try values.decodeIfPresent(Bool.self, forKey: .followsRain) ?? false
    }

    /// Scene variants to play, best first. A scene with none of them plays its usual one.
    public static func variants(_ part: Sun.Part, isRaining: Bool) -> [String] {
        let sky = switch part {
        case .dawn: ["dawn", "day"]
        case .day: ["day"]
        case .dusk: ["dusk", "day"]
        case .night: ["night"]
        }
        return (isRaining ? ["rain"] : []) + sky
    }
}

/// The weather outside, from open-meteo.com, which needs no account or key.
public enum RainReport {
    public static func url(for place: Place) -> URL {
        let near = place.rounded
        return URL(string: "https://api.open-meteo.com/v1/forecast?latitude=\(near.latitude)&longitude=\(near.longitude)&current=weather_code")!
    }

    /// Whether to ask again: every half hour, or sooner after a failure, as a Mac that just woke is
    /// often not online yet.
    public static func isDue(at now: Date, askedAt: Date?, failed: Bool) -> Bool {
        askedAt.map { now.timeIntervalSince($0) >= (failed ? 5 : 30) * 60 } ?? true
    }

    /// Whether it rains, or nil when the answer cannot be read.
    public static func isRaining(_ answer: Data) -> Bool? {
        struct Answer: Decodable {
            struct Current: Decodable { var weather_code: Int }
            var current: Current
        }
        guard let code = try? JSONDecoder().decode(Answer.self, from: answer).current.weather_code else { return nil }
        // WMO codes: drizzle and rain, showers, thunderstorms
        return (51...67).contains(code) || (80...82).contains(code) || (95...99).contains(code)
    }
}
