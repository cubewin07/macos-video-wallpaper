import CoreGraphics
import Foundation
import Testing
@testable import WallpaperCore

struct WindowSnapshotTests {
    let main = CGRect(x: 0, y: 0, width: 2560, height: 1440)
    let side = CGRect(x: 2560, y: -152, width: 1920, height: 1080)

    func window(_ id: Int, pid: pid_t = 100, layer: Int = 0, _ rect: CGRect, alpha: Double = 1) -> WindowInfo {
        WindowInfo(id: CGWindowID(id), ownerPID: pid, ownerName: "App", layer: layer, bounds: rect, alpha: alpha)
    }

    @Test func fullScreenWindowCoversOnlyItsDisplay() {
        let snapshot = WindowSnapshot(windows: [window(1, main)])
        #expect(snapshot.isCovered(main))
        #expect(!snapshot.isCovered(side))
    }

    @Test func windowsTogetherCanCoverADisplay() {
        let left = window(1, CGRect(x: 0, y: 0, width: 1300, height: 1440))
        let right = window(2, CGRect(x: 1280, y: 0, width: 1280, height: 1440))
        #expect(WindowSnapshot(windows: [left, right]).isCovered(main))

        let gap = window(2, CGRect(x: 1310, y: 0, width: 1250, height: 1440))
        #expect(!WindowSnapshot(windows: [left, gap]).isCovered(main))
    }

    @Test func zoomedWindowBelowTheMenuBarDoesNotCover() {
        let zoomed = window(1, CGRect(x: 0, y: 25, width: 2560, height: 1415))
        #expect(!WindowSnapshot(windows: [zoomed]).isCovered(main))
    }

    @Test func transparentOtherLayerAndIgnoredWindowsDoNotCover() {
        #expect(!WindowSnapshot(windows: [window(1, main, alpha: 0.5)]).isCovered(main))
        #expect(!WindowSnapshot(windows: [window(1, layer: 25, main)]).isCovered(main))
        #expect(!WindowSnapshot(windows: [window(1, pid: 7, main)]).isCovered(main, ignoring: 7))
    }

    @Test func hitTestAndFrontWindow() {
        let back = window(1, pid: 200, CGRect(x: 0, y: 0, width: 800, height: 600))
        let front = window(2, pid: 100, CGRect(x: 100, y: 100, width: 400, height: 300))
        let menu = window(3, layer: 24, CGRect(x: 0, y: 0, width: 2560, height: 25))
        let snapshot = WindowSnapshot(windows: [menu, front, back])
        #expect(!snapshot.isBareDesktop(CGPoint(x: 50, y: 50)))
        #expect(snapshot.isBareDesktop(CGPoint(x: 1000, y: 10)))
        #expect(snapshot.frontWindow(of: 100) == front)
        #expect(snapshot.windows(on: side).isEmpty)
    }

