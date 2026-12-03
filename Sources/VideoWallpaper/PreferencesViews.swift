import AVFoundation
import ServiceManagement
import SwiftUI

// MARK: - Desktop

struct DesktopPane: View {
    let store: PreferencesStore

    var body: some View {
        VStack(spacing: 14) {
            MonitorStage(store: store)
                .frame(height: 270)
            if let display = store.selectedDisplay {
                details(display)
            }
            Spacer(minLength: 0)
            Text("Desktop videos play while Video Wallpaper is running.")
                .font(.caption)
                .foregroundStyle(.secondary)
        }
        .padding(20)
    }

    private func details(_ display: PreferencesStore.Display) -> some View {
        HStack(spacing: 12) {
            VStack(alignment: .leading, spacing: 3) {
                Text(display.name).font(.headline)
                Text(verbatim: "\(Int(display.frame.width)) × \(Int(display.frame.height))\(display.isMain ? " · Main display" : "")")
                    .font(.subheadline)
                    .foregroundStyle(.secondary)
                Group {
                    if display.isMissing {
                        Label("File not found: \(display.video?.lastPathComponent ?? "")", systemImage: "exclamationmark.triangle")
                            .foregroundStyle(.orange)
                    } else {
                        Text(display.video?.lastPathComponent ?? "Showing the system wallpaper")
                    }
                }
                .lineLimit(1)
                .truncationMode(.middle)
                .padding(.top, 4)
            }
            Spacer()
            if display.video != nil {
                Button("Remove Video") { store.setDesktopVideo(nil, for: display.id) }
            }
            Button(display.video == nil ? "Choose Video…" : "Change Video…") {
                store.chooseDesktopVideo(for: display.id)
            }
            .buttonStyle(.borderedProminent)
        }
        .controlSize(.large)
        .padding(14)
        .background(.quaternary.opacity(0.5), in: RoundedRectangle(cornerRadius: 12))
    }
}

/// The monitors as they are arranged on the desk, each previewing its video.
private struct MonitorStage: View {
    let store: PreferencesStore

    var body: some View {
        GeometryReader { proxy in
            let union = store.displays.reduce(CGRect.null) { $0.union($1.frame) }
            let space = CGSize(width: proxy.size.width - 48, height: proxy.size.height - 48)
            let scale = min(space.width / union.width, space.height / union.height)
            let origin = CGPoint(x: (proxy.size.width - union.width * scale) / 2,
                                 y: (proxy.size.height - union.height * scale) / 2)
            ForEach(store.displays) { display in
                let size = CGSize(width: display.frame.width * scale, height: display.frame.height * scale)
                MonitorTile(display: display, isSelected: display.id == store.selection) {
                    store.selection = display.id
                }
                .frame(width: size.width - 8, height: size.height - 8)
                .position(x: origin.x + (display.frame.minX - union.minX) * scale + size.width / 2,
                          y: origin.y + (union.maxY - display.frame.maxY) * scale + size.height / 2)
            }
        }
        .background(
            LinearGradient(colors: [Color(white: 0.17), Color(white: 0.09)], startPoint: .top, endPoint: .bottom),
            in: RoundedRectangle(cornerRadius: 14))
    }
}

private struct MonitorTile: View {
    let display: PreferencesStore.Display
    let isSelected: Bool
    let select: () -> Void

