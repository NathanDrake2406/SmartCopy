//  SmartCopyApp.swift
import SwiftUI
import AppKit
import KeyboardShortcuts
import Carbon.HIToolbox
import ApplicationServices

@main
struct SmartCopyApp: App {
    @StateObject private var model = ClipModel.shared
    
    // timing constants
    private let clipboardReadDelay: Double = 0.2
    private let keyPressDelay: Double = 0.1
    private let clipboardRestoreDelay: Double = 0.25
    
    init() {
        checkAccessibilityPermissions()
        
        // wire up global keyboard shortcuts
        KeyboardShortcuts.onKeyUp(for: .add)   { ClipModel.shared.capture() }
        KeyboardShortcuts.onKeyUp(for: .paste) { ClipModel.shared.paste() }
        KeyboardShortcuts.onKeyUp(for: .clear) { ClipModel.shared.clear() }
    }
    
    private func checkAccessibilityPermissions() {
        let options = [kAXTrustedCheckOptionPrompt.takeUnretainedValue(): true] as CFDictionary
        let accessEnabled = AXIsProcessTrustedWithOptions(options)
        
        print("💣 accessibility permissions: \(accessEnabled ? "✅ granted" : "❌ missing")")
        
        if !accessEnabled {
            print("⚠️ app needs accessibility permissions to simulate keyboard shortcuts")
            
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.5) {
                showAccessibilityAlert()
            }
        }
    }
    
    private func showAccessibilityAlert() {
        let alert = NSAlert()
        alert.messageText = "Accessibility Permissions Required"
        alert.informativeText = """
        We need accessibility permissions to simulate Cmd+C and Cmd+V shortcuts.
        
        Please:
        1. Press Command + Options + C
        2. Click System Settings
        3. Enable permission for "SmartCopy"
        
        """
        
        let response = alert.runModal()
        if response == .alertFirstButtonReturn {
            // try to open system preferences directly to accessibility settings
            if let url = URL(string: "x-apple.systempreferences:com.apple.preference.security?Privacy_Accessibility") {
                NSWorkspace.shared.open(url)
            }
        }
    }

    var body: some Scene {
        // menu bar app with clipboard stack display
        MenuBarExtra(model.title, systemImage: "doc.on.doc") {
            VStack(alignment: .leading, spacing: 4) {
                // show each item in stack (truncated if too long)
                ForEach(model.stack.indices, id: \.self) { i in
                    let item = model.stack[i]
                    let preview = item.count > 30 ? "\(item.prefix(30))…" : item
                    Text("• \(preview)")
                        .font(.caption)
                }
                
                Divider()
                
                // action buttons
                HStack {
                    Button("Clear Stack") { model.clear() }
                    Spacer()
                    Button("Quit") { NSApp.terminate(nil) }
                }
            }
            .padding(8)
        }
        .menuBarExtraStyle(.menu)

        // settings window for keyboard shortcut customization
        Settings {
            VStack(alignment: .leading, spacing: 16) {
                Text("Keyboard Shortcuts")
                    .font(.headline)
                
                VStack(alignment: .leading, spacing: 12) {
                    VStack(alignment: .leading, spacing: 4) {
                        Text("Add to Stack")
                            .font(.subheadline)
                            .foregroundColor(.primary)
                        Text("Copies selected text and adds it to your clipboard stack")
                            .font(.caption)
                            .foregroundColor(.secondary)
                        KeyboardShortcuts.Recorder(for: .add)
                    }
                    
                    VStack(alignment: .leading, spacing: 4) {
                        Text("Paste Stack")
                            .font(.subheadline)
                            .foregroundColor(.primary)
                        Text("Pastes all items in your stack as combined text")
                            .font(.caption)
                            .foregroundColor(.secondary)
                        KeyboardShortcuts.Recorder(for: .paste)
                    }
                    
                    VStack(alignment: .leading, spacing: 4) {
                        Text("Clear Stack")
                            .font(.subheadline)
                            .foregroundColor(.primary)
                        Text("Removes all items from your clipboard stack")
                            .font(.caption)
                            .foregroundColor(.secondary)
                        KeyboardShortcuts.Recorder(for: .clear)
                    }
                }
            }
            .padding(20)
            .frame(width: 400, height: 280)
        }
    }
}

// MARK: - clipboard stack manager

final class ClipModel: ObservableObject {
    static let shared = ClipModel()
    
    @Published private(set) var stack: [String] = []
    var title: String { "📋(\(stack.count))" }

    private init() {}
    
