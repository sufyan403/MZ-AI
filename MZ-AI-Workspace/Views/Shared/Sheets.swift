//
//  Sheets.swift
//  MZ-AI-Workspace
//
//  The modal cards drawn over the window: Plans.
//  Same chrome as the New project dialog.
//

import SwiftUI
import StoreKit

/// Card chrome shared by the modal sheets.
private struct ModalCard<Content: View>: View {
    var theme: MuseTheme
    var width: CGFloat
    var icon: String
    var tint: Color?
    var title: String
    var subtitle: String
    var onClose: () -> Void
    @ViewBuilder var content: () -> Content

    var body: some View {
        VStack(alignment: .leading, spacing: 16) {
            HStack(alignment: .top, spacing: 12) {
                Image(systemName: icon)
                    .font(.muse(15, weight: .medium))
                    .foregroundStyle(tint ?? theme.accent)
                    .frame(width: 34, height: 34)
                    .background(RoundedRectangle(cornerRadius: 11, style: .continuous).fill((tint ?? theme.accent).opacity(0.16)))
                    .overlay(RoundedRectangle(cornerRadius: 11, style: .continuous).strokeBorder((tint ?? theme.accent).opacity(0.3), lineWidth: 1))
                VStack(alignment: .leading, spacing: 3) {
                    Text(title)
                        .font(.muse(18, weight: .semibold))
                        .foregroundStyle(theme.textPrimary)
                    Text(subtitle)
                        .font(.muse(12.5))
                        .lineSpacing(2)
                        .foregroundStyle(theme.textTertiary)
                        .fixedSize(horizontal: false, vertical: true)
                }
                Spacer(minLength: 0)
                PlainIconButton(systemImage: Icon.close, label: "Close", theme: theme, size: 28, action: onClose)
            }
            content()
        }
        .padding(.horizontal, 24)
        .padding(.top, 22)
        .padding(.bottom, 20)
        .frame(width: width)
        .background(RoundedRectangle(cornerRadius: 24, style: .continuous).fill(theme.popoverFill))
        .overlay(RoundedRectangle(cornerRadius: 24, style: .continuous).strokeBorder(theme.cardStroke.opacity(1.4), lineWidth: 1))
        .shadow(color: theme.shadow.opacity(0.6), radius: 40, y: 24)
        .onExitCommand(perform: onClose)
    }
}

// MARK: - Plans (premium screen)

struct UpgradeSheet: View {
    @Environment(AppModel.self) private var app
    var theme: MuseTheme
    var onClose: () -> Void

    @State private var selectedID: String = ProductID.yearly
    /// "3 days free" per product id, for products the user can still trial.
    @State private var trials: [String: String] = [:]
    @State private var errorMessage: String?

    private var store: PurchaseManager { app.purchases }
    private var selected: Product? { store.product(selectedID) ?? store.products.last }

    // Colours come from the theme, so the screen follows light / dark mode
    // and the accent picked in Settings. Only the brand gradient is fixed.
    private var ink: Color { theme.textPrimary }
    private var secondary: Color { theme.textSecondary }
    private var muted: Color { theme.textMuted }
    private var blue: Color { theme.accent }
    /// Plan rows and small controls: a quiet tint that reads on both grounds.
    private var rowFill: Color { theme.isDark ? Color.white.opacity(0.06) : Color(hex: "0B1424").opacity(0.045) }
    private var chipFill: Color { theme.isDark ? Color.white.opacity(0.10) : Color(hex: "0B1424").opacity(0.08) }
    /// The left pane sits a step darker (light) or lighter (dark) than the right.
    private var leftTint: Color { theme.isDark ? Color.white.opacity(0.035) : Color(hex: "0B1424").opacity(0.035) }
    /// Text on the gradient Continue button — dark in both modes for contrast.
    private let onBrand = Color(hex: "111114")
    private static let brand = LinearGradient(
        colors: [Color(hex: "5B8CFF"), Color(hex: "F27BA8"), Color(hex: "F8A06E")],
        startPoint: .leading,
        endPoint: .trailing
    )

    private let width: CGFloat = 960
    private let height: CGFloat = 620