    var body: some View {
        Button(action: select) {
            ZStack(alignment: .bottomLeading) {
                screen
                Text(display.name)
                    .font(.caption2.weight(.medium))
                    .lineLimit(1)
                    .padding(.horizontal, 7)
                    .padding(.vertical, 3)
                    .background(.black.opacity(0.55), in: Capsule())
                    .foregroundStyle(.white)
                    .padding(8)
            }
            .clipShape(RoundedRectangle(cornerRadius: 7))
            .overlay(RoundedRectangle(cornerRadius: 7).strokeBorder(.white.opacity(0.18)))
            .padding(3)
            .overlay(RoundedRectangle(cornerRadius: 10)
                .strokeBorder(Color.accentColor, lineWidth: 3)
                .opacity(isSelected ? 1 : 0))
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityLabel("\(display.name), \(display.video?.lastPathComponent ?? "system wallpaper")")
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

/// A still from the video, cropped the way the desktop player crops it.
private struct VideoFrame: View {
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
        let generator = AVAssetImageGenerator(asset: AVURLAsset(url: url))
        generator.appliesPreferredTrackTransform = true
        generator.maximumSize = CGSize(width: 800, height: 800)
        return try? await generator.image(at: CMTime(seconds: 1, preferredTimescale: 600)).image
    }
}

// MARK: - Lock screen

struct LockScreenPane: View {
    let store: PreferencesStore

    var body: some View {
        VStack(alignment: .leading, spacing: 16) {
            content.frame(maxWidth: .infinity, maxHeight: .infinity)
            Divider()
            HStack(spacing: 10) {
                if let progress = store.progress {
                    ProgressView().controlSize(.small)
                    Text(progress).lineLimit(1).truncationMode(.middle).foregroundStyle(.secondary)
                } else {
                    Text("Select a video under “My Videos” in Wallpaper Settings.")
                        .font(.callout)
                        .foregroundStyle(.secondary)
                }
                Spacer()
                Button("Wallpaper Settings…") { store.openWallpaperSettings() }
                Button("Add Video…") { store.addLockScreenVideo() }
                    .buttonStyle(.borderedProminent)
                    .disabled(store.progress != nil || store.isCatalogUnreadable)
            }
        }
        .padding(20)
    }

    @ViewBuilder private var content: some View {
        if store.isCatalogUnreadable {
            ContentUnavailableView("Wallpaper catalog not found", systemImage: "exclamationmark.triangle",
                                   description: Text("Open Wallpaper Settings once, then come back to this window."))
        } else if store.lockVideos.isEmpty {
            ContentUnavailableView("No lock screen videos", systemImage: "lock.display",
                                   description: Text("Add a video, then select it in Wallpaper Settings."))
        } else {
            ScrollView {
                LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 14), count: 3), spacing: 14) {
                    ForEach(store.lockVideos) { card($0) }
                }
            }
        }
    }

    private func card(_ item: PreferencesStore.LockVideo) -> some View {
        VStack(alignment: .leading, spacing: 6) {
            Color.black.opacity(0.35)
                .aspectRatio(16 / 9, contentMode: .fit)
                .overlay {
                    if let image = item.thumbnail {
                        Image(nsImage: image).resizable().scaledToFill()
                    }
                }
                .clipShape(RoundedRectangle(cornerRadius: 9))
                .overlay(RoundedRectangle(cornerRadius: 9).strokeBorder(.primary.opacity(0.1)))
            HStack {
                Text(item.video.name).lineLimit(1).truncationMode(.middle)
                Spacer(minLength: 4)
                Button { store.removeLockScreenVideo(item.video) } label: { Image(systemName: "trash") }
                    .buttonStyle(.borderless)
                    .disabled(store.progress != nil)
                    .help("Remove \(item.video.name)")
                    .accessibilityLabel("Remove \(item.video.name)")
            }
        }
    }
}

// MARK: - General

struct GeneralPane: View {
    let store: PreferencesStore

    var body: some View {
        Form {
            Section {
                Toggle(isOn: Binding(get: { store.loginStatus == .enabled || store.loginStatus == .requiresApproval },
                                     set: { store.setStartAtLogin($0) })) {
                    Text("Start at login")
                    Text(store.isPackagedApp
                         ? "Video Wallpaper opens in the menu bar when you log in."
                         : "Available in the packaged app (scripts/make-app.sh).")
                }
                .toggleStyle(.switch)
                .disabled(!store.isPackagedApp)
                if store.loginStatus == .requiresApproval {
                    LabeledContent("Waiting for your approval") {
                        Button("Open Login Items") { SMAppService.openSystemSettingsLoginItems() }
                    }
                }
            }
            Section {
                LabeledContent("Version",
                               value: Bundle.main.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String
                                   ?? "Development build")
            }
        }
        .formStyle(.grouped)
    }
}
