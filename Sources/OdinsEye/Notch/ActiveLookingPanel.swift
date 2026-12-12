import AppKit

/// Панель, которая всегда выглядит активной. В неактивном окне macOS рисует
/// вместо `glassEffect(.clear)` серую матовую заглушку, а чёлка и плеер на
/// блокировке ключевыми окнами не бывают. Метод закрытый: если macOS его
/// уберёт, вернётся заглушка, больше ничего не сломается.
class ActiveLookingPanel: NSPanel {
    @objc(_hasActiveAppearance) private func looksActive() -> Bool { true }
}
