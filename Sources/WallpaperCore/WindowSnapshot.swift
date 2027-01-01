import CoreGraphics
import Foundation

/// One on-screen window, from the fields `CGWindowListCopyWindowInfo` gives without
/// Screen Recording permission (no titles). Bounds are in global display coordinates:
/// origin at the top left of the main display, y growing downward.
public struct WindowInfo: Equatable, Sendable {
    public let id: CGWindowID
    public let ownerPID: pid_t
    public let ownerName: String
    public let layer: Int
    public let bounds: CGRect
    public let alpha: Double

    public init(id: CGWindowID, ownerPID: pid_t, ownerName: String, layer: Int, bounds: CGRect, alpha: Double) {
        self.id = id
        self.ownerPID = ownerPID
        self.ownerName = ownerName
        self.layer = layer
        self.bounds = bounds
        self.alpha = alpha
    }

    /// Ordinary app windows; menus, the Dock, overlays and our desktop windows use other layers.
    public var isNormal: Bool { layer == 0 }
    /// Windows that hide what is behind them.
    public var isOpaque: Bool { alpha >= 0.99 }

    private static let fullScreenOverlayOwners: Set<String> = [
        "Screenshot",
        "Notification Center",
        "Notification Centre",
    ]

    /// True for full-screen transparent system overlays (such as macOS `Screenshot` /
    /// `screencaptureui` leaving a layer-24 backing window or `Notification Center` /
    /// `Notification Centre` leaving a layer-23 backing window across a display) that should not
    /// block bare-desktop hit testing. Smaller toolbars or banners from the same processes are kept.
    /// Our own overlay (`OverlayWindows`, with `ownPID`) lets clicks through and counts too.
    public func isFullScreenOverlay(on display: CGRect? = nil, ownPID: pid_t) -> Bool {
        guard Self.fullScreenOverlayOwners.contains(ownerName) || ownerPID == ownPID, layer >= 20 else { return false }
        if let display, display.width > 0, display.height > 0 {
            return bounds.width >= display.width * 0.95 && bounds.height >= display.height * 0.95
        }
        return bounds.width >= 800 && bounds.height >= 600
    }
}

/// Where windows were at one moment, front to back.
public struct WindowSnapshot: Equatable, Sendable {
    public let windows: [WindowInfo]

    public init(windows: [WindowInfo]) { self.windows = windows }

    /// Reads the dictionaries `CGWindowListCopyWindowInfo` returns. Malformed entries are skipped.
    public init(windowList: [[String: Any]]) {
        windows = windowList.compactMap { entry in
            guard let id = entry[kCGWindowNumber as String] as? Int,
                  let pid = entry[kCGWindowOwnerPID as String] as? Int,
                  let layer = entry[kCGWindowLayer as String] as? Int,
                  let boundsDict = entry[kCGWindowBounds as String] as? NSDictionary,
                  let bounds = CGRect(dictionaryRepresentation: boundsDict as CFDictionary)
            else { return nil }
            return WindowInfo(id: CGWindowID(id), ownerPID: pid_t(pid),
                              ownerName: entry[kCGWindowOwnerName as String] as? String ?? "",
                              layer: layer, bounds: bounds,
                              alpha: entry[kCGWindowAlpha as String] as? Double ?? 1)
        }
    }

    /// Normal windows that overlap the display, front to back.
    public func windows(on display: CGRect) -> [WindowInfo] {
        windows.filter { $0.isNormal && $0.bounds.intersects(display) }
    }

    /// True when opaque normal windows together hide every point of the display,
    /// as a full-screen app does. Our own windows can be left out with `ignoring`.
    public func isCovered(_ display: CGRect, ignoring pid: pid_t? = nil) -> Bool {
        guard display.width > 0, display.height > 0 else { return false }
        let rects = opaqueRects(on: display, ignoring: pid)
        guard !rects.isEmpty else { return false }
        let xs = Set(rects.flatMap { [$0.minX, $0.maxX] } + [display.minX, display.maxX]).sorted()
        for (left, right) in zip(xs, xs.dropFirst()) where right > left {
            let intervals = mergedYIntervals(in: rects, coveringX: left, to: right)
            guard intervals.count == 1,
                  intervals[0].0 <= display.minY,
                  intervals[0].1 >= display.maxY else { return false }
        }
        return true
    }

    /// Fraction of `display` hidden by opaque normal windows, in `0...1`.
    public func coverage(of display: CGRect, ignoring pid: pid_t? = nil) -> Double {
        let displayArea = Double(display.width * display.height)
        guard displayArea > 0 else { return 0 }
        let rects = opaqueRects(on: display, ignoring: pid)
        guard !rects.isEmpty else { return 0 }
        let xs = Set(rects.flatMap { [$0.minX, $0.maxX] } + [display.minX, display.maxX]).sorted()
        var coveredArea = 0.0
        for (left, right) in zip(xs, xs.dropFirst()) where right > left {
            let width = Double(right - left)
            for (y0, y1) in mergedYIntervals(in: rects, coveringX: left, to: right) {
                coveredArea += width * Double(y1 - y0)
            }
        }
        return min(1, max(0, coveredArea / displayArea))
    }

