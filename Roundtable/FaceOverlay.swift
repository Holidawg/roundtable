#if os(iOS)
import UIKit

final class FaceOverlay: UIView {
    private var faces: [SpeakerFace] = []
    private var imageSize = CGSize.zero
    private var markers: [Int: FaceMarker] = [:]

    func clear() {
        display([], imageSize: .zero)
    }

    func display(_ faces: [SpeakerFace], imageSize: CGSize) {
        self.faces = faces
        self.imageSize = imageSize
        let visible = Set(faces.map(\.number))
        for number in markers.keys where !visible.contains(number) {
            markers.removeValue(forKey: number)?.removeFromSuperview()
        }
        for face in faces where markers[face.number] == nil {
            let marker = FaceMarker()
            marker.configure()
            addSubview(marker)
            markers[face.number] = marker
        }
        setNeedsLayout()
    }

    override func layoutSubviews() {
        super.layoutSubviews()
        guard imageSize.width > 0, imageSize.height > 0 else { return }

        // Match resizeAspectFill, including the part cropped outside the preview.
        let scale = max(bounds.width / imageSize.width, bounds.height / imageSize.height)
        let width = imageSize.width * scale
        let height = imageSize.height * scale
        for face in faces {
            let box = face.box
            let rect = CGRect(
                x: (bounds.width - width) / 2 + box.minX * width,
                y: (bounds.height - height) / 2 + (1 - box.maxY) * height,
                width: box.width * width,
                height: box.height * height
            )
            markers[face.number]?.place(face, in: rect, visible: bounds.inset(by: safeAreaInsets))
        }
    }
}

private final class FaceMarker: UIView {
    private let dots = CAShapeLayer()
    private let label = UILabel()

    func configure() {
        dots.fillColor = UIColor.cyan.cgColor
        dots.strokeColor = UIColor.black.cgColor
        dots.lineWidth = 0.75
        dots.actions = ["path": NSNull()]
        layer.addSublayer(dots)
        layer.borderWidth = 3
        layer.borderColor = UIColor.systemYellow.cgColor
        layer.cornerRadius = 8
        label.numberOfLines = 2
        label.adjustsFontSizeToFitWidth = true
        label.font = .preferredFont(forTextStyle: .headline)
        label.adjustsFontForContentSizeCategory = true
        label.textAlignment = .center
        label.textColor = .black
        label.backgroundColor = .systemYellow
        label.layer.cornerRadius = 5
        label.clipsToBounds = true
        addSubview(label)
    }

    func place(_ face: SpeakerFace, in rect: CGRect, visible: CGRect) {
        frame = rect
        isHidden = !rect.intersects(visible)
        let path = UIBezierPath()
        for point in face.lips.outer + face.lips.inner {
            let x = point.x * rect.width
            let y = (1 - point.y) * rect.height
            path.append(UIBezierPath(ovalIn: CGRect(x: x - 2, y: y - 2, width: 4, height: 4)))
        }
        dots.path = path.cgPath

        let status: String = switch face.state {
        case .unavailable: "Lips unclear"
        case .sampling: "Measuring…"
        case .still: "Still"
        case .open: "Mouth open"
        case .likelySpeaking: "Likely speaking"
        }
        let ratio = face.lips.ratio.map { String(format: "%.2f", Double($0)) } ?? "—"
        label.text = "Speaker \(face.number) · MAR \(ratio)\n\(status)"
        let color: UIColor = face.state == .likelySpeaking ? .systemGreen : .systemYellow
        label.backgroundColor = color
        layer.borderColor = color.cgColor
        let size = label.intrinsicContentSize
        let width = min(size.width + 16, max(0, visible.width))
        let height = size.height + 8
        let x = max(visible.minX, min(rect.midX - width / 2, visible.maxX - width))
        let y = max(visible.minY, rect.minY - height)
        label.frame = CGRect(x: x - rect.minX, y: y - rect.minY, width: width, height: height)
    }
}
#endif
