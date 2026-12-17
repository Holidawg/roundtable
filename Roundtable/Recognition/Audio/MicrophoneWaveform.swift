#if os(iOS)
import UIKit

final class MicrophoneWaveform: UIView {
    private var peaks: [MicrophonePeak] = []
    private let duration = 2.0
    private let level = UILabel()
    private var lastReading = -Double.infinity

    init() {
        super.init(frame: .zero)
        backgroundColor = UIColor.black.withAlphaComponent(0.82)
        isOpaque = false
        layer.cornerRadius = 14
        clipsToBounds = true
        contentMode = .redraw
        level.font = .monospacedDigitSystemFont(ofSize: 16, weight: .semibold)
        level.textColor = .white
        level.textAlignment = .center
        level.numberOfLines = 2
        level.adjustsFontSizeToFitWidth = true
        addSubview(level)
        reset()
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) { nil }

    override func layoutSubviews() {
        super.layoutSubviews()
        level.frame = CGRect(x: bounds.width - 126, y: 0, width: 120, height: bounds.height)
    }

    func reset() {
        peaks.removeAll()
        lastReading = -.infinity
        level.text = "Mic\nUnavailable"
        setNeedsDisplay()
    }

    func append(_ peak: MicrophonePeak) {
        if let last = peaks.last, peak.time < last.time { reset() }
        peaks.removeAll { peak.time - $0.time > duration }
        peaks.append(peak)
        // Keep the number readable while drawing every incoming buffer.
        if peak.time - lastReading >= 0.1, let value = peak.decibels {
            level.text = String(format: "Mic\n%.1f dBFS", value)
            lastReading = peak.time
        }
        setNeedsDisplay()
    }

    override func draw(_ rect: CGRect) {
        guard let newest = peaks.last, let context = UIGraphicsGetCurrentContext() else { return }
        let plot = bounds.inset(by: UIEdgeInsets(top: 8, left: 12, bottom: 8, right: 132))
        guard plot.width > 0 else { return }
        context.clip(to: plot)
        context.setStrokeColor(UIColor.white.withAlphaComponent(0.5).cgColor)
        context.move(to: CGPoint(x: plot.minX, y: plot.midY))
        context.addLine(to: CGPoint(x: plot.maxX, y: plot.midY))
        context.strokePath()

        // Compress amplitude for visibility without smoothing or delaying the waveform.
        func y(_ sample: Float) -> CGFloat {
            let magnitude = sqrt(CGFloat(abs(sample))) * plot.height / 2
            return plot.midY + (sample < 0 ? magnitude : -magnitude)
        }
        context.setStrokeColor(UIColor.systemMint.cgColor)
        context.setLineWidth(2)
        for peak in peaks {
            let x = plot.maxX - plot.width * (newest.time - peak.time) / duration
            context.move(to: CGPoint(x: x, y: y(peak.low)))
            context.addLine(to: CGPoint(x: x, y: y(peak.high)))
        }
        context.strokePath()
    }
}
#endif
