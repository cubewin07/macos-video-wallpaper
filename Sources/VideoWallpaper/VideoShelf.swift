import SwiftUI
import WallpaperCore

/// The videos the user added.
struct VideoShelf: View {
    let store: GalleryStore

    var body: some View {
        if store.items.isEmpty {
            ContentUnavailableView {
                Label("No videos yet", systemImage: "film.stack")
            } description: {
                Text("Add an MP4 or MOV, then put it on a monitor or the lock screen.")
            } actions: {
                Button("Add Videos…") { store.addVideos() }.buttonStyle(.borderedProminent)
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
        } else {
            ScrollView {
                LazyVGrid(columns: [GridItem(.adaptive(minimum: 170, maximum: 260), spacing: 14)], spacing: 14) {
                    ForEach(store.items) { VideoCard(store: store, item: $0) }
                }
                .padding(.vertical, 4)
                .padding(.horizontal, 3)
            }
        }
    }
}

/// One video in the library, with where it shows.
struct VideoCard: View {
    let store: GalleryStore
    let item: GalleryItem

    private var isSelected: Bool { store.selectedID == item.id }

    var body: some View {
        Button { store.selectedID = item.id } label: {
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
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        // Double-click puts the video on the selected monitor.
        .simultaneousGesture(TapGesture(count: 2).onEnded {
            guard item.path != nil, !store.isMissing(item) else { return NSSound.beep() }
            if store.isSpanning {
                store.span(item)
            } else if let display = store.targetID {
                store.setOnDesktop(item, display: display)
            }
        })
        .contextMenu {
            if item.path != nil {
                ForEach(store.displays) { display in
                    Button("Set on \(display.name)") { store.setOnDesktop(item, display: display.id) }
                        .disabled(store.isMissing(item))
                }
                // While spanning, this swaps the video on the monitors already spanned.
                Button(store.isSpanning ? "Span Instead" : "Span Across All Monitors") { store.span(item) }
                    .disabled(store.isMissing(item) || item.isPanorama || store.displays.count < 2)
            }
            LockScreenMenu(store: store, item: item)
            if let path = item.path, !WallpaperScene.isBundle(URL(fileURLWithPath: path)) {
                Button("Make Scene…") { store.openStudio(URL(fileURLWithPath: path)) }
                    .disabled(store.isMissing(item))
            }
            if let path = item.path {
                Button("Show in Finder") {
                    NSWorkspace.shared.activateFileViewerSelecting([URL(fileURLWithPath: path)])
                }
                Divider()
                Button("Remove from My Videos…", role: .destructive) { store.remove(item) }
                    .disabled(store.progress != nil)
            }
        }
        .accessibilityLabel(item.name)
        .accessibilityAddTraits(isSelected ? .isSelected : [])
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

/// Chooses which monitors' lock screens show the video, on every Space of each.
struct LockScreenMenu: View {
    let store: GalleryStore
    let item: GalleryItem

    var body: some View {
        let monitors = store.displays.sorted { $0.number < $1.number }
        Menu("Lock Screen") {
            ForEach(monitors) { display in
                // Turning one off does nothing: a lock screen always shows something, so pick another video.
                Toggle("Monitor \(display.number) · \(display.name)", isOn: Binding(
                    get: { isShown(on: display.id) },
                    set: { if $0 { store.showOnLockScreen(item, displays: [display.id]) } }))
            }
            if monitors.count > 1 {
                Divider()
                Button("All Monitors") { store.showOnLockScreen(item, displays: monitors.map(\.id)) }
                    .disabled(monitors.allSatisfy { isShown(on: $0.id) })
            }
        }
        .disabled(!store.canChooseLockScreen(item))
        .help(help)
    }

    private func isShown(on display: String) -> Bool {
        guard let id = item.lockID else { return false }
        return store.lockUse(id).contains { $0.display.id == display && $0.everySpace }
    }

    private var help: String {
        if store.isCatalogUnreadable { return "Open Wallpaper Settings once first, so macOS creates its video list." }
        if store.lockChoices == nil { return "The lock screen settings could not be read." }
        if item.lockID == nil { return "Shows it on a monitor's lock screen. The first time, a copy is converted for macOS." }
        return "Shows it on a monitor's lock screen, on all of that monitor's Spaces."
    }
}

/// One short line under a card's name: where the video shows on the desktop.
private struct WhereShown: View {
    let store: GalleryStore
    let item: GalleryItem

    /// The monitors showing it, left to right as the stage draws them.
    private var monitors: [GalleryStore.Display] {
        store.displays.filter { item.displays.contains($0.id) }
    }

    private var places: [String] {
        var places: [String] = []
        if !monitors.isEmpty {
            let names = store.names(monitors.map(\.id))
            places.append(item.isPanorama ? "Spanned: \(names)" : names == "Desktop" ? "Desktop" : "On \(names)")
        }
        return places
    }

    var body: some View {
        let places = places
        Text(places.isEmpty ? "Not on desktop" : places.joined(separator: " · "))
            .font(.caption)
            .foregroundStyle(places.isEmpty ? AnyShapeStyle(.tertiary) : AnyShapeStyle(Color.accentColor))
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

/// A lock and the numbers of the monitors whose lock screen shows the video.
/// A filled number means every Space of that monitor; an outlined one, only some.
private struct LockBadge: View {
    let store: GalleryStore
    let id: String

    var body: some View {
        let use = store.lockUse(id)
        if !use.isEmpty {
            HStack(spacing: 4) {
                Image(systemName: "lock.fill")
                ForEach(use, id: \.display.id) { entry in
                    Text("\(entry.display.number)")
                        .monospacedDigit()
                        .foregroundStyle(entry.everySpace ? .black : .white)
                        .frame(width: 16, height: 16)
                        .background(entry.everySpace ? .white : .clear, in: Circle())
                        .overlay(Circle().strokeBorder(.white, lineWidth: 1))
                }
            }
            .font(.caption2.weight(.bold))
            .foregroundStyle(.white)
            .padding(.horizontal, 7)
            .padding(.vertical, 4)
            .background(.black.opacity(0.65), in: Capsule())
            .padding(6)
            .help("Lock screen on \(store.lockPlaces(id) ?? "")")
            .accessibilityElement(children: .ignore)
            .accessibilityLabel("Lock screen on \(store.lockPlaces(id) ?? "")")
        }
    }
}
