//
//  AppLinks.swift
//  MZ-AI-Workspace
//
//  Addresses the Settings sheet opens. Fill these in before shipping —
//  until then each row explains what's missing instead of failing silently.
//

import Foundation

enum AppLinks {
    /// Where Contact Support writes to. Empty opens a new email with the
    /// subject filled in and no recipient.
    static let supportEmail = ""
    static let privacyPolicy: URL? = nil
    static let termsOfService: URL? = nil
    /// The Mac App Store id, for Rate App (e.g. "1234567890").
    static let appStoreID = ""
}
