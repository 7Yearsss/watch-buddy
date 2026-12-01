import Foundation
import MultipeerConnectivity
import Observation

/// Players nearby with the app open on 加好友 (MultipeerConnectivity over Wi‑Fi / Bluetooth, no server): each phone
/// advertises its friend code and pet look in the discovery info and browses for the others. Nothing else is shared
/// and no connection is made; adding still goes through the code.
@MainActor
@Observable
final class NearbyPlayers: NSObject {
    struct Player: Identifiable, Equatable {
        let id: String // the friend code
        let name: String
        let starter: String
        let stage: String
        let variant: String?
    }

    private(set) var players: [Player] = []

    private static let service = "pulseling-fr"
    @ObservationIgnored private var advertiser: MCNearbyServiceAdvertiser?
    @ObservationIgnored private var browser: MCNearbyServiceBrowser?
    /// Peer display name → code, so a lost peer can be removed.
    @ObservationIgnored private var byPeer: [String: String] = [:]

    func start(me: Player) {
        stop()
        let peer = MCPeerID(displayName: String(UUID().uuidString.prefix(8)))
        var info = ["c": me.id, "n": String(me.name.prefix(12)), "s": me.starter, "g": me.stage]
        if let v = me.variant { info["v"] = v }
        let advertiser = MCNearbyServiceAdvertiser(peer: peer, discoveryInfo: info, serviceType: Self.service)
        advertiser.delegate = self
        advertiser.startAdvertisingPeer()
        let browser = MCNearbyServiceBrowser(peer: peer, serviceType: Self.service)
        browser.delegate = self
        browser.startBrowsingForPeers()
        self.advertiser = advertiser
        self.browser = browser
    }

    func stop() {
        advertiser?.stopAdvertisingPeer()
        browser?.stopBrowsingForPeers()
        advertiser = nil
        browser = nil
        byPeer = [:]
        players = []
    }

    /// Screenshots and previews: one pet nearby.
    func demo(_ player: Player) { players = [player] }

    fileprivate func found(peer: String, info: [String: String]) {
        guard let code = info["c"], let starter = info["s"], let stage = info["g"] else { return }
        byPeer[peer] = code
        let player = Player(id: code, name: info["n"] ?? "", starter: starter, stage: stage, variant: info["v"])
        players.removeAll { $0.id == code }
        players.append(player)
    }

    fileprivate func lost(peer: String) {
        guard let code = byPeer.removeValue(forKey: peer) else { return }
        players.removeAll { $0.id == code }
    }
}

extension NearbyPlayers: MCNearbyServiceBrowserDelegate, MCNearbyServiceAdvertiserDelegate {
    nonisolated func browser(_ browser: MCNearbyServiceBrowser, foundPeer peerID: MCPeerID, withDiscoveryInfo info: [String: String]?) {
        let name = peerID.displayName
        let info = info ?? [:]
        Task { @MainActor in self.found(peer: name, info: info) }
    }

    nonisolated func browser(_ browser: MCNearbyServiceBrowser, lostPeer peerID: MCPeerID) {
        let name = peerID.displayName
        Task { @MainActor in self.lost(peer: name) }
    }

    nonisolated func browser(_ browser: MCNearbyServiceBrowser, didNotStartBrowsingForPeers error: any Error) {}

    /// Nobody connects: the discovery info is all that's needed.
    nonisolated func advertiser(_ advertiser: MCNearbyServiceAdvertiser, didReceiveInvitationFromPeer peerID: MCPeerID, withContext context: Data?, invitationHandler: @escaping (Bool, MCSession?) -> Void) {
        invitationHandler(false, nil)
    }
}