    var body: some View {
        HStack(spacing: 0) {
            pitch
                .frame(width: width * 0.46)
                .frame(maxHeight: .infinity)
                .background(leftTint)
                .overlay(alignment: .trailing) {
                    Rectangle().fill(theme.hairline).frame(width: 1)
                }
            plans
                .frame(maxWidth: .infinity, maxHeight: .infinity)
        }
        .frame(width: width, height: height)
        .background(theme.popoverFill)
        .onExitCommand(perform: onClose)
    }

    // MARK: Left — the pitch

    private var pitch: some View {
        VStack(alignment: .leading, spacing: 0) {
            HStack(spacing: 14) {
                Text("UNLOCK")
                    .font(.system(size: 50, weight: .black).width(.condensed))
                    .foregroundStyle(.white)
                    .padding(.horizontal, 14)
                    .padding(.top, 4)
                    .background(RoundedRectangle(cornerRadius: 16, style: .continuous).fill(Self.brand))
                Text("AI")
                    .font(.system(size: 50, weight: .black).width(.condensed))
                    .foregroundStyle(ink)
            }
            Text("WITHOUT LIMITS")
                .font(.system(size: 50, weight: .black).width(.condensed))
                .foregroundStyle(ink)
                .padding(.top, 2)

            Text("Chat, plan on boards, write notes and read your files faster — with every Muse tool unlocked.")
                .font(.system(size: 14.5))
                .lineSpacing(3)
                .foregroundStyle(secondary)
                .fixedSize(horizontal: false, vertical: true)
                .padding(.top, 14)

            HStack(spacing: 18) {
                laurels {
                    VStack(spacing: 3) {
                        Text("4.8")
                            .font(.system(size: 17, weight: .bold))
                            .foregroundStyle(ink)
                        HStack(spacing: 2) {
                            ForEach(0..<5, id: \.self) { _ in
                                Image(systemName: "star.fill")
                                    .font(.system(size: 10))
                                    .foregroundStyle(Color(hex: "F7B731"))
                            }
                        }
                        Text("Average rating")
                            .font(.system(size: 10.5))
                            .foregroundStyle(secondary)
                    }
                }
                laurels {
                    VStack(spacing: 2) {
                        Text("Loved by")
                            .font(.system(size: 10.5))
                            .foregroundStyle(secondary)
                        Text("Makers & teams")
                            .font(.system(size: 14, weight: .bold))
                            .foregroundStyle(ink)
                    }
                }
            }
            .padding(.top, 18)

            VStack(alignment: .leading, spacing: 13) {
                feature("infinity", "Unlimited Muse Chats", blue)
                feature("rectangle.3.group.fill", "Unlimited Boards", Color(hex: "8E6BE8"))
                feature("sparkles", "Ask Muse to Read & Group Boards", Color(hex: "F27BA8"))
                feature("doc.richtext.fill", "Analyze PDFs & Files", Color(hex: "F59A6B"))
                feature("bolt.fill", "Muse 2 Pro — Faster, Deeper Replies", Color(hex: "F2C94C"))
                feature("folder.fill.badge.plus", "Projects with Knowledge Files", Color(hex: "2FB38A"))
                feature("square.and.arrow.up.fill", "Export Notes, Boards & Chats", Color(hex: "E5534B"))
            }
            .padding(.top, 22)

            Spacer(minLength: 0)
        }
        .padding(.horizontal, 36)
        .padding(.top, 36)
        .padding(.bottom, 24)
    }

    private func laurels<Content: View>(@ViewBuilder _ content: () -> Content) -> some View {
        HStack(spacing: 4) {
            Image(systemName: "laurel.leading")
                .font(.system(size: 36, weight: .bold))
                .foregroundStyle(ink)
            content()
            Image(systemName: "laurel.trailing")
                .font(.system(size: 36, weight: .bold))
                .foregroundStyle(ink)
        }
    }

    private func feature(_ systemImage: String, _ title: String, _ tint: Color) -> some View {
        HStack(spacing: 12) {
            Image(systemName: systemImage)
                .font(.system(size: 13, weight: .semibold))
                .foregroundStyle(tint)
                .frame(width: 28, height: 28)
                .background(RoundedRectangle(cornerRadius: 8, style: .continuous).fill(tint.opacity(theme.isDark ? 0.18 : 0.14)))
            Text(title)
                .font(.system(size: 14.5, weight: .semibold))
                .foregroundStyle(ink)
        }
    }

    // MARK: Right — the plans

