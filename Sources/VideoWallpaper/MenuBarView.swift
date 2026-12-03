import SwiftUI
import WallpaperCore

/// Quick controls behind the menu bar icon, so the gallery window is needed only to add videos.
struct MenuBarView: View {
    let store: GalleryStore
    let openGallery: () -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            header
                .padding(14)
            Divider()
            section("Desktop") {
                if store.displays.isEmpty {
                    Text("No monitors found.").foregroundStyle(.secondary)
                }
                if store.displays.count > 1 {
                    Picker("Layout", selection: Binding(
                        get: { store.isSpanning },
                        set: { $0 ? store.startSpanning() : store.stopSpanning() })) {
                        Text("Separate").tag(false)
                        Text("Spanned").tag(true)
                    }
                    .pickerStyle(.segmented)
                    .labelsHidden()
                    .disabled(!store.isSpanning && store.desktopVideos.isEmpty)
                }
                if let panorama = store.panorama {
                    PanoramaRow(store: store, video: panorama)
                }
                ForEach(store.displays.filter { !store.spannedIDs.contains($0.id) }) {
                    MonitorRow(store: store, display: $0)
                }
            }
            Divider()
            section("Lock Screen") { LockScreenStatus(store: store) }
            Divider()
            section("Evening") { EveningControls(store: store) }
            Divider()
            section("Settings") {
                SettingsControls(store: store)
                Button("Open Data Folder") { store.openDataFolder() }
                    .buttonStyle(.link)
                    .help("Settings, lock screen video copies and catalog backups")
            }
            Divider()
            footer
                .padding(.horizontal, 14)
                .padding(.vertical, 10)
        }
        .frame(width: 340)
        .font(.callout)
    }

    private var header: some View {
        HStack(spacing: 10) {
            VStack(alignment: .leading, spacing: 2) {
                Text("Video Wallpaper").font(.headline)
                Text(summary).foregroundStyle(.secondary)
            }
            Spacer()
            Button {
                store.setPaused(!store.isPaused)
            } label: {
                Image(systemName: store.isPaused ? "play.fill" : "pause.fill")
                    .frame(width: 18, height: 18)
            }
            .buttonStyle(.bordered)
            .controlSize(.large)
            .disabled(playingCount == 0 && !store.isPaused)
            .help(store.isPaused ? "Resume all monitors" : "Pause all monitors")
            .accessibilityLabel(store.isPaused ? "Resume all monitors" : "Pause all monitors")
        }
    }

    private var playingCount: Int {
        (store.isSpanning ? 1 : 0) + store.displays.filter {
            !store.spannedIDs.contains($0.id) && $0.video != nil && !$0.isMissing
        }.count
    }

    private var summary: String {
        if store.isPaused { return "Paused" }
        if store.powerPauses.contains(.heat) { return "Paused while your Mac is hot" }
        if store.powerPauses.contains(.battery) { return "Paused on battery power" }
        let spanned = store.spannedIDs
        let playing = store.displays.filter {
            !spanned.contains($0.id) && $0.video != nil && !$0.isMissing
                && !store.pausedDisplays.contains($0.id) && !store.coveredDisplays.contains($0.id)
        }
        // A hidden span falls through to the count of the other monitors.
        if store.isSpanning, !spanned.isEmpty, !spanned.allSatisfy(store.coveredDisplays.contains) {
            let rest = playing.isEmpty ? "" : " + \(playing.count) more"
            return "Spanning \(store.names(spanned))\(rest)"
        }
        let hidden = store.displays.contains {
            ($0.video != nil || spanned.contains($0.id)) && store.coveredDisplays.contains($0.id)
        }
        switch playing.count {
        case 0 where hidden: return "Paused behind a full-screen app"
        case 0: return "No desktop videos playing"
        case 1: return "Playing on 1 monitor"
        default: return "Playing on \(playing.count) monitors"
        }
    }

    private var footer: some View {
        HStack {
            Button("Open Gallery…", action: openGallery)
                .buttonStyle(.borderedProminent)
                .keyboardShortcut(",", modifiers: .command)
            Spacer()
            Text(verbatim: "v\(Bundle.main.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String ?? "dev")")
                .font(.caption)
                .foregroundStyle(.tertiary)
            Button("Quit") { NSApp.terminate(nil) }
                .keyboardShortcut("q", modifiers: .command)
        }
    }

    private func section(_ title: String, @ViewBuilder content: () -> some View) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            Text(title)
                .font(.caption.weight(.semibold))
                .foregroundStyle(.secondary)
                .textCase(.uppercase)
            content()
        }
        .padding(14)
        .frame(maxWidth: .infinity, alignment: .leading)
    }
}

/// One monitor: what it plays, a menu to change it, and its own pause button.
private struct MonitorRow: View {
    let store: GalleryStore
    let display: GalleryStore.Display

    private var isPaused: Bool { store.pausedDisplays.contains(display.id) }
    private var isCovered: Bool { store.coveredDisplays.contains(display.id) && display.video != nil }
    private var current: String? { display.video?.path }

