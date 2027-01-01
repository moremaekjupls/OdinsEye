import AppKit

/// `OdinsEye --glass-preview light|dark`: панель и таблетка блокировки над
/// своими «обоями», чтобы снять стекло снимком экрана (`Scripts/glass-shots.sh`).
/// Только на временных данных: настоящий `config.json` и обои не трогаются.
/// Снимок системного стекла делается снаружи: `cacheDisplay` его не рисует.
@MainActor
enum GlassPreview {
    private static var wallpaper: NSWindow?

    static func run(controller: NotchController, style: String) {
        guard ProcessInfo.processInfo.environment["ODINSEYE_SUPPORT_DIR"] != nil,
              let vm = controller.viewModel, let screen = NotchGeometry.notched()?.screen ?? NSScreen.main else { return }
        // «light», «dark», «dark-island», «light-island», «dark-panel», «dark-ears», «dark-charge», «dark-low», «dark-currency», «dark-timer», «dark-counting», «dark-alert», «dark-moved», «dark-running», «dark-custom», «dark-both», «dark-long», «dark-longtab», «dark-allright».
        // Суффикс «-glass» включает вид «Стекло», без него «Чёрный».
        let light = style.hasPrefix("light")
        let parts = style.split(separator: "-").map(String.init)
        let mode = parts.dropFirst().first.flatMap { $0 == "glass" ? nil : $0 }
        ConfigStore.shared.glass = parts.last == "glass"

        // Только полоса под панелью и таблеткой, не весь экран: снимок берёт ровно её.
        let area = CGRect(
            x: screen.frame.midX - 560, y: screen.frame.midY - 160,
            width: 1120, height: screen.frame.maxY - (screen.frame.midY - 160))
        let window = NSWindow(contentRect: area, styleMask: .borderless, backing: .buffered, defer: false)
        window.isOpaque = true
        window.ignoresMouseEvents = true
        window.level = NSWindow.Level(rawValue: NSWindow.Level.floating.rawValue - 1)
        window.collectionBehavior = [.canJoinAllSpaces, .stationary]
        window.contentView = NSImageView(image: paper(size: area.size, light: light))
        window.setFrame(area, display: true)
        window.orderFrontRegardless()
        wallpaper = window

        DispatchQueue.main.asyncAfter(deadline: .now() + 1.2) {
            MainActor.assumeIsolated {
                // После запуска плеера: его первый отчёт иначе стирает подставной трек.
                vm.media.stageForE2E(
                    title: "Night Drive", artist: "Kira Sato", artwork: E2E.sampleArtwork(), duration: 211, position: 84,
                    playing: mode == "ears" || mode == "both")
                vm.tab = .media
                switch mode {
                case "ears":
                    // Свёрнутая чёлка с ушками: ничего не открываем.
                    controller.screenPanel?.stopPointerForPreview()
                case "charge", "low":
                    controller.screenPanel?.stopPointerForPreview()
                    let plugged = mode == "charge"
                    vm.charge.ingest(PowerReading(percent: plugged ? 64 : 21, onAC: false))
                    vm.charge.ingest(PowerReading(percent: plugged ? 64 : 10, onAC: plugged))
                case "island":
                    controller.screenPanel?.stopPointerForPreview()
                    controller.screenPanel?.open(by: .hover)
                case "counting":
                    controller.screenPanel?.stopPointerForPreview()
                    vm.timer.start(minutes: 18)
                case "both", "long":
                    controller.screenPanel?.stopPointerForPreview()
                    vm.timer.start(minutes: mode == "long" ? 90 : 18)
                case "running", "longtab", "custom":
                    vm.tab = .timer
                    if mode != "custom" { vm.timer.start(minutes: mode == "longtab" ? 90 : 18) }
                    controller.screenPanel?.stopPointerForPreview()
                    controller.screenPanel?.open(by: .menuToggle)
                    vm.tab = .timer
                    if mode == "custom" { clickCustom(controller.screenPanel?.window) }
                case "allright":
                    controller.screenPanel?.stopPointerForPreview()
                    for tab in NotchViewModel.Tab.rail { vm.moveButton(tab.rawValue, to: .right) }
                    controller.screenPanel?.open(by: .menuToggle)
                case "alert":
                    controller.screenPanel?.stopPointerForPreview()
                    vm.timer.start(seconds: 0.2)
                case "panel", "currency", "timer", "moved":
                    if mode == "currency" { vm.tab = .currency }
                    if mode == "timer" { vm.tab = .timer }
                    if mode == "moved" { vm.moveButton("shelf", to: .right) }
                    controller.screenPanel?.stopPointerForPreview()
                    controller.screenPanel?.open(by: .hover)
                    DispatchQueue.main.asyncAfter(deadline: .now() + 0.5) {
                        MainActor.assumeIsolated { controller.screenPanel?.expandIsland() }
                    }
                default:
                    controller.toggle()
                    vm.isPinned = true
                    vm.lockScreen.showPreview()
                }
            }
        }
        // Готово: скрипт снимает только эту полосу (верхний левый угол, pt) и
        // только после метки, чтобы не снять чужой экран, если окно не встало.
        DispatchQueue.main.asyncAfter(deadline: .now() + 2.2) {
            MainActor.assumeIsolated {
                guard let dir = ProcessInfo.processInfo.environment["ODINSEYE_SUPPORT_DIR"] else { return }
                let top = (NSScreen.screens.first?.frame.maxY ?? screen.frame.maxY) - area.maxY
                let rect = "\(Int(area.minX)),\(Int(top)),\(Int(area.width)),\(Int(area.height))"
                try? rect.write(toFile: dir + "/glass-ready", atomically: true, encoding: .utf8)
            }
        }
    }

