// Real mouse and keyboard events, posted to the session like those of a person. Needs the right "Accessibility".
// usage: input <pid> click <x> <y> | type <text> | tab        x and y from the upper left corner of the window's content
import Cocoa

let args = Array(CommandLine.arguments.dropFirst())
let pid = pid_t(args[0])!
let source = CGEventSource(stateID: .hidSystemState)

// Never type into another program: everything here stops unless the checked app is in front.
func front() {
  RunLoop.current.run(until: Date().addingTimeInterval(0.05))
  guard NSWorkspace.shared.frontmostApplication?.processIdentifier == pid else {
    FileHandle.standardError.write("the checked app is not in front, stopped\n".data(using: .utf8)!)
    exit(3)
  }
}
func post(_ event: CGEvent?) {
  event!.post(tap: .cghidEventTap)
  usleep(30_000)
}
func key(_ code: CGKeyCode, _ text: String) {
  front()
  for down in [true, false] {
    let event = CGEvent(keyboardEventSource: source, virtualKey: code, keyDown: down)!
    if !text.isEmpty {
      let units = Array(text.utf16)
      event.keyboardSetUnicodeString(stringLength: units.count, unicodeString: units)
    }
    post(event)
  }
}

switch args[1] {
case "click":
  front()
  let windows = CGWindowListCopyWindowInfo(.optionOnScreenOnly, kCGNullWindowID) as! [[String: Any]]
  let window = windows.first { $0[kCGWindowOwnerPID as String] as! pid_t == pid && $0[kCGWindowLayer as String] as! Int == 0 }!
  let bounds = CGRect(dictionaryRepresentation: window[kCGWindowBounds as String] as! CFDictionary)!
  let titleBar = bounds.height - 800
  let at = CGPoint(x: bounds.minX + Double(args[2])!, y: bounds.minY + titleBar + Double(args[3])!)
  for type in [CGEventType.mouseMoved, .leftMouseDown, .leftMouseUp] {
    post(CGEvent(mouseEventSource: source, mouseType: type, mouseCursorPosition: at, mouseButton: .left))
  }
case "type":
  // The key code is that of "a"; the text decides what arrives.
  for each in args[2] { key(0, String(each)) }
case "tab":
  key(48, "")
default:
  exit(2)
}
