import PulselingKit
import StoreKit
import SwiftUI

/// Pulseling Plus through the App Store (docs/design/06, 15): StoreKit sells it and the server decides what it unlocks,
/// after checking Apple's signature on every transaction. The phone only passes along what the App Store says it holds.
@MainActor
enum Plus {
    /// One subscription group, yearly first. Both start with a 7-day free trial (an introductory offer in App Store Connect).
    static let products = ["pulseling.plus.yearly", "pulseling.plus.monthly"]
    /// Linked from the sheet (the App Store asks for both): our privacy policy, and Apple's standard terms.
    static let privacy = URL(string: "https://api.pulseling.workers.dev/privacy")!
    static let support = URL(string: "https://api.pulseling.workers.dev/support")!
    static let terms = URL(string: "https://www.apple.com/legal/internet-services/itunes/dev/stdeula/")!

    /// For the life of the app: what it holds now, then every change (renewals, refunds, a purchase on another device).
    static func watch(_ model: AppModel) async {
        await sync(model)
        for await update in Transaction.updates {
            if case .verified(let t) = update { await t.finish() }
            await sync(model)
        }
    }

    static func sync(_ model: AppModel) async {
        var held: [String] = []
        for await result in Transaction.currentEntitlements {
            if case .verified(let t) = result, products.contains(t.productID) { held.append(result.jwsRepresentation) }
        }
        await model.syncPlus(held)
    }
}

/// The App Store's own subscription sheet (prices, the free week, terms and restore are the system's, as review
/// expects), on the journal's paper: the pet, and what Plus adds. Purchases carry the account id, so Apple's server
/// notifications reach the right save.
struct PlusSheet: View {
    @Bindable var model: AppModel
    @Environment(\.dismiss) private var dismiss
    @State private var bought = false

    var body: some View {
        SubscriptionStoreView(productIDs: Plus.products) {
            VStack(spacing: 16) {
                if let v = model.view { LivePet(look: .init(v.display), size: 120, moves: v.moves) }
                Text(verbatim: "Pulseling Plus").font(PixelFont.font(28))
                VStack(alignment: .leading, spacing: 12) {
                    Label("想聊多久聊多久", systemImage: "bubble.left.and.text.bubble.right.fill")
                    Label("每周一封亲手写的信", systemImage: "envelope.fill")
                    Label("每月一份它写的月报", systemImage: "calendar")
                    Label("一年的故事", systemImage: "book.closed.fill")
                    Label("全部历史和趋势", systemImage: "chart.line.uptrend.xyaxis")
                    Label("每月一张冻结卡", systemImage: "snowflake")
                    Label("每月一件新家具", systemImage: "sofa.fill")
                }
                .font(.headline)
                .padding(14)
                .paperCard(padding: 0)
            }
            .foregroundStyle(Paper.ink)
            .padding(.top, 24)
            .padding(.horizontal, 20)
        }
        .subscriptionStoreButtonLabel(.multiline)
        .storeButton(.visible, for: .restorePurchases)
        .storeButton(.visible, for: .policies)
        .subscriptionStorePolicyDestination(url: Plus.privacy, for: .privacyPolicy)
        .subscriptionStorePolicyDestination(url: Plus.terms, for: .termsOfService)
        .containerBackground(for: .subscriptionStore) { PaperPage() }
        .inAppPurchaseOptions { _ in
            guard let id = model.account?.userId.flatMap(UUID.init(uuidString:)) else { return [] }
            return [.appAccountToken(id)]
        }
        // Paper and ink: the sheet itself stays light even when the phone is dark (the store's own controls and the
        // sheet behind them follow the presentation's scheme, not this view's environment).
        .presentationBackground { PaperPage() }
        .preferredColorScheme(.light)
        .environment(\.colorScheme, .light)
        .tint(Color(red: 0.55, green: 0.27, blue: 0.16))
        .onInAppPurchaseCompletion { _, result in
            guard case .success(.success(let verified)) = result else { return }
            if case .verified(let t) = verified {
                bought = true
                Analytics.event("plus_bought", ["product": t.productID])
                await t.finish()
            }
            await Plus.sync(model)
            if model.account?.plus == true { dismiss() }
        }
        .sensoryFeedback(.success, trigger: model.account?.plus) { old, new in old != true && new == true }
        .onChange(of: model.account?.plus) { old, new in
            if old != true && new == true { Sound.star.play(volume: 0.5) }
        }
        .onAppear { Analytics.event("plus_shown") }
        .onDisappear { if !bought { Analytics.event("plus_closed") } }
    }
}
