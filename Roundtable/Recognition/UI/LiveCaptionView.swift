#if os(iOS)
import UIKit

final class LiveCaptionView: UILabel {
    private var source = CaptionSource.unidentified
    private var words = ""
    private var expiry: Task<Void, Never>?

    init() {
        super.init(frame: .zero)
        isHidden = true
        backgroundColor = UIColor.black.withAlphaComponent(0.9)
        textColor = .white
        font = .preferredFont(forTextStyle: .title3)
        adjustsFontForContentSizeCategory = true
        numberOfLines = 4
        lineBreakMode = .byTruncatingHead
        textAlignment = .center
        layer.cornerRadius = 12
        clipsToBounds = true
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) { nil }

    func show(_ text: String?, source: CaptionSource = .unidentified, temporary: Bool = false) {
        expiry?.cancel()
        words = text ?? ""
        self.source = source
        isHidden = words.isEmpty
        superview?.setNeedsLayout()
        guard temporary else { return }
        expiry = Task { [weak self] in
            try? await Task.sleep(for: .seconds(4))
            if !Task.isCancelled { self?.isHidden = true }
        }
    }

    func place(in area: CGRect, faces: [UUID: (number: Int, rect: CGRect)]) {
        guard !isHidden, area.width > 0, area.height > 0 else { return }
        let anchor: (number: Int, rect: CGRect)?
        switch source {
        case .confirmed(let id), .probable(let id): anchor = faces[id]
        case .unidentified: anchor = nil
        }
        if let anchor {
            let prefix = source.isProbable ? "Likely speaker" : "Speaker"
            text = "\(prefix) \(anchor.number) · \(words)"
        } else {
            text = words
        }
        let width = min(area.width, anchor == nil ? 640 : 380)
        let size = sizeThatFits(CGSize(width: max(1, width - 24), height: .greatestFiniteMagnitude))
        let height = min(area.height, size.height + 16)
        let center = anchor?.rect.midX ?? area.midX
        let top = anchor.map { $0.rect.maxY + 10 } ?? area.maxY
        frame = CGRect(x: min(max(area.minX, center - width / 2), area.maxX - width),
                       y: max(area.minY, min(top, area.maxY - height)), width: width, height: height)
    }

    override func drawText(in rect: CGRect) {
        super.drawText(in: rect.insetBy(dx: 12, dy: 8))
    }
}

private extension CaptionSource {
    var isProbable: Bool {
        if case .probable = self { return true }
        return false
    }
}
#endif
