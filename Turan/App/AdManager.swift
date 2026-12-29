import AppTrackingTransparency
import GoogleMobileAds
import SwiftUI
import UserMessagingPlatform

/// free — награда выдаётся сразу (Premium или реклама выключена); ready — ролик готов; loading — ещё нет.
enum RewardState { case free, ready, loading }

/// AdMob: баннер на картах и поле, реклама между городами, ролик за +60 с или жизнь. Сборка TestFlight та же, что для App Store: на свои объявления не нажимать.
@MainActor enum AdManager {
    static let ADS_ENABLED = true
    /// Куплен Premium: без баннера и рекламы между городами, награды без просмотра.
    static var premium = false
    #if DEBUG
    // официальные тестовые блоки Google
    static let BANNER = "ca-app-pub-3940256099942544/2435281174"
    private static let INTERSTITIAL = "ca-app-pub-3940256099942544/4411468910", REWARDED = "ca-app-pub-3940256099942544/1712485313"
    #else
    static let BANNER = "ca-app-pub-9638598348702189/1755423303"
    private static let INTERSTITIAL = "ca-app-pub-9638598348702189/1176216684", REWARDED = "ca-app-pub-9638598348702189/9053184195"
    #endif
    private(set) static var started = false
    private static weak var app: App?
    private static var asked = false, showing = false, inter: InterstitialAd?, rewarded: RewardedAd?, delegate = FullScreen()
    static var showsBanner: Bool { ADS_ENABLED && started && !premium }
    static var rewardState: RewardState { premium || !ADS_ENABLED ? .free : rewarded != nil ? .ready : .loading }

    static func topVC() -> UIViewController? {
        var vc = UIApplication.shared.connectedScenes.compactMap { $0 as? UIWindowScene }.flatMap { $0.windows }.first { $0.isKeyWindow }?.rootViewController
        while let p = vc?.presentedViewController { vc = p }
        return vc
    }
    /// Согласие (UMP: ЕЭЗ, Великобритания, Швейцария), затем вопрос Apple об отслеживании, затем SDK
    static func start(_ app: App) {
        if !ADS_ENABLED || premium || asked || Shots.active { return }
        asked = true; self.app = app
        Task { @MainActor in
            do { try await ConsentInformation.shared.requestConsentInfoUpdate(with: RequestParameters()); if let vc = topVC() { try await ConsentForm.loadAndPresentIfRequired(from: vc) } } catch {}
            if ATTrackingManager.trackingAuthorizationStatus == .notDetermined { _ = await ATTrackingManager.requestTrackingAuthorization() }
            if !ConsentInformation.shared.canRequestAds || started { asked = started; return } // нет ответа о согласии (нет сети): спросим, когда игрок вернётся
            started = true; _ = await MobileAds.shared.start(); loadInter(); loadRewarded(); app.changed()
        }
    }
    private static var tries = [0, 0], loading = [false, false]
    private static func loadInter() {
        if loading[0] || inter != nil { return }
        loading[0] = true
        InterstitialAd.load(with: INTERSTITIAL, request: Request()) { ad, _ in Task { @MainActor in loading[0] = false; inter = ad; again(0, ad != nil, loadInter) } }
    }
    private static func loadRewarded() {
        if loading[1] || rewarded != nil { return }
        loading[1] = true
        RewardedAd.load(with: REWARDED, request: Request()) { ad, _ in Task { @MainActor in loading[1] = false; rewarded = ad; app?.changed(); again(1, ad != nil, loadRewarded) } }
    }
    /// Показать нечего: пробуем позже, всё реже (1, 2, 4, 8, 16 минут)
    private static func again(_ i: Int, _ ok: Bool, _ load: @escaping @MainActor () -> Void) {
        if ok { tries[i] = 0; return }
        if tries[i] >= 5 { return }
        let wait = 60 * pow(2, Double(tries[i])); tries[i] += 1
        DispatchQueue.main.asyncAfter(deadline: .now() + wait) { if !premium { load() } }
    }
    /// Открыто окно, где предлагают ролик, а он не загружен: ещё одна попытка.
    static func wantReward() { if started && !premium { loadRewarded() } }

    /// Реклама между городами; then вызывается всегда — после закрытия или сразу, если показывать нечего.
    static func between(_ then: @escaping () -> Void) {
        if showing { return }
        guard showsBanner, let ad = inter, let vc = topVC() else { if showsBanner { loadInter() }; then(); return }
        inter = nil; showing = true
        delegate.closed = { showing = false; loadInter(); then() }
        ad.fullScreenContentDelegate = delegate; ad.present(from: vc)
    }
    /// grant вызывается, только если награда заслужена (или положена без просмотра).
    static func reward(_ grant: @escaping () -> Void) {
        if showing { return }
        if rewardState == .free { grant(); return }
        guard let ad = rewarded, let vc = topVC() else { wantReward(); return }
        var ok = false
        rewarded = nil; showing = true
        delegate.closed = { showing = false; loadRewarded(); if ok { grant() } }
        ad.fullScreenContentDelegate = delegate; ad.present(from: vc) { ok = true }
    }
    /// Форма «настройки приватности» — изменить решение о персональной рекламе
    static var privacyRequired: Bool { ADS_ENABLED && ConsentInformation.shared.privacyOptionsRequirementStatus == .required }
    static func showPrivacy() { if let vc = topVC() { Task { @MainActor in try? await ConsentForm.presentPrivacyOptionsForm(from: vc) } } }
}
private final class FullScreen: NSObject, FullScreenContentDelegate {
    var closed: () -> Void = {}
    func adDidDismissFullScreenContent(_ ad: FullScreenPresentingAd) { closed() }
    func ad(_ ad: FullScreenPresentingAd, didFailToPresentFullScreenContentWithError error: Error) { closed() }
}
/// Баннер внизу карт и поля. Место держится, пока объявление грузится (кнопки не прыгают под пальцем), и отдаётся, если показывать нечего.
struct AdBanner: View {
    @State private var none = false
    var body: some View { if !none { Banner { none = true }.frame(width: 320, height: 50).frame(maxWidth: .infinity).padding(.top, 6) } }
    private struct Banner: UIViewRepresentable {
        let failed: () -> Void
        func makeCoordinator() -> Watch { Watch(failed) }
        func makeUIView(context: Context) -> BannerView { let v = BannerView(adSize: AdSizeBanner); v.adUnitID = AdManager.BANNER; v.rootViewController = AdManager.topVC(); v.delegate = context.coordinator; v.load(Request()); return v }
        func updateUIView(_ v: BannerView, context: Context) {}
    }
    private final class Watch: NSObject, BannerViewDelegate {
        let failed: () -> Void; private var shown = false
        init(_ f: @escaping () -> Void) { failed = f }
        func bannerViewDidReceiveAd(_ bannerView: BannerView) { shown = true }
        func bannerView(_ bannerView: BannerView, didFailToReceiveAdWithError error: Error) { if !shown { failed() } }
    }
}
