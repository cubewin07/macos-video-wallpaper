import AVFoundation
import ServiceManagement
import SwiftUI
import WallpaperCore

struct GalleryView: View {
    /// What the library under the monitors lists.
    enum Shelf: String, CaseIterable {
        case videos = "Videos", companions = "Companions", effects = "Effects"
    }

    let store: GalleryStore
    @State private var shelf: Shelf
    /// Looked at in the inspector. Looking changes nothing on the desktop.
    @State private var companion: InteractiveWallpaper.Style
    @State private var effect: EffectChoice
    @State private var isDropTarget = false

    init(store: GalleryStore, shelf: Shelf = .videos, companion: InteractiveWallpaper.Style? = nil,
         effect: EffectChoice? = nil) {
        self.store = store
        let inUse = store.interactive.style
        _shelf = State(initialValue: shelf)
        _companion = State(initialValue: companion ?? (inUse.isCompanion ? inUse : .fox))
        _effect = State(initialValue: effect ?? EffectChoice.allCases.first { $0.style == inUse } ?? .ripple)
    }

    var body: some View {
        VStack(spacing: 0) {
            monitors
                .padding(.horizontal, 20)
                .padding(.top, 14)
                .padding(.bottom, 10)
            Divider()
            HStack(spacing: 0) {
                library
                    .padding(.horizontal, 20)
                    .padding(.top, 12)
                Divider()
                Inspector(store: store, shelf: shelf, companion: companion, effect: effect)
                    .frame(width: 290)
                    .background(.bar)
            }
        }
        .frame(minWidth: 920, minHeight: 620)
        // Companions and effects are drawn on the desktop only.
        .onChange(of: store.side) { if store.side == .lockScreen { shelf = .videos } }
        .onChange(of: store.targetID) { store.lockPreviewID = nil }
        .sheet(item: Binding(get: { store.studio }, set: { store.studio = $0 })) { source in
            StudioView(store: store, source: source.url) { store.studio = nil }
        }
    }

    /// Which side of the monitors is shown and what plays, the monitors, and one line under them
    /// about the selected one.
    private var monitors: some View {
        VStack(spacing: 10) {
            HStack(spacing: 10) {
                Picker("Show", selection: Binding(
                    get: { store.side }, set: { side in withAnimation(.smooth) { store.side = side } })) {
                    Text("Desktop").tag(GalleryStore.Side.desktop)
                    Text("Lock Screen").tag(GalleryStore.Side.lockScreen)
                }
                .pickerStyle(.segmented)
                .labelsHidden()
                .fixedSize()
                .help("See and set the monitors’ desktops or lock screens")
                if store.side == .desktop {
                    Text(store.playbackSummary).foregroundStyle(.secondary).lineLimit(1)
                }
                Spacer()
                if store.side == .desktop {
                    if store.displays.count > 1 { LayoutPicker(store: store) }
                    PauseAllButton(store: store).buttonStyle(.borderless)
                }
                Button { store.showsSettings.toggle() } label: {
                    Image(systemName: "gearshape").frame(width: 24, height: 24).contentShape(Rectangle())
                }
                .buttonStyle(.borderless)
                .help("Settings")
                .accessibilityLabel("Settings")
                .popover(isPresented: Binding(get: { store.showsSettings }, set: { store.showsSettings = $0 }),
                         arrowEdge: .bottom) {
                    SettingsControls(store: store).font(.callout).padding(16).frame(width: 320, alignment: .leading)
                }
            }
            .frame(minHeight: 24)
            MonitorStage(store: store)
                .frame(height: 188)
            HStack(spacing: 10) {
                if store.side == .lockScreen { LockStatus(store: store) } else { desktopStatus }
            }
            .frame(minHeight: 22)
        }
    }

    @ViewBuilder private var desktopStatus: some View {
        if let panorama = store.panorama {
            let name = panorama.deletingPathExtension().lastPathComponent
            if let text = store.fitText(panorama.path) {
                FitLine(store: store, name: name, text: text, isGood: store.fit(panorama.path)?.isGood ?? true)
            } else {
                status(name, "Spanned across \(store.names(store.spannedIDs))")
                Spacer(minLength: 8)
            }
        } else if let display = store.target {
            status(store.title(display), caption(display))
            Spacer(minLength: 8)
            if display.video != nil {
                let isPaused = store.pausedDisplays.contains(display.id)
                if store.displays.count > 1, !display.isMissing {
                    Button(isPaused ? "Resume" : "Pause") { store.setPaused(!isPaused, display: display.id) }
                        .buttonStyle(.link)
                        .disabled(store.isPaused)
                }
                Button("Use System Wallpaper") { store.clearDesktop(display.id) }
                    .buttonStyle(.link)
                    .help("Takes the video off this monitor")
            }
        }
    }

