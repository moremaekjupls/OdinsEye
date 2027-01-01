import AppKit
import SwiftUI

/// Проверка «снаружи внутри»: настоящее приложение выполняет сценарий над собой
/// и пишет отчёт. Запускается только флагом `--e2e <отчёт.json>` и только вместе
/// с `ODINSEYE_SUPPORT_DIR`, то есть на временных данных (`Scripts/e2e.sh`).
///
/// Зачем внутри процесса: клики снаружи требуют доступа к универсальному
/// доступу, а события, отправленные прямо окну (`NSWindow.sendEvent`), идут тем же
/// путём, что и мышь, и права не просят. Это не команда по сокету агента:
/// другой процесс до неё не дотянется.
@MainActor
enum E2E {
    private struct Check: Encodable { let name: String; let ok: Bool; let detail: String }
    private static var checks: [Check] = []

    private static func check(_ name: String, _ ok: Bool, _ detail: String = "") {
        checks.append(Check(name: name, ok: ok, detail: detail))
        NSLog("OdinsEye e2e: %@ %@ %@", ok ? "PASS" : "FAIL", name, detail)
    }

    static func run(vm: NotchViewModel, controller: NotchController, reportPath: String) {
        guard ProcessInfo.processInfo.environment["ODINSEYE_SUPPORT_DIR"] != nil else {
            NSLog("OdinsEye e2e: refusing to run without ODINSEYE_SUPPORT_DIR")
            exit(2)
        }
        Task { @MainActor in
            await scenario(vm: vm)
            await driftClick()
            await island(vm: vm, controller: controller)
            let data = (try? JSONEncoder().encode(checks)) ?? Data()
            try? data.write(to: URL(fileURLWithPath: reportPath))
            exit(checks.allSatisfy(\.ok) ? 0 : 1)
        }
    }

    private static func sleep(_ seconds: Double) async {
        try? await Task.sleep(nanoseconds: UInt64(seconds * 1_000_000_000))
    }

    private static func near(_ a: CGRect, _ b: CGRect) -> Bool {
        abs(a.minX - b.minX) < 1 && abs(a.minY - b.minY) < 1 && abs(a.width - b.width) < 1 && abs(a.height - b.height) < 1
    }

    /// Нажатие левой кнопкой в точке окна: те же события, что даёт мышь.
    private static func click(_ window: NSWindow, at point: CGPoint) async {
        for type in [NSEvent.EventType.leftMouseDown, .leftMouseUp] {
            if let event = NSEvent.mouseEvent(
                with: type, location: point, modifierFlags: [], timestamp: ProcessInfo.processInfo.systemUptime,
                windowNumber: window.windowNumber, context: nil, eventNumber: 0, clickCount: 1, pressure: 1) {
                window.sendEvent(event)
            }
            await sleep(0.08)
        }
    }