    private var plans: some View {
        VStack(spacing: 0) {
            HStack {
                Spacer()
                Button("Restore") { restore() }
                    .buttonStyle(.plain)
                    .font(.system(size: 12.5, weight: .medium))
                    .foregroundStyle(muted)
                    .disabled(store.isWorking)
                Button(action: onClose) {
                    Image(systemName: Icon.close)
                        .font(.system(size: 10, weight: .bold))
                        .foregroundStyle(secondary)
                        .frame(width: 26, height: 26)
                        .background(Circle().fill(chipFill))
                }
                .buttonStyle(.plain)
                .padding(.leading, 10)
                .help("Close")
                .keyboardShortcut(.cancelAction)
            }

            VStack(spacing: 6) {
                Text("Muse Pro")
                    .font(.system(size: 34, weight: .bold))
                    .foregroundStyle(ink)
                HStack(spacing: 6) {
                    Text("Your chats, boards and notes —")
                        .font(.system(size: 15))
                        .foregroundStyle(secondary)
                    Text("supercharged")
                        .font(.system(size: 15, weight: .bold))
                        .foregroundStyle(Self.brand)
                }
            }
            .padding(.top, 2)
            .padding(.bottom, 22)

            if store.isPro {
                proState
            } else {
                planList
                Spacer(minLength: 16)
                purchaseFooter
            }
        }
        .padding(.horizontal, 36)
        .padding(.top, 22)
        .padding(.bottom, 22)
        .task(id: store.products.map(\.id)) { await loadTrials() }
        .task {
            if store.products.isEmpty, store.loadState != .loading { await store.loadProducts() }
        }
    }

    // MARK: Plans

    @ViewBuilder
    private var planList: some View {
        switch store.loadState {
        case .loaded where !store.products.isEmpty:
            VStack(spacing: 14) {
                ForEach(store.products, id: \.id) { product in
                    planRow(product)
                }
            }
        case .failed(let message):
            VStack(spacing: 12) {
                Image(systemName: "exclamationmark.triangle")
                    .font(.system(size: 22))
                    .foregroundStyle(muted)
                Text(message)
                    .font(.system(size: 13))
                    .foregroundStyle(secondary)
                    .multilineTextAlignment(.center)
                SoftButton(title: "Try Again", systemImage: Icon.retry, theme: theme, height: 32) {
                    Task { await store.loadProducts() }
                }
            }
            .frame(maxWidth: .infinity)
            .frame(height: 268)
        default:
            VStack(spacing: 14) {
                ForEach(0..<3, id: \.self) { _ in
                    RoundedRectangle(cornerRadius: 18, style: .continuous)
                        .fill(rowFill)
                        .frame(height: 80)
                        .overlay(ProgressView().controlSize(.small).opacity(0.6))
                }
            }
        }
    }

    private var purchaseFooter: some View {
        VStack(spacing: 0) {
            if let errorMessage {
                Text(errorMessage)
                    .font(.system(size: 12))
                    .foregroundStyle(Color(hex: "E5534B"))
                    .multilineTextAlignment(.center)
                    .padding(.bottom, 6)
            }

            Text(selected.map(terms) ?? " ")
                .font(.system(size: 12.5, weight: .medium))
                .foregroundStyle(ink)
                .contentTransition(.opacity)
                .animation(Motion.select, value: selectedID)

            Button(action: buy) {
                ZStack {
                    Text(trials[selectedID] != nil ? "Start Free Trial" : "Continue")
                        .opacity(store.isWorking ? 0 : 1)
                    if store.isWorking {
                        ProgressView().controlSize(.small).tint(onBrand)
                    }
                }
                .font(.system(size: 16, weight: .semibold))
                .foregroundStyle(onBrand)
                .frame(width: 300, height: 50)
                .background(Capsule(style: .continuous).fill(Self.brand))
                .shadow(color: Color(hex: "F27BA8").opacity(0.35), radius: 12, y: 6)
                .opacity(selected == nil ? 0.5 : 1)
            }
            .buttonStyle(.plain)
            .keyboardShortcut(.defaultAction)
            .disabled(selected == nil || store.isWorking)
            .padding(.top, 10)

            HStack(spacing: 6) {
                Image(systemName: "checkmark.shield.fill")
                    .font(.system(size: 13))
                    .foregroundStyle(Color(hex: "2FB38A"))
                Text("No Commitment · Cancel Anytime")
                    .font(.system(size: 12.5, weight: .semibold))
                    .foregroundStyle(ink)
            }
            .padding(.top, 12)

            HStack(spacing: 8) {
                footerLink("Terms of Use") { app.openTermsOfService() }
                Text("|").foregroundStyle(muted.opacity(0.5))
                footerLink("Continue with Free", action: onClose)
                Text("|").foregroundStyle(muted.opacity(0.5))
                footerLink("Privacy Policy") { app.openPrivacyPolicy() }
            }
            .font(.system(size: 11.5))
            .padding(.top, 10)
        }
    }

