import AppKit
import ApplicationServices
import Foundation

private let geometryTolerance: CGFloat = 8.0
private let pollInterval: TimeInterval = 0.5
private let logURL = URL(fileURLWithPath: "/private/tmp/BlackMenubar.log")
private let blackWallpaperURL = URL(fileURLWithPath: "/private/tmp/BlackMenubar-black.png")

@main
struct BlackMenubarApp {
    private static var lastState = ""
    private static var originalWallpaperByScreenID: [NSNumber: URL?] = [:]
    private static var activeBlackScreenID: NSNumber?

    static func main() {
        log("BlackMenubar main entered")
        createBlackWallpaperIfNeeded()
        requestAccessibilityPermissionIfNeeded()
        updateState()

        Timer.scheduledTimer(withTimeInterval: pollInterval, repeats: true) { _ in
            updateState()
        }

        log("run loop starting")
        RunLoop.main.run()
    }

    private static func requestAccessibilityPermissionIfNeeded() {
        guard !AXIsProcessTrusted() else {
            log("accessibility=granted")
            return
        }

        log("accessibility=prompting")
        let promptKey = kAXTrustedCheckOptionPrompt.takeUnretainedValue() as String
        let options = NSDictionary(object: true, forKey: promptKey as NSString)
        _ = AXIsProcessTrustedWithOptions(options)
    }

    private static func updateState() {
        guard AXIsProcessTrusted() else {
            setBlackWallpaper(on: nil)
            recordState("accessibility=not_granted")
            return
        }

        guard let focusedWindow = focusedWindowElement(),
              !isFullScreen(window: focusedWindow),
              let windowFrame = frame(of: focusedWindow)
        else {
            setBlackWallpaper(on: nil)
            recordState("focused_window=none")
            return
        }

        let matchingScreenID = matchingScreenID(for: windowFrame)
        setBlackWallpaper(on: matchingScreenID)

        let state = "focused_window_frame=\(format(windowFrame)) maximized_screen=\(matchingScreenID?.stringValue ?? "none")"
        recordState(state)
    }

    private static func setBlackWallpaper(on targetScreenID: NSNumber?) {
        guard activeBlackScreenID != targetScreenID else {
            return
        }

        for screen in NSScreen.screens {
            guard let screenID = screenID(for: screen) else {
                continue
            }

            if screenID == targetScreenID {
                if originalWallpaperByScreenID[screenID] == nil {
                    originalWallpaperByScreenID[screenID] = NSWorkspace.shared.desktopImageURL(for: screen)
                }

                do {
                    try NSWorkspace.shared.setDesktopImageURL(blackWallpaperURL, for: screen, options: [:])
                    log("wallpaper=black screen=\(screenID)")
                } catch {
                    log("wallpaper=black_failed screen=\(screenID) error=\(error.localizedDescription)")
                }
            } else {
                restoreWallpaper(for: screen, screenID: screenID)
            }
        }

        activeBlackScreenID = targetScreenID
    }

    private static func restoreWallpaper(for screen: NSScreen, screenID: NSNumber) {
        guard let storedValue = originalWallpaperByScreenID.removeValue(forKey: screenID),
              let originalURL = storedValue
        else {
            return
        }

        do {
            try NSWorkspace.shared.setDesktopImageURL(originalURL, for: screen, options: [:])
            log("wallpaper=restored screen=\(screenID)")
        } catch {
            log("wallpaper=restore_failed screen=\(screenID) error=\(error.localizedDescription)")
        }
    }

    private static func createBlackWallpaperIfNeeded() {
        guard !FileManager.default.fileExists(atPath: blackWallpaperURL.path) else {
            return
        }

        let base64PNG = "iVBORw0KGgoAAAANSUhEUgAAAAEAAAABCAYAAAAfFcSJAAAADUlEQVR42mNkYPhfDwAChAI9jU77yQAAAABJRU5ErkJggg=="
        guard let pngData = Data(base64Encoded: base64PNG) else {
            log("black_wallpaper=create_failed")
            return
        }

        do {
            try pngData.write(to: blackWallpaperURL)
            log("black_wallpaper=created")
        } catch {
            log("black_wallpaper=create_failed error=\(error.localizedDescription)")
        }
    }

    private static func recordState(_ state: String) {
        guard state != lastState else {
            return
        }

        lastState = state
        log(state)
    }

