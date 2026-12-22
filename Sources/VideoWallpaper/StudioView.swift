import AVFoundation
import SwiftUI
import WallpaperCore

/// The clip the studio sheet is open for.
struct StudioSource: Identifiable {
    let url: URL
    var id: URL { url }
}

/// Settings for one scene being made, and a preview player that loops the trimmed part.
@MainActor @Observable
final class StudioModel {
    let source: URL
    var name: String
    private(set) var duration: Double = 0
    private(set) var pictureSize: CGSize?
    // Each keeps the other at least 1 s away. A clip shorter than that (or one that did not load,
    // so its duration is 0) has no such pair, and the two would set each other forever.
    var inPoint: Double = 0 {
        didSet {
            if duration >= 1, inPoint > outPoint - 1 { outPoint = min(duration, inPoint + 1) }
            seek(inPoint)
        }
    }
    var outPoint: Double = 0 {
        didSet {
            if duration >= 1, outPoint < inPoint + 1 { inPoint = max(0, outPoint - 1) }
            seek(max(inPoint, outPoint - 1.5))
        }
    }
    var isSeamless = true
    var crossfade: Double = 1
    var focus = WallpaperScene.Focus.center
    var fitsMonitors = true
    var makesLockScreenVideo = false
    var isMaking = false
    /// The sheet is gone; a scene still being made finishes without it.
    private(set) var isClosed = false

    let player = AVPlayer()
    private var observer: Any?

    /// The tallest monitor in pixels; the video is made no taller.
    let monitorHeight = NSScreen.screens.map { Int($0.frame.height * $0.backingScaleFactor) }.max()

    init(source: URL) {
        self.source = source
        name = source.deletingPathExtension().lastPathComponent
        player.isMuted = true
        player.replaceCurrentItem(with: AVPlayerItem(url: source))
        // Loop the trimmed part.
        observer = player.addPeriodicTimeObserver(forInterval: CMTime(value: 1, timescale: 20), queue: .main) { [weak self] time in
            MainActor.assumeIsolated {
                guard let self, self.duration > 0, time.seconds >= self.outPoint - 0.03 else { return }
                self.seek(self.inPoint)
            }
        }
        Task { await load() }
    }

    func stop() {
        isClosed = true
        player.pause()
        if let observer { player.removeTimeObserver(observer) }
        observer = nil
    }

    private func load() async {
        let asset = AVURLAsset(url: source)
        duration = (try? await asset.load(.duration).seconds) ?? 0
        outPoint = duration
        inPoint = 0
        pictureSize = await SceneMedia.pictureSize(source)
        // The sheet may have closed while this loaded; stop() removed the observer then.
        if observer != nil { player.play() }
    }

    private func seek(_ seconds: Double) {
        player.seek(to: CMTime(seconds: seconds, preferredTimescale: 600), toleranceBefore: .zero, toleranceAfter: .zero)
    }

    var options: Studio.Options {
        Studio.Options(name: name, trim: .init(start: inPoint, end: outPoint), crossfade: isSeamless ? crossfade : 0,
                       maxHeight: fitsMonitors ? monitorHeight : nil,
                       focus: focus == .center ? nil : focus, makesLockScreenVideo: makesLockScreenVideo)
    }

    /// The plan for what is set now, or the reason it cannot be made.
    var plan: Result<Studio.Plan, Error> {
        Result { try Studio.plan(duration: duration, options: options) }
    }

    var nameProblem: String? {
        let trimmed = name.trimmingCharacters(in: .whitespaces)
        if trimmed.isEmpty { return "Give the scene a name." }
        if trimmed.contains("/") { return "A name cannot contain “/”." }
        return nil
    }
}

/// The studio sheet: turn a clip into a looping scene (issue #9).
struct StudioView: View {
    let store: GalleryStore
    @State private var model: StudioModel
    let close: () -> Void