    /// Already subscribed: say so, and offer to manage it.
    private var proState: some View {
        VStack(spacing: 14) {
            Spacer(minLength: 0)
            Image(systemName: "checkmark.seal.fill")
                .font(.system(size: 44))
                .foregroundStyle(Self.brand)
            Text("You're on Muse Pro")
                .font(.system(size: 20, weight: .bold))
                .foregroundStyle(ink)
            if let plan = store.activePlanName {
                Text("\(plan) plan — every tool is unlocked.")
                    .font(.system(size: 13.5))
                    .foregroundStyle(secondary)
            }
            HStack(spacing: 10) {
                SoftButton(title: "Manage Subscription", systemImage: "creditcard", theme: theme, height: 36) {
                    if let url = URL(string: "https://apps.apple.com/account/subscriptions") {
                        NSWorkspace.shared.open(url)
                    }
                }
                AccentButton(title: "Done", systemImage: nil, theme: theme, height: 36, fullWidth: false, radius: 11, action: onClose)
            }
            .padding(.top, 6)
            Spacer(minLength: 0)
        }
        .frame(maxWidth: .infinity)
    }

    private func footerLink(_ title: String, action: @escaping () -> Void) -> some View {
        Button(title, action: action)
            .buttonStyle(.plain)
            .foregroundStyle(muted)
    }

    private func planRow(_ product: Product) -> some View {
        let isSelected = selected?.id == product.id
        let badge = badge(for: product)
        let perWeek = store.perWeekPrice(product)
        return Button {
            withAnimation(Motion.select) { selectedID = product.id }
            errorMessage = nil
        } label: {
            HStack(spacing: 14) {
                ZStack {
                    Circle()
                        .fill(isSelected ? blue : chipFill)
                        .frame(width: 22, height: 22)
                    if isSelected {
                        Image(systemName: "checkmark")
                            .font(.system(size: 10, weight: .bold))
                            .foregroundStyle(theme.onAccent)
                    }
                }
                VStack(alignment: .leading, spacing: 3) {
                    Text(PurchaseManager.planName(product))
                        .font(.system(size: 16.5, weight: .bold))
                        .foregroundStyle(ink)
                    HStack(alignment: .firstTextBaseline, spacing: 8) {
                        Text(product.displayPrice)
                            .font(.system(size: 21, weight: .bold))
                            .foregroundStyle(ink)
                        if let perWeek {
                            Text(perWeek)
                                .font(.system(size: 13, weight: product.id == ProductID.monthly ? .semibold : .medium))
                                .foregroundStyle(product.id == ProductID.monthly ? ink : muted)
                        } else {
                            Text(PurchaseManager.periodName(product))
                                .font(.system(size: 13, weight: .medium))
                                .foregroundStyle(muted)
                        }
                    }
                }
                Spacer(minLength: 0)
                if let badge {
                    Text(badge.text)
                        .font(.system(size: 11.5, weight: .bold))
                        .foregroundStyle(badge.ink)
                        .padding(.horizontal, 14)
                        .frame(height: 32)
                        .background(RoundedRectangle(cornerRadius: 10, style: .continuous).fill(badge.fill))
                }
            }
            .padding(.horizontal, 16)
            .frame(height: 80)
            .background(
                RoundedRectangle(cornerRadius: 18, style: .continuous)
                    .fill(isSelected ? theme.accentWash : rowFill)
            )
            .overlay(
                RoundedRectangle(cornerRadius: 18, style: .continuous)
                    .strokeBorder(isSelected ? blue.opacity(0.75) : .clear, lineWidth: 1.5)
            )
            .contentShape(RoundedRectangle(cornerRadius: 18, style: .continuous))
        }
        .buttonStyle(.plain)
        .accessibilityLabel("\(PurchaseManager.planName(product)), \(product.displayPrice) \(PurchaseManager.periodName(product))")
        .accessibilityAddTraits(isSelected ? .isSelected : [])
    }

