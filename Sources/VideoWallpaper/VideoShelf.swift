import SwiftUI
import WallpaperCore

/// The videos the user added. Arrow keys move the selection, Return puts it on the selected
/// monitor and Delete removes it.
struct VideoShelf: View {
    private static let cardWidth: CGFloat = 170, spacing: CGFloat = 14
    let store: GalleryStore
    @FocusState private var isFocused: Bool
    @State private var width: CGFloat = 0

    var body: some View {
        if store.items.isEmpty {
            ContentUnavailableView {
                Label("No videos yet", systemImage: "film.stack")
            } description: {
                Text("Drop MP4 or MOV files here, or straight onto a monitor above.")
            } actions: {
                Button("Add Videos…") { store.addVideos() }.buttonStyle(.borderedProminent)
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
        } else {
            ScrollViewReader { scroller in
                ScrollView {
                    LazyVGrid(columns: [GridItem(.adaptive(minimum: Self.cardWidth, maximum: 260), spacing: Self.spacing)],
                              spacing: Self.spacing) {
                        ForEach(store.items) { item in
                            VideoCard(store: store, item: item) { isFocused = true }
                        }
                    }
                    .padding(.vertical, 4)
                    .padding(.horizontal, 3)
                }
                .onGeometryChange(for: CGFloat.self, of: \.size.width) { width = $0 }
                .focusable()
                .focusEffectDisabled()
                .focused($isFocused)
                .onMoveCommand(perform: move)
                .onDeleteCommand { if let item = store.selected { store.remove(item) } }
                .onKeyPress(.return) {
                    guard let item = store.selected else { return .ignored }
                    store.place(item)
                    return .handled
                }
                .onChange(of: store.selectedID) {
                    if let id = store.selectedID { withAnimation { scroller.scrollTo(id) } }
                }
            }
        }
    }

    private func move(_ direction: MoveCommandDirection) {
        let columns = max(1, Int((width - 6 + Self.spacing) / (Self.cardWidth + Self.spacing)))
        let step = switch direction {
        case .left: -1
        case .right: 1
        case .up: -columns
        case .down: columns
        @unknown default: 0
        }
        guard let now = store.items.firstIndex(where: { $0.id == store.selectedID }) else {
            if let first = store.items.first { store.select(first) }
            return
        }
        if store.items.indices.contains(now + step) { store.select(store.items[now + step]) }
    }
}

/// One video in the library, with where it shows. Drag it onto a monitor to play it there.
struct VideoCard: View {
    let store: GalleryStore
    let item: GalleryItem
    let focus: () -> Void

    private var isSelected: Bool { store.selectedID == item.id }

    var body: some View {
        // Not a Button, which would take the drag.
        card
            .contentShape(Rectangle())
            .onTapGesture {
                store.select(item)
                focus()
            }
            .simultaneousGesture(TapGesture(count: 2).onEnded { store.place(item) })
            .draggableFile(store.isMissing(item) ? nil : item.path)
            .contextMenu { menu }
            .accessibilityElement(children: .ignore)
            .accessibilityLabel(label)
            .accessibilityAddTraits(isSelected ? [.isButton, .isSelected] : .isButton)
            .accessibilityAction { store.select(item) }
    }

    private var card: some View {
        VStack(alignment: .leading, spacing: 6) {
            preview
                .aspectRatio(16 / 9, contentMode: .fit)
                .overlay {
                    let isSetting = store.steps?.itemID == item.id
                    if isSetting || store.finishedItemID == item.id {
                        CardProgressOverlay(steps: isSetting ? store.steps : nil, finished: !isSetting)
                    }
                }
                .clipShape(RoundedRectangle(cornerRadius: 9))
                .overlay(alignment: .topTrailing) {
                    if let id = item.lockID { LockBadge(store: store, id: id) }
                }
                .overlay(RoundedRectangle(cornerRadius: 9).strokeBorder(.primary.opacity(0.12)))
                .padding(3)
                .overlay(RoundedRectangle(cornerRadius: 12)
                    .strokeBorder(Color.accentColor, lineWidth: 3)
                    .opacity(isSelected ? 1 : 0))
            VStack(alignment: .leading, spacing: 2) {
                Text(item.name)
                    .lineLimit(1)
                    .truncationMode(.middle)
                WhereShown(store: store, item: item)
            }
            .padding(.horizontal, 3)
        }
    }

    private var label: String {
        var parts = [item.name]
        if store.isMissing(item) { parts.append("file not found") }
        if !item.displays.isEmpty {
            parts.append("on " + ListFormatter.localizedString(byJoining: store.displays
                .filter { item.displays.contains($0.id) }.map(store.title)))
        }
        if let places = item.lockID.flatMap(store.lockPlaces) { parts.append("lock screen on \(places)") }
        return parts.joined(separator: ", ")
    }