    private func caption(_ display: GalleryStore.Display) -> String {
        var parts = [display.video?.deletingPathExtension().lastPathComponent ?? "System wallpaper"]
        if let note = store.pauseNote(display) { parts.append(note) }
        if store.title(display) != display.name { parts.append(display.name) }
        parts.append("\(Int(display.frame.width)) × \(Int(display.frame.height))")
        return parts.joined(separator: " · ")
    }

    private var library: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack {
                if store.side == .desktop {
                    Picker("Library", selection: $shelf) {
                        ForEach(Shelf.allCases, id: \.self) { Text($0.rawValue).tag($0) }
                    }
                    .pickerStyle(.segmented)
                    .labelsHidden()
                    .fixedSize()
                } else {
                    Text("Videos").font(.headline)
                }
                Spacer()
                switch shelf {
                case .videos:
                    Button("New Scene…", systemImage: "wand.and.stars") { store.openStudio() }
                        .help("Trim a clip, make it loop without a jump, and save it as a scene")
                    Button("Add Videos…", systemImage: "plus") { store.addVideos() }
                case .companions:
                    Text("One companion or click effect at a time").font(.caption).foregroundStyle(.secondary)
                case .effects:
                    EmptyView()
                }
            }
            .frame(minHeight: 24)
            ZStack(alignment: .top) {
                switch shelf {
                case .videos: VideoShelf(store: store).transition(.opacity)
                case .companions: CompanionShelf(store: store, selection: $companion).transition(.opacity)
                case .effects: EffectShelf(store: store, effect: $effect).transition(.opacity)
                }
            }
            .animation(.easeInOut(duration: 0.18), value: shelf)
        }
        .overlay {
            if isDropTarget {
                RoundedRectangle(cornerRadius: 12)
                    .strokeBorder(Color.accentColor, style: StrokeStyle(lineWidth: 2, dash: [7, 5]))
                    .padding(-6)
                    .allowsHitTesting(false)
            }
        }
        .dropDestination(for: URL.self) { urls, _ in
            shelf = .videos
            return store.drop(urls)
        } isTargeted: { isDropTarget = $0 }
    }
}

// MARK: - Monitors

/// The monitors as they are arranged on the desk, each previewing its video.
private struct MonitorStage: View {
    let store: GalleryStore

    /// Shows each monitor's lock screen instead of its desktop.
    private var showsLockScreen: Bool { store.side == .lockScreen }

    var body: some View {
        GeometryReader { proxy in
            let union = store.displays.reduce(CGRect.null) { $0.union($1.frame) }
            let space = CGSize(width: proxy.size.width - 40, height: proxy.size.height - 28)
            let scale = min(space.width / union.width, space.height / union.height)
            let origin = CGPoint(x: (proxy.size.width - union.width * scale) / 2,
                                 y: (proxy.size.height - union.height * scale) / 2)
            let place = { (display: GalleryStore.Display) -> CGRect in
                CGRect(x: origin.x + (display.frame.minX - union.minX) * scale,
                       y: origin.y + (union.maxY - display.frame.maxY) * scale,
                       width: display.frame.width * scale, height: display.frame.height * scale)
            }
            // A panorama is one picture across the union, seen through each monitor.
            if !showsLockScreen, let panorama = store.panorama {
                VideoFrame(url: panorama)
                    .frame(width: union.width * scale, height: union.height * scale)
                    .position(x: origin.x + union.width * scale / 2, y: origin.y + union.height * scale / 2)
                    .mask {
                        ZStack(alignment: .topLeading) {
                            ForEach(store.displays.filter { store.spannedIDs.contains($0.id) }) { display in
                                let rect = place(display).insetBy(dx: 6, dy: 6)
                                RoundedRectangle(cornerRadius: 7)
                                    .frame(width: rect.width, height: rect.height)
                                    .position(x: rect.midX, y: rect.midY)
                            }
                        }
                        .frame(width: proxy.size.width, height: proxy.size.height)
                    }
            }
            ForEach(store.displays) { display in
                let rect = place(display)
                let isSpanned = !showsLockScreen && store.spannedIDs.contains(display.id)
                MonitorTile(display: display, title: store.title(display),
                            isSelected: !isSpanned && display.id == store.targetID, showsScreen: !isSpanned,
                            note: showsLockScreen ? nil : store.pauseNote(display),
                            spanToggle: store.isSpanning && !showsLockScreen ? (isSpanned, { store.toggleSpan(display.id) }) : nil,
                            lock: showsLockScreen ? lockFace(display) : nil,
                            drop: { store.drop($0, on: display) }) {
                    if !isSpanned { store.targetID = display.id }
                }
                .frame(width: rect.width - 6, height: rect.height - 6)
                .position(x: rect.midX, y: rect.midY)
            }
        }
        .background(.primary.opacity(0.05), in: RoundedRectangle(cornerRadius: 14, style: .continuous))
    }