    private func badge(for product: Product) -> (text: String, fill: Color, ink: Color)? {
        switch product.id {
        case ProductID.weekly:
            return ("BASIC", chipFill, secondary)
        case ProductID.monthly:
            return trials[product.id] != nil ? ("FREE TRIAL", blue, theme.onAccent) : ("POPULAR", blue, theme.onAccent)
        case ProductID.yearly:
            // Inverted: black on light, white on dark — like the PRO pill.
            let saving = store.yearlySavingsPercent.map { "SAVE \($0)%" } ?? "BEST VALUE"
            return (saving, ink, theme.isDark ? Color(hex: "0B0C10") : .white)
        default:
            return nil
        }
    }

    /// The line above the button, from the real product.
    private func terms(_ product: Product) -> String {
        let period = PurchaseManager.periodName(product)
        if let trial = trials[product.id] {
            return "\(trial.prefix(1).uppercased() + trial.dropFirst()), then \(product.displayPrice) \(period)."
        }
        if product.id == ProductID.yearly, let saving = store.yearlySavingsPercent {
            return "Save \(saving)% — \(product.displayPrice) billed once a year."
        }
        return "\(product.displayPrice) \(period). Cancel anytime."
    }

    // MARK: Actions

    private func loadTrials() async {
        var result: [String: String] = [:]
        for product in store.products {
            if let trial = await store.freeTrialText(product) { result[product.id] = trial }
        }
        trials = result
    }

    private func buy() {
        guard let product = selected else { return }
        errorMessage = nil
        Task {
            do {
                switch try await store.purchase(product) {
                case .purchased:
                    onClose()
                    app.show(toast: "Welcome to Muse Pro — everything is unlocked", systemImage: "checkmark.seal.fill")
                case .pending:
                    app.show(toast: "Purchase pending — it unlocks as soon as it's approved", systemImage: "hourglass")
                case .cancelled:
                    break
                }
            } catch {
                errorMessage = "The purchase didn't go through: \(error.localizedDescription)"
            }
        }
    }

    private func restore() {
        errorMessage = nil
        Task {
            do {
                if try await store.restore() {
                    app.show(toast: "Muse Pro restored", systemImage: "checkmark.seal.fill")
                } else {
                    errorMessage = "No active Muse Pro subscription was found for this Apple Account."
                }
            } catch {
                errorMessage = "Restore failed: \(error.localizedDescription)"
            }
        }
    }
}

// MARK: - Settings

/// Settings as a sheet: appearance on top, then the account and app rows.
struct SettingsSheet: View {
    @Environment(AppModel.self) private var app
    var theme: MuseTheme
    var onClose: () -> Void

    @State private var isConfirmingClear = false
    @State private var isConfirmingReset = false

    private let danger = Color(hex: "EE6B60")

    /// Tall enough for everything on a big screen; scrolls on a small one.
    private var sheetHeight: CGFloat {
        let screen = NSApp.mainWindow?.contentLayoutRect.height ?? 900
        return min(780, max(420, screen - 120))
    }

