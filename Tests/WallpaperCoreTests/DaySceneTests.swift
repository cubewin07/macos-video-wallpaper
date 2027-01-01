import Foundation
import Testing
@testable import WallpaperCore

@Suite struct DaySceneTests {
    private let london = Place(latitude: 51.5, longitude: -0.12)!

    private func date(_ text: String) -> Date { try! Date(text, strategy: .iso8601) }

    @Test func theSunStandsWhereItShould() {
        // Solstice and equinox noons: 90 - latitude + declination
        #expect(abs(Sun.altitude(at: date("2026-06-21T12:02:00Z"), place: london) - 61.9) < 0.5)
        #expect(abs(Sun.altitude(at: date("2026-12-21T11:58:00Z"), place: london) - 15.1) < 0.5)
        let quito = Place(latitude: 0, longitude: -78.5)!
        #expect(Sun.altitude(at: date("2026-03-20T17:21:00Z"), place: quito) > 88.5)
        // Sunset in Sydney on 1 January 2026 was about 20:09, UTC+11
        let sydney = Place(latitude: -33.87, longitude: 151.21)!
        #expect(abs(Sun.altitude(at: date("2026-01-01T09:09:00Z"), place: sydney)) < 1.5)
    }

    @Test func aDayGoesThroughItsParts() {
        let parts = stride(from: 0, to: 24 * 60, by: 5).map { Sun.part(at: date("2026-03-20T00:00:00Z") + Double($0) * 60, place: london) }
        var order: [Sun.Part] = []
        for part in parts where part != order.last { order.append(part) }
        #expect(order == [.night, .dawn, .day, .dusk, .night])
    }

    @Test func theNextPartIsFound() throws {
        let next = try #require(Sun.next(after: date("2026-03-20T12:00:00Z"), place: london))
        #expect(next.part == .dusk)
        #expect(abs(next.date.timeIntervalSince(date("2026-03-20T17:36:00Z"))) < 10 * 60)
        #expect(Sun.next(after: date("2026-06-21T12:00:00Z"), place: Place(latitude: 80, longitude: 0)!) == nil)
    }

    @Test func aTimeZoneGivesItsCity() throws {
        let table = "# code\tcoordinates\tTZ\nNZ\t-3652+17446\tPacific/Auckland\tmost\nVN\t+1045+10640\tAsia/Ho_Chi_Minh\nUS\t+404251-0740023\tAmerica/New_York\tEastern\n"
        let auckland = try #require(Place.city(of: "Pacific/Auckland", table: table))
        #expect(auckland.name == "Auckland")
        #expect(abs(auckland.place.latitude + 36.867) < 0.01 && abs(auckland.place.longitude - 174.767) < 0.01)
        #expect(Place.city(of: "Asia/Saigon", table: table)?.name == "Ho Chi Minh")
        #expect(abs(try #require(Place.city(of: "America/New_York", table: table)).place.longitude + 74.006) < 0.01)
        #expect(Place.city(of: "GMT", table: table) == nil)
        #expect(Place.cityOfThisMac(TimeZone(identifier: "Europe/London")!)?.name == "London")
    }

    @Test func aTypedPlaceIsRead() {
        #expect(Place(parsing: " -36.85, 174.76 ") == Place(latitude: -36.85, longitude: 174.76))
        for bad in ["", "12", "91, 0", "0, 181", "a, b", "1,2,3"] { #expect(Place(parsing: bad) == nil) }
    }

    @Test func theWeatherServiceOnlyLearnsTheRoughPlace() {
        let url = RainReport.url(for: Place(latitude: -36.8485, longitude: 174.7633)!).absoluteString
        #expect(url.contains("latitude=-36.8&") && url.contains("longitude=174.8&"))
    }

    @Test(arguments: [(0, false), (3, false), (45, false), (61, true), (71, false), (81, true), (85, false), (95, true)])
    func rainIsReadFromTheAnswer(code: Int, rains: Bool) {
        #expect(RainReport.isRaining(Data(#"{"current":{"time":"x","weather_code":\#(code)}}"#.utf8)) == rains)
        #expect(RainReport.isRaining(Data("{}".utf8)) == nil)
    }

    @Test func aFailedAnswerIsAskedForAgainSooner() {
        let now = date("2026-06-21T12:00:00Z")
        #expect(RainReport.isDue(at: now, askedAt: nil, failed: false))
        #expect(!RainReport.isDue(at: now, askedAt: now - 29 * 60, failed: false))
        #expect(RainReport.isDue(at: now, askedAt: now - 30 * 60, failed: false))
        #expect(!RainReport.isDue(at: now, askedAt: now - 4 * 60, failed: true))
        #expect(RainReport.isDue(at: now, askedAt: now - 5 * 60, failed: true))
    }

    @Test func scenesPlayTheBestVariantTheyHave() {
        func plays(_ kinds: [String], _ part: Sun.Part, rain: Bool = false) -> String? {
            let scene = WallpaperScene(name: "s", variants: kinds.map { .init(kind: $0, video: "\($0).mov") })
            return scene.playback(in: URL(fileURLWithPath: "/s"), preferring: DayScenes.variants(part, isRaining: rain))?
                .video.deletingPathExtension().lastPathComponent
        }
        #expect(plays(["any", "dusk", "night"], .dusk) == "dusk")
        #expect(plays(["any", "day", "night"], .dawn) == "day")
        #expect(plays(["any", "night"], .day) == "any")
        #expect(plays(["any", "night", "rain"], .night, rain: true) == "rain")
        #expect(plays(["any", "night"], .night, rain: true) == "night")
        #expect(plays(["any"], .night) == "any")
    }

    @Test func settingsLoadAndSurvive() throws {
        let decoder = JSONDecoder()
        #expect(try decoder.decode(AppSettings.self, from: Data("{}".utf8)).dayScenes == .standard)
        #expect(try decoder.decode(DayScenes.self, from: Data(#"{"isOn":true,"place":{"latitude":200,"longitude":0}}"#.utf8))
            == DayScenes(isOn: true))
        var settings = AppSettings()
        settings.dayScenes = DayScenes(isOn: true, place: london, followsRain: true)
        settings.devWeather = DevWeather(isOn: true)
        #expect(try decoder.decode(AppSettings.self, from: JSONEncoder().encode(settings)) == settings)
    }
}