    /// Клик с дрожанием трекпада по жидкой кнопке: ровно одно нажатие, жест
    /// родителя (остров раскрывается по клику) не срабатывает. Кнопка пробная:
    /// настоящая пауза остановила бы музыку на Маке.
    private static func driftClick() async {
        final class Hits { var button = 0, parent = 0 }
        let hits = Hits()
        let window = NSPanel(
            contentRect: NSRect(x: 200, y: 200, width: 120, height: 120),
            styleMask: [.borderless, .nonactivatingPanel], backing: .buffered, defer: false)
        window.contentView = NSHostingView(
            rootView: Button { hits.button += 1 } label: { Image(systemName: "play.fill") }
                .buttonStyle(NotchButtonStyle(size: 40, prominent: true))
                .frame(width: 120, height: 120)
                .contentShape(Rectangle())
                .onTapGesture { hits.parent += 1 })
        window.orderFrontRegardless()
        await sleep(0.5)
        let steps: [(NSEvent.EventType, CGPoint)] = [
            (.leftMouseDown, CGPoint(x: 60, y: 60)), (.leftMouseDragged, CGPoint(x: 63, y: 61)),
            (.leftMouseUp, CGPoint(x: 63, y: 61)),
        ]
        for (type, point) in steps {
            if let event = NSEvent.mouseEvent(
                with: type, location: point, modifierFlags: [], timestamp: ProcessInfo.processInfo.systemUptime,
                windowNumber: window.windowNumber, context: nil, eventNumber: 0, clickCount: 1, pressure: 1) {
                window.sendEvent(event)
            }
            await sleep(0.08)
        }
        await sleep(0.3)
        check("click with drift presses once", hits.button == 1, "\(hits.button)")
        check("parent tap stays silent", hits.parent == 0, "\(hits.parent)")

        // Отпустили в 40 pt от кнопки: это отмена, а не нажатие.
        let away: [(NSEvent.EventType, CGPoint)] = [
            (.leftMouseDown, CGPoint(x: 60, y: 60)), (.leftMouseDragged, CGPoint(x: 100, y: 60)),
            (.leftMouseUp, CGPoint(x: 100, y: 60)),
        ]
        for (type, point) in away {
            if let event = NSEvent.mouseEvent(
                with: type, location: point, modifierFlags: [], timestamp: ProcessInfo.processInfo.systemUptime,
                windowNumber: window.windowNumber, context: nil, eventNumber: 0, clickCount: 1, pressure: 1) {
                window.sendEvent(event)
            }
            await sleep(0.08)
        }
        await sleep(0.3)
        check("release far away presses nothing", hits.button == 1, "\(hits.button)")
        window.orderOut(nil)
    }

    private static func shot(_ window: NSWindow, _ name: String) {
        guard let view = window.contentView,
              let rep = view.bitmapImageRepForCachingDisplay(in: view.bounds) else { return }
        view.cacheDisplay(in: view.bounds, to: rep)
        let dir = Support.folder
        try? rep.representation(using: .png, properties: [:])?.write(to: dir.appendingPathComponent("e2e-\(name).png"))
    }

    /// 5. Остров B: наведение при музыке даёт остров 320×170, раскрытие панель
    /// 620×208, без музыки наведение сразу панель. Только на Mac с вырезом.
    private static func island(vm: NotchViewModel, controller: NotchController) async {
        guard let screen = controller.screenPanel else {
            NSLog("OdinsEye e2e: no notch on this Mac, island checks skipped")
            return
        }
        let state = screen.state
        screen.stopPointerForPreview()
        vm.media.stageForE2E(
            title: "Night Drive", artist: "Kira Sato", artwork: sampleArtwork(), duration: 211, position: 84)
        screen.open(by: .hover)
        await sleep(0.6)
        check("hover with music opens the island", state.level == .island, "\(state.level)")
        check("island is 320x170", state.bodySize == IslandPolicy.islandSize, "\(state.bodySize)")
        screen.expandIsland()
        await sleep(0.6)
        check("expand gives the panel", state.level == .panel && state.bodySize == IslandPolicy.panelSize,
              "\(state.level) \(state.bodySize)")
        screen.close()
        await sleep(0.8)
        check("leaving closes", state.level == .closed)

        // Ушки: играет музыка, чёлка свёрнута — по 36 pt с каждой стороны.
        vm.media.stageForE2E(
            title: "Night Drive", artist: "Kira Sato", artwork: sampleArtwork(), duration: 211, position: 84,
            playing: true)
        await sleep(0.6)
        check("ears show while playing", vm.ears.isShown)
        check("closed notch widens by 2x36",
              abs(state.bodySize.width - (screen.geometry.notchSize.width + 2 * MusicEarsPolicy.earWidth)) < 0.5,
              "\(state.bodySize)")
        check("Peeky yields to the ears", vm.avatar.isYielding && !vm.avatar.isPresent)

        // Зарядка поверх музыки: ушки по 52 pt на 3 с, потом снова музыкальные.
        vm.charge.ingest(PowerReading(percent: 64, onAC: false))
        vm.charge.ingest(PowerReading(percent: 64, onAC: true))
        await sleep(0.6)
        check("charging takes the ears", vm.charge.current == .plugged(64), "\(String(describing: vm.charge.current))")
        check("closed notch widens by 2x52",
              abs(state.bodySize.width - (screen.geometry.notchSize.width + 2 * ChargePolicy.earWidth)) < 0.5,
              "\(state.bodySize)")
        await sleep(ChargePolicy.holdFor)
        check("music ears come back",
              vm.charge.current == nil
                  && abs(state.bodySize.width - (screen.geometry.notchSize.width + 2 * MusicEarsPolicy.earWidth)) < 0.5,
              "\(state.bodySize)")
        vm.media.clearStageForE2E()
        screen.open(by: .hover)
        await sleep(0.6)
        check("hover without music opens the panel", state.level == .panel, "\(state.level)")
        screen.close()
        await sleep(0.6)
    }

