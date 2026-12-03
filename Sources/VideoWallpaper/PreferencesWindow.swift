import AppKit
import AVFoundation
import ServiceManagement
import UniformTypeIdentifiers
import WallpaperCore

@MainActor
final class PreferencesWindow: NSObject {
    private let model: AppModel
    private let window: NSWindow
    private let content = NSStackView()
    private static let width: CGFloat = 520
    /// Name of the file being converted. Only one change to the catalog runs at a time.
    private var busy: String?

    init(model: AppModel) {
        self.model = model
        window = NSWindow(contentRect: NSRect(x: 0, y: 0, width: Self.width, height: 200),
                          styleMask: [.titled, .closable, .miniaturizable], backing: .buffered, defer: false)
        super.init()
        window.title = "Video Wallpaper"
        window.isReleasedWhenClosed = false

        content.orientation = .vertical
        content.alignment = .leading
        content.spacing = 10
        content.edgeInsets = NSEdgeInsets(top: 20, left: 20, bottom: 20, right: 20)
        content.widthAnchor.constraint(equalToConstant: Self.width).isActive = true
        window.contentView = content

        NotificationCenter.default.addObserver(
            forName: NSApplication.didChangeScreenParametersNotification, object: nil, queue: .main
        ) { [weak self] _ in MainActor.assumeIsolated { self?.reload() } }
    }

    func show() {
        reload()
        if !window.isVisible { window.center() }
        NSApp.activate()
        window.makeKeyAndOrderFront(nil)
    }

    private func reload() {
        content.arrangedSubviews.forEach { $0.removeFromSuperview() }
        addDesktopSection()
        add(separator())
        addLockScreenSection()
        add(separator())
        addGeneralSection()
        content.layoutSubtreeIfNeeded()
        window.setContentSize(content.fittingSize)
    }

    // MARK: - Desktop videos

    private func addDesktopSection() {
        add(heading("Desktop"))
        add(note("Plays while this app is running. Each monitor has its own video."))
        for screen in NSScreen.screens {
            guard let display = screen.displayUUID else { continue }
            let size = screen.frame.size
            add(NSTextField(labelWithString: "\(screen.localizedName) (\(Int(size.width))×\(Int(size.height)))"))

            let video = model.video(for: display)
            var text = video?.lastPathComponent ?? "System wallpaper"
            if let video, !FileManager.default.fileExists(atPath: video.path) { text += " (file not found)" }
            let name = note(text)
            let choose = Button("Choose…") { [weak self] in self?.chooseDesktopVideo(for: display) }
            let clear = Button("Clear") { [weak self] in self?.setDesktopVideo(nil, for: display) }
            clear.isEnabled = video != nil
            add(row(name, [choose, clear]))
        }
    }

    private func chooseDesktopVideo(for display: String) {
        pickVideo { [weak self] url in
            Task { @MainActor in
                guard (try? await AVURLAsset(url: url).load(.isPlayable)) == true else {
                    self?.report("\(url.lastPathComponent) cannot be played. Use an MP4 or MOV (H.264 or HEVC).")
                    return
                }
                self?.setDesktopVideo(url, for: display)
            }
        }
    }

    private func setDesktopVideo(_ url: URL?, for display: String) {
        do {
            try model.setVideo(url, for: display)
        } catch {
            report("The choice could not be saved: \(error.localizedDescription)")
        }
        reload()
    }

    // MARK: - Lock screen videos

    private func addLockScreenSection() {
        add(heading("Lock screen"))
        add(note("Added videos appear under \"\(Catalog.title)\" in System Settings > Wallpaper."))
        do {
            let videos = try model.library.videos()
            if videos.isEmpty { add(note("No videos added yet")) }
            for video in videos {
                let remove = Button("Remove") { [weak self] in self?.removeLockScreenVideo(video) }
                remove.isEnabled = busy == nil
                add(row(NSTextField(labelWithString: video.name), [remove]))
            }
        } catch {
            add(note("The wallpaper catalog could not be read. Open System Settings > Wallpaper once, then try again."))
        }

        let addButton = Button("Add Video…") { [weak self] in
            self?.pickVideo { url in self?.addLockScreenVideo(url) }
        }
        addButton.isEnabled = busy == nil
        let open = Button("Open Wallpaper Settings") {
            let link = "x-apple.systempreferences:com.apple.Wallpaper-Settings.extension"
            if let url = URL(string: link) { NSWorkspace.shared.open(url) }
        }
        var controls: [NSView] = [addButton, open]
        if let busy {
            let spinner = NSProgressIndicator()
            spinner.style = .spinning
            spinner.controlSize = .small
            spinner.startAnimation(nil)
            controls += [spinner, note("Working on \(busy)…")]
        }
        add(NSStackView(views: controls))
    }

