import AppKit
import SwiftUI
import Combine
import ServiceManagement

/// Borderless panel that can still receive clicks for its buttons and context menu.
final class WidgetPanel: NSPanel {
    override var canBecomeKey: Bool { true }
}

@MainActor
final class AppDelegate: NSObject, NSApplicationDelegate {
    private let store = UsageStore()
    private var panel: WidgetPanel!
    private var statusItem: NSStatusItem!
    private var cancellables = Set<AnyCancellable>()

    private let floatKey = "floatAboveWindows"
    private var floats: Bool {
        get { UserDefaults.standard.bool(forKey: floatKey) }
        set { UserDefaults.standard.set(newValue, forKey: floatKey); applyLevel() }
    }

    func applicationDidFinishLaunching(_ notification: Notification) {
        NSApp.setActivationPolicy(.accessory)   // no Dock icon
        buildPanel()
        buildStatusItem()
        store.start()

        store.$account.combineLatest(store.$accountError)
            .receive(on: RunLoop.main)
            .sink { [weak self] _ in self?.updateStatusTitle() }
            .store(in: &cancellables)
    }

    // MARK: Desktop panel

    private func buildPanel() {
        let host = NSHostingView(rootView: WidgetView(store: store))
        host.sizingOptions = [.preferredContentSize]

        panel = WidgetPanel(contentRect: NSRect(x: 0, y: 0, width: 300, height: 360),
                            styleMask: [.borderless, .nonactivatingPanel],
                            backing: .buffered, defer: false)
        panel.contentView = host
        panel.isOpaque = false
        panel.backgroundColor = .clear
        panel.hasShadow = true
        panel.isMovableByWindowBackground = true
        panel.hidesOnDeactivate = false
        panel.collectionBehavior = [.canJoinAllSpaces, .stationary, .ignoresCycle, .fullScreenNone]
        panel.menu = contextMenu()
        host.menu = panel.menu
        applyLevel()

        if !panel.setFrameUsingName("ClaudeMeterWidget"), let screen = NSScreen.main {
            let v = screen.visibleFrame
            panel.setFrameTopLeftPoint(NSPoint(x: v.maxX - 330, y: v.maxY - 30))
        }
        panel.setFrameAutosaveName("ClaudeMeterWidget")
        panel.orderFrontRegardless()
    }

    private func applyLevel() {
        panel?.level = floats
            ? .floating
            : NSWindow.Level(rawValue: Int(CGWindowLevelForKey(.desktopIconWindow)) + 1)
        panel?.orderFrontRegardless()
    }

    // MARK: Menus

    private func contextMenu() -> NSMenu {
        let m = NSMenu()
        m.delegate = self
        m.addItem(withTitle: "Refresh Now", action: #selector(refresh), keyEquivalent: "r").target = self
        m.addItem(.separator())
        m.addItem(withTitle: "Float Above Windows", action: #selector(toggleFloat), keyEquivalent: "").target = self
        m.addItem(withTitle: "Launch at Login", action: #selector(toggleLogin), keyEquivalent: "").target = self
        m.addItem(withTitle: "Show Widget", action: #selector(showWidget), keyEquivalent: "").target = self
        m.addItem(.separator())
        m.addItem(withTitle: "Quit Claude Meter", action: #selector(quit), keyEquivalent: "q").target = self
        return m
    }

    private func buildStatusItem() {
        statusItem = NSStatusBar.system.statusItem(withLength: NSStatusItem.variableLength)
        statusItem.button?.image = NSImage(systemSymbolName: "sparkle", accessibilityDescription: "Claude usage")
        statusItem.button?.imagePosition = .imageLeading
        statusItem.menu = contextMenu()
    }

    private func updateStatusTitle() {
        guard let button = statusItem?.button else { return }
        if let h = store.headline {
            button.title = " \(Int(h.utilization.rounded()))%"
            button.toolTip = "\(h.label): \(Int(h.utilization.rounded()))%"
        } else {
            button.title = store.accountError == nil ? "" : " !"
            button.toolTip = store.accountError
        }
    }

    @objc private func refresh() { store.refresh() }
    @objc private func toggleFloat() { floats.toggle() }
    @objc private func showWidget() { panel.orderFrontRegardless() }
    @objc private func quit() { NSApp.terminate(nil) }

    @objc private func toggleLogin() {
        let svc = SMAppService.mainApp
        do {
            if svc.status == .enabled { try svc.unregister() } else { try svc.register() }
        } catch {
            let alert = NSAlert()
            alert.messageText = "Couldn't change Launch at Login"
            alert.informativeText = "\(error.localizedDescription)\n\nRun the app from ClaudeMeter.app (not `swift run`) and try again."
            alert.runModal()
        }
    }
}

extension AppDelegate: NSMenuDelegate {
    nonisolated func menuNeedsUpdate(_ menu: NSMenu) {
        MainActor.assumeIsolated {
            for item in menu.items {
                switch item.action {
                case #selector(toggleFloat): item.state = floats ? .on : .off
                case #selector(toggleLogin): item.state = SMAppService.mainApp.status == .enabled ? .on : .off
                default: break
                }
            }
        }
    }
}

MainActor.assumeIsolated {
    let app = NSApplication.shared
    let delegate = AppDelegate()
    app.delegate = delegate
    app.run()
}
