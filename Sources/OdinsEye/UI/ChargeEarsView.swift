import SwiftUI

private extension ChargeEvent {
    var tint: Color {
        switch self {
        case .plugged: return Color(red: 0.20, green: 0.84, blue: 0.40)
        case .low: return Color(red: 1.0, green: 0.31, blue: 0.27)
        }
    }
}

/// Левое ушко: молния при подключении, пустая батарея при низком заряде.
struct ChargeIcon: View {
    let event: ChargeEvent

    var body: some View {
        icon
            .font(.system(size: 13, weight: .semibold))
            .foregroundStyle(event.tint)
    }

    @ViewBuilder
    private var icon: some View {
        switch event {
        case .plugged: Image(systemName: "bolt.fill").accessibilityLabel(Text("Charging"))
        case .low: Image(systemName: "battery.25percent").accessibilityLabel(Text("Low Battery"))
        }
    }
}

/// Правое ушко: проценты.
struct ChargePercent: View {
    let event: ChargeEvent

    var body: some View {
        Text(verbatim: "\(event.percent)%")
            .font(.system(size: 13, weight: .semibold).monospacedDigit())
            .foregroundStyle(event.tint)
            .fixedSize()
    }
}