    var body: some View {
        HStack(spacing: 10) {
            thumbnail
                .frame(width: 64, height: 36)
                .clipShape(RoundedRectangle(cornerRadius: 5))
                .overlay(RoundedRectangle(cornerRadius: 5).strokeBorder(.primary.opacity(0.15)))
                .opacity(isPaused || isCovered || store.isPaused || !store.powerPauses.isEmpty ? 0.55 : 1)

            VStack(alignment: .leading, spacing: 1) {
                Text(display.name).fontWeight(.medium).lineLimit(1)
                picker
                if isCovered {
                    Text("Paused, hidden by a full-screen window")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                        .lineLimit(1)
                }
            }
            Spacer(minLength: 4)
            Button {
                store.setPaused(!isPaused, display: display.id)
            } label: {
                Image(systemName: isPaused ? "play.fill" : "pause.fill").frame(width: 14)
            }
            .buttonStyle(.borderless)
            .disabled(display.video == nil || display.isMissing || store.isPaused)
            .help(isPaused ? "Resume this monitor" : "Pause this monitor")
            .accessibilityLabel(isPaused ? "Resume \(display.name)" : "Pause \(display.name)")
        }
    }

    @ViewBuilder private var thumbnail: some View {
        if let video = display.video, !display.isMissing {
            VideoFrame(url: video)
        } else {
            Color.secondary.opacity(0.18).overlay {
                Image(systemName: display.isMissing ? "exclamationmark.triangle" : "photo")
                    .foregroundStyle(.secondary)
            }
        }
    }

    private var picker: some View {
        Menu {
            ForEach(store.desktopVideos) { item in
                Button {
                    store.setOnDesktop(item, display: display.id)
                } label: {
                    if item.path == current { Label(item.name, systemImage: "checkmark") } else { Text(item.name) }
                }
            }
            if !store.desktopVideos.isEmpty { Divider() }
            Button("System Wallpaper") { store.clearDesktop(display.id) }
                .disabled(display.video == nil)
        } label: {
            Text(label).lineLimit(1).truncationMode(.middle)
        }
        .menuStyle(.borderlessButton)
        .fixedSize(horizontal: false, vertical: true)
        .frame(maxWidth: 190, alignment: .leading)
        .foregroundStyle(.secondary)
    }

    private var label: String {
        guard let video = display.video else { return "System wallpaper" }
        let name = video.deletingPathExtension().lastPathComponent
        return display.isMissing ? "\(name) (not found)" : name
    }
}

/// The one video spread across the chosen monitors, with a menu to pick another.
private struct PanoramaRow: View {
    let store: GalleryStore
    let video: URL

    var body: some View {
        HStack(spacing: 10) {
            VideoFrame(url: video)
                .frame(width: 64, height: 36)
                .clipShape(RoundedRectangle(cornerRadius: 5))
                .overlay(RoundedRectangle(cornerRadius: 5).strokeBorder(.primary.opacity(0.15)))
                .opacity(store.isPaused || !store.powerPauses.isEmpty ? 0.55 : 1)
            VStack(alignment: .leading, spacing: 1) {
                Text("Spanned: \(store.names(store.spannedIDs))").fontWeight(.medium).lineLimit(1)
                Menu {
                    ForEach(store.desktopVideos) { item in
                        Button {
                            store.span(item)
                        } label: {
                            if item.isPanorama { Label(item.name, systemImage: "checkmark") } else { Text(item.name) }
                        }
                    }
                } label: {
                    Text(video.deletingPathExtension().lastPathComponent).lineLimit(1).truncationMode(.middle)
                }
                .menuStyle(.borderlessButton)
                .fixedSize(horizontal: false, vertical: true)
                .frame(maxWidth: 190, alignment: .leading)
                if let fit = store.fit(video.path) {
                    Text(fit.isGood ? "\(Int((fit.visible * 100).rounded()))% of the picture shows"
                         : "\(Int(((1 - fit.visible) * 100).rounded()))% cut off; change it in the gallery")
                        .font(.caption)
                        .foregroundStyle(fit.isGood ? AnyShapeStyle(.secondary) : AnyShapeStyle(Color.orange))
                        .lineLimit(1)
                }
            }
            Spacer(minLength: 0)
        }
        .help(store.fitText(video.path) ?? "")
    }
}

private struct LockScreenStatus: View {
    let store: GalleryStore

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            if let progress = store.progress {
                HStack(spacing: 6) {
                    ProgressView().controlSize(.small)
                    Text(progress).lineLimit(1).truncationMode(.middle)
                }
            }
            if store.isCatalogUnreadable {
                Text("Open Wallpaper Settings once so macOS creates its video list.")
                    .foregroundStyle(.secondary)
            } else if store.lockVideos.isEmpty {
                Text("No lock screen videos. Add one in the gallery.")
                    .foregroundStyle(.secondary)
            } else {
                if store.lockSummary.isEmpty {
                    Text(store.lockVideos.map(\.name).joined(separator: ", "))
                        .lineLimit(2)
                } else {
                    ForEach(store.lockSummary, id: \.id) { line in
                        Text("\(line.monitor): \(line.video)").lineLimit(2)
                    }
                }
                Text("Pick one under “My Videos” in Wallpaper Settings.")
                    .foregroundStyle(.secondary)
            }
            Button("Open Wallpaper Settings") { store.openWallpaperSettings() }
                .buttonStyle(.link)
        }
    }
}
