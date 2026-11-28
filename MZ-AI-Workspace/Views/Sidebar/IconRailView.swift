//
//  IconRailView.swift
//  MZ-AI-Workspace
//
//  The 76px rail the design uses on Workspace, Notes and Projects.
//

import SwiftUI

struct IconRailView: View {
    @Environment(AppModel.self) private var app
    var theme: MuseTheme

    private var store: WorkspaceStore { app.store }

    var body: some View {
        VStack(spacing: 10) {
            BrandMark(theme: theme, size: 32)
                .padding(.top, 34)

            Button { app.newChat() } label: {
                Image(systemName: Icon.plus)
                    .font(.muse(17, weight: .bold))
                    .foregroundStyle(theme.accent)
                    .frame(width: Metric.toolSize, height: Metric.toolSize)
                    .background(
                        RoundedRectangle(cornerRadius: 13, style: .continuous).fill(theme.accentWash)
                    )
                    .overlay(
                        RoundedRectangle(cornerRadius: 13, style: .continuous)
                            .strokeBorder(theme.accentEdge, lineWidth: 1)
                    )
            }
            .buttonStyle(.plain)
            .help("New chat")
            .padding(.top, 4)

            PlainIconButton(systemImage: Icon.home, label: "Home", theme: theme, size: Metric.toolSize, isActive: app.isHomeRoute) {
                app.openHome()
            }
            PlainIconButton(systemImage: Icon.workspace, label: "Workspace", theme: theme, size: Metric.toolSize, isActive: app.isBoardRoute) {
                app.openWorkspace()
            }
            PlainIconButton(systemImage: Icon.notes, label: "Notes", theme: theme, size: Metric.toolSize, isActive: app.isNotesRoute) {
                app.openNotes()
            }
            PlainIconButton(systemImage: Icon.projects, label: "Projects", theme: theme, size: Metric.toolSize, isActive: app.isProjectsRoute) {
                app.openProjects()
            }

            Spacer(minLength: 0)

            PlainIconButton(systemImage: Icon.collapse, label: "Expand sidebar", theme: theme, size: 34) {
                app.toggleSidebar()
            }
            PlainIconButton(systemImage: "gearshape", label: "Settings (⌘,)", theme: theme, size: 34) {
                app.openSettings()
            }
            .padding(.bottom, 14)
        }
        .frame(width: Metric.railWidth)
        .background(theme.railFill)
        .hairline(theme, edge: .trailing)
    }
}
