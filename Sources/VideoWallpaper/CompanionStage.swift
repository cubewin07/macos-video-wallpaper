import AppKit
import QuartzCore
import WallpaperCore

/// Hosts one transparent desktop-layer companion window (`desktopWindow + 2`) per active display
/// and moves the companions that live on them (#17). While they roam, all displays are one desk.
@MainActor
final class CompanionStage: NSObject {
    private struct Entry {
        let slot: Int
        let window: NSWindow
        var view: CompanionCanvasView?
    }

    /// What the companions were born from; any change to it starts them afresh.
    private struct Birth: Equatable {
        /// Nil while there are only toys and weather.
        var style: InteractiveWallpaper.Style?
        var variant: Int?
        var roams: Bool
        var displays: [String]
    }

    var settings = InteractiveWallpaper.standard {
        didSet {
            guard settings != oldValue else { return }
            entries.values.forEach {
                $0.view?.settings = settings
                $0.view?.needsDisplay = true
            }
        }
    }

    /// The toys that are out, whoever lives on the desk.
    var toys = DeskToys.standard {
        didSet {
            guard toys != oldValue else { return }
            scenes.forEach { $0.population.stock(toys, in: $0.world) }
        }
    }
    /// What falls over all of it.
    var weather = DeskWeather.standard {
        didSet { if weather != oldValue { scenes.forEach { $0.weather.set(weather) } } }
    }
    private var hasCompanion = false
    /// A companion's own choices hold only while it is there.
    private var usesWindows: Bool { !hasCompanion || settings.usesWindows }
    private var roams: Bool { !hasCompanion || settings.roams }

    private var entries: [String: Entry] = [:]
    private var scenes: [CompanionScene] = []
    private var born: Birth?
    private var displaySlots: [String: Int] = [:]
    private var link: CADisplayLink?
    private weak var linkHost: NSView?
    private var lastTick: CFTimeInterval?
    private var clock = FixedStepClock()
    private var windows = WindowSnapshot(windows: [])
    private var lastWindowRead: CFTimeInterval = 0
    /// Asked for while a mouse button is down, so a window being dragged keeps its riders.
    var readWindows: (() -> Void)?
    private var pointer = PointerTracker()
    private lazy var grabber = GrabPanel(
        onPress: { [weak self] point in self?.press(at: point) },
        onDrag: { [weak self] point in self?.dragHeld(to: point) },
        onRelease: { [weak self] point in self?.letGo(at: point) })
    /// The press in progress.
    private var hand: CompanionHand?

    func updateWindows(_ snapshot: WindowSnapshot) {
        windows = snapshot
        for scene in scenes {
            let pointer = scene.world.pointer
            scene.world = furnished(scene.world.screens)
            scene.world.pointer = pointer
        }
    }

    private func furnished(_ screens: [CompanionWorld.Screen]) -> CompanionWorld {
        var world = CompanionWorld(screens: screens)
        if usesWindows { world.furnish(with: windows) }
        return world
    }