    /// The selected monitor shows the previewed video; the others what their lock screen shows now.
    private func lockFace(_ display: GalleryStore.Display) -> LockFace {
        if display.id == store.targetID, let item = store.lockPreview {
            return LockFace(picture: store.lockPreviewPicture(item), name: item.name, badge: "Preview")
        }
        guard let look = store.lockLook(display) else {
            return LockFace(picture: nil, name: "Unknown", badge: nil)
        }
        return LockFace(picture: look.picture, name: look.name, badge: look.differsBySpace ? "Differs by Space" : nil)
    }
}

/// What a monitor tile draws in the Lock Screen view.
struct LockFace {
    let picture: URL?
    let name: String
    let badge: String?
}

/// The selected monitor and what it shows, in one line: the name, then the detail.
@MainActor func status(_ title: String, _ detail: String) -> some View {
    HStack(spacing: 6) {
        Text(title).fontWeight(.semibold).lineLimit(1)
        Text(verbatim: detail)
            .foregroundStyle(.secondary)
            .lineLimit(1)
            .truncationMode(.middle)
    }
}

/// Under the monitors in the Lock Screen view: what the selected monitor's lock screen shows, or
/// the video being tried on it and the button that sets it.
private struct LockStatus: View {
    let store: GalleryStore

    var body: some View {
        if let problem = store.lockProblem {
            Notice(problem)
            Spacer(minLength: 8)
            Button("Open Wallpaper Settings") { store.openWallpaperSettings() }.buttonStyle(.link)
        } else if let display = store.target {
            if let item = store.lockPreview {
                status(store.title(display), "Preview of \(item.name), not set yet")
                Spacer(minLength: 8)
                Button("Stop Preview") { store.lockPreviewID = nil }
                    .buttonStyle(.link)
                Button("Set on Lock Screen") { store.showOnLockScreen(item, displays: [display.id]) }
                    .controlSize(.small)
                    .buttonStyle(.borderedProminent)
                    .disabled(!store.canChooseLockScreen(item))
                    .help("Converts it if needed, then sets it on every Space of this monitor")
            } else {
                status(store.title(display), store.lockSummary.first { $0.id == display.id }?.video ?? "Unknown")
                Spacer(minLength: 8)
                Text("Click a video to try it on this lock screen")
                    .font(.caption)
                    .foregroundStyle(.secondary)
                    .lineLimit(1)
            }
        }
    }
}

/// A lock screen as macOS draws it: the video, the date and a large clock at the top, and the
/// account at the bottom. Sizes follow the tile so it reads the same on every monitor.
private struct LockScreenFace: View {
    let face: LockFace

    var body: some View {
        GeometryReader { proxy in
            let height = proxy.size.height
            ZStack {
                picture
                LinearGradient(colors: [.black.opacity(0.28), .clear, .clear, .black.opacity(0.3)],
                               startPoint: .top, endPoint: .bottom)
                TimelineView(.everyMinute) { context in
                    VStack(spacing: height * 0.005) {
                        Text(context.date, format: .dateTime.weekday(.wide).day().month(.wide))
                            .font(.system(size: max(6, height * 0.05), weight: .semibold))
                        Text(context.date, format: .dateTime.hour(.defaultDigits(amPM: .omitted)).minute())
                            .font(.system(size: height * 0.21, weight: .bold, design: .rounded))
                            .opacity(0.92)
                    }
                    .padding(.top, height * 0.07)
                    .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
                }
                VStack(spacing: height * 0.02) {
                    Image(systemName: "person.crop.circle.fill")
                        .font(.system(size: height * 0.085))
                        .symbolRenderingMode(.hierarchical)
                    if height > 110 {
                        Text("Enter Password")
                            .font(.system(size: height * 0.032))
                            .padding(.horizontal, height * 0.04)
                            .padding(.vertical, height * 0.012)
                            .background(.white.opacity(0.22), in: Capsule())
                    }
                }
                .padding(.bottom, height * 0.08)
                .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .bottom)
            }
            .foregroundStyle(.white)
            .shadow(color: .black.opacity(0.25), radius: 2)
        }
        .overlay(alignment: .topLeading) {
            if let badge = face.badge {
                Label(badge, systemImage: badge == "Preview" ? "eye.fill" : "square.stack.3d.up")
                    .font(.caption2.weight(.semibold))
                    .padding(.horizontal, 7)
                    .padding(.vertical, 3)
                    .background(badge == "Preview" ? Color.accentColor : .black.opacity(0.55), in: Capsule())
                    .foregroundStyle(.white)
                    .padding(7)
            }
        }
    }

    @ViewBuilder private var picture: some View {
        if let picture = face.picture {
            VideoFrame(url: picture)
        } else {
            // Not from this app (an Apple wallpaper): no picture here, so say which it is.
            ZStack {
                LinearGradient(colors: [Color(white: 0.3), Color(white: 0.12)], startPoint: .top, endPoint: .bottom)
                Text(face.name)
                    .font(.caption)
                    .foregroundStyle(.white.opacity(0.6))
                    .padding(.top, 40)
            }
        }
    }
}