    private static func focusedWindowElement() -> AXUIElement? {
        let systemWideElement = AXUIElementCreateSystemWide()
        var focusedApplicationValue: CFTypeRef?
        let appResult = AXUIElementCopyAttributeValue(
            systemWideElement,
            kAXFocusedApplicationAttribute as CFString,
            &focusedApplicationValue
        )

        guard appResult == .success,
              let focusedApplication = focusedApplicationValue
        else {
            return nil
        }

        var focusedWindowValue: CFTypeRef?
        let applicationElement = unsafeBitCast(focusedApplication, to: AXUIElement.self)
        let windowResult = AXUIElementCopyAttributeValue(
            applicationElement,
            kAXFocusedWindowAttribute as CFString,
            &focusedWindowValue
        )

        guard windowResult == .success,
              let focusedWindow = focusedWindowValue
        else {
            return nil
        }

        return unsafeBitCast(focusedWindow, to: AXUIElement.self)
    }

    private static func frame(of window: AXUIElement) -> CGRect? {
        var positionValue: CFTypeRef?
        var sizeValue: CFTypeRef?

        guard AXUIElementCopyAttributeValue(window, kAXPositionAttribute as CFString, &positionValue) == .success,
              AXUIElementCopyAttributeValue(window, kAXSizeAttribute as CFString, &sizeValue) == .success,
              let position = positionValue,
              let size = sizeValue
        else {
            return nil
        }

        var point = CGPoint.zero
        var cgSize = CGSize.zero

        let positionAXValue = unsafeBitCast(position, to: AXValue.self)
        let sizeAXValue = unsafeBitCast(size, to: AXValue.self)

        guard AXValueGetValue(positionAXValue, .cgPoint, &point),
              AXValueGetValue(sizeAXValue, .cgSize, &cgSize)
        else {
            return nil
        }

        return CGRect(origin: point, size: cgSize)
    }

    private static func isFullScreen(window: AXUIElement) -> Bool {
        var fullScreenValue: CFTypeRef?
        let result = AXUIElementCopyAttributeValue(window, "AXFullScreen" as CFString, &fullScreenValue)

        guard result == .success,
              let value = fullScreenValue
        else {
            return false
        }

        return (value as? Bool) == true
    }

    private static func matchingScreenID(for windowFrame: CGRect) -> NSNumber? {
        for screen in NSScreen.screens {
            guard let screenID = screenID(for: screen) else {
                continue
            }

            if rect(windowFrame, matches: accessibilityCoordinates(for: screen.visibleFrame)) {
                return screenID
            }
        }

        return nil
    }

    private static func screenID(for screen: NSScreen) -> NSNumber? {
        screen.deviceDescription[NSDeviceDescriptionKey("NSScreenNumber")] as? NSNumber
    }

    private static func accessibilityCoordinates(for appKitRect: CGRect) -> CGRect {
        let mainScreenMaxY = NSScreen.screens.first?.frame.maxY ?? 0
        return CGRect(
            x: appKitRect.minX,
            y: mainScreenMaxY - appKitRect.maxY,
            width: appKitRect.width,
            height: appKitRect.height
        )
    }

    private static func rect(_ lhs: CGRect, matches rhs: CGRect) -> Bool {
        let xMatches = abs(lhs.minX - rhs.minX) <= geometryTolerance
        let yMatches = abs(lhs.minY - rhs.minY) <= geometryTolerance
        let widthMatches = abs(lhs.width - rhs.width) <= geometryTolerance
        let heightMatches = abs(lhs.height - rhs.height) <= geometryTolerance

        return xMatches && yMatches && widthMatches && heightMatches
    }

    private static func format(_ rect: CGRect) -> String {
        "x:\(Int(rect.minX)) y:\(Int(rect.minY)) w:\(Int(rect.width)) h:\(Int(rect.height))"
    }

    private static func log(_ message: String) {
        let timestamp = ISO8601DateFormatter().string(from: Date())
        let line = "\(timestamp) \(message)\n"

        guard let data = line.data(using: .utf8) else {
            return
        }

        if FileManager.default.fileExists(atPath: logURL.path),
           let handle = try? FileHandle(forWritingTo: logURL) {
            handle.seekToEndOfFile()
            handle.write(data)
            try? handle.close()
        } else {
            try? data.write(to: logURL)
        }
    }
}