    /// Фон и карточка одним кадром, как они стоят на экране: снимок раскрытого вида.
    private static func composite(backdrop: NSWindow, card: NSWindow, name: String) {
        guard let bView = backdrop.contentView, let cView = card.contentView,
              let bRep = bView.bitmapImageRepForCachingDisplay(in: bView.bounds),
              let cRep = cView.bitmapImageRepForCachingDisplay(in: cView.bounds) else { return }
        bView.cacheDisplay(in: bView.bounds, to: bRep)
        cView.cacheDisplay(in: cView.bounds, to: cRep)
        let size = backdrop.frame.size
        let image = NSImage(size: size)
        image.lockFocus()
        bRep.draw(in: CGRect(origin: .zero, size: size))
        let origin = CGPoint(x: card.frame.minX - backdrop.frame.minX, y: card.frame.minY - backdrop.frame.minY)
        // `draw(in:)` у представления копирует пиксели вместе с прозрачностью
        // и закрашивает фон чёрным; нужно наложение.
        cRep.draw(in: CGRect(origin: origin, size: card.frame.size), from: .zero, operation: .sourceOver,
                  fraction: 1, respectFlipped: false, hints: nil)
        image.unlockFocus()
        guard let tiff = image.tiffRepresentation, let rep = NSBitmapImageRep(data: tiff) else { return }
        try? rep.representation(using: .png, properties: [:])?.write(
            to: Support.folder.appendingPathComponent("e2e-\(name).png"))
    }

    /// Обложка-заглушка: ночной город из градиента и огней, без чужих картинок.
    static func sampleArtwork() -> NSImage {
        let side: CGFloat = 600
        let image = NSImage(size: CGSize(width: side, height: side))
        image.lockFocus()
        NSGradient(colors: [NSColor(red: 0.06, green: 0.04, blue: 0.12, alpha: 1),
                            NSColor(red: 0.42, green: 0.08, blue: 0.30, alpha: 1),
                            NSColor(red: 0.85, green: 0.35, blue: 0.15, alpha: 1)])?
            .draw(in: CGRect(x: 0, y: 0, width: side, height: side), angle: -90)
        var seed: UInt64 = 7
        func next() -> CGFloat { seed = seed &* 6364136223846793005 &+ 1; return CGFloat(seed >> 33) / CGFloat(1 << 31) }
        for _ in 0..<70 {
            let r = 4 + next() * 22
            NSColor(red: 1, green: 0.5 + next() * 0.4, blue: 0.3 + next() * 0.5, alpha: 0.25 + next() * 0.5).setFill()
            NSBezierPath(ovalIn: CGRect(x: next() * side, y: next() * side * 0.7, width: r, height: r)).fill()
        }
        image.unlockFocus()
        return image
    }

