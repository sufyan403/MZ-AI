//
//  NewProjectSheet.swift
//  MZ-AI-Workspace
//
//  A home for related chats, boards and notes — and the instructions
//  Muse should follow inside it.
//

import SwiftUI

struct NewProjectSheet: View {
    @Environment(AppModel.self) private var app
    var theme: MuseTheme
    var onClose: () -> Void

    @FocusState private var nameFocused: Bool
    @State private var isConfirmingDelete = false

    private var vm: ProjectsViewModel { app.projects }

    var body: some View {
        VStack(alignment: .leading, spacing: 16) {
            heading
            nameAndColour
            field(
                label: "Description",
                optional: true,
                text: Binding(get: { vm.draft.blurb }, set: { vm.draft.blurb = $0 }),
                placeholder: "What is this project for?"
            )
            instructions
            footer
        }
        .padding(.horizontal, 24)
        .padding(.top, 22)
        .padding(.bottom, 20)
        .frame(width: 560)
        .background(
            RoundedRectangle(cornerRadius: 24, style: .continuous)
                .fill(theme.popoverFill)
        )
        .overlay(
            RoundedRectangle(cornerRadius: 24, style: .continuous)
                .strokeBorder(theme.cardStroke.opacity(1.4), lineWidth: 1)
        )
        .shadow(color: theme.shadow.opacity(0.6), radius: 40, y: 24)
        .onAppear { nameFocused = true }
        .onExitCommand(perform: close)
    }

    private var heading: some View {
        HStack(alignment: .top, spacing: 12) {
            Image(systemName: Icon.projects)
                .font(.muse(15, weight: .medium))
                .foregroundStyle(theme.accent)
                .frame(width: 34, height: 34)
                .background(RoundedRectangle(cornerRadius: 11, style: .continuous).fill(theme.accentWash))
                .overlay(RoundedRectangle(cornerRadius: 11, style: .continuous).strokeBorder(theme.accentEdge, lineWidth: 1))

            VStack(alignment: .leading, spacing: 3) {
                Text(vm.isEditing ? "Project settings" : "New project")
                    .font(.muse(18, weight: .semibold))
                    .foregroundStyle(theme.textPrimary)
                Text(vm.isEditing
                     ? "Rename it, recolour it, change who can open it, or update what Muse follows inside it."
                     : "A home for related chats, boards and notes — and the instructions Muse should follow inside it.")
                    .font(.muse(12.5))
                    .lineSpacing(2)
                    .foregroundStyle(theme.textTertiary)
                    .fixedSize(horizontal: false, vertical: true)
            }

            PlainIconButton(systemImage: Icon.close, label: "Close", theme: theme, size: 28, action: close)
        }
    }

    private var nameAndColour: some View {
        HStack(alignment: .bottom, spacing: 12) {
            VStack(alignment: .leading, spacing: 6) {
                Text("Name")
                    .font(.muse(12, weight: .medium))
                    .foregroundStyle(theme.textSecondary)
                HStack(spacing: 9) {
                    RoundedRectangle(cornerRadius: 3, style: .continuous)
                        .fill(vm.draft.color.color)
                        .frame(width: 9, height: 9)
                    TextField("Project name", text: Binding(get: { vm.draft.name }, set: { vm.draft.name = $0 }))
                        .textFieldStyle(.plain)
                        .font(.muse(14))
                        .foregroundStyle(theme.textPrimary)
                        .focused($nameFocused)
                        .onSubmit(create)
                }
                .padding(.horizontal, 12)
                .frame(height: 42)
                .glassField(theme, radius: Metric.controlRadius, focused: nameFocused)
            }

            VStack(alignment: .leading, spacing: 6) {
                Text("Colour")
                    .font(.muse(12, weight: .medium))
                    .foregroundStyle(theme.textSecondary)
                HStack(spacing: 6) {
                    ForEach(ProjectColor.allCases) { colour in
                        ColorSwatchButton(
                            color: colour.color,
                            isSelected: vm.draft.color == colour,
                            label: colour.title
                        ) {
                            withAnimation(Motion.select) { vm.draft.color = colour }
                        }
                    }
                }
                .padding(.horizontal, 10)
                .frame(height: 42)
                .glassField(theme, radius: Metric.controlRadius)
            }
        }
    }

    private func field(label: String, optional: Bool, text: Binding<String>, placeholder: String) -> some View {
        VStack(alignment: .leading, spacing: 6) {
            HStack(spacing: 4) {
                Text(label)
                    .font(.muse(12, weight: .medium))
                    .foregroundStyle(theme.textSecondary)
                if optional {
                    Text("· optional")
                        .font(.muse(12))
                        .foregroundStyle(theme.textMuted)
                }
            }
            TextField(placeholder, text: text)
                .textFieldStyle(.plain)
                .font(.muse(14))
                .foregroundStyle(theme.textPrimary)
                .padding(.horizontal, 12)
                .frame(height: 42)
                .glassField(theme, radius: Metric.controlRadius)
        }
    }

