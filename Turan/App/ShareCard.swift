import UIKit

/// «Поделиться достижением»: картинка 1080×1350 и текст со ссылкой на сайт.
@MainActor enum ShareCard {
    static func share(_ background: UIImage, _ headline: String, _ caption: String, _ art: UIImage) {
        guard let vc = AdManager.topVC() else { return }
        let picture = draw(background, headline, caption, art)
        let a = UIActivityViewController(activityItems: [picture, "\(S.TITLE): \(headline)\n\(App.SITE)"], applicationActivities: nil)
        a.popoverPresentationController?.sourceView = vc.view
        vc.present(a, animated: true)
    }
    static func draw(_ background: UIImage, _ headline: String, _ caption: String, _ art: UIImage) -> UIImage {
        let W: CGFloat = 1080, H: CGFloat = 1350, gold = hexc(0xffd879)
        return render(CGSize(width: W, height: H), opaque: true, scale: 1) { g in
            // фон города заполняет карточку целиком, прижат к низу
            let k = max(W / background.size.width, H / background.size.height), w = background.size.width * k, h = background.size.height * k
            background.draw(in: CGRect(x: (W - w) / 2, y: H - h, width: w, height: h))
            g.setFillColor(hexc(0x0b1730, 0.7).cgColor); g.fill([CGRect(x: 0, y: 0, width: W, height: H)])
            g.stroke(rounded(CGRect(x: 24, y: 24, width: W - 48, height: H - 48), 36), gold, 6)
            @discardableResult func text(_ s: String, _ top: CGFloat, _ size: CGFloat, _ color: UIColor, _ bold: Bool) -> CGFloat {
                let p = NSMutableParagraphStyle(); p.alignment = .center
                let at: [NSAttributedString.Key: Any] = [.font: serif(size, bold: bold), .foregroundColor: color, .paragraphStyle: p]
                let r = (s as NSString).boundingRect(with: CGSize(width: W - 120, height: 500), options: .usesLineFragmentOrigin, attributes: at, context: nil)
                (s as NSString).draw(with: CGRect(x: 60, y: top, width: W - 120, height: r.height + 10), options: .usesLineFragmentOrigin, attributes: at, context: nil)
                return r.height
            }
            text(S.TITLE, 70, 68, gold, true)
            let q = 640 / max(art.size.width, art.size.height), aw = art.size.width * q, ah = art.size.height * q
            art.draw(in: CGRect(x: (W - aw) / 2, y: 250 + (640 - ah) / 2, width: aw, height: ah))
            let used = text(headline, 930, 56, .white, true)
            text(caption, 930 + used + 24, 40, .white, false)
            text("ARESTI Labs · arestilabs.com", H - 105, 36, gold, false)
        }
    }
}
