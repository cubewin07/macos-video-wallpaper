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
        let items = settings.gallery(lockVideos: [])
        #expect(items.map(\.path) == ["/v/a.mov", "/v/wide.mov"])
        #expect(items.map(\.isPanorama) == [false, true])
        #expect(items[0].displays.isEmpty)

        settings.forget("/v/wide.mov")
        #expect(settings.panorama == nil)
        #expect(settings.gallery(lockVideos: [])[0].displays == ["A"])
    }
}
