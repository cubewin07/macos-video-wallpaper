import CoreGraphics

/// Layout for one video spread across monitors as they are arranged in System Settings.
/// Works in points, so monitors of different pixel density get the same slice per point,
/// and the space between monitors in the arrangement is cropped away with no gap.
public enum Panorama {
    /// The smallest rectangle holding every monitor; the video fills it, cropped to its shape.
    public static func union(_ displays: [CGRect]) -> CGRect {
        displays.reduce(CGRect.null) { $0.union($1) }
    }

    /// Where the spread video's layer goes inside one monitor's window: the whole union, moved
    /// so the monitor's corner is the window's origin. All frames must share one coordinate space.
    public static func layerFrame(for display: CGRect, in union: CGRect) -> CGRect {
        union.offsetBy(dx: -display.minX, dy: -display.minY)
    }

    /// The video scaled to fill `area` (no bars), moved so `focus` sits as near the middle as the
    /// edges allow. `area` is y-up like AppKit; `focus` is y-down from the picture's top left.
    /// With the centre as focus this is what `resizeAspectFill` draws.
    public static func fillFrame(video: CGSize, in area: CGRect, focus: WallpaperScene.Focus) -> CGRect {
        guard video.width > 0, video.height > 0 else { return area }
        let scale = max(area.width / video.width, area.height / video.height)
        let size = CGSize(width: video.width * scale, height: video.height * scale)
        func place(_ middle: CGFloat, _ point: CGFloat, _ length: CGFloat, _ low: CGFloat, _ high: CGFloat) -> CGFloat {
            min(low, max(high - length, middle - point * length))
        }
        return CGRect(x: place(area.midX, focus.x, size.width, area.minX, area.maxX),
                      y: place(area.midY, 1 - focus.y, size.height, area.minY, area.maxY),
                      width: size.width, height: size.height)
    }
}

/// How well a video fills the monitors it is spread across.
public struct PanoramaFit: Equatable, Sendable {
    /// Share of the video still on screen after cropping it to fill the monitors, 0 to 1.
    public let visible: Double
    /// True when the video is too narrow, so its top and bottom are cut; false when its sides are.
    public let cutsTopAndBottom: Bool
    /// How many of these monitors, side by side, the video is wide enough for.
    public let monitorsWide: Double

    /// Less than a tenth of the picture lost.
    public var isGood: Bool { visible >= 0.9 }
}

extension Panorama {
    public static func fit(video: CGSize, displays: [CGRect]) -> PanoramaFit? {
        let area = union(displays)
        guard video.width > 0, video.height > 0, !displays.isEmpty, area.width > 0, area.height > 0 else { return nil }
        let videoAspect = video.width / video.height
        let areaAspect = area.width / area.height
        let monitorAspect = displays.map { $0.width / $0.height }.reduce(0, +) / Double(displays.count)
        return PanoramaFit(visible: min(videoAspect, areaAspect) / max(videoAspect, areaAspect),
                           cutsTopAndBottom: videoAspect < areaAspect,
                           monitorsWide: videoAspect / monitorAspect)
    }

    /// The neighbouring monitors (left to right, two or more) the video fills best; more monitors
    /// win a near tie. Empty with fewer than two monitors.
    public static func bestSpan(video: CGSize, displays: [(id: String, frame: CGRect)]) -> [String] {
        let row = displays.sorted { $0.frame.minX < $1.frame.minX }
        guard row.count >= 2 else { return [] }
        var best: (ids: [String], visible: Double) = ([], -1)
        for start in row.indices {
            for end in row.indices where end > start {
                let run = Array(row[start...end])
                guard let fit = fit(video: video, displays: run.map(\.frame)) else { continue }
                if fit.visible > best.visible + 0.02
                    || (fit.visible >= best.visible - 0.02 && run.count > best.ids.count) {
                    best = (run.map(\.id), fit.visible)
                }
            }
        }
        return best.ids
    }

    /// Short names from the arrangement, clearer than two similar model names:
    /// Left/Right (Middle), or Top/Bottom, else Monitor 1, 2… from the left.
    public static func labels(_ displays: [(id: String, frame: CGRect)]) -> [String: String] {
        guard displays.count > 1 else { return Dictionary(uniqueKeysWithValues: displays.map { ($0.id, "Desktop") }) }
        let byX = displays.sorted { $0.frame.midX < $1.frame.midX }
        let byY = displays.sorted { $0.frame.midY > $1.frame.midY }
        let sideBySide = zip(byX, byX.dropFirst()).allSatisfy { $0.frame.maxX <= $1.frame.minX + 1 }
        let stacked = zip(byY, byY.dropFirst()).allSatisfy { $0.frame.minY >= $1.frame.maxY - 1 }
        func name(_ list: [(id: String, frame: CGRect)], _ words: [String]) -> [String: String] {
            Dictionary(uniqueKeysWithValues: zip(list.map(\.id), words))
        }
        if sideBySide && displays.count == 2 { return name(byX, ["Left", "Right"]) }
        if sideBySide && displays.count == 3 { return name(byX, ["Left", "Middle", "Right"]) }
        if stacked && displays.count == 2 { return name(byY, ["Top", "Bottom"]) }
        return name(byX, byX.indices.map { "Monitor \($0 + 1)" })
    }
}
