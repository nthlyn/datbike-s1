import UIKit

/// Vẽ ghim trạm và ghim gộp, theo hình trong docs/mau_giao_dien.html.
@MainActor
enum PinArt {
    static let canvas = CGSize(width: 48, height: 52)
    /// Từ tâm hình tới mũi ghim, để mũi ghim chỉ đúng tọa độ.
    static let tipOffset: CGFloat = 18

    private static var cache: [String: UIImage] = [:]

    static func pin(_ kind: StationKind, selected: Bool) -> UIImage {
        cached("\(kind.rawValue)-\(selected)") { context in
            drawPin(
                in: context, selected: selected, colors: kind.colors,
                icon: UIImage(named: kind.iconName), iconSize: CGSize(width: 17, height: 17))
        }
    }

    /// Địa chỉ vừa tìm được: cùng dáng ghim, màu xanh dương của tab Bản đồ, không lẫn với trạm sạc.
    static let place: UIImage = UIGraphicsImageRenderer(size: canvas).image { renderer in
        drawPin(
            in: renderer.cgContext, selected: true, colors: (0xa8d8ff, 0x58b4ff, 0x1467b8),
            icon: UIImage(systemName: "flag.fill"), iconSize: CGSize(width: 14, height: 15))
    }

    /// Chỗ xe đang đỗ: vòng tròn cam, nằm đúng tâm chứ không có mũi như ghim.
    static let bike: UIImage = UIGraphicsImageRenderer(size: CGSize(width: 46, height: 46)).image { renderer in
        let circle = UIBezierPath(
            arcCenter: CGPoint(x: 23, y: 23), radius: 17.2, startAngle: 0, endAngle: 2 * .pi, clockwise: true)
        drawShadow(of: circle, in: renderer.cgContext)
        UIColor(hex: 0xff9f55).setFill()
        circle.fill()
        UIColor.white.setStroke()
        circle.lineWidth = 2.5
        circle.stroke()
        UIImage(named: "icon-xe-may")?
            .withTintColor(UIColor(hex: 0x241203), renderingMode: .alwaysOriginal)
            .draw(in: CGRect(x: 13, y: 13, width: 20, height: 20))
    }

    /// Hai đầu của một chuyến đã đi.
    static let startFlag = flag(0x33b069)
    static let endFlag = flag(0xe5484d)

    private static func flag(_ color: UInt32) -> UIImage {
        let side: CGFloat = 34
        return UIGraphicsImageRenderer(size: CGSize(width: side, height: side)).image { renderer in
            let circle = UIBezierPath(
                arcCenter: CGPoint(x: side / 2, y: side / 2), radius: 11.5, startAngle: 0, endAngle: 2 * .pi, clockwise: true)
            drawShadow(of: circle, in: renderer.cgContext)
            UIColor(hex: color).setFill()
            circle.fill()
            UIColor.white.setStroke()
            circle.lineWidth = 2
            circle.stroke()
            UIImage(systemName: "flag.fill")?
                .withTintColor(.white, renderingMode: .alwaysOriginal)
                .draw(in: CGRect(x: side / 2 - 5, y: side / 2 - 5.5, width: 10.5, height: 11))
        }
    }

    private static func drawPin(
        in context: CGContext, selected: Bool, colors: (light: UInt32, main: UInt32, dark: UInt32),
        icon: UIImage?, iconSize: CGSize
    ) {
        let center = CGPoint(x: canvas.width / 2, y: canvas.height / 2)
        let scale: CGFloat = selected ? 1.18 : 1
        context.saveGState()
        // Phóng to quanh mũi ghim, không phải quanh tâm, để mũi không lệch khỏi chỗ.
        context.translateBy(x: center.x, y: center.y + tipOffset)
        context.scaleBy(x: scale, y: scale)
        context.translateBy(x: 0, y: -tipOffset)

        context.saveGState()
        context.rotate(by: -.pi / 4)
        let shape = teardrop(side: 28, tip: 4)
        drawShadow(of: shape, in: context)
        if selected {
            UIColor.white.setFill()
            shape.fill()
        } else {
            context.saveGState()
            shape.addClip()
            drawGradient(from: colors.light, to: colors.main, side: 28, in: context)
            context.restoreGState()
            UIColor.white.withAlphaComponent(0.4).setStroke()
            let inner = teardrop(side: 26.5, tip: 3.4)
            inner.lineWidth = 1.5
            inner.stroke()
        }
        context.restoreGState()

        icon?
            .withTintColor(UIColor(hex: selected ? colors.dark : 0x0b0f14), renderingMode: .alwaysOriginal)
            .draw(in: CGRect(
                x: -iconSize.width / 2, y: -iconSize.height / 2, width: iconSize.width, height: iconSize.height))
        context.restoreGState()
    }

