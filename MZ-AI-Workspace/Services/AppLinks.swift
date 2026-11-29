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
    /// Contact Support opens this page; the email above is only a fallback.
    static let contactUs: URL? = URL(string: "https://sites.google.com/view/mz-contact/contactus")
    static let privacyPolicy: URL? = URL(string: "https://sites.google.com/view/mz-ai/privacy")
    static let termsOfService: URL? = URL(string: "https://sites.google.com/view/mzaiwork/terms")
    /// The Mac App Store id, for Rate App (e.g. "1234567890").
    static let appStoreID = "6840293088"
}
