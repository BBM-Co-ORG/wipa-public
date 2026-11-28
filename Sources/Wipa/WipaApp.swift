import SwiftUI
import AppKit

@MainActor
final class WipaAppDelegate: NSObject, NSApplicationDelegate {
    func applicationDidFinishLaunching(_ notification: Notification) {
        NSApp.setActivationPolicy(.regular)
        if let appIcon = Bundle.main.url(forResource: "AppIcon", withExtension: "icns").flatMap({ NSImage(contentsOf: $0) })
            ?? WipaBrandAssets.logoImage {
            NSApp.applicationIconImage = appIcon
        }
        WipaStore.shared.applyAppearance()
        WipaCoordinator.shared.setup()
        FloatingHUDController.shared.startObserving()
        NSApp.activate(ignoringOtherApps: true)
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

        MenuBarExtra {
            MenuBarContentView()
        } label: {
            Image(nsImage: WipaBrandAssets.menuBarIcon)
                .accessibilityLabel("Wipa • วิภา")
        }
        .menuBarExtraStyle(.window)
    }
}
