import AppKit

/// Значок строки меню: одноцветный робот (утверждён 12.12), шаблон, чтобы
/// система красила его как свои значки в светлой и тёмной строке.
///
/// Сетка 36 единиц на 18 pt, y сверху вниз: рожки, тело со скруглением 11,
/// ручки по бокам; визор вырезан, глаза внутри него залиты.
enum MenuBarIcon {
    static func robot() -> NSImage {
        let image = NSImage(size: NSSize(width: 18, height: 18), flipped: true) { _ in
            let g = NSAffineTransform()
            g.scale(by: 0.5)
            g.concat()

            let shape = NSBezierPath()
            shape.windingRule = .evenOdd
            // Рожки.
            shape.append(NSBezierPath(ovalIn: CGRect(x: 15.2, y: 1.2, width: 3.2, height: 5)))
            shape.append(NSBezierPath(ovalIn: CGRect(x: 18.6, y: 0.4, width: 3, height: 6.2)))
            NSColor.black.setFill()
            shape.fill()

            // Тело и ручки одним контуром, визор — дыра в нём.
            let body = NSBezierPath(roundedRect: CGRect(x: 6, y: 4.5, width: 24, height: 28.5), xRadius: 11, yRadius: 11)
            body.append(NSBezierPath(ovalIn: CGRect(x: 3, y: 17, width: 5.5, height: 9)))
            body.append(NSBezierPath(ovalIn: CGRect(x: 27.5, y: 17, width: 5.5, height: 9)))
            body.windingRule = .nonZero
            body.fill()
            NSGraphicsContext.current?.compositingOperation = .destinationOut
            NSBezierPath(roundedRect: CGRect(x: 8.5, y: 10.5, width: 19, height: 11), xRadius: 5.5, yRadius: 5.5).fill()
            NSGraphicsContext.current?.compositingOperation = .sourceOver

            // Глаза.
            NSBezierPath(ovalIn: CGRect(x: 13, y: 12.8, width: 3.2, height: 6.4)).fill()
            NSBezierPath(ovalIn: CGRect(x: 19.8, y: 12.8, width: 3.2, height: 6.4)).fill()
            return true
        }
        image.isTemplate = true
        image.accessibilityDescription = "Odin's Eye"
        return image
    }
}
