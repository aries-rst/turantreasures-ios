import Foundation
import StoreKit

/// Разовая покупка Premium: без баннера и рекламы между городами, +60 с и жизнь без просмотра роликов.
@MainActor final class Premium {
    static let PRODUCT = "com.ariesrst.turantreasures.app.premium"
    private unowned let app: App
    private(set) var owned: Bool, price: String?
    private var product: Product?
    /// Покупка или восстановление идёт: окно Apple открывается через пару секунд, лишние нажатия поставили бы в очередь ещё одно
    private(set) var busy = false
    init(_ app: App) { self.app = app; owned = UserDefaults.standard.bool(forKey: "premium"); AdManager.premium = owned }

    func start() {
        Task { @MainActor in
            await load(); await check(false)
            for await r in Transaction.updates { if case .verified(let x) = r, x.productID == Premium.PRODUCT { apply(x.revocationDate == nil); await x.finish() } }
        }
    }
    /// Окно Premium открыто, а цены ещё нет: спросить магазин снова
    func refresh() { if product == nil { Task { @MainActor in await load() } } }
    private func load() async { if let p = try? await Product.products(for: [Premium.PRODUCT]).first { product = p; price = p.displayPrice; app.changed() } }
    private func check(_ manual: Bool) async {
        var own = false
        for await r in Transaction.currentEntitlements { if case .verified(let x) = r, x.productID == Premium.PRODUCT, x.revocationDate == nil { own = true } }
        apply(own)
        if manual { app.toast(own ? S.PREMIUM_ACTIVE : S.NOT_BOUGHT) }
    }
    func restore() {
        if busy { return }
        busy = true; app.changed()
        Task { @MainActor in try? await AppStore.sync(); await check(true); busy = false; app.changed() }
    }
    func buy() {
        if busy || owned { return }
        busy = true; app.changed()
        Task { @MainActor in
            defer { busy = false; app.changed() }
            if product == nil { await load() }
            guard let p = product else { app.toast(S.STORE_WAIT); return }
            do {
                switch try await p.purchase() {
                case .success(.verified(let x)): apply(true); await x.finish(); app.audio.play(.artifact)
                case .pending: app.toast(S.PENDING)
                default: break
                }
            } catch { app.toast(S.STORE_WAIT) }
        }
    }
    private func apply(_ v: Bool) {
        if owned == v { return }
        owned = v; AdManager.premium = v; UserDefaults.standard.set(v, forKey: "premium"); app.changed()
    }
}
