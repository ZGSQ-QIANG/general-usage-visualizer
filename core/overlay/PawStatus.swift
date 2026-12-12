import AppKit

enum PawStatus {
    static func image(remaining: Double?) -> NSImage {
        let image = NSImage(size: NSSize(width: 18, height: 18), flipped: false) { _ in
            let track = NSBezierPath(ovalIn: NSRect(x: 0.8, y: 0.8, width: 16.4, height: 16.4))
            track.lineWidth = 1.35
            NSColor.black.withAlphaComponent(0.18).setStroke()
            if remaining == nil { track.setLineDash([1.2, 1.5], count: 2, phase: 0) }
            track.stroke()
            NSColor.black.set()
            if let remaining, remaining > 0 {
                if remaining >= 100 {
                    track.stroke()
                } else {
                    let arc = NSBezierPath()
                    arc.lineWidth = track.lineWidth
                    arc.lineCapStyle = .round
                    arc.appendArc(withCenter: NSPoint(x: 9, y: 9), radius: 8.2,
                                  startAngle: 90, endAngle: 90 - 3.6 * remaining, clockwise: true)
                    arc.stroke()
                }
            }
            for side: CGFloat in [-1, 1] {
                for (offset, y, angle) in [(1.55, 11.85, 12.0), (3.8, 9.65, 26.0)] {
                    let toe = NSBezierPath(ovalIn: NSRect(x: -1.18, y: -1.5, width: 2.36, height: 3))
                    var t = AffineTransform()
                    t.translate(x: 9 + side * offset, y: y)
                    t.rotate(byDegrees: -side * angle)
                    toe.transform(using: t)
                    toe.fill()
                }
            }
            let pad = NSBezierPath()
            pad.move(to: NSPoint(x: 9, y: 9.45))
            pad.curve(to: NSPoint(x: 12.25, y: 6.05), controlPoint1: NSPoint(x: 10.3, y: 9.45), controlPoint2: NSPoint(x: 12.25, y: 7.1))
            pad.curve(to: NSPoint(x: 9, y: 5.03), controlPoint1: NSPoint(x: 12.25, y: 3.9), controlPoint2: NSPoint(x: 10.25, y: 5.03))
            pad.curve(to: NSPoint(x: 5.75, y: 6.05), controlPoint1: NSPoint(x: 7.75, y: 5.03), controlPoint2: NSPoint(x: 5.75, y: 3.9))
            pad.curve(to: NSPoint(x: 9, y: 9.45), controlPoint1: NSPoint(x: 5.75, y: 7.1), controlPoint2: NSPoint(x: 7.7, y: 9.45))
            pad.fill()
            return true
        }
        image.isTemplate = true
        return image
    }

    static func display(_ snapshot: QuotaSnapshot, weekly: Bool) -> (remaining: Double?, tip: String) {
        let week = snapshot.short == nil ? snapshot.week != nil : weekly && snapshot.week != nil
        let selected = week ? snapshot.week : snapshot.short
        let formatter = DateFormatter()
        formatter.dateFormat = "M月d日 HH:mm"
        func line(_ label: String, _ quota: Quota?) -> String {
            guard let quota else { return label + "  暂无数据" }
            let reset = quota.reset.map { formatter.string(from: Date(timeIntervalSince1970: $0)) + " 重置" } ?? "重置时间未知"
            return "\(label)  剩余 \(Int((100 - quota.used).rounded()))%  ·  \(reset)"
        }
        let title = selected == nil ? "等待 Codex 额度" : (week ? "进度环 · 每周" : "进度环 · 5 小时")
        return (selected.map { 100 - $0.used }, [title, line("5 小时", snapshot.short), line("每周", snapshot.week)].joined(separator: "\n"))
    }
}