    private var instructions: some View {
        VStack(alignment: .leading, spacing: 6) {
            Text("Instructions for Muse")
                .font(.muse(12, weight: .medium))
                .foregroundStyle(theme.textSecondary)

            ZStack(alignment: .topLeading) {
                if vm.draft.instructions.isEmpty {
                    Text("Assumptions to hold, the tone to write in, what to avoid. Muse follows these in every chat in this project.")
                        .font(.muse(14))
                        .foregroundStyle(theme.textMuted)
                        .padding(.horizontal, 12)
                        .padding(.top, 11)
                        .allowsHitTesting(false)
                }
                TextEditor(text: Binding(get: { vm.draft.instructions }, set: { vm.draft.instructions = $0 }))
                    .font(.muse(14))
                    .foregroundStyle(theme.textPrimary)
                    .scrollContentBackground(.hidden)
                    .background(.clear)
                    .padding(.horizontal, 8)
                    .padding(.vertical, 6)
                    .frame(height: 78)
            }
            .glassField(theme, radius: Metric.controlRadius)

            HStack(spacing: 6) {
                Image(systemName: Icon.brand)
                    .font(.muse(10, weight: .semibold))
                    .foregroundStyle(theme.accent)
                Text(vm.isEditing ? "Add or remove files from the project's side panel." : "You can add files as project knowledge once it exists.")
                    .font(.muse(11.5))
                    .foregroundStyle(theme.textMuted)
            }
        }
    }

    private var access: some View {
        VStack(alignment: .leading, spacing: 7) {
            Text("Who can open it")
                .font(.muse(12, weight: .medium))
                .foregroundStyle(theme.textSecondary)

            HStack(spacing: 10) {
                ForEach(ProjectAccess.allCases) { option in
                    Button {
                        withAnimation(Motion.select) { vm.draft.access = option }
                    } label: {
                        HStack(alignment: .top, spacing: 10) {
                            Image(systemName: vm.draft.access == option ? "largecircle.fill.circle" : "circle")
                                .font(.muse(14))
                                .foregroundStyle(vm.draft.access == option ? theme.accent : theme.textMuted)
                            VStack(alignment: .leading, spacing: 2) {
                                Text(option.title)
                                    .font(.muse(13, weight: .medium))
                                    .foregroundStyle(theme.textPrimary)
                                Text(option.blurb)
                                    .font(.muse(11.5))
                                    .lineSpacing(1)
                                    .foregroundStyle(theme.textTertiary)
                                    .multilineTextAlignment(.leading)
                                    .fixedSize(horizontal: false, vertical: true)
                            }
                            Spacer(minLength: 0)
                        }
                        .padding(.horizontal, 12)
                        .padding(.vertical, 11)
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .background(
                            RoundedRectangle(cornerRadius: 13, style: .continuous)
                                .fill(vm.draft.access == option ? theme.accentWash.opacity(0.8) : theme.cardFill)
                        )
                        .overlay(
                            RoundedRectangle(cornerRadius: 13, style: .continuous)
                                .strokeBorder(vm.draft.access == option ? theme.accent : theme.cardStroke, lineWidth: 1)
                        )
                    }
                    .buttonStyle(.plain)
                }
            }
        }
    }

    private var footer: some View {
        HStack(spacing: 12) {
            if let project = vm.editing {
                Menu {
                    Button(project.isArchived ? "Restore from Archive" : "Archive Project") {
                        app.toggleArchive(project.id)
                        close()
                    }
                    Divider()
                    Button("Delete Project…", role: .destructive) { isConfirmingDelete = true }
                } label: {
                    MenuChrome(theme: theme, height: 38) {
                        HStack(spacing: 6) {
                            Text("Manage").font(.muse(12.5, weight: .medium))
                            Image(systemName: Icon.chevronDown).font(.muse(9, weight: .semibold)).foregroundStyle(theme.textMuted)
                        }
                        .padding(.horizontal, 11)
                    }
                }
                .menuStyle(.borderlessButton)
                .menuIndicator(.hidden)
                .fixedSize()
                .confirmationDialog("Delete “\(project.name)”?", isPresented: $isConfirmingDelete) {
                    Button("Delete Project", role: .destructive) {
                        let id = project.id
                        close()
                        app.deleteProject(id)
                    }
                } message: {
                    Text("Its chats, boards and notes stay in your workspace, outside any project. Its knowledge files are removed.")
                }
            } else {
                Text("All of this is editable later in project settings.")
                    .font(.muse(11.5))
                    .foregroundStyle(theme.textMuted)
            }
            Spacer(minLength: 0)
            SoftButton(title: "Cancel", theme: theme, height: 38, action: close)
            AccentButton(
                title: vm.isEditing ? "Save changes" : "Create project",
                systemImage: nil,
                theme: theme,
                height: 38,
                fullWidth: false,
                radius: 11,
                action: create
            )
            .opacity(vm.draft.isValid ? 1 : 0.5)
            .disabled(!vm.draft.isValid)
        }
    }

    private func create() {
        if vm.isEditing {
            guard let project = vm.saveEdit() else { return }
            onClose()
            app.show(toast: "“\(project.name)” saved", systemImage: Icon.projects)
            return
        }
        guard let project = vm.createFromDraft() else { return }
        onClose()
        app.open(project: project.id)
        app.show(toast: "“\(project.name)” created", systemImage: Icon.projects)
        app.askForRating()
    }

    private func close() {
        vm.endEdit()
        onClose()
    }
}
