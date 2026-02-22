//
//  SoundburstApp.swift
//  Soundburst
//

import SwiftUI

@main
struct SoundburstApp: App {
    @NSApplicationDelegateAdaptor(AppDelegate.self) var appDelegate

    var body: some Scene {
        // Menu bar only — no main window. Icon shows green / orange / red from StatusBarController.
        Settings {
            EmptyView()
        }
    }
}
