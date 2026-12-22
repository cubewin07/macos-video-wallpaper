import AppKit
import SwiftUI
import WallpaperCore

/// Development aid: with `VWALL_SNAPSHOT_DIR` set, draws companion scenes to PNG files and quits,
/// so their look can be checked without touching the desktop. With `VWALL_ROOT` set too, it also
/// draws the popover and gallery as that folder's settings would fill it.
@MainActor
enum Snapshots {
    static func runIfAsked() {
        guard let path = ProcessInfo.processInfo.environment["VWALL_SNAPSHOT_DIR"] else { return }
        let folder = URL(fileURLWithPath: path)
        try? FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        companions(into: folder)
        // Only from a test folder, never from the user's own settings
        if ProcessInfo.processInfo.environment["VWALL_ROOT"] != nil { interface(into: folder) }
        exit(0)
    }

    private static func interface(into folder: URL) {
        let store = GalleryStore(model: AppModel())
        store.refresh()
        for scheme in [ColorScheme.dark, .light] {
            let suffix = scheme == .dark ? "dark" : "light"
            func popover(_ page: MenuBarView.Page?) {
                render(MenuBarView(store: store, page: page) {}, scheme: scheme,
                       to: folder.appendingPathComponent("popover-\(page?.rawValue ?? "home")-\(suffix).png"))
            }
            popover(nil)
            if scheme == .dark { MenuBarView.Page.allCases.forEach(popover) }
            func gallery(_ name: String, _ view: GalleryView) {
                render(view, scheme: scheme, size: CGSize(width: 980, height: 760),
                       to: folder.appendingPathComponent("gallery-\(name)-\(suffix).png"))
            }
            store.selectedID = store.items.first?.id
            gallery("videos", GalleryView(store: store))
            gallery("companions", GalleryView(store: store, shelf: .companions))
            gallery("effects", GalleryView(store: store, shelf: .effects, effect: .windows))
            gallery("ripple", GalleryView(store: store, shelf: .effects, effect: .ripple))
        }
    }

    /// Lays a view out in an unshown window, waits for its thumbnails, and saves what it draws.
    private static func render(_ view: some View, scheme: ColorScheme, size: CGSize? = nil, to file: URL) {
        let host = NSHostingView(rootView: view
            .background(Color(nsColor: .windowBackgroundColor))
            .environment(\.controlActiveState, .key))
        let window = NSWindow(contentRect: .zero, styleMask: .borderless, backing: .buffered, defer: false)
        window.appearance = NSAppearance(named: scheme == .dark ? .darkAqua : .aqua)
        window.isReleasedWhenClosed = false
        window.contentView = host
        for _ in 0..<2 {
            window.setContentSize(size ?? host.fittingSize)
            host.layoutSubtreeIfNeeded()
            RunLoop.main.run(until: Date(timeIntervalSinceNow: 0.4))
        }
        guard let drawn = host.bitmapImageRepForCachingDisplay(in: host.bounds) else { return }
        host.cacheDisplay(in: host.bounds, to: drawn)
        try? drawn.representation(using: .png, properties: [:])?.write(to: file)
        window.close()
    }

    /// Each companion after a while on a desk with two windows, drawn over grey stand-ins.
    private static func companions(into folder: URL) {
        let screen = CGRect(x: 0, y: 0, width: 1440, height: 900)
        let windows = [CGRect(x: 150, y: 560, width: 420, height: 270), CGRect(x: 700, y: 330, width: 520, height: 300)]
        var world = CompanionWorld(screens: [.init(frame: screen, floorY: 830)])
        world.isSolid = true
        (world.ledges, world.obstacles) = WindowSnapshot(windows: windows.enumerated().map { index, rect in
            WindowInfo(id: CGWindowID(index + 1), ownerPID: 1, ownerName: "App", layer: 0, bounds: rect, alpha: 1)
        }).companionSurfaces(on: world.screens)

        for style in InteractiveWallpaper.Style.allCases where style.isCompanion {
            let settings = InteractiveWallpaper(isOn: true, style: style)
            let scene = CompanionScene(
                population: CompanionPopulation(style: style, homes: [.init(frame: screen, slot: 0, seed: 7)]),
                world: world)
            func run(_ seconds: Double) {
                for _ in 0..<Int(seconds * 120) {
                    scene.population.step(dt: 1.0 / 120, world: world, settings: settings)
                }
            }
            let view = CompanionCanvasView(frame: NSRect(origin: .zero, size: screen.size), scene: scene,
                                           origin: .zero, settings: settings)
            for (index, seconds) in [3.0, 8.0].enumerated() {
                run(seconds)
                write(view, over: windows, to: folder.appendingPathComponent("\(style.rawValue)-\(index).png"))
            }
            // Swung to the right by the hand
            guard let creature = scene.population.firstCreature else { continue }
            scene.population.grab(creature, at: CGPoint(x: 300, y: 200))
            run(1.5)
            scene.population.drag(to: CGPoint(x: 900, y: 200))
            run(0.12)
            write(view, over: windows, to: folder.appendingPathComponent("\(style.rawValue)-held.png"))
        }
    }

    private static func write(_ view: CompanionCanvasView, over windows: [CGRect], to file: URL) {
        guard let drawn = view.bitmapImageRepForCachingDisplay(in: view.bounds) else { return }
        view.cacheDisplay(in: view.bounds, to: drawn)
        let size = view.bounds.size
        let image = NSImage(size: size, flipped: true) { bounds in
            NSColor(white: 0.12, alpha: 1).setFill()
            bounds.fill()
            for window in windows {
                NSColor(white: 0.32, alpha: 1).setFill()
                NSBezierPath(roundedRect: window, xRadius: 10, yRadius: 10).fill()
            }
            drawn.draw(in: bounds, from: .zero, operation: .sourceOver, fraction: 1, respectFlipped: true, hints: nil)
            return true
        }
        guard let tiff = image.tiffRepresentation, let bitmap = NSBitmapImageRep(data: tiff),
              let png = bitmap.representation(using: .png, properties: [:]) else { return }
        try? png.write(to: file)
    }
}
