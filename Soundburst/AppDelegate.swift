//
//  AppDelegate.swift
//  Soundburst
//
//  Creates the menu bar item and runs the audio level monitor.
//

import AppKit
import SwiftUI

final class AppDelegate: NSObject, NSApplicationDelegate {
    private var statusBarController: StatusBarController?
    private let workspaceNotificationCenter = NSWorkspace.shared.notificationCenter

    func applicationDidFinishLaunching(_ notification: Notification) {
        statusBarController = StatusBarController()
        statusBarController?.setup()
        workspaceNotificationCenter.addObserver(
            self,
            selector: #selector(systemWillSleep),
            name: NSWorkspace.willSleepNotification,
            object: nil
        )
        workspaceNotificationCenter.addObserver(
            self,
            selector: #selector(systemDidWake),
            name: NSWorkspace.didWakeNotification,
            object: nil
        )
    }

    func applicationWillTerminate(_ notification: Notification) {
        workspaceNotificationCenter.removeObserver(self)
        statusBarController?.tearDown()
    }

    @objc private func systemWillSleep(_ notification: Notification) {
        statusBarController?.handleSystemWillSleep()
    }

    @objc private func systemDidWake(_ notification: Notification) {
        statusBarController?.handleSystemDidWake()
    }
}
