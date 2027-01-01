import CoreGraphics

enum RailSide: Equatable {
    case left, right
}

/// Какие кнопки стоят слева, какие справа. Хранится только сторона: порядок
/// внутри колонки постоянный. Чистые правила.
enum RailLayout {
    /// Булавка: не вкладка, но переезжает так же.
    static let pin = "pin"
    static let defaultRight: Set<String> = [pin, "timer"]
    /// Сколько подержать кнопку, чтобы она поднялась.
    static let liftAfter = Duration.milliseconds(350)

    static func columns(tabs: [String], right: Set<String>) -> (left: [String], right: [String]) {
        let all = tabs + [pin]
        // Булавка наверху своей колонки, дальше вкладки в порядке рейки.
        let ordered = [pin] + tabs
        return (all.filter { !right.contains($0) }, ordered.filter { right.contains($0) })
    }

    static func moving(_ id: String, to side: RailSide, in right: Set<String>) -> Set<String> {
        var result = right
        if side == .right { result.insert(id) } else { result.remove(id) }
        return result
    }

    /// Сторона по точке отпускания внутри тела панели; мимо неё `nil`.
    static func side(at point: CGPoint, in size: CGSize) -> RailSide? {
        let slack: CGFloat = 12
        guard point.x >= -slack, point.x <= size.width + slack,
              point.y >= -slack, point.y <= size.height + slack else { return nil }
        return point.x < size.width / 2 ? .left : .right
    }
}
