import SwiftUI
import AppKit

/// Window controller for the Settings window
/// Uses NSWindow directly for more control over window behavior
final class SettingsWindowController: NSObject, NSWindowDelegate {
    
    // MARK: - Singleton
    
    static let shared = SettingsWindowController()
    
    // MARK: - Properties
    
    private var windowController: NSWindowController?
    private var hostingController: NSHostingController<AnyView>?
    private weak var appState: AppState?
    
    /// Access to the settings window
    var window: NSWindow? {
        windowController?.window
    }
    
    // MARK: - Public Methods
    
    /// Show the settings window
    /// - Parameter appState: The app state to inject into the view
    func show(appState: AppState, selectedItem: SettingsNavigationItem = .general) {
        self.appState = appState
        
        // If window exists and is visible, just bring it to front with updated content
        if let existingWindow = windowController?.window, existingWindow.isVisible {
            hostingController?.rootView = AnyView(
                SettingsView(initialSelection: selectedItem)
                    .environmentObject(appState)
            )
            existingWindow.makeKeyAndOrderFront(nil)
            NSApp.activate(ignoringOtherApps: true)
            return
        }
        
        let rootView = AnyView(
            SettingsView(initialSelection: selectedItem)
                .environmentObject(appState)
        )
        
        let hostingController = NSHostingController(rootView: rootView)
        self.hostingController = hostingController
        
        // Create window with appropriate style
        let window = NSWindow(contentViewController: hostingController)
        window.title = "Settings"
        window.styleMask = [.titled, .closable, .miniaturizable, .resizable]
        window.isReleasedWhenClosed = false
        window.delegate = self
        window.setContentSize(NSSize(width: 780, height: 640))
        window.minSize = NSSize(width: 680, height: 500)
        window.center()
        
        // Set window level to floating so it stays on top of menu bar
        window.level = .floating

        // Store reference and show
        windowController = NSWindowController(window: window)
        windowController?.showWindow(nil)

        // Activate the app to bring window to front
        NSApp.activate(ignoringOtherApps: true)
    }
    
    /// Close the settings window if open
    func close() {
        windowController?.close()
        windowController = nil
        hostingController = nil
    }

    /// Lets go of the window however it closes. A closed window that is kept
    /// goes on redrawing its views with every app state change.
    func windowWillClose(_ notification: Notification) {
        guard let window = notification.object as? NSWindow, window === windowController?.window else { return }
        windowController = nil
        hostingController = nil
    }
}
