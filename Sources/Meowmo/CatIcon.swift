import AppKit

/// 菜单栏小猫图标（矢量绘制，无需图片资源）
/// - 平时：模板图标，跟随系统明暗
/// - 提醒时：橙色小猫
enum CatIcon {
    static func image(alert: Bool, size: CGFloat = 18) -> NSImage {
        let img = NSImage(size: NSSize(width: size, height: size), flipped: false) { rect in
            let s = rect.width / 18          // 以 18pt 为基准缩放
            func p(_ x: CGFloat, _ y: CGFloat) -> NSPoint { NSPoint(x: x * s, y: y * s) }

            (alert ? Theme.nsAccent : NSColor.black).setFill()

            // 脸
            NSBezierPath(ovalIn: NSRect(x: 2 * s, y: 1.5 * s, width: 14 * s, height: 11.5 * s)).fill()
            // 左耳
            let l = NSBezierPath()
            l.move(to: p(2.6, 8)); l.line(to: p(3.6, 16.6)); l.line(to: p(8.3, 12)); l.close(); l.fill()
            // 右耳
            let r = NSBezierPath()
            r.move(to: p(15.4, 8)); r.line(to: p(14.4, 16.6)); r.line(to: p(9.7, 12)); r.close(); r.fill()

            // 镂空：眼睛 + 鼻子
            NSGraphicsContext.current?.compositingOperation = .clear
            NSBezierPath(ovalIn: NSRect(x: 5.1 * s, y: 6.3 * s, width: 2.2 * s, height: 2.9 * s)).fill()
            NSBezierPath(ovalIn: NSRect(x: 10.7 * s, y: 6.3 * s, width: 2.2 * s, height: 2.9 * s)).fill()
            let n = NSBezierPath()
            n.move(to: p(8.1, 5.0)); n.line(to: p(9.9, 5.0)); n.line(to: p(9.0, 3.9)); n.close(); n.fill()
            NSGraphicsContext.current?.compositingOperation = .sourceOver
            return true
        }
        img.isTemplate = !alert
        return img
    }
}