/// The panorama and how well it fills its monitors, with a quick way to a better choice.
private struct FitLine: View {
    let store: GalleryStore
    let name: String
    let text: String
    let isGood: Bool

    var body: some View {
        HStack(spacing: 6) {
            Image(systemName: isGood ? "checkmark.circle.fill" : "exclamationmark.triangle.fill")
                .foregroundStyle(isGood ? .green : .orange)
            status(name, text).help(text)
            Spacer(minLength: 8)
            if let best = store.bestSpan {
                Button("Span \(store.names(best)) instead") { store.useBestFit() }
                    .buttonStyle(.link)
            }
        }
    }
}

private struct MonitorTile: View {
    let display: GalleryStore.Display
    let title: String
    let isSelected: Bool
    /// False when a panorama is drawn behind the tiles.
    var showsScreen = true
    /// Why the video stands still, if it does.
    var note: String?
    /// While spanning: whether this monitor is in the panorama, and how to change that.
    var spanToggle: (isOn: Bool, toggle: () -> Void)?
    /// In the Lock Screen view: what the lock screen shows, drawn instead of the desktop.
    var lock: LockFace?
    let drop: ([URL]) -> Bool
    let select: () -> Void
    @State private var isDropTarget = false

    var body: some View {
        Button(action: select) {
            ZStack(alignment: .bottomLeading) {
                if let lock { LockScreenFace(face: lock) } else if showsScreen { screen } else { Color.clear }
                if note != nil { Color.black.opacity(0.4) }
                HStack(spacing: 4) {
                    if note != nil { Image(systemName: "pause.fill") }
                    Text(title)
                }
                .font(.caption2.weight(.semibold))
                .lineLimit(1)
                .padding(.horizontal, 7)
                .padding(.vertical, 3)
                .background(.black.opacity(0.55), in: Capsule())
                .foregroundStyle(.white)
                .padding(7)
                if isDropTarget {
                    Color.accentColor.opacity(0.45).overlay {
                        Label(lock == nil ? "Play here" : "Try here", systemImage: "arrow.down.circle.fill")
                            .font(.callout.weight(.semibold))
                            .foregroundStyle(.white)
                    }
                }
            }
            .clipShape(RoundedRectangle(cornerRadius: 7))
            .overlay(RoundedRectangle(cornerRadius: 7).strokeBorder(.white.opacity(0.18)))
            .shadow(color: .black.opacity(showsScreen ? 0.25 : 0), radius: 5, y: 2)
            .padding(3)
            .overlay(RoundedRectangle(cornerRadius: 10)
                .strokeBorder(Color.accentColor, lineWidth: 3)
                .opacity(isSelected ? 1 : 0))
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .dropDestination(for: URL.self) { urls, _ in drop(urls) } isTargeted: { isDropTarget = $0 }
        .help([display.name, note].compactMap { $0 }.joined(separator: "\n"))
        .overlay(alignment: .topTrailing) {
            if let spanToggle {
                Button(action: spanToggle.toggle) {
                    Label(spanToggle.isOn ? "Spanned" : "Span", systemImage: spanToggle.isOn ? "checkmark.circle.fill" : "plus.circle")
                        .font(.caption2.weight(.semibold))
                        .padding(.horizontal, 7)
                        .padding(.vertical, 3)
                        .background(spanToggle.isOn ? Color.accentColor : .black.opacity(0.55), in: Capsule())
                        .foregroundStyle(.white)
                }
                .buttonStyle(.plain)
                .padding(9)
                .help(spanToggle.isOn ? "Take this monitor out of the panorama" : "Spread the panorama onto this monitor too")
            }
        }
        .accessibilityLabel(lock.map { "\(title) lock screen, \($0.badge == "Preview" ? "preview of " : "")\($0.name)" }
            ?? [title, display.video?.lastPathComponent ?? "system wallpaper", note].compactMap { $0 }.joined(separator: ", "))
        .accessibilityAddTraits(isSelected ? .isSelected : [])
    }

    @ViewBuilder private var screen: some View {
        if let video = display.video, !display.isMissing {
            VideoFrame(url: video)
        } else {
            ZStack {
                Color(white: 0.24)
                VStack(spacing: 6) {
                    Image(systemName: display.isMissing ? "exclamationmark.triangle" : "photo")
                        .font(.title2)
                    Text(display.isMissing ? "File not found" : "System wallpaper")
                        .font(.caption)
                }
                .foregroundStyle(.white.opacity(0.55))
            }
        }
    }
}

/// A still from the video (or the image itself), cropped the way the desktop player crops it.
struct VideoFrame: View {
    let url: URL
    @State private var image: CGImage?

