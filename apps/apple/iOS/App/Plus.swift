import PulselingKit
import StoreKit
import SwiftUI

/// Pulseling Plus through the App Store (docs/design/06, 15): StoreKit sells it and the server decides what it unlocks,
/// after checking Apple's signature on every transaction. The phone only passes along what the App Store says it holds.
@MainActor
enum Plus {
    /// One subscription group, yearly first. Both start with a 7-day free trial (an introductory offer in App Store Connect).
    static let products = ["pulseling.plus.yearly", "pulseling.plus.monthly"]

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

/// The App Store's own subscription sheet, under the pet and what Plus adds. Restore is on it too.
struct PlusSheet: View {
    @Bindable var model: AppModel
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        SubscriptionStoreView(productIDs: Plus.products) {
            VStack(spacing: 18) {
                if let v = model.view { PetFigure(look: .init(v.display), size: 120) }
                Text(verbatim: "Pulseling Plus").font(.largeTitle.weight(.bold))
                VStack(alignment: .leading, spacing: 12) {
                    Label("它会开口说话", systemImage: "bubble.left.and.text.bubble.right.fill")
                    Label("每周一封亲手写的信", systemImage: "envelope.fill")
                    Label("全部历史和趋势", systemImage: "chart.line.uptrend.xyaxis")
                }
                .font(.headline)
                .foregroundStyle(Palette.ink)
            }
            .padding(.top, 24)
            .padding(.horizontal, 20)
        }
        .subscriptionStoreButtonLabel(.multiline)
        .storeButton(.visible, for: .restorePurchases)
        .tint(Palette.accent)
        .onInAppPurchaseCompletion { _, result in
            guard case .success(.success(let verified)) = result else { return }
            if case .verified(let t) = verified { await t.finish() }
            await Plus.sync(model)
            if model.account?.plus == true { dismiss() }
        }
        .sensoryFeedback(.success, trigger: model.account?.plus) { old, new in old != true && new == true }
    }
}
