// Sources/ForelApp/AppDelegate.swift
import AppKit
import Combine
import ForelCore
import Lab421Licensing

@MainActor
final class AppDelegate: NSObject, NSApplicationDelegate, NSWindowDelegate {
    static var launchContext: (model: AppModel, updater: UpdaterManager)?

    var statusBarController: StatusBarController?
    private var model: AppModel?
    private var updater: UpdaterManager?
    let license = ForelLicenseManager(
        isEnabled: BuildCapabilities.current.usesDirectLicensing,
        productID: ForelLicensing.productID,
        appName: ForelLicensing.appName,
        deviceNameFallback: "This Mac",
        secureStore: ForelKeychainLicenseStore(
            service: ForelLicensing.keychainService,
            userDefaultsSuiteName: ForelLicensing.userDefaultsSuite
        ),
        deviceIdentifierProvider: HardwareDeviceIdentifierProvider(userDefaultsSuiteName: ForelLicensing.userDefaultsSuite),
        offlineTokenPublicKeyRaw: ForelLicensing.productionPublicKeyRaw,
        baseURL: ForelLicensing.baseURL
    )
    let settingsNavigation = SettingsNavigation()
    private var subscriptions = Set<AnyCancellable>()
    private var mainWindow: NSWindow?
    private var activatesMainWindowWhenAttached = false
    private var licenseApplied = false
    private var windowCloseObserver: NSObjectProtocol?

    func configure(model: AppModel, updater: UpdaterManager) {
        self.model = model
        self.updater = updater
        observeWindowClose()
        setUpStatusBar()
        showMainWindowOnFirstLaunch()
        applyLicense()
    }

    /// SwiftUI's `Window(..., id: "main")` replaces `window.delegate` with its
    /// own coordinator, so `windowShouldClose` may never fire. Observing
    /// `NSWindow.willCloseNotification` guarantees we catch every close button
    /// click or ⌘W on the main window and switch cleanly to `.accessory`.
    private func observeWindowClose() {
        guard windowCloseObserver == nil else { return }
        windowCloseObserver = NotificationCenter.default.addObserver(
            forName: NSWindow.willCloseNotification,
            object: nil,
            queue: .main
        ) { [weak self] notification in
            guard let closingWindow = notification.object as? NSWindow else { return }
            MainActor.assumeIsolated {
                self?.handleWindowClosing(closingWindow)
            }
        }
    }

    private func handleWindowClosing(_ closingWindow: NSWindow) {
        let isMain = (closingWindow === mainWindow)
            || (closingWindow.identifier?.rawValue == "main")
            || (closingWindow.minSize.width >= 900 && !(closingWindow is NSPanel))
        guard isMain else { return }

        // Switch to menu-bar-only mode once no other normal window (like Settings) is open.
        DispatchQueue.main.async {
            let hasOtherVisibleStandardWindow = NSApp.windows.contains { win in
                win !== closingWindow
                    && win.isVisible
                    && !(win is NSPanel)
                    && !String(describing: type(of: win)).contains("StatusBar")
                    && !String(describing: type(of: win)).contains("Popover")
                    && !String(describing: type(of: win)).contains("MenuBar")
            }
            if !hasOtherVisibleStandardWindow {
                NSApp.deactivate()
                NSApp.setActivationPolicy(.accessory)
            }
        }
    }

    private func applyLicense() {
        guard !licenseApplied, let model else { return }
        licenseApplied = true
        model.setLicenseAccessLimited(!license.hasAccess)
        license.$state
            .removeDuplicates()
            .dropFirst()
            .sink { [weak self] state in
                guard let self else { return }
                self.model?.setLicenseAccessLimited(state == .free)
            }
            .store(in: &subscriptions)
        license.start()
    }

    func mainWindowDidAttach(_ window: NSWindow) {
        let isNewWindow = (mainWindow !== window)
        mainWindow = window
        if isNewWindow {
            window.isReleasedWhenClosed = false
            window.title = AppInfo.name
            window.titleVisibility = .hidden
        }
        if activatesMainWindowWhenAttached || window.isVisible {
            activatesMainWindowWhenAttached = false
            presentMainWindow(window)
        }
    }

