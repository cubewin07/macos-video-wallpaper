import CoreGraphics
import Foundation
import Testing
@testable import WallpaperCore

struct PanoramaTests {
    // This Mac's arrangement, in AppKit coordinates (y up): a 1080p monitor to the right, lower.
    let main = CGRect(x: 0, y: 0, width: 2560, height: 1440)
    let side = CGRect(x: 2560, y: 208, width: 1920, height: 1080)

    @Test func layersLineUpAcrossMonitors() {
        let union = Panorama.union([main, side])
        #expect(union == CGRect(x: 0, y: 0, width: 4480, height: 1440))
        #expect(Panorama.layerFrame(for: main, in: union) == CGRect(x: 0, y: 0, width: 4480, height: 1440))
        // The side window shows the part of the video that starts 2560 points in and 208 up.
        let sideLayer = Panorama.layerFrame(for: side, in: union)
        #expect(sideLayer == CGRect(x: -2560, y: -208, width: 4480, height: 1440))
        // The same point of the video lands at the same screen point from either window.
        let videoPoint = CGPoint(x: 3000, y: 900)
        #expect(CGPoint(x: videoPoint.x + sideLayer.minX + side.minX, y: videoPoint.y + sideLayer.minY + side.minY) == videoPoint)
    }

    @Test func panoramaReplacesPerMonitorVideosAndIsForgotten() {
        var settings = AppSettings(videos: ["A": "/v/a.mov"], library: ["/v/a.mov"], panorama: "/v/wide.mov")
        #expect(settings.hasDesktopVideo)
        let items = settings.gallery(lockVideos: [], connected: ["A"])
        #expect(items.map(\.path) == ["/v/a.mov", "/v/wide.mov"])
        #expect(items.map(\.isPanorama) == [false, true])
        #expect(items[0].displays.isEmpty)

        settings.forget("/v/wide.mov")
        #expect(settings.panorama == nil)
        #expect(settings.gallery(lockVideos: [], connected: ["A"])[0].displays == ["A"])
    }
}

struct PanoramaFitTests {
    let main = CGRect(x: 0, y: 0, width: 2560, height: 1440)
    let side = CGRect(x: 2560, y: 208, width: 1920, height: 1080)

    @Test func ordinaryVideoIsTooNarrowForTwoMonitors() throws {
        // 16:9 over a 4480 x 1440 union: about 57% of the height stays.
        let fit = try #require(Panorama.fit(video: CGSize(width: 1920, height: 1080), displays: [main, side]))
        #expect(fit.cutsTopAndBottom)
        #expect(abs(fit.visible - 0.571) < 0.01)
        #expect(!fit.isGood)
        #expect(abs(fit.monitorsWide - 1) < 0.01)
    }

    @Test func wideVideoFits() throws {
        let fit = try #require(Panorama.fit(video: CGSize(width: 4480, height: 1440), displays: [main, side]))
        #expect(fit.isGood && fit.visible == 1)
        #expect(abs(fit.monitorsWide - 1.75) < 0.01)
    }

    @Test func bestSpanPicksTheMonitorsTheVideoFills() {
        let a = CGRect(x: 0, y: 0, width: 1920, height: 1080)
        let b = CGRect(x: 1920, y: 0, width: 1920, height: 1080)
        let c = CGRect(x: 3840, y: 0, width: 1920, height: 1080)
        let three = [(id: "A", frame: a), (id: "B", frame: b), (id: "C", frame: c)]
        #expect(Panorama.bestSpan(video: CGSize(width: 3840, height: 1080), displays: three) == ["A", "B"])
        #expect(Panorama.bestSpan(video: CGSize(width: 5760, height: 1080), displays: three) == ["A", "B", "C"])
        #expect(Panorama.bestSpan(video: CGSize(width: 1920, height: 1080), displays: [three[0]]).isEmpty)
    }

    @Test func labelsFollowTheArrangement() {
        #expect(Panorama.labels([(id: "M", frame: main), (id: "S", frame: side)]) == ["M": "Left", "S": "Right"])
        let top = CGRect(x: 0, y: 1440, width: 1920, height: 1080)
        #expect(Panorama.labels([(id: "M", frame: main), (id: "T", frame: top)]) == ["T": "Top", "M": "Bottom"])
        #expect(Panorama.labels([(id: "M", frame: main)]) == ["M": "Desktop"])
    }

    @Test func panoramaCanCoverSomeMonitors() {
        var settings = AppSettings(videos: ["A": "/v/a.mov", "C": "/v/c.mov"], library: ["/v/a.mov", "/v/c.mov"],
                                   panorama: "/v/wide.mov")
        settings.panoramaDisplays = ["A", "B"]
        #expect(settings.spannedDisplays(connected: ["A", "B", "C"]) == ["A", "B"])
        let items = settings.gallery(lockVideos: [], connected: ["A", "B", "C"])
        #expect(items.first { $0.path == "/v/wide.mov" }?.displays == ["A", "B"])
        #expect(items.first { $0.path == "/v/a.mov" }?.displays == [])
        #expect(items.first { $0.path == "/v/c.mov" }?.displays == ["C"])
        settings.panoramaDisplays = nil
        #expect(settings.spannedDisplays(connected: ["A", "C"]) == ["A", "C"])
    }

    @Test func forgettingThePanoramaForgetsItsMonitors() {
        var settings = AppSettings(library: ["/v/wide.mov", "/v/b.mov"], panorama: "/v/wide.mov")
        settings.panoramaDisplays = ["A", "B"]
        settings.forget("/v/wide.mov")
        #expect(settings.panorama == nil && settings.panoramaDisplays == nil)
        settings.panorama = "/v/b.mov"
        #expect(settings.spannedDisplays(connected: ["A", "B", "C"]) == ["A", "B", "C"])
    }
}
