//
//  MuseApp.swift
//  MZ-AI-Workspace
//
//  Muse — chatbot, workspace and notes, built from the Claude design canvas.
//

import SwiftUI

@main
struct MuseApp: App {

    @State private var model: AppModel

    init() {
        // Firebase first — the assistant calls Cloud Functions.
        FirebaseSetup.configure()
        _model = State(initialValue: AppModel())
    }

    var body: some Scene {
        WindowGroup {
            ContentView()
                .environment(model)
                .preferredColorScheme(model.appearance.colorScheme)
                .frame(minWidth: 1_060, minHeight: 700)
                .onDisappear { model.saveNow() }
        }
        .windowStyle(.hiddenTitleBar)
        .windowResizability(.contentMinSize)
        .defaultSize(width: 1_440, height: 900)
        .commands { MuseCommands(model: model) }
    }
}
