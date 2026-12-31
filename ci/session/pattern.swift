// Fills the Mac's display with a moving, colourful picture and prints the mouse and
// keyboard input it gets, so that a test can see what arrives on the host.
import AppKit

final class Pattern: NSView {
    private var step = 0
    override var acceptsFirstResponder: Bool { true }

    override func draw(_ dirty: NSRect) {
        let colours: [NSColor] = [.red, .green, .yellow, .blue, .magenta, .cyan]
        let width = bounds.width / CGFloat(colours.count)
        for (index, colour) in colours.enumerated() {
            colour.setFill()
            NSRect(x: CGFloat(index) * width, y: 0, width: width, height: bounds.height).fill()
        }
        NSColor.black.setFill()
        let x = CGFloat(step * 48 % Int(bounds.width))
        NSRect(x: x, y: 0, width: bounds.width / 8, height: bounds.height / 2).fill()
    }

    func advance() {
        step += 1
        needsDisplay = true
    }

    private func report(_ text: String) {
        print(text)
        fflush(stdout)
    }

    override func mouseDown(with event: NSEvent) { report("press left") }
    override func keyDown(with event: NSEvent) {
        report("press key \(event.keyCode) control=\(event.modifierFlags.contains(.control)) text=\(event.characters ?? "")")
    }
    override func flagsChanged(with event: NSEvent) {
        report("control=\(event.modifierFlags.contains(.control))")
    }
}

final class KeyWindow: NSWindow {
    override var canBecomeKey: Bool { true }
}

let app = NSApplication.shared
app.setActivationPolicy(.regular)
let frame = NSScreen.main!.frame
let window = KeyWindow(contentRect: frame, styleMask: .borderless, backing: .buffered, defer: false)
let pattern = Pattern(frame: frame)
window.contentView = pattern
window.level = .screenSaver
window.makeKeyAndOrderFront(nil)
window.makeFirstResponder(pattern)
app.activate(ignoringOtherApps: true)
Timer.scheduledTimer(withTimeInterval: 0.2, repeats: true) { _ in
    pattern.advance()
    // A question from macOS would otherwise keep the keyboard.
    if !window.isKeyWindow {
        app.activate(ignoringOtherApps: true)
        window.makeKeyAndOrderFront(nil)
    }
}
app.run()