    /// Regions of `display` that were covered in `previous` and are now uncovered.
    public func newlyUncovered(from previous: WindowSnapshot, on display: CGRect,
                               ignoring pid: pid_t? = nil) -> UncoveredRegion {
        let displayArea = Double(display.width * display.height)
        let fallbackCenter = CGPoint(x: display.midX, y: display.midY)
        guard displayArea > 0, self != previous else {
            return UncoveredRegion(fraction: 0, bounds: .null, center: fallbackCenter)
        }
        let prevRects = previous.opaqueRects(on: display, ignoring: pid)
        guard !prevRects.isEmpty else { return UncoveredRegion(fraction: 0, bounds: .null, center: fallbackCenter) }
        let currRects = opaqueRects(on: display, ignoring: pid)
        let allRects = prevRects + currRects
        let xs = Set(allRects.flatMap { [$0.minX, $0.maxX] } + [display.minX, display.maxX]).sorted()

        var uncoveredArea = 0.0
        var weightedX = 0.0
        var weightedY = 0.0
        var bounds = CGRect.null

        for (left, right) in zip(xs, xs.dropFirst()) where right > left {
            let prevY = mergedYIntervals(in: prevRects, coveringX: left, to: right)
            guard !prevY.isEmpty else { continue }
            let currY = mergedYIntervals(in: currRects, coveringX: left, to: right)
            let diffY = subtractIntervals(currY, from: prevY)
            guard !diffY.isEmpty else { continue }
            let width = Double(right - left)
            let midX = Double((left + right) / 2)
            for (y0, y1) in diffY {
                let height = Double(y1 - y0)
                let area = width * height
                uncoveredArea += area
                weightedX += midX * area
                weightedY += Double((y0 + y1) / 2) * area
                bounds = bounds.union(CGRect(x: left, y: y0, width: right - left, height: y1 - y0))
            }
        }
        guard uncoveredArea > 0 else {
            return UncoveredRegion(fraction: 0, bounds: .null, center: fallbackCenter)
        }
        return UncoveredRegion(
            fraction: min(1, max(0, uncoveredArea / displayArea)),
            bounds: bounds,
            center: CGPoint(x: weightedX / uncoveredArea, y: weightedY / uncoveredArea)
        )
    }

    private func opaqueRects(on display: CGRect, ignoring pid: pid_t?) -> [CGRect] {
        var rects: [CGRect] = []
        rects.reserveCapacity(16)
        for window in windows where window.isNormal && window.isOpaque && window.ownerPID != pid {
            let clipped = window.bounds.intersection(display)
            guard !clipped.isNull && !clipped.isEmpty else { continue }
            rects.append(clipped)
        }
        return rects
    }

    /// Sorted, merged Y intervals of rectangles covering the vertical strip `[left, right]`.
    private func mergedYIntervals(in rects: [CGRect], coveringX left: CGFloat, to right: CGFloat) -> [(CGFloat, CGFloat)] {
        var raw: [(CGFloat, CGFloat)] = []
        for rect in rects where rect.minX <= left && rect.maxX >= right {
            raw.append((rect.minY, rect.maxY))
        }
        guard !raw.isEmpty else { return [] }
        raw.sort { $0.0 < $1.0 }
        var merged: [(CGFloat, CGFloat)] = [raw[0]]
        for (start, end) in raw.dropFirst() {
            if start <= merged[merged.count - 1].1 {
                if end > merged[merged.count - 1].1 {
                    merged[merged.count - 1].1 = end
                }
            } else {
                merged.append((start, end))
            }
        }
        return merged
    }

    /// Returns `a \ b` for sorted, disjoint intervals `a` and `b`.
    private func subtractIntervals(_ b: [(CGFloat, CGFloat)], from a: [(CGFloat, CGFloat)]) -> [(CGFloat, CGFloat)] {
        guard !b.isEmpty else { return a }
        var result: [(CGFloat, CGFloat)] = []
        var j = 0
        for (start, end) in a {
            var cur = start
            while j < b.count && b[j].1 <= cur { j += 1 }
            var k = j
            while k < b.count && b[k].0 < end {
                if b[k].0 > cur { result.append((cur, b[k].0)) }
                cur = max(cur, b[k].1)
                if cur >= end { break }
                k += 1
            }
            if cur < end { result.append((cur, end)) }
        }
        return result
    }

    /// Regions of a display that just became uncovered when windows moved, minimized or closed.
    public struct UncoveredRegion: Equatable, Sendable {
        public let fraction: Double
        public let bounds: CGRect
        public let center: CGPoint

        public init(fraction: Double, bounds: CGRect, center: CGPoint) {
            self.fraction = fraction
            self.bounds = bounds
            self.center = center
        }
    }

    /// True when no normal window is under the point, so a click there lands on the desktop.
    public func isBareDesktop(_ point: CGPoint) -> Bool {
        !windows.contains { $0.isNormal && $0.bounds.contains(point) }
    }

    /// True when a click at `point` lands on bare desktop rather than any visible app window,
    /// floating panel, Dock, menu bar, or popover. Skips invisible/tiny helper windows and
    /// lingering full-screen system overlays like `Screenshot` and `Notification Center` /
    /// `Notification Centre` (#38), and our own click-through overlay.
    public func isDesktopClick(_ point: CGPoint, on display: CGRect? = nil,
                               ownPID: pid_t = ProcessInfo.processInfo.processIdentifier) -> Bool {
        !windows.contains {
            $0.layer >= 0 && $0.alpha > 0.05 && $0.bounds.width >= 20 && $0.bounds.height >= 20
                && !$0.isFullScreenOverlay(on: display, ownPID: ownPID)
                && $0.bounds.contains(point)
        }
    }

    /// The frontmost visible normal window of an app, skipping invisible or tiny helper windows
    /// (e.g. Chrome/Electron/IME tracking windows at layer 0).
    public func frontWindow(of pid: pid_t) -> WindowInfo? {
        windows.first {
            $0.isNormal && $0.ownerPID == pid && $0.alpha > 0.05
                && $0.bounds.width >= 50 && $0.bounds.height >= 50
        }
    }
}
