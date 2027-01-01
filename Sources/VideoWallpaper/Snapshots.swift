import AppKit
import SwiftUI
import WallpaperCore

/// Development aid: with `VWALL_SNAPSHOT_DIR` set, draws companion scenes to PNG files and quits,
/// so their look can be checked without touching the desktop. With `VWALL_ROOT` set too, it also
/// draws the popover and gallery as that folder's settings would fill it. `VWALL_SNAPSHOT_ONLY` is
/// a regular expression that picks files by name, so several runs can share the work.
@MainActor
enum Snapshots {
    private static let environment = ProcessInfo.processInfo.environment
    static var isActive: Bool { environment["VWALL_SNAPSHOT_DIR"] != nil }

    static func runIfAsked() {
        guard let path = environment["VWALL_SNAPSHOT_DIR"] else { return }
        let folder = URL(fileURLWithPath: path)
        try? FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        companions(into: folder)
        // Only from a test folder, never from the user's own settings
        if environment["VWALL_ROOT"] != nil { interface(into: folder) }
        exit(0)
    }

    private static func isWanted(_ name: String) -> Bool {
        environment["VWALL_SNAPSHOT_ONLY"].map { name.range(of: $0, options: .regularExpression) != nil } ?? true
    }

    private static func interface(into folder: URL) {
        let store = GalleryStore(model: AppModel())
        store.refresh()
        // Picture sizes are read in the background
        RunLoop.main.run(until: Date(timeIntervalSinceNow: 0.3))
        for scheme in [ColorScheme.dark, .light] {
            let suffix = scheme == .dark ? "dark" : "light"
            func draw(_ name: String, _ view: @autoclosure () -> some View, size: CGSize? = nil) {
                guard isWanted("\(name)-\(suffix)") else { return }
                render(view(), scheme: scheme, size: size, to: folder.appendingPathComponent("\(name)-\(suffix).png"))
            }
            for page in [nil] + MenuBarView.Page.allCases.map(Optional.some) {
                store.popoverPage = page
                draw("popover-\(page?.rawValue ?? "home")", MenuBarView(store: store) {})
            }
            draw("recap-card", RecapCard(content: .example, day: .now, isStill: true))
            let window = CGSize(width: 980, height: 760)
            store.selectedID = store.items.first?.id
            draw("gallery-videos", GalleryView(store: store), size: window)
            draw("gallery-companions", GalleryView(store: store, shelf: .companions), size: window)
            draw("gallery-other", GalleryView(store: store, shelf: .companions, companion: .koi), size: window)
            draw("gallery-windows", GalleryView(store: store, shelf: .effects, effect: .windows), size: window)
            draw("gallery-evening", GalleryView(store: store, shelf: .effects, effect: .evening), size: window)
            draw("gallery-weather", GalleryView(store: store, shelf: .effects, effect: .weather), size: window)
            draw("gallery-toys", GalleryView(store: store, shelf: .effects, effect: .toys), size: window)
            draw("gallery-ripple", GalleryView(store: store, shelf: .effects, effect: .ripple), size: window)
            draw("gallery-small", GalleryView(store: store), size: CGSize(width: 920, height: 620))
            store.side = .lockScreen
            draw("gallery-lock", GalleryView(store: store), size: window)
            if let item = store.items.last { store.select(item) }
            draw("gallery-preview", GalleryView(store: store), size: window)
            store.side = .desktop
            if let path = store.desktopVideos.first?.path {
                draw("studio", StudioView(store: store, source: URL(fileURLWithPath: path)) {})
            }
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
        world.furnish(with: WindowSnapshot(windows: windows.enumerated().map { index, rect in
            WindowInfo(id: CGWindowID(index + 1), ownerPID: 1, ownerName: "App", layer: 0, bounds: rect, alpha: 1)
        }))

        if isWanted("toys") { toys(world, over: windows, into: folder) }
        for kind in DeskWeather.Kind.allCases where isWanted("weather-\(kind.rawValue)") {
            weather(kind, world, over: windows, into: folder)
        }
        for style in InteractiveWallpaper.Style.allCases where style.isCompanion && isWanted(style.rawValue) {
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

    /// The toys falling, then at rest with a fox among them.
    private static func toys(_ world: CompanionWorld, over windows: [CGRect], into folder: URL) {
        let settings = InteractiveWallpaper(isOn: true, style: .fox)
        let home = CompanionPopulation.Home(frame: world.screens[0].frame, slot: 0, seed: 7)
        let scene = CompanionScene(population: CompanionPopulation(style: .fox, homes: [home]), world: world)
        scene.population.stock(DeskToys(isOn: true, scale: 1.3), in: world)
        let view = CompanionCanvasView(frame: NSRect(origin: .zero, size: home.frame.size), scene: scene, origin: .zero,
                                       settings: settings)
        for (index, seconds) in [0.35, 0.4, 2.0, 4.0].enumerated() {
            for _ in 0..<Int(seconds * 120) {
                scene.population.step(dt: FixedStepClock.step, world: world, settings: settings)
            }
            write(view, over: windows, to: folder.appendingPathComponent("toys-\(index).png"))
        }
    }

    /// A while into the weather, with a fox and the toys out in it.
    private static func weather(_ kind: DeskWeather.Kind, _ world: CompanionWorld, over windows: [CGRect], into folder: URL) {
        let settings = InteractiveWallpaper(isOn: true, style: .fox)
        let home = CompanionPopulation.Home(frame: world.screens[0].frame, slot: 0, seed: 7)
        let scene = CompanionScene(population: CompanionPopulation(style: .fox, homes: [home]), world: world)
        scene.population.stock(DeskToys(isOn: true), in: world)
        scene.weather.set(DeskWeather(isOn: true, kind: kind, amount: 1, wind: 0.3))
        for _ in 0..<(60 * 75) { scene.step(2, settings: settings) }
        let view = CompanionCanvasView(frame: NSRect(origin: .zero, size: home.frame.size), scene: scene, origin: .zero,
                                       settings: settings)
        write(view, over: windows, to: folder.appendingPathComponent("weather-\(kind.rawValue).png"))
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
