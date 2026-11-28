import SwiftUI
import AppKit

@MainActor
final class WipaAppDelegate: NSObject, NSApplicationDelegate {
    func applicationDidFinishLaunching(_ notification: Notification) {
        NSApp.setActivationPolicy(.regular)
        NSWindow.allowsAutomaticWindowTabbing = false
        if let appIcon = Bundle.main.url(forResource: "AppIcon", withExtension: "icns").flatMap({ NSImage(contentsOf: $0) })
            ?? WipaBrandAssets.logoImage {
            NSApp.applicationIconImage = appIcon
        }
        WipaStore.shared.applyAppearance()
        L10n.applyLanguage(WipaStore.shared.settings.appLanguage)
        WipaCoordinator.shared.setup()
        FloatingHUDController.shared.startObserving()
        FloatingMeetingBarController.shared.startObserving()
        NSApp.activate(ignoringOtherApps: true)
    }

    func applicationShouldHandleReopen(_ sender: NSApplication, hasVisibleWindows flag: Bool) -> Bool {
        if FloatingMeetingBarController.shared.restoreHiddenMainWindowIfNeeded() {
            return false
        }
        return true
    }

    func applicationWillTerminate(_ notification: Notification) {
        HotkeyAndPasteService.shared.unregisterHotkeys()
        OpenThaiStreamingService.shared.stopLocalSidecar()
    }
}

@main
struct WipaApp: App {
    @NSApplicationDelegateAdaptor(WipaAppDelegate.self) var appDelegate

    var body: some Scene {
        WindowGroup("Wipa • วิภา", id: "main") {
            MainWindowView()
        }
        .defaultSize(width: 1120, height: 740)
        .commands {
            WipaMenuCommands()
        }

        MenuBarExtra {
            MenuBarContentView()
        } label: {
            Image(nsImage: WipaBrandAssets.menuBarIcon)
                .accessibilityLabel("Wipa • วิภา")
        }
        .menuBarExtraStyle(.window)
    }
}
