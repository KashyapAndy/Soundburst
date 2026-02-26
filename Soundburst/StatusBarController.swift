//
//  StatusBarController.swift
//  Soundburst
//
//  Menu bar icon (green / orange / red) and dropdown menu.
//

import AppKit
import SwiftUI

final class StatusBarController: NSObject, ObservableObject, NSMenuDelegate {
    private var statusItem: NSStatusItem?
    private var statusMenuItem: NSMenuItem?
    private let monitor = AudioLevelMonitor()
    private var updateTimer: Timer?
    private var menuIsOpen = false
    private var levelWindow: NSWindow?

    override init() {
        super.init()
    }

    func setup() {
        statusItem = NSStatusBar.system.statusItem(withLength: NSStatusItem.squareLength)
        statusItem?.button?.title = ""
        statusItem?.button?.image = makeIcon(color: .green)
        statusItem?.button?.imagePosition = .imageOnly
        updateTooltip()

        let menu = NSMenu()
        menu.delegate = self
        let titleItem = NSMenuItem(title: "Soundburst", action: nil, keyEquivalent: "")
        titleItem.isEnabled = false
        menu.addItem(titleItem)
        statusMenuItem = NSMenuItem(title: statusText(), action: nil, keyEquivalent: "")
        statusMenuItem?.isEnabled = false
        menu.addItem(statusMenuItem!)
        menu.addItem(NSMenuItem.separator())
        let levelItem = NSMenuItem(title: "Show input level…", action: #selector(showLevelWindow), keyEquivalent: "")
        levelItem.target = self
        menu.addItem(levelItem)
        menu.addItem(NSMenuItem.separator())
        let quitItem = NSMenuItem(title: "Quit", action: #selector(quit), keyEquivalent: "q")
        quitItem.target = self
        menu.addItem(quitItem)
        statusItem?.menu = menu

        monitor.start()
        // ~30 Hz for continuous real-time icon and menu updates.
        updateTimer = Timer.scheduledTimer(withTimeInterval: 1.0 / 30.0, repeats: true) { [weak self] _ in
            self?.refreshIcon()
        }
        RunLoop.main.add(updateTimer!, forMode: .common)
    }

    func menuWillOpen(_ menu: NSMenu) {
        menuIsOpen = true
        statusMenuItem?.title = statusText()
    }

    func menuDidClose(_ menu: NSMenu) {
        menuIsOpen = false
    }

    private func statusText() -> String {
        let pct = Int(monitor.level * 100)
        switch monitor.volumeLevel {
        case .green:  return "● Green — Comfortable (\(pct)%)"
        case .orange: return "● Orange — Getting loud (\(pct)%)"
        case .red:    return "● Red — Too loud (\(pct)%)"
        }
    }

    private func updateTooltip() {
        let tip: String
        switch monitor.volumeLevel {
        case .green:  tip = "Comfortable"
        case .orange: tip = "Getting loud"
        case .red:    tip = "Too loud — ease off"
        }
        statusItem?.button?.toolTip = tip
    }

    func tearDown() {
        levelWindow?.close()
        levelWindow = nil
        updateTimer?.invalidate()
        updateTimer = nil
        monitor.stop()
        if let item = statusItem {
            NSStatusBar.system.removeStatusItem(item)
        }
        statusItem = nil
    }

    /// Called before system sleep so stale buffers/state do not survive wake.
    func handleSystemWillSleep() {
        monitor.stop()
        refreshIcon()
    }

    /// Called after wake; delayed restart avoids device graph glitches right after resume.
    func handleSystemDidWake() {
        monitor.stop()
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.8) { [weak self] in
            self?.monitor.start()
            self?.refreshIcon()
        }
    }

    @objc private func showLevelWindow() {
        if levelWindow == nil {
            let content = LevelMeterView(monitor: monitor)
            let hosting = NSHostingView(rootView: content)
            levelWindow = NSWindow(
                contentRect: NSRect(x: 0, y: 0, width: 340, height: 160),
                styleMask: [.titled, .closable],
                backing: .buffered,
                defer: false
            )
            levelWindow?.title = "Raw input level"
            levelWindow?.contentView = hosting
            levelWindow?.isReleasedWhenClosed = false
        }
        levelWindow?.makeKeyAndOrderFront(nil)
    }

    @objc private func quit() {
        levelWindow?.close()
        levelWindow = nil
        NSApplication.shared.terminate(nil)
    }

    private func refreshIcon() {
        let color: NSColor
        switch monitor.volumeLevel {
        case .green:  color = NSColor.systemGreen
        case .orange: color = NSColor.systemOrange
        case .red:    color = NSColor.systemRed
        }
        statusItem?.button?.image = makeIcon(color: color)
        updateTooltip()
        // Live-update the menu text when the menu is open (real-time percentage).
        if menuIsOpen {
            statusMenuItem?.title = statusText()
        }
    }

    /// Solid color circle for menu bar (no template — actual green/orange/red).
    private func makeIcon(color: NSColor) -> NSImage {
        let size: CGFloat = 22
        let image = NSImage(size: NSSize(width: size, height: size))
        image.lockFocus()
        color.setFill()
        NSBezierPath(ovalIn: NSRect(x: 2, y: 2, width: size - 4, height: size - 4)).fill()
        image.unlockFocus()
        image.isTemplate = false
        return image
    }
}