    private static func scenario(vm: NotchViewModel) async {
        let config = ConfigStore.shared

        // 1. Ползунки пишутся на диск и не зависят друг от друга.
        config.glassTint = 0.15
        config.lockGlassTint = 0.25
        let disk = (try? JSONSerialization.jsonObject(with: Data(contentsOf: ConfigStore.file))) as? [String: Any]
        check("tint reaches disk", (disk?["glassTint"] as? Double).map { abs($0 - 0.15) < 0.001 } ?? false)
        check("lock tint independent", (disk?["lockGlassTint"] as? Double).map { abs($0 - 0.25) < 0.001 } ?? false)

        // 2. Второй стор на тот же файл (как второй экземпляр) не стирает ползунок.
        let other = ConfigStore(file: ConfigStore.file)
        other.sounds = false
        let again = ConfigStore(file: ConfigStore.file)
        check("second writer keeps tint", abs(again.glassTint - 0.15) < 0.001 && again.sounds == false)

        // 3. Агент: переключатель прячет остров и записывается.
        vm.avatar.setEnabled(false)
        check("agent hidden", !vm.avatar.isEnabled && !vm.avatar.isPresent && config.showAgent == false)
        vm.avatar.setEnabled(true)
        check("agent flag back", vm.avatar.isEnabled && config.showAgent == true)

        // 4. Раскладка блокировки: обложка над плеером, всё выше зоны пароля.
        // Подставной трек с обложкой: на машине проверки может ничего не играть.
        vm.media.stageForE2E(
            title: "Night Drive", artist: "Kira Sato", artwork: sampleArtwork(), duration: 211, position: 84)
        await sleep(0.3)
        vm.lockScreen.showPreview()
        await sleep(0.6)
        guard let window = vm.lockScreen.previewWindow, let layout = vm.lockScreen.layout else {
            check("preview window exists", false); return
        }
        check("starts as player only", near(window.frame, layout.collapsedFrame), "\(window.frame)")
        check("cover fits", layout.coverSide >= LockScreenPolicy.minCover, "cover \(layout.coverSide)")
        shot(window, "player")

        // Нажатие на маленькую обложку выдвигает большую, второе нажатие убирает.
        await click(window, at: CGPoint(x: 20 + 23, y: window.frame.height - 14 - 23))
        await sleep(0.7)
        check("tap shows big cover", vm.lockScreen.cover.expanded && near(window.frame, layout.frame), "\(window.frame)")
        let k = LockScreenPolicy.frameScale(on: layout.screen)
        check("cover is 260 x frame scale", abs(layout.coverSide - LockScreenPolicy.maxCover * k) < 0.5, "cover \(layout.coverSide)")
        check("pill is 380 x frame scale", abs(layout.playerWidth(expanded: true) - LockScreenPolicy.expandedColumnWidth * k) < 0.5
              && layout.collapsedFrame.width == LockScreenPolicy.columnWidth)
        check("no thumbnail while expanded", !layout.showsThumbnail(expanded: vm.lockScreen.cover.expanded))
        shot(window, "cover")
        if let backdrop = vm.lockScreen.backdrop {
            check("backdrop fills the screen", near(backdrop.frame, layout.screen), "\(backdrop.frame)")
            // Вариант «как в кадре» (12.12): фон ловит касание, чтобы свернуть
            // обложку, но клавиатуру не берёт — пароль остаётся системным.
            check("backdrop never takes the keyboard", !backdrop.canBecomeKey && !backdrop.ignoresMouseEvents)
            check("backdrop is under the player", backdrop.level.rawValue < window.level.rawValue)
            shot(backdrop, "backdrop")
            composite(backdrop: backdrop, card: window, name: "lock-expanded")
        } else {
            check("backdrop shown", false)
        }
        // По центру большой обложки: в кадре 7b она ниже верха окна на coverInset.
        await click(window, at: CGPoint(x: window.frame.width / 2, y: window.frame.height - layout.coverInset - layout.coverSide / 2))
        await sleep(1.2)
        check("tap hides big cover", !vm.lockScreen.cover.expanded && near(window.frame, layout.collapsedFrame), "\(window.frame)")
        check("backdrop removed", vm.lockScreen.backdrop == nil)

        // Касание фона мимо обложки тоже сворачивает её.
        await click(window, at: CGPoint(x: 20 + 23, y: window.frame.height - 14 - 23))
        await sleep(0.7)
        if let backdrop = vm.lockScreen.backdrop, vm.lockScreen.cover.expanded {
            await click(backdrop, at: CGPoint(x: 40, y: backdrop.frame.height / 2))
            await sleep(1.2)
            check("tap on backdrop hides big cover", !vm.lockScreen.cover.expanded && vm.lockScreen.backdrop == nil)
        } else {
            check("cover expands again", false)
        }
    }
}