    var body: some View {
        Color.black
            .overlay {
                if let image {
                    Image(decorative: image, scale: 1).resizable().scaledToFill()
                }
            }
            .clipped()
            .task(id: url) { image = await Self.still(of: url) }
    }

    nonisolated private static func still(of url: URL) async -> CGImage? {
        if url.pathExtension.lowercased() == "png" {
            guard let source = CGImageSourceCreateWithURL(url as CFURL, nil) else { return nil }
            return CGImageSourceCreateImageAtIndex(source, 0, nil)
        }
        // A scene shows a frame from its loop.
        guard let playback = try? WallpaperScene.Playback.of(url) else { return nil }
        let generator = AVAssetImageGenerator(asset: AVURLAsset(url: playback.video))
        generator.appliesPreferredTrackTransform = true
        generator.maximumSize = CGSize(width: 800, height: 800)
        let second = playback.loop.map { $0.start + min(1, $0.duration / 2) } ?? 1
        return try? await generator.image(at: CMTime(seconds: second, preferredTimescale: 600)).image
    }
}

// MARK: - Settings

/// The app's settings, the same in the gallery's gear popover and the menu bar popover.
struct SettingsControls: View {
    let store: GalleryStore

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            VStack(alignment: .leading, spacing: 8) {
                GroupHeading("App")
                SwitchRow(title: "Start at login",
                          detail: store.isPackagedApp ? "Desktop videos play only while the app runs."
                              : "Available in the packaged app.",
                          isOn: Binding(get: { store.loginStatus == .enabled || store.loginStatus == .requiresApproval },
                                        set: { store.setStartAtLogin($0) }))
                    .disabled(!store.isPackagedApp)
                if store.isPackagedApp, store.loginStatus == .requiresApproval {
                    Button("Approve in Login Items…") { SMAppService.openSystemSettingsLoginItems() }
                }
                SwitchRow(title: "Show in Dock",
                          isOn: Binding(get: { store.showsInDock }, set: { store.setShowsInDock($0) }))
            }
            VStack(alignment: .leading, spacing: 8) {
                GroupHeading("Pause desktop videos")
                SwitchRow(title: "On battery power",
                          isOn: Binding(get: { store.pausesOnBattery }, set: { store.setPausesOnBattery($0) }))
                SwitchRow(title: "When the Mac is hot",
                          isOn: Binding(get: { store.pausesWhenHot }, set: { store.setPausesWhenHot($0) }))
                SwitchRow(title: "Behind full-screen apps",
                          isOn: Binding(get: { store.pausesWhenCovered }, set: { store.setPausesWhenCovered($0) }))
            }
            Divider()
            HStack {
                Button("Open Data Folder") { store.openDataFolder() }
                    .buttonStyle(.link)
                    .help("Settings, lock screen video copies and catalog backups")
                Spacer()
                Text(verbatim: "Version \(Bundle.main.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String ?? "dev")")
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }
        }
    }
}

/// The running change: its step in words, and a bar while the share done is known.
struct ProgressLine: View {
    let store: GalleryStore

    var body: some View {
        if let progress = store.progress {
            VStack(alignment: .leading, spacing: 4) {
                HStack(spacing: 6) {
                    if store.progressFraction == nil { ProgressView().controlSize(.small) }
                    Text(progress).lineLimit(1).truncationMode(.middle)
                    if let done = store.progressFraction {
                        Text("\(Int(done * 100))%").monospacedDigit()
                    }
                }
                if let done = store.progressFraction {
                    ProgressView(value: done).progressViewStyle(.linear).frame(maxWidth: 260)
                }
            }
            .accessibilityElement(children: .combine)
        }
    }
}
