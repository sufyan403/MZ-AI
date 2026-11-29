//
//  ContentView.swift
//  MZ-AI-Workspace
//
//  The window: glass ground, sidebar (or icon rail), the current screen,
//  and the overlays — command palette, New project dialog, toasts.
//

import SwiftUI

struct ContentView: View {
    @Environment(AppModel.self) private var app
    @Environment(\.colorScheme) private var scheme

    private var theme: MuseTheme { app.theme(for: scheme) }

    var body: some View {
        HStack(spacing: 0) {
            if app.isSidebarCollapsed {
                IconRailView(theme: theme)
                    .transition(.move(edge: .leading))
            } else {
                SidebarView(theme: theme)
                    .transition(.move(edge: .leading))
            }

            detail
                .frame(maxWidth: .infinity, maxHeight: .infinity)
        }
        .background(theme.windowFill)
        .museDesktopBackground(theme)
        .overlay(alignment: .bottom) { toastLayer }
        .overlay { paletteLayer }
        .overlay { newProjectLayer }
        .sheet(item: Binding(get: { app.sheet }, set: { app.sheet = $0 })) { sheet in
            Group {
                switch sheet {
                case .upgrade:
                    UpgradeSheet(theme: theme) { app.dismissSheet() }
                case .settings:
                    SettingsSheet(theme: theme) { app.dismissSheet() }
                }
            }
            .environment(app)
        }
        .alert(
            app.prompt?.title ?? "",
            isPresented: Binding(get: { app.prompt != nil }, set: { if !$0 { app.prompt = nil } }),
            presenting: app.prompt
        ) { prompt in
            TextField(prompt.placeholder, text: Binding(
                get: { app.prompt?.text ?? "" },
                set: { app.prompt?.text = $0 }
            ))
            Button(prompt.confirmTitle) {
                let value = app.prompt?.text ?? prompt.text
                app.prompt = nil
                prompt.onSubmit(value)
            }
            .keyboardShortcut(.defaultAction)
            Button("Cancel", role: .cancel) { app.prompt = nil }
        } message: { prompt in
            if !prompt.message.isEmpty { Text(prompt.message) }
        }
        .alert(
            "Send files to Muse?",
            // The buttons clear the request themselves; dismissing here first
            // could drop the send before "Agree & Send" runs.
            isPresented: Binding(get: { app.pendingFileSend != nil }, set: { _ in })
        ) {
            Button("Agree & Send") { app.agreeToFileConsent() }
                .keyboardShortcut(.defaultAction)
            Button("Cancel", role: .cancel) { app.declineFileConsent() }
        } message: {
            Text("To answer you, Muse securely sends the images and documents you attach to our AI service for processing. They are used only to answer your request and are not stored on our servers.")
        }
        .task { await app.startPurchases() }
        .animation(Motion.panel, value: app.isSidebarCollapsed)
        .onChange(of: app.network.status) { _, status in
            guard status == .offline else { return }
            app.show(toast: "You're offline — messages will queue", systemImage: Icon.offline)
        }
    }

    // MARK: Screens

    @ViewBuilder
    private var detail: some View {
        switch app.route {
        case .home:
            HomeView(theme: theme)
        case .chat:
            ChatView(theme: theme)
        case .board:
            BoardView(theme: theme)
        case .notes:
            NotesView(theme: theme)
        case .projects:
            ProjectsView(theme: theme)
        case .project(let id):
            if let project = app.store.project(id) {
                ProjectDetailView(project: project, theme: theme)
            } else {
                ProjectsView(theme: theme)
            }
        }
    }

    // MARK: Overlays

    @ViewBuilder
    private var toastLayer: some View {
        if let toast = app.toast {
            ToastView(toast: toast, theme: theme)
                .padding(.bottom, 26)
        }
    }

    @ViewBuilder
    private var paletteLayer: some View {
        if app.isSearchPresented {
            ZStack {
                theme.scrim
                    .ignoresSafeArea()
                    .onTapGesture { app.isSearchPresented = false }
                CommandPalette(theme: theme) { app.isSearchPresented = false }
                    .padding(.bottom, 80)
            }
            .transition(.opacity)
        }
    }

    @ViewBuilder
    private var newProjectLayer: some View {
        if app.isNewProjectPresented {
            ZStack {
                theme.scrim
                    .ignoresSafeArea()
                    .onTapGesture {
                        app.projects.endEdit()
                        app.isNewProjectPresented = false
                    }
                NewProjectSheet(theme: theme) { app.isNewProjectPresented = false }
            }
            .transition(.opacity.combined(with: .scale(scale: 0.98)))
        }
    }
}
