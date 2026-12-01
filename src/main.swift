import AppKit
import SwiftUI

@MainActor
final class AppDelegate: NSObject, NSApplicationDelegate, NSWindowDelegate {
    private var settingsWindow: NSWindow?
    private let store = ConfigStore()
    private var didReceiveOpenEvent = false
    private var pendingTerminateWorkItem: DispatchWorkItem?

    func applicationWillFinishLaunching(_ notification: Notification) {
        // Start hidden from Dock so URL-routing launches never flash or steal focus
        NSApp.setActivationPolicy(.accessory)
    }

    func applicationDidFinishLaunching(_ notification: Notification) {
        // Give macOS a brief window to deliver application(_:open:) if launched via URL/file
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.30) { [weak self] in
            guard let self else { return }
            if !self.didReceiveOpenEvent {
                self.showSettingsWindow()
            }
        }
    }

    func application(_ application: NSApplication, open urls: [URL]) {
        didReceiveOpenEvent = true
        pendingTerminateWorkItem?.cancel()

        // Always load the latest saved config from disk
        let config = ConfigStore.loadOrCreate(at: store.configURL)
        let group = DispatchGroup()

        for url in urls {
            group.enter()
            if url.isFileURL {
                let path = url.path
                let decision = RouterEngine.routeLocalFile(path, config: config)
                RouterEngine.openTarget(path, browser: decision.browser, profile: decision.profile) {
                    group.leave()
                }
            } else {
                let urlString = url.absoluteString
                let decision = RouterEngine.routeURL(urlString, config: config)
                RouterEngine.openTarget(urlString, browser: decision.browser, profile: decision.profile) {
                    group.leave()
                }
            }
        }

        // If launched solely for routing (settings window is not open), exit cleanly after browser activation
        if settingsWindow?.isVisible != true {
            let workItem = DispatchWorkItem { [weak self] in
                if self?.settingsWindow?.isVisible != true {
                    NSApp.terminate(nil)
                }
            }
            pendingTerminateWorkItem = workItem
            group.notify(queue: .main) {
                DispatchQueue.main.asyncAfter(deadline: .now() + 0.35, execute: workItem)
            }
        }
    }

    func applicationShouldHandleReopen(_ sender: NSApplication, hasVisibleWindows flag: Bool) -> Bool {
        showSettingsWindow()
        return true
    }

    func windowWillClose(_ notification: Notification) {
        if (notification.object as? NSWindow) === settingsWindow {
            settingsWindow = nil
            NSApp.terminate(nil)
        }
    }

    private func showSettingsWindow() {
        pendingTerminateWorkItem?.cancel()
        store.reload()

        NSApp.setActivationPolicy(.regular)
        setupMainMenuIfNeeded()

        if let window = settingsWindow {
            window.makeKeyAndOrderFront(nil)
            NSApp.activate(ignoringOtherApps: true)
            return
        }

        let hostingController = NSHostingController(rootView: SettingsView(store: store))
        let window = NSWindow(contentViewController: hostingController)
        window.title = "LinkRouter 설정"
        window.styleMask = [.titled, .closable, .miniaturizable, .resizable]
        window.setContentSize(NSSize(width: 780, height: 540))
        window.center()
        window.delegate = self
        window.makeKeyAndOrderFront(nil)

        self.settingsWindow = window
        NSApp.activate(ignoringOtherApps: true)
    }

    private func setupMainMenuIfNeeded() {
        guard NSApp.mainMenu == nil else { return }

        let mainMenu = NSMenu()

        // App menu
        let appMenuItem = NSMenuItem()
        let appMenu = NSMenu(title: "LinkRouter")
        appMenu.addItem(withTitle: "LinkRouter 종료", action: #selector(NSApplication.terminate(_:)), keyEquivalent: "q")
        appMenuItem.submenu = appMenu
        mainMenu.addItem(appMenuItem)

        // Edit menu (enables Cmd+C/V/X/A/Z in text fields)
        let editMenuItem = NSMenuItem()
        let editMenu = NSMenu(title: "편집")
        editMenu.addItem(withTitle: "실행 취소", action: Selector(("undo:")), keyEquivalent: "z")
        editMenu.addItem(withTitle: "다시 실행", action: Selector(("redo:")), keyEquivalent: "Z")
        editMenu.addItem(.separator())
        editMenu.addItem(withTitle: "오려두기", action: #selector(NSText.cut(_:)), keyEquivalent: "x")
        editMenu.addItem(withTitle: "복사", action: #selector(NSText.copy(_:)), keyEquivalent: "c")
        editMenu.addItem(withTitle: "붙여넣기", action: #selector(NSText.paste(_:)), keyEquivalent: "v")
        editMenu.addItem(withTitle: "모두 선택", action: #selector(NSText.selectAll(_:)), keyEquivalent: "a")
        editMenuItem.submenu = editMenu
        mainMenu.addItem(editMenuItem)

        // Window menu
        let windowMenuItem = NSMenuItem()
        let windowMenu = NSMenu(title: "윈도우")
        windowMenu.addItem(withTitle: "닫기", action: #selector(NSWindow.performClose(_:)), keyEquivalent: "w")
        windowMenu.addItem(withTitle: "최소화", action: #selector(NSWindow.performMiniaturize(_:)), keyEquivalent: "m")
        windowMenuItem.submenu = windowMenu
        mainMenu.addItem(windowMenuItem)

        NSApp.mainMenu = mainMenu
    }
}

MainActor.assumeIsolated {
    let app = NSApplication.shared
    let delegate = AppDelegate()
    app.delegate = delegate
    app.run()
}
