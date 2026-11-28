//
//  ConnectivityBanner.swift
//  MZ-AI-Workspace
//
//  A professional app says when it can't reach the network, rather than
//  failing quietly. This is the one place that reports it.
//

import SwiftUI

struct ConnectivityBanner: View {
    var monitor: NetworkMonitor
    var theme: MuseTheme

    var body: some View {
        HStack(spacing: 10) {
            Image(systemName: Icon.offline)
                .font(.muse(13, weight: .medium))
                .foregroundStyle(Color(hex: "F0796B"))
            Text(monitor.bannerMessage)
                .font(.muse(12.5))
                .foregroundStyle(theme.textPrimary)
            Spacer(minLength: 0)
        }
        .padding(.horizontal, 14)
        .frame(height: 38)
        .background(
            RoundedRectangle(cornerRadius: Metric.controlRadius, style: .continuous)
                .fill(Color(hex: "F0796B").opacity(0.12))
        )
        .overlay(
            RoundedRectangle(cornerRadius: Metric.controlRadius, style: .continuous)
                .strokeBorder(Color(hex: "F0796B").opacity(0.3), lineWidth: 1)
        )
        .padding(.horizontal, 22)
        .padding(.top, 10)
        .transition(.move(edge: .top).combined(with: .opacity))
    }
}

struct ToastView: View {
    var toast: Toast
    var theme: MuseTheme

    var body: some View {
        HStack(spacing: 9) {
            Image(systemName: toast.systemImage)
                .font(.muse(13, weight: .semibold))
                .foregroundStyle(theme.accent)
            Text(toast.message)
                .font(.muse(13, weight: .medium))
                .foregroundStyle(theme.textPrimary)
        }
        .padding(.horizontal, 16)
        .frame(height: 42)
        .glassPopover(theme, radius: 14)
        .transition(.move(edge: .bottom).combined(with: .opacity))
    }
}
