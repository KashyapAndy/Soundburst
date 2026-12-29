//
//  StatusBarController.swift
//  Soundburst
//
//  Menu bar icon (green / orange / red, gray when not measuring) and dropdown menu.
//

import AppKit
import Combine
import ServiceManagement
import SwiftUI

final class StatusBarController: NSObject, ObservableObject, NSMenuDelegate, NSWindowDelegate {
    private var statusItem: NSStatusItem?
    private var statusMenuItem: NSMenuItem?
    private var openSettingsItem: NSMenuItem?
    private var finishSetupItem: NSMenuItem?
    private let monitor = AudioLevelMonitor()
    private var cancellables = Set<AnyCancellable>()
    private var calibrationHintItem: NSMenuItem?
    private var speakerHintItem: NSMenuItem?
    private var reportWindow: NSWindow?
    private var welcomeWindow: NSWindow?
    private let microphoneMenu = NSMenu()
    private var launchAtLoginItem: NSMenuItem?
    private var menuIsOpen = false
    private var levelWindow: NSWindow?
    private var calibrationWindow: NSWindow?

    /// Drawn once; the button image is swapped only when the color changes.
    private let icons: [VolumeLevel: NSImage] = [
        .green: StatusBarController.makeIcon(color: .systemGreen),
        .orange: StatusBarController.makeIcon(color: .systemOrange),
        .red: StatusBarController.makeIcon(color: .systemRed),
        .unavailable: StatusBarController.makeIcon(color: .systemGray),
    ]

    override init() {
        super.init()
    }

