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

    func applicationDidFinishLaunching(_ notification: Notification) {
        // Unit tests run inside the app: don't use the mic or touch the real usage history.
        guard !Self.isHostingUnitTests else { return }
        // Two copies would overwrite each other's usage history.
        guard !Self.anotherCopyIsRunning else {
            NSLog("Soundburst is already running; quitting this copy.")
            NSApp.terminate(nil)
            return
        }
        statusBarController = StatusBarController()
        statusBarController?.setup()
    }

    func applicationWillTerminate(_ notification: Notification) {
        statusBarController?.tearDown()
    }

    static var isHostingUnitTests: Bool {
        let environment = ProcessInfo.processInfo.environment
        return environment["XCTestConfigurationFilePath"] != nil || environment["XCTestBundlePath"] != nil
    }

    private static var anotherCopyIsRunning: Bool {
        guard let bundleID = Bundle.main.bundleIdentifier else { return false }
        let current = NSRunningApplication.current
        let others = NSRunningApplication.runningApplications(withBundleIdentifier: bundleID)
            .filter { $0.processIdentifier != current.processIdentifier && !$0.isTerminated }
            .map { RunningCopy(launched: $0.launchDate, pid: $0.processIdentifier) }
        return RunningCopy(launched: current.launchDate ?? Date(), pid: current.processIdentifier)
            .shouldYield(to: others)
    }
}

/// Decides which of several running copies stays: the one launched first.
struct RunningCopy {
    /// nil when macOS doesn't know, which for another copy is treated as "was already running".
    var launched: Date?
    var pid: Int32

    func shouldYield(to others: [RunningCopy]) -> Bool {
        let mine = launched ?? .distantPast
        return others.contains { other in
            let theirs = other.launched ?? .distantPast
            return theirs == mine ? other.pid < pid : theirs < mine
        }
    }
}
