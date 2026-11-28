//
//  ScreenHeader.swift
//  MZ-AI-Workspace
//
//  The 56px bar at the top of every screen: title, breadcrumb, actions.
//

import SwiftUI

struct ScreenHeader<Leading: View, Trailing: View>: View {
    var theme: MuseTheme
    @ViewBuilder var leading: () -> Leading
    @ViewBuilder var trailing: () -> Trailing

    var body: some View {
        HStack(spacing: 10) {
            leading()
            Spacer(minLength: 8)
            trailing()
        }
        .padding(.horizontal, 22)
        .frame(height: Metric.headerHeight)
        .hairline(theme, edge: .bottom)
    }
}

/// Breadcrumb text: "Workspace / Q4 planning".
struct Breadcrumb: View {
    var trail: [String]
    var theme: MuseTheme

    var body: some View {
        HStack(spacing: 7) {
            ForEach(Array(trail.enumerated()), id: \.offset) { index, part in
                if index > 0 {
                    Text("/")
                        .font(.muse(13))
                        .foregroundStyle(theme.textMuted.opacity(0.7))
                }
                Text(part)
                    .font(.muse(index == trail.count - 1 ? 13.5 : 13, weight: index == trail.count - 1 ? .semibold : .regular))
                    .foregroundStyle(index == trail.count - 1 ? theme.textPrimary : theme.textTertiary)
                    .lineLimit(1)
            }
        }
    }
}

/// The model picker from the design ("Muse 2 Pro"). The choice is saved
/// and sent with every request.
struct ModelPicker: View {
    @Environment(AppModel.self) private var app
    var theme: MuseTheme

    var body: some View {
        Menu {
            ForEach(AssistantModel.allCases) { option in
                Button {
                    app.model = option
                } label: {
                    if option == app.model {
                        Label("\(option.title) — \(option.blurb)", systemImage: "checkmark")
                    } else {
                        Text("\(option.title) — \(option.blurb)")
                    }
                }
            }
        } label: {
            HStack(spacing: 7) {
                LiveDot(color: theme.accent, size: 7)
                Text(app.model.title).font(.muse(12.5, weight: .medium))
                Image(systemName: Icon.chevronDown)
                    .font(.muse(9, weight: .semibold))
                    .foregroundStyle(theme.textMuted)
            }
            .foregroundStyle(theme.textPrimary.opacity(0.92))
            .padding(.horizontal, 11)
            .frame(height: 32)
            .glassField(theme, radius: 9)
        }
        .menuStyle(.borderlessButton)
        .menuIndicator(.hidden)
        .fixedSize()
        .help("Model")
    }
}