    func setup() {
        statusItem = NSStatusBar.system.statusItem(withLength: NSStatusItem.squareLength)
        statusItem?.button?.title = ""
        statusItem?.button?.imagePosition = .imageOnly

        let menu = NSMenu()
        menu.delegate = self
        let titleItem = NSMenuItem(title: "Soundburst", action: nil, keyEquivalent: "")
        titleItem.isEnabled = false
        menu.addItem(titleItem)
        let statusLine = NSMenuItem(title: "", action: nil, keyEquivalent: "")
        statusLine.isEnabled = false
        menu.addItem(statusLine)
        statusMenuItem = statusLine
        let settingsItem = NSMenuItem(title: "Open Microphone Settings…", action: #selector(openMicrophoneSettings), keyEquivalent: "")
        settingsItem.target = self
        settingsItem.isHidden = true
        menu.addItem(settingsItem)
        openSettingsItem = settingsItem
        // Before the welcome window's Continue, nothing listens yet: offer a way back to it.
        let setupItem = NSMenuItem(title: "Finish Setup…", action: #selector(finishSetup), keyEquivalent: "")
        setupItem.target = self
        setupItem.isHidden = WelcomeStore.hasSeenWelcome
        menu.addItem(setupItem)
        finishSetupItem = setupItem
        let hintItem = NSMenuItem(title: "", action: nil, keyEquivalent: "")
        hintItem.isEnabled = false
        hintItem.isHidden = true
        menu.addItem(hintItem)
        calibrationHintItem = hintItem
        let speakerItem = NSMenuItem(title: "Speaker audio playing — readings may include it", action: nil, keyEquivalent: "")
        speakerItem.isEnabled = false
        speakerItem.isHidden = true
        menu.addItem(speakerItem)
        speakerHintItem = speakerItem
        menu.addItem(NSMenuItem.separator())
        let reportItem = NSMenuItem(title: "Today's Report…", action: #selector(showReportWindow), keyEquivalent: "")
        reportItem.target = self
        menu.addItem(reportItem)
        let privacyItem = NSMenuItem(title: "Privacy & Tips…", action: #selector(showPrivacyAndTips), keyEquivalent: "")
        privacyItem.target = self
        menu.addItem(privacyItem)
        let levelItem = NSMenuItem(title: "Show speaking level…", action: #selector(showLevelWindow), keyEquivalent: "")
        levelItem.target = self
        menu.addItem(levelItem)
        let calibrateItem = NSMenuItem(title: "Calibrate…", action: #selector(showCalibrationWindow), keyEquivalent: "")
        calibrateItem.target = self
        menu.addItem(calibrateItem)
        let microphoneItem = NSMenuItem(title: "Microphone", action: nil, keyEquivalent: "")
        microphoneItem.submenu = microphoneMenu
        menu.addItem(microphoneItem)
        menu.addItem(NSMenuItem.separator())
        let loginItem = NSMenuItem(title: "Launch at Login", action: #selector(toggleLaunchAtLogin), keyEquivalent: "")
        loginItem.target = self
        menu.addItem(loginItem)
        launchAtLoginItem = loginItem
        menu.addItem(NSMenuItem.separator())
        let aboutItem = NSMenuItem(title: "About Soundburst", action: #selector(showAbout), keyEquivalent: "")
        aboutItem.target = self
        menu.addItem(aboutItem)
        let quitItem = NSMenuItem(title: "Quit Soundburst", action: #selector(quit), keyEquivalent: "q")
        quitItem.target = self
        menu.addItem(quitItem)
        statusItem?.menu = menu

        // Icon, tooltip and menu state change only when the color or the issue changes.
        Publishers.CombineLatest(monitor.$volumeLevel, monitor.$issue)
            .removeDuplicates { $0.0 == $1.0 && $0.1 == $1.1 }
            .sink { [weak self] volume, issue in
                self?.applyState(volume: volume, issue: issue)
            }
            .store(in: &cancellables)

        // Live percentage only while the menu is open.
        monitor.$level
            .sink { [weak self] value in
                guard let self, self.menuIsOpen else { return }
                self.statusMenuItem?.title = Self.statusText(
                    level: value, volume: self.monitor.volumeLevel, issue: self.monitor.issue
                )
            }
            .store(in: &cancellables)

        // First run: explain privacy and tips before macOS shows the microphone prompt.
        if WelcomeStore.hasSeenWelcome {
            monitor.start()
        } else {
            showWelcomeWindow(firstRun: true)
        }
    }

    func menuWillOpen(_ menu: NSMenu) {
        menuIsOpen = true
        finishSetupItem?.isHidden = WelcomeStore.hasSeenWelcome
        let needsCalibration = monitor.issue == nil && !monitor.isCalibratedForCurrentDevice
        calibrationHintItem?.isHidden = !needsCalibration
        calibrationHintItem?.title = "Not calibrated for \(monitor.inputDeviceName)"
        speakerHintItem?.isHidden = !(monitor.issue == nil && monitor.speakerAudioActive)
        rebuildMicrophoneMenu()
        launchAtLoginItem?.state = SMAppService.mainApp.status == .enabled ? .on : .off
        statusMenuItem?.title = Self.statusText(
            level: monitor.level, volume: monitor.volumeLevel, issue: monitor.issue
        )
    }

    func menuDidClose(_ menu: NSMenu) {
        menuIsOpen = false
    }

    private func applyState(volume: VolumeLevel, issue: MonitorIssue?) {
        statusItem?.button?.image = icons[volume]
        statusItem?.button?.toolTip = Self.tooltip(volume: volume, issue: issue)
        openSettingsItem?.isHidden = issue != .permissionDenied
        statusMenuItem?.title = Self.statusText(level: monitor.level, volume: volume, issue: issue)

        // First time the mic is live and the user has never calibrated: offer it once.
        if volume != .unavailable, !CalibrationStore.wasOffered, !monitor.hasEverCalibrated {
            CalibrationStore.wasOffered = true
            DispatchQueue.main.async { [weak self] in self?.presentCalibration(onboarding: true) }
        }
    }

    private static func statusText(level: Float, volume: VolumeLevel, issue: MonitorIssue?) -> String {
        let pct = Int(level * 100)
        switch volume {
        case .green:       return "● Green — Comfortable (\(pct)%)"
        case .orange:      return "● Orange — Getting loud (\(pct)%)"
        case .red:         return "● Red — Too loud (\(pct)%)"
        case .unavailable: return "● \(unavailableMessage(issue))"
        }
    }

    private static func tooltip(volume: VolumeLevel, issue: MonitorIssue?) -> String {
        switch volume {
        case .green:       return "Comfortable"
        case .orange:      return "Getting loud"
        case .red:         return "Too loud — ease off"
        case .unavailable: return unavailableMessage(issue)
        }
    }

    /// Before the first-run welcome is finished the microphone hasn't been requested yet,
    /// so "Waiting for microphone access" would send people looking for a prompt that isn't there.
    private static func unavailableMessage(_ issue: MonitorIssue?) -> String {
        if issue == .awaitingPermission && !WelcomeStore.hasSeenWelcome {
            return "Click Finish Setup to start"
        }
        return issue?.message ?? "Microphone unavailable"
    }

    @objc private func finishSetup() {
        showWelcomeWindow(firstRun: true)
    }

    func tearDown() {
        levelWindow?.close()
        levelWindow = nil
        calibrationWindow?.close()
        calibrationWindow = nil
        reportWindow?.close()
        reportWindow = nil
        welcomeWindow?.close()
        welcomeWindow = nil
        cancellables.removeAll()
        monitor.stop()
        if let item = statusItem {
            NSStatusBar.system.removeStatusItem(item)
        }
        statusItem = nil
    }

    @objc private func showLevelWindow() {
        if levelWindow == nil {
            levelWindow = makeWindow(title: "Speaking level", rootView: LevelMeterView(monitor: monitor))
        }
        Self.bringToFront(levelWindow)
    }

    /// Standard macOS About panel: icon, name, version (build), credits and copyright from Info.plist.
    @objc private func showAbout() {
        let credits = NSAttributedString(
            string: "Shows how loud you're speaking so you can go easy on your voice.\nSoundburst never records, saves or uploads audio.",
            attributes: [
                .font: NSFont.systemFont(ofSize: NSFont.smallSystemFontSize),
                .foregroundColor: NSColor.secondaryLabelColor,
                .paragraphStyle: {
                    let style = NSMutableParagraphStyle()
                    style.alignment = .center
                    return style
                }(),
            ]
        )
        NSApp.activate()
        NSApp.orderFrontStandardAboutPanel(options: [.credits: credits])
        // The standard About panel isn't one of our windows, so find it and raise it the same way.
        DispatchQueue.main.async {
            // Our own windows are plain NSWindows; the About panel is the visible NSPanel.
            let about = NSApp.windows.first { $0.isVisible && $0 is NSPanel }
            Self.bringToFront(about)
        }
    }

    @objc private func showPrivacyAndTips() {
        showWelcomeWindow(firstRun: false)
    }

    private func showWelcomeWindow(firstRun: Bool) {
        welcomeWindow?.close()
        let view = WelcomeView(isFirstRun: firstRun) { [weak self] in
            guard let self else { return }
            self.welcomeWindow?.close()
            if firstRun {
                WelcomeStore.hasSeenWelcome = true
                self.monitor.start()  // triggers the macOS microphone prompt
            }
        }
        // On first run there's no close button: "Continue" is the only way forward,
        // so the monitor can't be left unstarted.
        welcomeWindow = makeWindow(
            title: firstRun ? "Welcome" : "Privacy & Tips",
            rootView: view,
            closable: !firstRun
        )
        if firstRun {
            Self.presentForOnboarding(welcomeWindow)
        } else {
            Self.bringToFront(welcomeWindow)
        }
    }

    @objc private func showReportWindow() {
        if reportWindow == nil {
            reportWindow = makeWindow(title: "Report", rootView: DailyReportView(monitor: monitor))
        }
        Self.bringToFront(reportWindow)
    }

    @objc private func showCalibrationWindow() {
        presentCalibration(onboarding: false)
    }

    /// `onboarding`: offered automatically right after first setup, so it floats like the welcome window.
    private func presentCalibration(onboarding: Bool) {
        monitor.resetCalibrationState()
        if calibrationWindow == nil {
            let view = CalibrationView(monitor: monitor) { [weak self] in
                self?.calibrationWindow?.close()
            }
            calibrationWindow = makeWindow(title: "Calibrate Soundburst", rootView: view)
        }
        if onboarding {
            Self.presentForOnboarding(calibrationWindow)
        } else {
            calibrationWindow?.level = .normal
            Self.bringToFront(calibrationWindow)
        }
    }

    private func makeWindow<Content: View>(title: String, rootView: Content, closable: Bool = true) -> NSWindow {
        let hosting = NSHostingView(rootView: rootView)
        let window = NSWindow(
            contentRect: NSRect(origin: .zero, size: hosting.fittingSize),
            styleMask: closable ? [.titled, .closable] : [.titled],
            backing: .buffered,
            defer: false
        )
        window.title = title
        window.contentView = hosting
        window.isReleasedWhenClosed = false
        window.delegate = self
        window.center()
        return window
    }

    /// A closed window's SwiftUI view would otherwise keep observing the monitor and redrawing
    /// in the background. Tear it down and drop our reference so it's freed; menu items recreate it.
    func windowWillClose(_ notification: Notification) {
        guard let window = notification.object as? NSWindow else { return }
        window.contentView = nil
        window.delegate = nil
        if window === levelWindow { levelWindow = nil }
        if window === reportWindow { reportWindow = nil }
        if window === calibrationWindow { calibrationWindow = nil }
        if window === welcomeWindow { welcomeWindow = nil }
    }

    /// Menu-bar-only apps aren't brought forward automatically, and on macOS 14+ `NSApp.activate()`
    /// is only a request that the system can decline (often while the menu is still closing).
    /// So: wait for the menu to close, force the window above other apps' windows, then make it key.
    /// Activation can still be refused, and focus can snap back to the previous app as the menu
    /// finishes closing, leaving the window behind. So the window is raised in the floating layer
    /// (always above normal windows) and dropped back to the normal layer a moment later. It stays
    /// on top unless the user has already moved to another app; then it goes behind that app's window.
    private static func bringToFront(_ window: NSWindow?, staysFloating: Bool = false) {
        guard let window else { return }
        DispatchQueue.main.async {
            window.level = .floating
            NSApp.activate()
            window.orderFrontRegardless()
            window.makeKeyAndOrderFront(nil)
            guard !staysFloating else { return }
            let raisedAt = ProcessInfo.processInfo.systemUptime
            DispatchQueue.main.asyncAfter(deadline: .now() + 1.0) {
                guard window.isVisible, window.level == .floating else { return }
                let coveringWindow = userMovedOn(since: raisedAt) ? frontWindowOfAnotherApp() : nil
                window.level = .normal
                // Lowering the level puts a window at the front of the normal layer.
                if let coveringWindow {
                    window.order(.below, relativeTo: coveringWindow)
                } else {
                    window.orderFrontRegardless()
                }
            }
        }
    }

    /// True if the user clicked or typed in another app after `uptime`. Only the time since the last
    /// click or key press is read, never what it was. Another app being active isn't enough on its own:
    /// macOS can refuse to activate Soundburst, and that must not push its window back.
    private static func userMovedOn(since uptime: TimeInterval) -> Bool {
        guard !NSApp.isActive else { return false }
        let elapsed = ProcessInfo.processInfo.systemUptime - uptime
        return [CGEventType.leftMouseDown, .rightMouseDown, .keyDown].contains {
            CGEventSource.secondsSinceLastEventType(.combinedSessionState, eventType: $0) < elapsed
        }
    }

    /// Window number of the frontmost normal window that isn't ours. Reads window order only.
    private static func frontWindowOfAnotherApp() -> Int? {
        let options: CGWindowListOption = [.optionOnScreenOnly, .excludeDesktopElements]
        guard let windows = CGWindowListCopyWindowInfo(options, kCGNullWindowID) as? [[String: Any]] else { return nil }
        let ownPID = ProcessInfo.processInfo.processIdentifier
        return windows.first {
            $0[kCGWindowLayer as String] as? Int == 0 && $0[kCGWindowOwnerPID as String] as? Int32 != ownPID
        }?[kCGWindowNumber as String] as? Int
    }

    /// First-run windows (welcome, then calibration) are the only cue a new user gets from an app with
    /// no Dock icon, but the app that launched Soundburst (Finder, TestFlight) finishes activating a
    /// moment later and lands on top. Float them above normal windows until the user finishes them,
    /// and raise them again once the launch has settled, unless the user is already busy elsewhere.
    private static func presentForOnboarding(_ window: NSWindow?) {
        guard let window else { return }
        window.level = .floating
        bringToFront(window, staysFloating: true)
        let presentedAt = ProcessInfo.processInfo.systemUptime
        for delay in [0.6, 1.5] {
            DispatchQueue.main.asyncAfter(deadline: .now() + delay) {
                guard window.isVisible, !userMovedOn(since: presentedAt) else { return }
                NSApp.activate()
                window.orderFrontRegardless()
                window.makeKeyAndOrderFront(nil)
            }
        }
    }

    // MARK: - Microphone selection

    private func rebuildMicrophoneMenu() {
        microphoneMenu.removeAllItems()
        let preferred = monitor.preferredInputUID
        let devices = AudioDevices.inputDevices()

        let defaultName = AudioDevices.defaultInputDevice()?.name
        let defaultItem = NSMenuItem(
            title: defaultName.map { "System Default (\($0))" } ?? "System Default",
            action: #selector(selectMicrophone(_:)), keyEquivalent: ""
        )
        defaultItem.target = self
        defaultItem.representedObject = nil
        defaultItem.state = preferred == nil ? .on : .off
        microphoneMenu.addItem(defaultItem)
        microphoneMenu.addItem(NSMenuItem.separator())

        for device in devices {
            let item = NSMenuItem(title: device.name, action: #selector(selectMicrophone(_:)), keyEquivalent: "")
            item.target = self
            item.representedObject = device.uid
            item.state = device.uid == preferred ? .on : .off
            microphoneMenu.addItem(item)
        }

        // A chosen mic that's unplugged: show it so the user knows why the default is in use.
        if let preferred, !devices.contains(where: { $0.uid == preferred }) {
            let missing = NSMenuItem(title: "Selected mic not connected — using default", action: nil, keyEquivalent: "")
            missing.isEnabled = false
            microphoneMenu.addItem(NSMenuItem.separator())
            microphoneMenu.addItem(missing)
        }
    }

    @objc private func selectMicrophone(_ sender: NSMenuItem) {
        monitor.selectInput(uid: sender.representedObject as? String)
    }

    // MARK: - Launch at login

    @objc private func toggleLaunchAtLogin() {
        let service = SMAppService.mainApp
        do {
            if service.status == .enabled {
                try service.unregister()
            } else {
                try service.register()
            }
        } catch {
            let alert = NSAlert()
            alert.messageText = "Couldn't change Launch at Login"
            alert.informativeText = "You can add Soundburst in System Settings → General → Login Items."
            alert.addButton(withTitle: "Open Login Items")
            alert.addButton(withTitle: "Cancel")
            NSApp.activate()
            // A modal alert behind other apps would block Soundburst invisibly; keep it on top.
            alert.window.level = .floating
            if alert.runModal() == .alertFirstButtonReturn {
                SMAppService.openSystemSettingsLoginItems()
            }
            return
        }
        if service.status == .requiresApproval {
            SMAppService.openSystemSettingsLoginItems()
        }
        launchAtLoginItem?.state = service.status == .enabled ? .on : .off
    }

    @objc private func openMicrophoneSettings() {
        if let url = URL(string: "x-apple.systempreferences:com.apple.preference.security?Privacy_Microphone") {
            NSWorkspace.shared.open(url)
        }
    }

    @objc private func quit() {
        levelWindow?.close()
        levelWindow = nil
        calibrationWindow?.close()
        calibrationWindow = nil
        reportWindow?.close()
        reportWindow = nil
        welcomeWindow?.close()
        welcomeWindow = nil
        NSApplication.shared.terminate(nil)
    }

    /// Solid color circle for menu bar (no template — actual green/orange/red).
    private static func makeIcon(color: NSColor) -> NSImage {
        let size: CGFloat = 22
        let image = NSImage(size: NSSize(width: size, height: size), flipped: false) { rect in
            color.setFill()
            NSBezierPath(ovalIn: rect.insetBy(dx: 2, dy: 2)).fill()
            return true
        }
        image.isTemplate = false
        return image
    }
}