    init(store: GalleryStore, source: URL, close: @escaping () -> Void) {
        self.store = store
        _model = State(initialValue: StudioModel(source: source))
        self.close = close
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            Text("New Scene").font(.title2.weight(.semibold))
            HStack(alignment: .top, spacing: 18) {
                VStack(alignment: .leading, spacing: 8) {
                    FocusPreview(model: model)
                        .frame(width: 400, height: 225)
                        .clipShape(RoundedRectangle(cornerRadius: 8))
                    Text("Click the picture to choose what stays in view when a monitor crops it.")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                    trim
                }
                .frame(width: 400)
                settings
            }
            .disabled(model.isMaking)
            Divider()
            footer
        }
        .padding(20)
        .frame(width: 760)
        .onDisappear { model.stop() }
    }

    private var trim: some View {
        VStack(alignment: .leading, spacing: 4) {
            row("Start", value: $model.inPoint)
            row("End", value: $model.outPoint)
        }
        .padding(.top, 4)
    }

    private func row(_ label: String, value: Binding<Double>) -> some View {
        HStack {
            Text(label).frame(width: 40, alignment: .leading)
            Slider(value: value, in: 0...max(model.duration, 0.1))
            Text(Self.time(value.wrappedValue)).monospacedDigit().frame(width: 52, alignment: .trailing)
        }
        .disabled(model.duration == 0)
    }

    private var settings: some View {
        Form {
            TextField("Name", text: $model.name)
            Section {
                Toggle("Seamless loop", isOn: $model.isSeamless)
                if model.isSeamless {
                    Picker("Blend", selection: $model.crossfade) {
                        ForEach([0.5, 1, 1.5, 2, 3], id: \.self) { Text("\(Self.time($0, short: true))").tag($0) }
                    }
                }
                Text(loopText).font(.caption).foregroundStyle(.secondary).fixedSize(horizontal: false, vertical: true)
            }
            Section {
                if let monitor = model.monitorHeight, monitor < pictureHeight {
                    Picker("Size", selection: $model.fitsMonitors) {
                        Text("Fit my monitors (\(monitor)p)").tag(true)
                        Text("Keep original (\(pictureHeight)p)").tag(false)
                    }
                } else {
                    // Never scaled up, so there is nothing to choose.
                    LabeledContent("Size", value: pictureHeight > 0 ? "\(pictureHeight)p, as recorded" : "As recorded")
                }
                Toggle("Make a lock screen version", isOn: $model.makesLockScreenVideo)
                if model.makesLockScreenVideo {
                    Text("Takes longer: a 4K copy padded to an hour, cropped around your focus point. Show the scene on a lock screen later with no wait.")
                        .font(.caption).foregroundStyle(.secondary).fixedSize(horizontal: false, vertical: true)
                }
            }
        }
        .formStyle(.grouped)
        .scrollContentBackground(.hidden)
        .frame(width: 300)
        .scrollDisabled(true)
    }

    private var loopText: String {
        switch model.plan {
        case .failure(let error): return "\(error)"
        case .success(let plan):
            let length = "Each loop is \(Self.time(plan.output))."
            guard plan.crossfade > 0 else { return "\(length) It jumps from the end back to the start." }
            return "\(length) The last \(Self.time(plan.crossfade, short: true)) fade into the start, so there is no jump."
        }
    }

    private var pictureHeight: Int { Int(model.pictureSize?.height ?? 0) }

    private var footer: some View {
        HStack(spacing: 10) {
            if model.isMaking {
                ProgressView().controlSize(.small)
                Text(store.progress ?? "Making…").foregroundStyle(.secondary).lineLimit(1)
            } else if let problem = model.nameProblem {
                Text(problem).foregroundStyle(.orange)
            } else {
                Text("Saved to My Videos as a scene.").foregroundStyle(.secondary)
            }
            Spacer()
            // Making goes on without the sheet; the gallery shows how far it is.
            Button(model.isMaking ? "Continue in Background" : "Cancel", action: close)
                .keyboardShortcut(.cancelAction)
            Button("Make Scene") {
                model.isMaking = true
                model.player.pause()
                store.makeScene(from: model.source, options: model.options) { made in
                    model.isMaking = false
                    guard !model.isClosed else { return }
                    if made { close() } else { model.player.play() }
                }
            }
            .keyboardShortcut(.defaultAction)
            .disabled(model.isMaking || model.nameProblem != nil || (try? model.plan.get()) == nil || store.progress != nil)
        }
    }

    static func time(_ seconds: Double, short: Bool = false) -> String {
        if short { return String(format: seconds == seconds.rounded() ? "%.0f s" : "%.1f s", seconds) }
        let whole = Int(seconds)
        return String(format: "%d:%02d.%d", whole / 60, whole % 60, Int((seconds - Double(whole)) * 10))
    }
}

/// The looping preview, with a marker at the focus point. Clicking moves it.
private struct FocusPreview: View {
    let model: StudioModel

    var body: some View {
        GeometryReader { proxy in
            let picture = Self.pictureRect(model.pictureSize, in: proxy.size)
            ZStack(alignment: .topLeading) {
                Color.black
                PlayerLayerView(player: model.player)
                Circle()
                    .strokeBorder(.white, lineWidth: 2)
                    .background(Circle().fill(Color.accentColor.opacity(0.35)))
                    .frame(width: 22, height: 22)
                    .shadow(radius: 2)
                    .position(x: picture.minX + CGFloat(model.focus.x) * picture.width,
                              y: picture.minY + CGFloat(model.focus.y) * picture.height)
                    .allowsHitTesting(false)
            }
            .contentShape(Rectangle())
            .gesture(DragGesture(minimumDistance: 0).onChanged { drag in
                guard picture.width > 0, picture.height > 0 else { return }
                let x = Double((drag.location.x - picture.minX) / picture.width)
                let y = Double((drag.location.y - picture.minY) / picture.height)
                model.focus = .init(x: (min(1, max(0, x)) * 100).rounded() / 100,
                                    y: (min(1, max(0, y)) * 100).rounded() / 100)
            })
            .accessibilityLabel("Preview; focus at \(Int(model.focus.x * 100))% across, \(Int(model.focus.y * 100))% down")
        }
    }

    /// Where the whole picture sits in the view (fitted, with bars).
    static func pictureRect(_ picture: CGSize?, in view: CGSize) -> CGRect {
        guard let picture, picture.width > 0, picture.height > 0 else { return CGRect(origin: .zero, size: view) }
        let scale = min(view.width / picture.width, view.height / picture.height)
        let size = CGSize(width: picture.width * scale, height: picture.height * scale)
        return CGRect(x: (view.width - size.width) / 2, y: (view.height - size.height) / 2,
                      width: size.width, height: size.height)
    }
}

private struct PlayerLayerView: NSViewRepresentable {
    let player: AVPlayer

    func makeNSView(context: Context) -> NSView {
        let view = NSView()
        let layer = AVPlayerLayer(player: player)
        layer.videoGravity = .resizeAspect
        view.layer = layer
        view.wantsLayer = true
        return view
    }

    func updateNSView(_ view: NSView, context: Context) {}
}