    func sync(
        companion: Bool,
        toys: DeskToys,
        weather: DeskWeather,
        displayIDs: Set<String>,
        pausedDisplays: Set<String>,
        settings: InteractiveWallpaper
    ) {
        hasCompanion = companion && settings.style.isCompanion
        self.settings = settings
        self.toys = toys
        self.weather = weather
        guard hasCompanion || toys.isOn || weather.isOn, !displayIDs.isEmpty else {
            stop()
            return
        }

        var screens: [(id: String, screen: NSScreen, bounds: CGRect)] = []
        for screen in NSScreen.screens {
            guard let id = screen.displayUUID, let number = screen.displayID, displayIDs.contains(id) else { continue }
            screens.append((id, screen, CGDisplayBounds(number)))
        }
        screens.sort { ($0.bounds.minX, $0.bounds.minY, $0.id) < ($1.bounds.minX, $1.bounds.minY, $1.id) }

        for (id, entry) in entries where !screens.contains(where: { $0.id == id }) {
            entry.window.close()
            entries[id] = nil
        }
        var usedSlots = Set(entries.values.map(\.slot))
        for (id, screen, _) in screens {
            if let entry = entries[id] {
                if entry.window.frame != screen.frame { entry.window.setFrame(screen.frame, display: false) }
            } else {
                var slot = displaySlots[id] ?? 0
                while usedSlots.contains(slot) { slot += 1 }
                usedSlots.insert(slot)
                displaySlots[id] = slot
                entries[id] = Entry(slot: slot, window: makeWindow(on: screen))
            }
        }

        // The menu bar and Dock mark where the usable floor is
        let primaryHeight = NSScreen.screens.first?.frame.height ?? 0
        let worldScreens = screens.map { item in
            CompanionWorld.Screen(frame: item.bounds, floorY: primaryHeight - item.screen.visibleFrame.minY,
                                  isActive: !pausedDisplays.contains(item.id))
        }
        let birth = Birth(style: hasCompanion ? settings.style : nil, variant: hasCompanion ? settings.variant : nil,
                          roams: roams, displays: screens.map(\.id))
        let groups = roams ? [Array(screens.indices)] : screens.indices.map { [$0] }
        if birth != born || scenes.count != groups.count {
            born = birth
            dropHand()
            // Another companion on the same desk finds the snow and the toys as they were
            let before = scenes.count == groups.count ? scenes : []
            scenes = groups.map { group in
                let homes = group.compactMap { index -> CompanionPopulation.Home? in
                    let (id, _, bounds) = screens[index]
                    guard let slot = entries[id]?.slot else { return nil }
                    return .init(frame: bounds, slot: slot, seed: CompanionSeed.hash(id))
                }
                return CompanionScene(
                    population: CompanionPopulation(style: birth.style, homes: homes, variant: birth.variant),
                    world: furnished(group.map { worldScreens[$0] }))
            }
            for (old, new) in zip(before, scenes) {
                new.population.adopt(old.population.toyBox)
                new.weather = old.weather
            }
            for scene in scenes { scene.weather.set(weather) }
            entries.keys.forEach { entries[$0]?.view = nil }
        }

        for (group, scene) in zip(groups, scenes) {
            scene.world = furnished(group.map { worldScreens[$0] })
            scene.population.stock(toys, in: scene.world)
            for index in group {
                let (id, screen, bounds) = screens[index]
                guard let entry = entries[id] else { continue }
                let frame = NSRect(origin: .zero, size: screen.frame.size)
                if let view = entry.view {
                    view.frame = frame
                    view.origin = bounds.origin
                    view.needsDisplay = true
                } else {
                    let view = CompanionCanvasView(frame: frame, scene: scene, origin: bounds.origin,
                                                   settings: settings)
                    view.wantsLayer = true
                    entry.window.contentView = view
                    fadeIn(entry.window)
                    entries[id]?.view = view
                    if linkHost !== view { invalidateLink() }
                }
            }
        }

        ensureDisplayLink()
        let anyPlaying = worldScreens.contains(where: \.isActive)
        if !anyPlaying {
            lastTick = nil
            dropHand()
        }
        link?.isPaused = !anyPlaying
    }

    func handleClick(at quartzPoint: CGPoint, displayID: String) {
        guard let scene = entries[displayID]?.view?.scene,
              !scene.world.isFrozen(quartzPoint) else { return }
        scene.population.handleClick(at: quartzPoint, world: scene.world, settings: settings)
        redraw()
    }

    /// A click on the desktop blows snow and leaves about.
    func puff(at quartzPoint: CGPoint, displayID: String) {
        guard weather.isOn, let scene = entries[displayID]?.view?.scene, !scene.world.isFrozen(quartzPoint) else { return }
        scene.weather.puff(at: quartzPoint)
    }

    // MARK: - Picking companions up

    private func quartz(_ appKit: NSPoint) -> CGPoint {
        InteractiveWallpaper.quartzPoint(fromAppKit: appKit, primaryHeight: NSScreen.screens.first?.frame.height ?? 0)
    }