    @ViewBuilder private var menu: some View {
        if item.path != nil {
            ForEach(store.displays.sorted { $0.number < $1.number }) { display in
                Button("Set on \(store.title(display))") { store.setOnDesktop(item, display: display.id) }
                    .disabled(store.isMissing(item))
            }
            if store.displays.count > 1 {
                // While spanning, this swaps the video on the monitors already spanned.
                Button(store.isSpanning ? "Span Instead" : "Span Across All Monitors") { store.span(item) }
                    .disabled(store.isMissing(item) || item.isPanorama)
            }
            Divider()
        }
        LockScreenMenu(store: store, item: item)
        if let path = item.path {
            Divider()
            if !WallpaperScene.isBundle(URL(fileURLWithPath: path)) {
                Button("Make Scene…") { store.openStudio(URL(fileURLWithPath: path)) }
                    .disabled(store.isMissing(item))
            }
            if store.isMissing(item) {
                Button("Find File…") { store.locate(item) }
            } else {
                Button("Show in Finder") { store.showInFinder(item) }
            }
        }
        Divider()
        Button("Remove from My Videos…", role: .destructive) { store.remove(item) }
            .disabled(store.progress != nil)
    }

    @ViewBuilder private var preview: some View {
        if let path = item.path {
            if store.isMissing(item) {
                Color.black.opacity(0.35).overlay {
                    Label("File not found", systemImage: "exclamationmark.triangle").font(.caption)
                }
            } else {
                VideoFrame(url: URL(fileURLWithPath: path))
            }
        } else {
            if let id = item.lockID { VideoFrame(url: store.lockThumbnail(id)) } else { Color.black }
        }
    }
}

private extension View {
    /// Dragging gives the file itself, so it can go onto a monitor.
    @ViewBuilder func draggableFile(_ path: String?) -> some View {
        if let path { draggable(URL(fileURLWithPath: path)) } else { self }
    }
}

/// Chooses which monitors' lock screens show the video, on every Space of each.
struct LockScreenMenu: View {
    let store: GalleryStore
    let item: GalleryItem

    var body: some View {
        let monitors = store.displays.sorted { $0.number < $1.number }
        Menu("Lock Screen") {
            ForEach(monitors) { display in
                // Turning one off does nothing: a lock screen always shows something, so pick another video.
                Toggle(store.title(display), isOn: Binding(
                    get: { store.isLockScreen(item, on: display) },
                    set: { if $0 { store.showOnLockScreen(item, displays: [display.id]) } }))
            }
            if monitors.count > 1 {
                Divider()
                Button("All Monitors") { store.showOnLockScreen(item, displays: monitors.map(\.id)) }
                    .disabled(monitors.allSatisfy { store.isLockScreen(item, on: $0) })
            }
        }
        .disabled(!store.canChooseLockScreen(item))
    }
}

/// One short line under a card's name: where the video shows on the desktop.
private struct WhereShown: View {
    let store: GalleryStore
    let item: GalleryItem

    /// The monitors showing it, left to right.
    private var monitors: [GalleryStore.Display] {
        store.displays.filter { item.displays.contains($0.id) }.sorted { $0.number < $1.number }
    }

    private var place: String? {
        guard !monitors.isEmpty else { return nil }
        let names = store.names(monitors.map(\.id))
        return item.isPanorama ? "Spanned: \(names)" : store.displays.count == 1 ? "On your desktop" : "On \(names)"
    }

    var body: some View {
        Text(place ?? item.path.flatMap(store.sizeText) ?? "Not in use")
            .font(.caption)
            .foregroundStyle(place == nil ? AnyShapeStyle(.secondary) : AnyShapeStyle(Color.accentColor))
            .lineLimit(1)
            .truncationMode(.tail)
            .help(tooltip)
    }

    private var tooltip: String {
        var lines = monitors.map { item.isPanorama ? "Spanned across \($0.name)" : "Plays on \($0.name)" }
        if let id = item.lockID {
            lines.append(store.lockPlaces(id).map { "Lock screen on \($0)" }
                ?? "Converted for the lock screen, but not shown on one")
        }
        return lines.isEmpty ? "Not on any desktop or lock screen" : lines.joined(separator: "\n")
    }
}

/// A lock, and which monitors' lock screens show the video when that is not all of them.
private struct LockBadge: View {
    let store: GalleryStore
    let id: String

    var body: some View {
        let use = store.lockUse(id)
        if !use.isEmpty {
            HStack(spacing: 4) {
                Image(systemName: "lock.fill")
                if use.count < store.displays.count || !use.allSatisfy(\.everySpace) {
                    // Paler where only some of the monitor's Spaces show it
                    ForEach(use, id: \.display.id) { entry in
                        Text(store.title(entry.display)).opacity(entry.everySpace ? 1 : 0.6)
                    }
                }
            }
            .font(.caption2.weight(.semibold))
            .lineLimit(1)
            .foregroundStyle(.white)
            .padding(.horizontal, 7)
            .padding(.vertical, 4)
            .background(.black.opacity(0.65), in: Capsule())
            .padding(6)
            .help("Lock screen on \(store.lockPlaces(id) ?? "")")
        }
    }
}