    private func presentMainWindow(_ window: NSWindow) {
        let showsDock = model?.showDockIcon != false
        if showsDock {
            NSApp.setActivationPolicy(.regular)
        }
        if window.isMiniaturized {
            window.deminiaturize(nil)
        }
        DispatchQueue.main.async {
            if showsDock {
                NSApp.setActivationPolicy(.regular)
            }
            window.makeKeyAndOrderFront(nil)
            window.orderFrontRegardless()
            NSApp.activate(ignoringOtherApps: true)
        }
        WindowActivation.activateSoon(window, showsDockIcon: showsDock)
    }

    private func showMainWindowOnFirstLaunch() {
        guard let model else { return }
        guard (try? model.db.getSetting("has_launched_before")) == nil else { return }
        try? model.db.setSetting("has_launched_before", "1")
        model.detailRoute = .rules
        model.showsOnboarding = true
        openMainWindow()
        enableLaunchAtLoginByDefault()
    }

    private func enableLaunchAtLoginByDefault() {
        guard let model else { return }
        try? model.db.setSetting("launch_at_login", "1")
        LoginItem.setEnabled(true)
    }

    func applicationDidFinishLaunching(_ notification: Notification) {
        if warnAndQuitIfRunningFromDiskImage() {
            return
        }

        if model == nil, let context = Self.launchContext {
            model = context.model
            updater = context.updater
        }

        if let appIcon = AppIcons.appIcon {
            NSApp.applicationIconImage = appIcon
        }

        observeWindowClose()

        if mainWindow == nil, let window = findSwiftUIMainWindow() {
            mainWindowDidAttach(window)
        }
        setUpStatusBar()
        applyLicense()
    }

    private func findSwiftUIMainWindow() -> NSWindow? {
        NSApp.windows.first { window in
            let className = String(describing: type(of: window))
            guard !(window is NSPanel),
                  !className.contains("StatusBar"),
                  !className.contains("Popover"),
                  !className.contains("MenuBar") else {
                return false
            }
            if let id = window.identifier?.rawValue {
                if id.contains("Settings") { return false }
                if id == "main" || id.contains("main") || id.contains("AppWindow") {
                    return true
                }
            }
            return window.contentView != nil && window.minSize.width >= 900
        }
    }

    func applicationWillTerminate(_ notification: Notification) {
        model?.recordLastSeen()
    }

    private func warnAndQuitIfRunningFromDiskImage() -> Bool {
        guard Bundle.main.bundleURL.path.hasPrefix("/Volumes/") else { return false }
        let alert = NSAlert()
        alert.alertStyle = .warning
        alert.messageText = L10n.string("app_move_forel_applications_first")
        alert.informativeText = L10n.string("app_forel_running_installer_disk")
        alert.addButton(withTitle: L10n.string("quit"))
        alert.runModal()
        NSApp.terminate(nil)
        return true
    }

    func applicationShouldHandleReopen(_ sender: NSApplication, hasVisibleWindows flag: Bool) -> Bool {
        if !flag {
            openMainWindow()
        }
        return true
    }

    private func setUpStatusBar() {
        guard statusBarController == nil, let model, let updater else { return }
        statusBarController = StatusBarController(
            model: model,
            updater: updater,
            license: license,
            onOpenMainWindow: { [weak self] in self?.openMainWindow() },
            onOpenLicense: { [weak self] in self?.prepareLicenseSettings() }
        )
    }

    private func prepareLicenseSettings() {
        settingsNavigation.selectedCategory = .license
        NSApp.activate(ignoringOtherApps: true)
    }

    func openMainWindow() {
        let showsDock = model?.showDockIcon != false
        if showsDock {
            NSApp.setActivationPolicy(.regular)
        }
        if let targetWindow = mainWindow ?? findSwiftUIMainWindow() {
            if mainWindow !== targetWindow {
                mainWindow = targetWindow
                targetWindow.isReleasedWhenClosed = false
            }
            activatesMainWindowWhenAttached = false
            presentMainWindow(targetWindow)
            return
        }
        activatesMainWindowWhenAttached = true
    }

    func applicationShouldTerminateAfterLastWindowClosed(_ sender: NSApplication) -> Bool {
        false
    }
}
