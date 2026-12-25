import Cocoa
import FlutterMacOS

/// Takes the place of the runner's own in the check. It lets Dart click and type: the events go to the window as those of the
/// system do, so the check needs neither the pointer nor the keyboard of the person, and also works behind a locked screen.
@main
class AppDelegate: FlutterAppDelegate {
  override func applicationShouldTerminateAfterLastWindowClosed(_ sender: NSApplication) -> Bool {
    return true
  }

  override func applicationSupportsSecureRestorableState(_ app: NSApplication) -> Bool {
    return true
  }

  override func applicationDidFinishLaunching(_ notification: Notification) {
    guard let window = mainFlutterWindow, let portal = window.contentViewController as? FlutterViewController else { return }
    let channel = FlutterMethodChannel(name: "check/input", binaryMessenger: portal.engine.binaryMessenger)
    channel.setMethodCallHandler { call, result in
      if call.method == "app" {
        result([window.title, self.middle(NSApp.applicationIconImage)])
        return
      }
      if let at = call.arguments as? [Double] {
        self.click(window, NSPoint(x: at[0], y: portal.view.bounds.height - at[1]))
      } else if call.method == "quit" {
        NSApp.terminate(nil)
      } else if call.method == "close" {
        window.performClose(nil)
      } else if let letter = call.arguments as? String {
        self.key(window, letter, command: call.method == "command")
      }
      result(nil)
    }
  }

  /// The color in the middle of a picture, such as "#006a6a".
  private func middle(_ picture: NSImage) -> String {
    guard let data = picture.tiffRepresentation, let bits = NSBitmapImageRep(data: data),
      let color = bits.colorAt(x: bits.pixelsWide / 2, y: bits.pixelsHigh / 2)?.usingColorSpace(.sRGB)
    else { return "none" }
    let parts = [color.redComponent, color.greenComponent, color.blueComponent].map { Int(($0 * 255).rounded()) }
    return String(format: "#%02x%02x%02x", parts[0], parts[1], parts[2])
  }

  private func click(_ window: NSWindow, _ at: NSPoint) {
    for type in [NSEvent.EventType.leftMouseDown, .leftMouseUp] {
      window.sendEvent(NSEvent.mouseEvent(
        with: type, location: at, modifierFlags: [], timestamp: ProcessInfo.processInfo.systemUptime,
        windowNumber: window.windowNumber, context: nil, eventNumber: 0, clickCount: 1, pressure: 1)!)
    }
  }

  private func key(_ window: NSWindow, _ letter: String, command: Bool) {
    let codes: [String: UInt16] = ["a": 0, "b": 11, "c": 8, "d": 2, "e": 14, "f": 3, "g": 5, "h": 4, "x": 7, "y": 16]
    // Flutter goes by the bit of the left Command key, which the general flag does not have.
    let flags: NSEvent.ModifierFlags = command ? [.command, .init(rawValue: UInt(NX_DEVICELCMDKEYMASK))] : []
    for type in [NSEvent.EventType.keyDown, .keyUp] {
      let event = NSEvent.keyEvent(
        with: type, location: .zero, modifierFlags: flags,
        timestamp: ProcessInfo.processInfo.systemUptime, windowNumber: window.windowNumber, context: nil,
        characters: letter, charactersIgnoringModifiers: letter, isARepeat: false, keyCode: codes[letter]!)!
      // As NSApplication does: a key with Command first goes through all views of the window.
      if command && type == .keyDown && window.performKeyEquivalent(with: event) { continue }
      window.sendEvent(event)
    }
  }
}
