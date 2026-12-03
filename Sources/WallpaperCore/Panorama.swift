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
}