    var body: some View {
        VStack(spacing: 0) {
            header
            ScrollView(.vertical) {
                VStack(alignment: .leading, spacing: 18) {
                    appearance
                    group("General") {
                        // Pro users already have it — no need to sell it.
                        if !app.isPro {
                            row("sparkles", "Muse Pro", "Unlimited boards, faster replies and every tool.") {
                                app.presentUpgrade()
                            }
                        }
                        row("dollarsign.circle", "Restore Purchase", "Restore previous subscriptions.") { app.restorePurchases() }
                        row("star", "Rate App", "Enjoying Muse? Leave a review.") { app.rateApp() }
                        row("bubble.left.and.text.bubble.right", "Contact Support", "Need help or have feedback?") { app.contactSupport() }
                        row("hand.raised", "Privacy Policy", nil) { app.openPrivacyPolicy() }
                        row("doc.text", "Terms of Service", nil) { app.openTermsOfService() }
                    }
                    group("Data") {
                        destructiveRow(
                            "trash",
                            "Clear Chat History",
                            "Remove all saved conversations permanently.",
                            button: "Trash",
                            disabled: app.store.chats.isEmpty
                        ) { isConfirmingClear = true }
                        row("xmark.bin", "Erase Workspace", "Delete every chat, board, note and project.") {
                            isConfirmingReset = true
                        }
                    }
                    Text("Muse \(Bundle.main.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String ?? "1.0")")
                        .font(.muse(11.5))
                        .foregroundStyle(theme.textMuted)
                        .frame(maxWidth: .infinity)
                        .padding(.top, 2)
                }
                .padding(.horizontal, 22)
                .padding(.bottom, 22)
            }
            .scrollIndicators(.never)
        }
        .frame(width: 520, height: sheetHeight)
        .background(theme.popoverFill)
        .onExitCommand(perform: onClose)
        .confirmationDialog("Clear all chat history?", isPresented: $isConfirmingClear) {
            Button("Delete \(app.store.chats.count) Chats", role: .destructive) { app.clearChatHistory() }
        } message: {
            Text("Every conversation is removed permanently. Notes, boards and projects are kept.")
        }
        .confirmationDialog("Erase your whole workspace?", isPresented: $isConfirmingReset) {
            Button("Erase Everything", role: .destructive) {
                onClose()
                app.eraseWorkspace()
            }
        } message: {
            Text("All chats, boards, notes, projects and their files are deleted. This can't be undone.")
        }
    }

    // MARK: Header

    private var header: some View {
        HStack {
            Text("Settings")
                .font(.muse(20, weight: .bold))
                .foregroundStyle(theme.textPrimary)
            Spacer(minLength: 0)
            Button(action: onClose) {
                Image(systemName: Icon.close)
                    .font(.muse(10, weight: .bold))
                    .foregroundStyle(theme.textSecondary)
                    .frame(width: 28, height: 28)
                    .background(Circle().fill(theme.isDark ? Color.white.opacity(0.08) : Color(hex: "0B1424").opacity(0.06)))
            }
            .buttonStyle(.plain)
            .help("Close")
            .keyboardShortcut(.cancelAction)
        }
        .padding(.horizontal, 22)
        .padding(.top, 20)
        .padding(.bottom, 14)
    }

    // MARK: Appearance

    private var appearance: some View {
        group("Appearance") {
            VStack(alignment: .leading, spacing: 14) {
                HStack(spacing: 10) {
                    ForEach([MuseAppearance.light, .dark, .system]) { option in
                        appearanceTile(option)
                    }
                }
                HStack(spacing: 10) {
                    Text("Accent")
                        .font(.muse(13, weight: .medium))
                        .foregroundStyle(theme.textSecondary)
                    Spacer(minLength: 0)
                    ForEach(MuseAccent.allCases) { option in
                        ColorSwatchButton(color: option.swatch, isSelected: app.accent == option, size: 22, label: option.title) {
                            withAnimation(Motion.select) { app.accent = option }
                        }
                    }
                }
                .padding(.horizontal, 4)
            }
            .padding(14)
        }
    }

    /// A little window preview per appearance, like System Settings.
    private func appearanceTile(_ option: MuseAppearance) -> some View {
        let selected = app.appearance == option
        return Button {
            withAnimation(Motion.select) { app.appearance = option }
        } label: {
            VStack(spacing: 8) {
                preview(option)
                    .frame(height: 64)
                    .clipShape(RoundedRectangle(cornerRadius: 10, style: .continuous))
                    .overlay(
                        RoundedRectangle(cornerRadius: 10, style: .continuous)
                            .strokeBorder(selected ? theme.accent : theme.cardStroke, lineWidth: selected ? 2.5 : 1)
                    )
                Text(option == .system ? "System" : option.title)
                    .font(.muse(12.5, weight: selected ? .semibold : .regular))
                    .foregroundStyle(selected ? theme.textPrimary : theme.textSecondary)
            }
            .frame(maxWidth: .infinity)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityLabel("\(option.title) appearance")
        .accessibilityAddTraits(selected ? .isSelected : [])
    }

    @ViewBuilder
    private func preview(_ option: MuseAppearance) -> some View {
        switch option {
        case .light: miniWindow(dark: false)
        case .dark: miniWindow(dark: true)
        case .system:
            HStack(spacing: 0) {
                miniWindow(dark: false)
                miniWindow(dark: true)
            }
        }
    }

    private func miniWindow(dark: Bool) -> some View {
        let ground = dark ? Color(hex: "1B1C21") : Color(hex: "F2F3F5")
        let bar = dark ? Color.white.opacity(0.10) : Color.black.opacity(0.08)
        return ZStack(alignment: .topLeading) {
            ground
            HStack(alignment: .top, spacing: 5) {
                RoundedRectangle(cornerRadius: 3).fill(bar).frame(width: 16)
                VStack(alignment: .leading, spacing: 4) {
                    RoundedRectangle(cornerRadius: 2).fill(theme.accent.opacity(0.9)).frame(width: 26, height: 5)
                    RoundedRectangle(cornerRadius: 2).fill(bar).frame(height: 5)
                    RoundedRectangle(cornerRadius: 2).fill(bar).frame(width: 34, height: 5)
                }
            }
            .padding(8)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }

    // MARK: Rows

    private func group<Content: View>(_ title: String, @ViewBuilder content: () -> Content) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            Text(title.uppercased())
                .font(.muse(11, weight: .semibold))
                .tracking(0.8)
                .foregroundStyle(theme.textMuted)
                .padding(.leading, 4)
            VStack(spacing: 2) {
                content()
            }
            .padding(4)
            .background(
                RoundedRectangle(cornerRadius: 18, style: .continuous)
                    .fill(theme.isDark ? Color.white.opacity(0.04) : Color(hex: "0B1424").opacity(0.035))
            )
        }
    }