    static func cluster(_ group: StationGroup) -> UIImage {
        let counts = group.kindCounts
        let key = counts.map { "\($0.kind.rawValue)\($0.count)" }.joined(separator: "-")
        return cached("gop-\(key)") { context in
            let center = CGPoint(x: canvas.width / 2, y: canvas.height / 2)
            let circle = UIBezierPath(arcCenter: center, radius: 13.5, startAngle: 0, endAngle: 2 * .pi, clockwise: true)
            drawShadow(of: circle, in: context)

            var start = -CGFloat.pi / 2
            for (kind, count) in counts {
                let end = start + 2 * .pi * CGFloat(count) / CGFloat(group.stations.count)
                let slice = UIBezierPath()
                slice.move(to: center)
                slice.addArc(withCenter: center, radius: 13.5, startAngle: start, endAngle: end, clockwise: true)
                slice.close()
                UIColor(hex: kind.colors.main).setFill()
                slice.fill()
                start = end
            }
            UIColor(hex: 0x0e1b15).setFill()
            UIBezierPath(arcCenter: center, radius: 10.7, startAngle: 0, endAngle: 2 * .pi, clockwise: true).fill()

            let text = NSAttributedString(string: "\(group.stations.count)", attributes: [
                .font: UIFont.systemFont(ofSize: 14, weight: .semibold),
                .foregroundColor: UIColor(hex: 0xeaf6ee),
            ])
            let size = text.size()
            text.draw(at: CGPoint(x: center.x - size.width / 2, y: center.y - size.height / 2))
        }
    }

    private static func cached(_ key: String, draw: (CGContext) -> Void) -> UIImage {
        if let image = cache[key] { return image }
        let image = UIGraphicsImageRenderer(size: canvas).image { draw($0.cgContext) }
        cache[key] = image
        return image
    }

    /// Vuông bo tròn hết cỡ, riêng góc dưới trái nhọn. Xoay 45 độ thì góc đó thành mũi ghim.
    private static func teardrop(side: CGFloat, tip: CGFloat) -> UIBezierPath {
        let r = side / 2
        let path = UIBezierPath()
        path.move(to: CGPoint(x: -r, y: 0))
        path.addArc(withCenter: .zero, radius: r, startAngle: .pi, endAngle: .pi / 2, clockwise: true)
        path.addLine(to: CGPoint(x: -r + tip, y: r))
        path.addArc(
            withCenter: CGPoint(x: -r + tip, y: r - tip), radius: tip,
            startAngle: .pi / 2, endAngle: .pi, clockwise: true)
        path.close()
        return path
    }

    private static func drawShadow(of shape: UIBezierPath, in context: CGContext) {
        context.saveGState()
        context.setShadow(offset: CGSize(width: 0, height: 2), blur: 5, color: UIColor.black.withAlphaComponent(0.6).cgColor)
        UIColor.black.setFill()
        shape.fill()
        context.restoreGState()
    }

    private static func drawGradient(from light: UInt32, to main: UInt32, side: CGFloat, in context: CGContext) {
        let colors = [UIColor(hex: light).cgColor, UIColor(hex: main).cgColor] as CFArray
        guard let gradient = CGGradient(colorsSpace: CGColorSpaceCreateDeviceRGB(), colors: colors, locations: [0, 1])
        else { return }
        context.drawLinearGradient(
            gradient,
            start: CGPoint(x: -side / 2, y: -side / 2), end: CGPoint(x: side / 2, y: side / 2),
            options: [])
    }
}
