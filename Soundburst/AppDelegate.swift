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
        statusBarController = StatusBarController()
        statusBarController?.setup()
    }

    func applicationWillTerminate(_ notification: Notification) {
        statusBarController?.tearDown()
    }
}