    private func addLockScreenVideo(_ url: URL) {
        let library = model.library
        change(url.lastPathComponent) { try library.add(url) }
    }

    private func removeLockScreenVideo(_ video: Library.Video) {
        let alert = NSAlert()
        alert.messageText = "Remove \"\(video.name)\" from the lock screen videos?"
        alert.informativeText = "If it is selected in System Settings, choose another wallpaper there."
        alert.addButton(withTitle: "Remove")
        alert.addButton(withTitle: "Cancel")
        alert.beginSheetModal(for: window) { [weak self] response in
            guard response == .alertFirstButtonReturn, let self else { return }
            let library = model.library
            change(video.name) { try library.remove(video.id) }
        }
    }

    /// Converting takes a while, so catalog changes run off the main thread.
    private func change<T>(_ name: String, _ work: @escaping @Sendable () throws -> T) {
        busy = name
        reload()
        Task {
            let result = await Task.detached { () -> String? in
                do {
                    _ = try work()
                    return nil
                } catch {
                    return "\(error)"
                }
            }.value
            busy = nil
            reload()
            if let result {
                window.makeKeyAndOrderFront(nil)
                report("\(name): \(result)")
            }
        }
    }

    // MARK: - General

    private func addGeneralSection() {
        add(heading("General"))
        let service = SMAppService.mainApp
        let isApp = Bundle.main.bundleURL.pathExtension == "app"
        let checkbox = Button("Start at login") { [weak self] in self?.toggleStartAtLogin() }
        checkbox.setButtonType(.switch)
        checkbox.state = isApp && service.status == .enabled ? .on : .off
        checkbox.isEnabled = isApp
        add(checkbox)
        if !isApp {
            add(note("Available in the packaged app (scripts/make-app.sh)."))
        } else if service.status == .requiresApproval {
            add(note("Waiting for your approval in Login Items."))
            add(Button("Open Login Items") { SMAppService.openSystemSettingsLoginItems() })
        }
    }

    private func toggleStartAtLogin() {
        let service = SMAppService.mainApp
        do {
            if service.status == .enabled || service.status == .requiresApproval {
                try service.unregister()
            } else {
                try service.register()
            }
        } catch {
            report("Start at login could not be changed: \(error.localizedDescription)")
        }
        reload()
    }

    // MARK: - Helpers

    private func pickVideo(_ completion: @escaping @MainActor (URL) -> Void) {
        let panel = NSOpenPanel()
        panel.allowedContentTypes = [.movie]
        panel.beginSheetModal(for: window) { response in
            if response == .OK, let url = panel.url { completion(url) }
        }
    }

    private func report(_ message: String) {
        let alert = NSAlert()
        alert.messageText = message
        alert.beginSheetModal(for: window)
    }

    private func add(_ view: NSView) {
        content.addArrangedSubview(view)
    }

    private func separator() -> NSBox {
        let line = NSBox()
        line.boxType = .separator
        line.widthAnchor.constraint(equalToConstant: Self.width - 40).isActive = true
        return line
    }

    private func heading(_ text: String) -> NSTextField {
        let label = NSTextField(labelWithString: text)
        label.font = .boldSystemFont(ofSize: NSFont.systemFontSize)
        return label
    }

    private func note(_ text: String) -> NSTextField {
        let label = NSTextField(labelWithString: text)
        label.textColor = .secondaryLabelColor
        label.lineBreakMode = .byTruncatingMiddle
        label.setContentCompressionResistancePriority(.defaultLow, for: .horizontal)
        return label
    }

    /// A label on the left and buttons on the right, across the window.
    private func row(_ label: NSView, _ buttons: [NSView]) -> NSStackView {
        let spacer = NSView()
        spacer.setContentHuggingPriority(.init(1), for: .horizontal)
        let row = NSStackView(views: [label, spacer] + buttons)
        row.widthAnchor.constraint(equalToConstant: Self.width - 40).isActive = true
        return row
    }
}

/// A push button that runs a closure.
final class Button: NSButton {
    private var handler: (() -> Void)?

    convenience init(_ title: String, handler: @escaping () -> Void) {
        self.init(title: title, target: nil, action: nil)
        self.handler = handler
        target = self
        action = #selector(run)
    }

    @objc private func run() { handler?() }
}
