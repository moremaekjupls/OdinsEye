import AppKit
import Combine

/// Обратный отсчёт. Хранит время конца, а не тики: сон Mac отсчёт не сбивает.
/// Перезапуск приложения таймер сбрасывает.
@MainActor
final class CountdownTimer: ObservableObject {
    enum Phase: Equatable {
        case idle
        case running(end: Date, total: TimeInterval)
        /// Вышло и ждёт OK.
        case done
    }

    static let presets = [5, 10, 25, 45]
    static let customRange = 1...180
    /// Сколько раз звенит, пока не нажали OK.
    static let ringLimit = 5

    @Published private(set) var phase = Phase.idle

    private let now: () -> Date
    private let ring: () -> Void
    private var expiry: Task<Void, Never>?
    private var ringing: Task<Void, Never>?
    private var wake: AnyCancellable?

    init(now: @escaping () -> Date = Date.init, ring: @escaping () -> Void = { NSSound(named: "Glass")?.play() }) {
        self.now = now
        self.ring = ring
        wake = NSWorkspace.shared.notificationCenter.publisher(for: NSWorkspace.didWakeNotification)
            .receive(on: DispatchQueue.main)
            .sink { [weak self] _ in MainActor.assumeIsolated { self?.check() } }
    }

    var isRunning: Bool {
        if case .running = phase { return true }
        return false
    }

    var isDone: Bool { phase == .done }

    var remaining: TimeInterval { remaining(at: now()) }

    func remaining(at date: Date) -> TimeInterval {
        guard case .running(let end, _) = phase else { return 0 }
        return max(end.timeIntervalSince(date).rounded(.up), 0)
    }

    /// Какая доля ещё осталась, для кольца.
    func fraction(at date: Date) -> Double {
        guard case .running(_, let total) = phase, total > 0 else { return 0 }
        return min(remaining(at: date) / total, 1)
    }

    func start(minutes: Int) {
        start(seconds: TimeInterval(minutes * 60))
    }

    func start(seconds: TimeInterval) {
        guard seconds > 0 else { return }
        ringing?.cancel()
        phase = .running(end: now().addingTimeInterval(seconds), total: seconds)
        expiry?.cancel()
        expiry = Task { [weak self] in await Self.wait(for: self) }
    }

    /// Сон идёт по своим часам, а конец задан по настенным: если те перевели
    /// назад, ждём остаток ещё раз.
    private static func wait(for timer: CountdownTimer?) async {
        weak let timer = timer
        while let left = timer?.secondsLeft {
            guard left > 0 else {
                timer?.check()
                return
            }
            try? await Task.sleep(for: .seconds(left))
            guard !Task.isCancelled else { return }
        }
    }

    private var secondsLeft: TimeInterval? {
        guard case .running(let end, _) = phase else { return nil }
        return end.timeIntervalSince(now())
    }

    /// Пора ли объявить конец. Зовётся по сроку и после пробуждения.
    func check() {
        guard case .running(let end, _) = phase, now() >= end else { return }
        expiry?.cancel()
        phase = .done
        ring()
        ringing = Task { [weak self] in
            for _ in 1..<Self.ringLimit {
                try? await Task.sleep(for: .seconds(2))
                guard !Task.isCancelled else { return }
                self?.ring()
            }
        }
    }

    func cancel() {
        expiry?.cancel()
        ringing?.cancel()
        phase = .idle
    }

    func acknowledge() {
        guard isDone else { return }
        cancel()
    }

    static func label(_ seconds: TimeInterval) -> String {
        let total = Int(seconds)
        let (hours, minutes, rest) = (total / 3600, total % 3600 / 60, total % 60)
        return hours > 0
            ? String(format: "%d:%02d:%02d", hours, minutes, rest)
            : String(format: "%d:%02d", minutes, rest)
    }
}