    /// Нажатие на плитку «Свои» во вкладке таймера: теми же событиями, что даёт мышь.
    private static func clickCustom(_ window: NSWindow?) {
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.5) {
            MainActor.assumeIsolated {
                guard let window else { return }
                window.ignoresMouseEvents = false
                let point = CGPoint(x: window.frame.width / 2 + 219, y: window.frame.height - 113)
                for type in [NSEvent.EventType.leftMouseDown, .leftMouseUp] {
                    if let event = NSEvent.mouseEvent(
                        with: type, location: point, modifierFlags: [], timestamp: ProcessInfo.processInfo.systemUptime,
                        windowNumber: window.windowNumber, context: nil, eventNumber: 0, clickCount: 1, pressure: 1) {
                        window.sendEvent(event)
                    }
                }
            }
        }
    }

    /// Обои: светлые или тёмные, с цветными пятнами, чтобы было видно, что
    /// стекло пропускает фон.
    private static func paper(size: CGSize, light: Bool) -> NSImage {
        let image = NSImage(size: size)
        image.lockFocus()
        let colors: [NSColor] = light
            ? [NSColor(red: 0.93, green: 0.95, blue: 0.98, alpha: 1), NSColor(red: 0.80, green: 0.88, blue: 0.97, alpha: 1)]
            : [NSColor(red: 0.05, green: 0.07, blue: 0.13, alpha: 1), NSColor(red: 0.12, green: 0.18, blue: 0.30, alpha: 1)]
        NSGradient(colors: colors)?.draw(in: CGRect(origin: .zero, size: size), angle: -90)
        let spots: [(CGFloat, CGFloat, CGFloat, NSColor)] = [
            (0.38, 0.86, 160, .systemOrange), (0.55, 0.80, 120, .systemTeal), (0.62, 0.90, 90, .systemPink),
            (0.45, 0.45, 180, .systemOrange), (0.56, 0.52, 120, .systemBlue),
        ]
        for (x, y, r, color) in spots {
            color.withAlphaComponent(light ? 0.85 : 0.9).setFill()
            NSBezierPath(ovalIn: CGRect(x: size.width * x - r, y: size.height * y - r, width: 2 * r, height: 2 * r)).fill()
        }
        // Мелкий текст под панелью: читается ли он сквозь стекло.
        let attrs: [NSAttributedString.Key: Any] = [
            .font: NSFont.systemFont(ofSize: 15, weight: .medium),
            .foregroundColor: light ? NSColor.black.withAlphaComponent(0.7) : NSColor.white.withAlphaComponent(0.7),
        ]
        for row in 0..<8 {
            ("Lorem ipsum, обои под стеклом " as NSString).draw(
                at: CGPoint(x: size.width * 0.3 + CGFloat(row % 2) * 40, y: size.height - 60 - CGFloat(row) * 26),
                withAttributes: attrs)
        }
        image.unlockFocus()
        return image
    }
}