    // capture currently selected text and add to stack
    func capture() {
        print("🔥 capturing text...")
        
        // simulate Cmd+C to copy selected text
        simulateKeyPress(key: CGKeyCode(kVK_ANSI_C))

        // wait a bit then read what got copied
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.2) { [weak self] in
            self?.readFromClipboard()
        }
    }
    
    private func readFromClipboard() {
        let pasteboard = NSPasteboard.general
        guard let text = pasteboard.string(forType: .string)?
                .trimmingCharacters(in: .whitespacesAndNewlines),
              !text.isEmpty else {
            print("[!] no text found on clipboard")
            return
        }
        
        // don't add duplicates
        guard stack.last != text else {
            print("[!] text already at top of stack")
            return
        }
        
        stack.append(text)
       // NSSound.beep()
        print("[+] added to stack: \"\(text.prefix(50))...\" (total: \(stack.count))")
    }
    
    // paste all stack items as one combined text
    func paste() {
        print("🔥 pasting stack...")
        guard !stack.isEmpty else {
            print("[!] stack is empty")
            return
        }

        DispatchQueue.main.async {
            // save what's currently on clipboard so we can restore it
            let backup = ClipboardBackup.capture()

            // combine all stack items with smart spacing
            let combined = self.smartJoin(self.stack)
            
            // put combined text on clipboard
            let pasteboard = NSPasteboard.general
            pasteboard.clearContents()
            pasteboard.setString(combined, forType: .string)
            print("  - placed combined text on clipboard (\(combined.count) chars)")

            // simulate Cmd+V to paste it
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.1) {
                self.simulateKeyPress(key: CGKeyCode(kVK_ANSI_V))

                // restore original clipboard and clear stack
                DispatchQueue.main.asyncAfter(deadline: .now() + 0.25) {
                    backup.restore()
                    print("[>] paste complete, stack cleared")
                }
            }
        }
    }
    
    // intelligently join text pieces with proper spacing
    // handles punctuation so you don't get weird spaces like "hello , world"
    func smartJoin(_ parts: [String]) -> String {
        let neverSpaceBefore = CharacterSet(charactersIn: ",.;:!?)]}’”\"")
        let neverSpaceAfter = CharacterSet(charactersIn: "([{‘“\"")
        
        var result = ""
        
        for rawPart in parts {
            let part = rawPart.trimmingCharacters(in: .whitespacesAndNewlines)
            guard !part.isEmpty else { continue }
            
            if result.isEmpty {
                result = part
                continue
            }
            
            let lastChar = result.unicodeScalars.last
            let firstChar = part.unicodeScalars.first
            
            // add space unless we have punctuation that shouldn't have spaces
            let shouldAddSpace =
                (lastChar.map { !CharacterSet.whitespacesAndNewlines.contains($0) && !neverSpaceBefore.contains($0) } ?? false) &&
                (firstChar.map { !CharacterSet.whitespacesAndNewlines.contains($0) && !neverSpaceAfter.contains($0) } ?? false)
            
            if shouldAddSpace {
                result.append(" ")
            }
            result.append(part)
        }
        
        return result
    }

    func clear() {
        let wasEmpty = stack.isEmpty
        stack.removeAll()
        
        if !wasEmpty {
            //NSSound.beep()
            print("[×] stack cleared")
        }
    }

    // simulate pressing a key with Cmd modifier
    private func simulateKeyPress(key: CGKeyCode) {
        print("    - simulating Cmd+\(keyCodeToString(key))")
        
        let eventSource = CGEventSource(stateID: .combinedSessionState)
        let commandFlag: CGEventFlags = .maskCommand
        
        guard let keyDown = CGEvent(keyboardEventSource: eventSource, virtualKey: key, keyDown: true),
              let keyUp = CGEvent(keyboardEventSource: eventSource, virtualKey: key, keyDown: false) else {
            print("    - failed to create key events")
            return
        }
        
        keyDown.flags = commandFlag
        keyUp.flags = commandFlag
        
        keyDown.post(tap: .cgSessionEventTap)
        usleep(5_000) // tiny delay between key down and up
        keyUp.post(tap: .cgSessionEventTap)
        
        print("    - key events sent")
    }
    
    // helper to make log messages more readable
    private func keyCodeToString(_ keyCode: CGKeyCode) -> String {
        switch keyCode {
        case CGKeyCode(kVK_ANSI_C): return "C"
        case CGKeyCode(kVK_ANSI_V): return "V"
        default: return "key\(keyCode)"
        }
    }
}

// MARK: - clipboard backup/restore helper

struct ClipboardBackup {
    let strings: [String]
    // could add more types later: images, URLs, RTF, etc.

    static func capture() -> ClipboardBackup {
        let pasteboard = NSPasteboard.general
        let strings = pasteboard.readObjects(forClasses: [NSString.self], options: nil) as? [String] ?? []
        return ClipboardBackup(strings: strings)
    }

    func restore() {
        let pasteboard = NSPasteboard.general
        pasteboard.clearContents()
        let writeableStrings: [NSPasteboardWriting] = strings.map { $0 as NSString }
        pasteboard.writeObjects(writeableStrings)
    }
}

// MARK: - keyboard shortcut definitions

extension KeyboardShortcuts.Name {
    /// ⌘⇧C - add selected text to stack
    static let add = Self("addToStack",
                          default: .init(.c, modifiers: [.command, .shift]))

    /// ⌘⇧V - paste entire stack as combined text
    static let paste = Self("pasteStack",
                            default: .init(.v, modifiers: [.command, .shift]))
    
    /// ⌘⇧X - clear the entire stack
    static let clear = Self("clearStack",
                            default: .init(.x, modifiers: [.command, .shift]))
}
