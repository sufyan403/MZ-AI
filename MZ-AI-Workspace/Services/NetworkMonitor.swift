//
//  NetworkMonitor.swift
//  MZ-AI-Workspace
//
//  Live connectivity. The app never pretends to be online: the header shows
//  the state, the composer refuses to send while offline and queues instead.
//
//  Note: path monitoring needs no entitlement. If you later point the
//  assistant at a real API, switch on "Outgoing Connections (Client)"
//  in Signing & Capabilities.
//

import Foundation
import Network
import Observation
import os

@MainActor
@Observable
final class NetworkMonitor {

    enum Status: Equatable {
        case online
        case offline

        var isReachable: Bool { self != .offline }
    }

    private(set) var status: Status = .online
    private(set) var interface: String = "Wi-Fi"
    private(set) var isExpensive = false
    private(set) var lastChange: Date = .now

    private let monitor = NWPathMonitor()
    private let queue = DispatchQueue(label: "co.mz.ai.network-monitor")
    private let log = Logger(subsystem: "co.mz.ai.workspace", category: "network")

    init() {
        monitor.pathUpdateHandler = { [weak self] path in
            // Reduce the path to plain values before hopping to the main actor.
            let satisfied = path.status == .satisfied
            let constrained = path.isConstrained
            let expensive = path.isExpensive
            let name = Self.interfaceName(for: path)

            Task { @MainActor [weak self] in
                self?.apply(satisfied: satisfied, constrained: constrained, expensive: expensive, interface: name)
            }
        }
        monitor.start(queue: queue)
    }

    deinit {
        monitor.cancel()
    }

    private func apply(satisfied: Bool, constrained: Bool, expensive: Bool, interface: String) {
        // Low Data Mode still counts as online — the app doesn't call it out.
        let next: Status = satisfied ? .online : .offline
        self.interface = interface
        self.isExpensive = expensive
        guard next != status else { return }
        status = next
        lastChange = .now
        log.info("Connectivity changed to \(String(describing: next), privacy: .public) over \(interface, privacy: .public)")
    }

    private nonisolated static func interfaceName(for path: NWPath) -> String {
        if path.usesInterfaceType(.wifi) { return "Wi-Fi" }
        if path.usesInterfaceType(.wiredEthernet) { return "Ethernet" }
        if path.usesInterfaceType(.cellular) { return "Cellular" }
        if path.usesInterfaceType(.other) { return "VPN" }
        return "Network"
    }

    var bannerMessage: String {
        switch status {
        case .online: "Connected over \(interface)"
        case .offline: "You're offline. Anything you send is queued and goes out when you reconnect."
        }
    }
}