    private func iconCircle(_ systemImage: String, tint: Color? = nil) -> some View {
        Image(systemName: systemImage)
            .font(.muse(16, weight: .medium))
            .foregroundStyle(tint ?? theme.textPrimary)
            .frame(width: 44, height: 44)
            .background(Circle().fill(theme.isDark ? Color.white.opacity(0.08) : Color.white))
            .overlay(Circle().strokeBorder(theme.cardStroke, lineWidth: theme.isDark ? 1 : 0))
            .shadow(color: .black.opacity(theme.isDark ? 0 : 0.04), radius: 3, y: 1)
    }

    private func labels(_ title: String, _ subtitle: String?) -> some View {
        VStack(alignment: .leading, spacing: 3) {
            Text(title)
                .font(.muse(14.5, weight: .semibold))
                .foregroundStyle(theme.textPrimary)
            if let subtitle {
                Text(subtitle)
                    .font(.muse(12.5))
                    .foregroundStyle(theme.textSecondary)
                    .fixedSize(horizontal: false, vertical: true)
            }
        }
    }

    private func row(_ systemImage: String, _ title: String, _ subtitle: String?, action: @escaping () -> Void) -> some View {
        SettingsRow(theme: theme, action: action) {
            HStack(spacing: 14) {
                iconCircle(systemImage)
                labels(title, subtitle)
                Spacer(minLength: 8)
                Image(systemName: "arrow.right")
                    .font(.muse(14, weight: .semibold))
                    .foregroundStyle(theme.textPrimary)
            }
        }
    }

    private func destructiveRow(
        _ systemImage: String,
        _ title: String,
        _ subtitle: String,
        button: String,
        disabled: Bool,
        action: @escaping () -> Void
    ) -> some View {
        HStack(spacing: 14) {
            iconCircle(systemImage)
            labels(title, subtitle)
            Spacer(minLength: 8)
            Button(action: action) {
                Text(button)
                    .font(.muse(13, weight: .semibold))
                    .foregroundStyle(.white)
                    .padding(.horizontal, 18)
                    .frame(height: 34)
                    .background(Capsule(style: .continuous).fill(danger))
            }
            .buttonStyle(.plain)
            .disabled(disabled)
            .opacity(disabled ? 0.45 : 1)
            .help(disabled ? "There are no chats to clear" : "Delete all chats")
        }
        .padding(.horizontal, 10)
        .padding(.vertical, 10)
    }
}

/// A full-width row with a hover wash.
private struct SettingsRow<Content: View>: View {
    var theme: MuseTheme
    var action: () -> Void
    @ViewBuilder var content: () -> Content

    @State private var hovering = false

    var body: some View {
        Button(action: action) {
            content()
                .padding(.horizontal, 10)
                .padding(.vertical, 10)
                .background(
                    RoundedRectangle(cornerRadius: 14, style: .continuous)
                        .fill(hovering ? theme.rowHover : .clear)
                )
                .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .onHover { value in withAnimation(Motion.hover) { hovering = value } }
    }
}
