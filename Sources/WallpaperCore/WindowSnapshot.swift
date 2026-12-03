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
        let rects = windows
            .filter { $0.isNormal && $0.isOpaque && $0.ownerPID != pid }
            .map { $0.bounds.intersection(display) }
            .filter { !$0.isNull && !$0.isEmpty }
        guard !rects.isEmpty else { return false }
        // Split the display along every window edge; each cell is wholly inside or outside a window.
        let xs = Set(rects.flatMap { [$0.minX, $0.maxX] } + [display.minX, display.maxX]).sorted()
        let ys = Set(rects.flatMap { [$0.minY, $0.maxY] } + [display.minY, display.maxY]).sorted()
        for (left, right) in zip(xs, xs.dropFirst()) {
            for (top, bottom) in zip(ys, ys.dropFirst()) {
                let center = CGPoint(x: (left + right) / 2, y: (top + bottom) / 2)
                if !rects.contains(where: { $0.contains(center) }) { return false }
            }
        }
        return true
    }

    /// True when no normal window is under the point, so a click there lands on the desktop.
    public func isBareDesktop(_ point: CGPoint) -> Bool {
        !windows.contains { $0.isNormal && $0.bounds.contains(point) }
    }

    /// The frontmost normal window of an app, such as the one `NSWorkspace` reports as active.
    public func frontWindow(of pid: pid_t) -> WindowInfo? {
        windows.first { $0.isNormal && $0.ownerPID == pid }
    }
}