    @Test func readsTheWindowListFormat() {
        let entry: [String: Any] = [
            kCGWindowNumber as String: 42, kCGWindowOwnerPID as String: 9, kCGWindowOwnerName as String: "Finder",
            kCGWindowLayer as String: 0, kCGWindowAlpha as String: 1.0,
            kCGWindowBounds as String: CGRect(x: 1, y: 2, width: 3, height: 4).dictionaryRepresentation,
        ]
        let snapshot = WindowSnapshot(windowList: [entry, ["junk": true]])
        #expect(snapshot.windows == [WindowInfo(id: 42, ownerPID: 9, ownerName: "Finder", layer: 0,
                                                bounds: CGRect(x: 1, y: 2, width: 3, height: 4), alpha: 1)])
    }

    @Test func coverageMeasuresFractionWithoutDoubleCountingOverlap() {
        #expect(WindowSnapshot(windows: []).coverage(of: main) == 0)

        let half = window(1, CGRect(x: 0, y: 0, width: 1280, height: 1440))
        let overlap = window(2, CGRect(x: 640, y: 0, width: 640, height: 1440))
        let offscreen = window(3, side)
        let snapshot = WindowSnapshot(windows: [half, overlap, offscreen])
        #expect(abs(snapshot.coverage(of: main) - 0.5) < 0.0001)

        let full = WindowSnapshot(windows: [window(1, pid: 7, main)])
        #expect(full.coverage(of: main) == 1)
        #expect(full.coverage(of: main, ignoring: 7) == 0)
    }

    @Test func newlyUncoveredTracksClosedAndMovedWindows() {
        let big = window(1, CGRect(x: 0, y: 0, width: 1280, height: 1440))
        let small = window(2, CGRect(x: 1280, y: 0, width: 640, height: 720))
        let before = WindowSnapshot(windows: [big, small])

        // Closing `big` uncovers the left half of `main`.
        let afterClose = WindowSnapshot(windows: [small])
        let closed = afterClose.newlyUncovered(from: before, on: main)
        #expect(abs(closed.fraction - 0.5) < 0.0001)
        #expect(closed.bounds == CGRect(x: 0, y: 0, width: 1280, height: 1440))
        #expect(closed.center == CGPoint(x: 640, y: 720))

        // Opening a window uncovers nothing.
        let opened = before.newlyUncovered(from: afterClose, on: main)
        #expect(opened.fraction == 0)
        #expect(opened.bounds.isNull)

        // Moving `small` right by 320 px uncovers a 320 x 720 strip on its old left edge.
        let movedSmall = window(2, CGRect(x: 1600, y: 0, width: 640, height: 720))
        let moved = WindowSnapshot(windows: [big, movedSmall]).newlyUncovered(from: before, on: main)
        #expect(moved.bounds == CGRect(x: 1280, y: 0, width: 320, height: 720))
        #expect(moved.center == CGPoint(x: 1440, y: 360))
    }

    @Test func frontWindowSkipsInvisibleAndTinyHelperWindows() {
        let hidden = window(1, pid: 100, CGRect(x: 0, y: 0, width: 500, height: 500), alpha: 0)
        let tiny = window(2, pid: 100, CGRect(x: 0, y: 0, width: 1, height: 1), alpha: 1)
        let real = window(3, pid: 100, CGRect(x: 100, y: 100, width: 600, height: 400), alpha: 1)
        let snapshot = WindowSnapshot(windows: [hidden, tiny, real])
        #expect(snapshot.frontWindow(of: 100) == real)
    }

    @Test func desktopClickIgnoresHelpersAndDesktopLayersButRejectsChromeAndWindows() {
        let normal = window(1, layer: 0, CGRect(x: 100, y: 100, width: 500, height: 400))
        let menuBar = window(2, layer: 24, CGRect(x: 0, y: 0, width: 2560, height: 30))
        let dock = window(3, layer: 20, CGRect(x: 700, y: 1360, width: 1160, height: 80))
        let popover = window(4, layer: 101, CGRect(x: 1900, y: 40, width: 320, height: 480))
        let invisibleHelper = window(5, layer: 0, CGRect(x: 0, y: 30, width: 2560, height: 1410), alpha: 0)
        let tinyHelper = window(6, layer: 0, CGRect(x: 1500, y: 500, width: 10, height: 10), alpha: 1)
        let desktopWidget = window(7, layer: -2147483601, CGRect(x: 1200, y: 50, width: 200, height: 200))

        let snapshot = WindowSnapshot(windows: [popover, menuBar, dock, normal, invisibleHelper, tinyHelper, desktopWidget])

        #expect(!snapshot.isDesktopClick(CGPoint(x: 200, y: 200)))
        #expect(!snapshot.isDesktopClick(CGPoint(x: 50, y: 15)))
        #expect(!snapshot.isDesktopClick(CGPoint(x: 1000, y: 1400)))
        #expect(!snapshot.isDesktopClick(CGPoint(x: 2000, y: 200)))
        #expect(snapshot.isDesktopClick(CGPoint(x: 1505, y: 505)))
        #expect(snapshot.isDesktopClick(CGPoint(x: 1250, y: 100)))
        #expect(snapshot.isDesktopClick(CGPoint(x: 900, y: 600)))
    }

    @Test func desktopClickIgnoresFullScreenScreenshotOverlayButRejectsToolbarAndNormalWindows() {
        let display = CGRect(x: 0, y: 0, width: 1920, height: 1080)
        let screenshotOverlay = WindowInfo(
            id: 24889, ownerPID: 60047, ownerName: "Screenshot",
            layer: 24, bounds: display, alpha: 1.0
        )
        let screenshotToolbar = WindowInfo(
            id: 24890, ownerPID: 60047, ownerName: "Screenshot",
            layer: 24, bounds: CGRect(x: 660, y: 920, width: 600, height: 64), alpha: 1.0
        )
        let normalApp = window(1, layer: 0, CGRect(x: 100, y: 100, width: 500, height: 400))

        let snapshot = WindowSnapshot(windows: [screenshotOverlay, screenshotToolbar, normalApp])

        // Bare desktop underneath the lingering full-screen Screenshot overlay counts as a desktop click
        #expect(snapshot.isDesktopClick(CGPoint(x: 1200, y: 400), on: display))
        #expect(snapshot.isDesktopClick(CGPoint(x: 1200, y: 400)))
        // Clicking the smaller Screenshot capture toolbar or a real app window is still rejected
        #expect(!snapshot.isDesktopClick(CGPoint(x: 900, y: 950), on: display))
        #expect(!snapshot.isDesktopClick(CGPoint(x: 250, y: 250), on: display))
    }

    @Test func desktopClickIgnoresFullScreenNotificationCenterOverlaysButRejectsBanners() {
        let display = CGRect(x: 0, y: 0, width: 1920, height: 1080)
        for owner in ["Notification Center", "Notification Centre"] {
            let fullOverlay = WindowInfo(
                id: 30001, ownerPID: 500, ownerName: owner,
                layer: 23, bounds: display, alpha: 1.0
            )
            let banner = WindowInfo(
                id: 30002, ownerPID: 500, ownerName: owner,
                layer: 23, bounds: CGRect(x: 1540, y: 40, width: 360, height: 96), alpha: 1.0
            )
            let sidebar = WindowInfo(
                id: 30003, ownerPID: 500, ownerName: owner,
                layer: 23, bounds: CGRect(x: 1540, y: 0, width: 380, height: 1080), alpha: 1.0
            )
            let snapshot = WindowSnapshot(windows: [fullOverlay, banner, sidebar])

            #expect(snapshot.isDesktopClick(CGPoint(x: 800, y: 500), on: display))
            #expect(!snapshot.isDesktopClick(CGPoint(x: 1650, y: 80), on: display))
            #expect(!snapshot.isDesktopClick(CGPoint(x: 1700, y: 500), on: display))
        }

        let otherAppOverlay = WindowInfo(
            id: 30004, ownerPID: 501, ownerName: "OtherApp",
            layer: 24, bounds: display, alpha: 1.0
        )
        #expect(!WindowSnapshot(windows: [otherAppOverlay]).isDesktopClick(CGPoint(x: 800, y: 500), on: display))
    }

    /// While the edge glow shows (#15), clicks still reach companions and click effects.
    @Test func desktopClickIgnoresOurOwnOverlayButNotOurPopover() {
        let display = CGRect(x: 0, y: 0, width: 1920, height: 1080)
        let overlay = WindowInfo(id: 1, ownerPID: 42, ownerName: "Video Wallpaper", layer: 25, bounds: display, alpha: 1)
        let popover = WindowInfo(id: 2, ownerPID: 42, ownerName: "Video Wallpaper", layer: 25,
                                 bounds: CGRect(x: 1500, y: 30, width: 340, height: 500), alpha: 1)
        let snapshot = WindowSnapshot(windows: [popover, overlay])
        #expect(snapshot.isDesktopClick(CGPoint(x: 800, y: 500), on: display, ownPID: 42))
        #expect(snapshot.isDesktopClick(CGPoint(x: 800, y: 500), ownPID: 42))
        #expect(!snapshot.isDesktopClick(CGPoint(x: 1600, y: 100), on: display, ownPID: 42))
        #expect(!snapshot.isDesktopClick(CGPoint(x: 800, y: 500), on: display, ownPID: 7))
    }
}
