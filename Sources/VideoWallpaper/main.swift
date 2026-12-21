import AppKit

let app = NSApplication.shared
Snapshots.runIfAsked()
app.setActivationPolicy(.accessory)
let delegate = AppDelegate()
app.delegate = delegate
app.run()
