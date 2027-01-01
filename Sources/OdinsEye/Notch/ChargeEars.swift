import Combine
import CoreGraphics
import Foundation

/// Что сообщает батарея.
struct PowerReading: Equatable {
    let percent: Int
    let onAC: Bool
}

enum ChargeEvent: Equatable {
    case plugged(Int)
    case low(Int)

    var percent: Int {
        switch self {
        case .plugged(let percent), .low(let percent): return percent
        }
    }
}

/// Ушки зарядки (вариант А): значок и проценты у выреза на 3 с. Чистые правила.
enum ChargePolicy {
    static let earWidth: CGFloat = 52
    static let holdFor: TimeInterval = 3
    static let lowThresholds = [20, 10]

    /// Событие на переходе между двумя отчётами. Первый отчёт молчит.
    static func event(from old: PowerReading?, to new: PowerReading) -> ChargeEvent? {
        guard let old else { return nil }
        if new.onAC { return old.onAC ? nil : .plugged(new.percent) }
        guard !old.onAC else { return nil }
        let crossed = lowThresholds.contains { old.percent > $0 && new.percent <= $0 }
        return crossed ? .low(new.percent) : nil
    }

    /// Запрос агента важнее зарядки.
    static func visible(_ event: ChargeEvent?, agentWaiting: Bool) -> ChargeEvent? {
        agentWaiting ? nil : event
    }

    /// Ширина ушка по тому, что в нём: зарядка важнее музыки.
    static func earWidth(charge: ChargeEvent?, music: Bool) -> CGFloat? {
        if charge != nil { return earWidth }
        return music ? MusicEarsPolicy.earWidth : nil
    }

    static func collapsedSize(notch: CGSize, earWidth: CGFloat?) -> CGSize {
        CGSize(width: notch.width + 2 * (earWidth ?? 0), height: notch.height)
    }
}

/// Держит событие зарядки свои 3 с и прячет его, пока агент ждёт ответа.
@MainActor
final class ChargeEars: ObservableObject {
    @Published private(set) var current: ChargeEvent?

    private var event: ChargeEvent?
    private var reading: PowerReading?
    private var expiry: Task<Void, Never>?
    private var monitor: PowerMonitor?
    private let agents: AgentSessionStore
    private var cancellable: AnyCancellable?

    init(agents: AgentSessionStore) {
        self.agents = agents
        // `@Published` сообщает до записи: пересчёт на следующем обороте.
        cancellable = agents.$pending
            .receive(on: DispatchQueue.main)
            .sink { [weak self] _ in MainActor.assumeIsolated { self?.refresh() } }
    }

    func startMonitoring() {
        monitor = PowerMonitor { [weak self] reading in self?.ingest(reading) }
    }

    func ingest(_ next: PowerReading) {
        let fresh = ChargePolicy.event(from: reading, to: next)
        reading = next
        // Зарядку выдернули раньше, чем прошли 3 с: убрать сразу.
        if !next.onAC, case .plugged = event { show(nil) }
        if let fresh { show(fresh) }
    }

    private func show(_ next: ChargeEvent?) {
        event = next
        refresh()
        expiry?.cancel()
        guard next != nil else { return }
        expiry = Task { [weak self] in
            try? await Task.sleep(for: .seconds(ChargePolicy.holdFor))
            guard !Task.isCancelled else { return }
            self?.event = nil
            self?.refresh()
        }
    }

    private func refresh() {
        let next = ChargePolicy.visible(event, agentWaiting: agents.hasPending)
        if next != current { current = next }
    }
}