    /// Tells each desk where the pointer is, and puts the grab panel under it while it is over a
    /// creature, so a press there reaches the creature instead of the desktop.
    private func followPointer(dt: Double) {
        guard (hasCompanion && settings.followsCursor) || toys.isOn || weather.isOn else {
            for scene in scenes { scene.world.pointer = nil }
            dropHand()
            return
        }
        let mouse = NSEvent.mouseLocation
        let point = quartz(mouse)
        let tracked = pointer.update(to: point, dt: dt)
        let pressed = NSEvent.pressedMouseButtons != 0
        let scene = scenes.first { scene in scene.world.screens.contains { $0.isActive && $0.frame.contains(point) } }
        let onDesktop = hand != nil || (scene != nil && windows.isDesktopClick(point))
        let isNoticed = onDesktop && (!hasCompanion || settings.followsCursor)
        for other in scenes { other.world.pointer = other === scene && isNoticed ? tracked : nil }
        // Never appear under a button already held: that is someone selecting or dragging files
        if hand == nil {
            if !pressed, onDesktop, let scene, let creature = scene.population.creature(at: point, settings: settings),
               creature.isToy || settings.followsCursor {
                grabber.show(at: mouse)
            } else if !pressed {
                grabber.orderOut(nil)
            }
        }
    }

    private func press(at appKit: NSPoint) {
        let point = quartz(appKit)
        guard let scene = scenes.first(where: { $0.world.screens.contains { $0.frame.contains(point) } }) else { return }
        // Shown over a toy, the panel must not pick up a companion that is not to be played with
        hand = CompanionHand(pressing: point, in: scene, settings: settings,
                             toysOnly: !hasCompanion || !settings.followsCursor)
    }

    private func dragHeld(to appKit: NSPoint) {
        hand?.move(to: quartz(appKit))
    }

    private func letGo(at appKit: NSPoint) {
        guard let hand else { return }
        self.hand = nil
        hand.end(at: quartz(appKit), settings: settings)
        grabber.orderOut(nil)
        redraw()
    }

    /// Ends a press whose release will never come: hiding the panel takes the button up with it.
    private func dropHand() {
        hand?.cancel()
        hand = nil
        grabber.orderOut(nil)
    }

    func stop() {
        dropHand()
        pointer.reset()
        invalidateLink()
        lastTick = nil
        entries.values.forEach { fadeOut($0.window) }
        entries = [:]
        scenes = []
        born = nil
        displaySlots = [:]
        clock.reset()
    }

    /// Creatures come and go softly instead of popping in and out.
    private func fadeIn(_ window: NSWindow) {
        window.alphaValue = 0
        window.orderFront(nil)
        NSAnimationContext.runAnimationGroup { context in
            context.duration = 0.6
            window.animator().alphaValue = 1
        }
    }

    private func fadeOut(_ window: NSWindow) {
        NSAnimationContext.runAnimationGroup { context in
            context.duration = 0.35
            window.animator().alphaValue = 0
        } completionHandler: {
            MainActor.assumeIsolated { window.close() }
        }
    }

    private func invalidateLink() {
        link?.invalidate()
        link = nil
        linkHost = nil
    }

    private func ensureDisplayLink() {
        guard link == nil, let host = entries.values.compactMap(\.view).first else { return }
        let link = host.displayLink(target: self, selector: #selector(tick))
        link.preferredFrameRateRange = CAFrameRateRange(minimum: 24, maximum: 60, preferred: 60)
        link.add(to: .main, forMode: .common)
        self.link = link
        self.linkHost = host
    }

    private func makeWindow(on screen: NSScreen) -> NSWindow {
        let window = NSWindow(contentRect: screen.frame, styleMask: .borderless, backing: .buffered, defer: false)
        window.setFrame(screen.frame, display: false)
        // Above Player's video window (+1), strictly below desktop icons and every app window.
        window.level = NSWindow.Level(rawValue: Int(CGWindowLevelForKey(.desktopWindow)) + 2)
        window.collectionBehavior = [.canJoinAllSpaces, .stationary, .ignoresCycle]
        window.ignoresMouseEvents = true
        window.isOpaque = false
        window.backgroundColor = .clear
        window.hasShadow = false
        window.isReleasedWhenClosed = false
        return window
    }

    @objc private func tick(_ link: CADisplayLink) {
        let dt = lastTick.map { max(0, link.timestamp - $0) } ?? 0
        lastTick = link.timestamp
        if usesWindows && NSEvent.pressedMouseButtons != 0 && link.timestamp - lastWindowRead > 0.1 {
            lastWindowRead = link.timestamp
            readWindows?()
        }
        followPointer(dt: dt)
        let steps = clock.steps(for: dt)
        guard steps > 0 else { return }
        for scene in scenes { scene.step(steps, settings: settings) }
        redraw()
    }

    private func redraw() {
        entries.values.forEach { $0.view?.needsDisplay = true }
    }
}
