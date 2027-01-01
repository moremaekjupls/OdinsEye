import SwiftUI

private let timerTint = Color(red: 1.0, green: 0.62, blue: 0.04)

/// Кольцо остатка.
private struct TimerRing: View {
    let fraction: Double
    let lineWidth: CGFloat

    var body: some View {
        ZStack {
            Circle().stroke(Theme.surfaceHover, lineWidth: lineWidth)
            Circle()
                .trim(from: 0, to: fraction)
                .stroke(timerTint, style: StrokeStyle(lineWidth: lineWidth, lineCap: .round))
                .rotationEffect(.degrees(-90))
        }
    }
}

/// Вкладка «Таймер»: слева кольцо, справа пресеты или своё время.
struct TimerPane: View {
    @ObservedObject var timer: CountdownTimer
    @State private var customMinutes = 15
    @State private var choosing = false

    var body: some View {
        if timer.isDone {
            TimerDoneView(timer: timer)
        } else {
            HStack(spacing: 16) {
                ring
                if choosing { custom } else { presets }
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
        }
    }

    private var ring: some View {
        TimelineView(.periodic(from: .now, by: 1)) { context in
            ZStack {
                TimerRing(fraction: timer.fraction(at: context.date), lineWidth: 7)
                VStack(spacing: 4) {
                    Text(verbatim: CountdownTimer.label(timer.remaining(at: context.date)))
                        .font(.system(size: 26, weight: .medium, design: .rounded).monospacedDigit())
                        .foregroundStyle(timer.isRunning ? Theme.primary : Theme.tertiary)
                        .lineLimit(1)
                        .minimumScaleFactor(0.6)
                    if timer.isRunning {
                        Button(localized("Cancel")) { timer.cancel() }
                            .buttonStyle(.plate)
                    }
                }
                .padding(.horizontal, 14)
            }
        }
        // Толщина кольца выходит за круг: без отступа панель её срезает.
        .padding(4)
        .frame(width: 128, height: 128)
    }

    private var presets: some View {
        HStack(spacing: 8) {
            ForEach(CountdownTimer.presets, id: \.self) { minutes in
                tile(action: { timer.start(minutes: minutes) }) {
                    Text(verbatim: "\(minutes)")
                        .font(.system(size: 26, weight: .medium, design: .rounded))
                        .foregroundStyle(Theme.primary)
                    Text("min")
                }
            }
            tile(action: { choosing = true }) {
                Image(systemName: "plus").font(.system(size: 18, weight: .medium))
                Text("Custom")
            }
        }
    }

    private var custom: some View {
        HStack(spacing: 10) {
            stepButton("minus", by: -1)
            Text(verbatim: "\(customMinutes)")
                .font(.system(size: 40, weight: .medium, design: .rounded).monospacedDigit())
                .foregroundStyle(Theme.primary)
                .frame(minWidth: 70)
            Text("min").font(.panelCaption).foregroundStyle(Theme.tertiary)
            stepButton("plus", by: 1)
            Spacer(minLength: 0)
            Button(localized("Start")) {
                timer.start(minutes: customMinutes)
                choosing = false
            }
            .buttonStyle(.plate)
            Button(localized("Back")) { choosing = false }
                .buttonStyle(.plate)
        }
        .frame(maxWidth: .infinity)
    }

    private func stepButton(_ symbol: String, by step: Int) -> some View {
        Button {
            let range = CountdownTimer.customRange
            customMinutes = min(max(customMinutes + step, range.lowerBound), range.upperBound)
        } label: {
            Image(systemName: symbol)
                .font(.system(size: 14, weight: .semibold))
                .foregroundStyle(Theme.secondary)
                .frame(width: 32, height: 32)
                .background(Circle().fill(Theme.surface))
                .contentShape(Circle())
        }
        .buttonStyle(.pressable)
        .buttonRepeatBehavior(.enabled)
    }

    private func tile(action: @escaping () -> Void, @ViewBuilder label: () -> some View) -> some View {
        Button(action: action) {
            VStack(spacing: 4) { label() }
                .font(.panelCaption)
                .foregroundStyle(Theme.tertiary)
                .frame(maxWidth: .infinity)
                .frame(height: 84)
                .background(
                    RoundedRectangle(cornerRadius: 12, style: .continuous).fill(Theme.surface))
                .contentShape(RoundedRectangle(cornerRadius: 12, style: .continuous))
        }
        .buttonStyle(.pressable)
    }
}

/// «Время вышло» с кнопкой OK: в острове и во вкладке.
struct TimerDoneView: View {
    @ObservedObject var timer: CountdownTimer

    var body: some View {
        HStack(spacing: 12) {
            Image(systemName: "timer")
                .font(.system(size: 18, weight: .semibold))
                .foregroundStyle(timerTint)
            Text("Time's up")
                .font(.system(size: 14, weight: .semibold))
                .foregroundStyle(Theme.primary)
            Spacer(minLength: 0)
            Button { timer.acknowledge() } label: {
                Text("OK")
                    .font(.system(size: 12, weight: .semibold))
                    .foregroundStyle(Theme.primary)
                    .frame(width: 56, height: 28)
                    .background(Capsule().fill(Theme.surfaceHover))
                    .contentShape(Capsule())
            }
            .buttonStyle(.pressable)
        }
        .padding(.horizontal, 18)
        .padding(.bottom, 12)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }
}

/// Левое ушко таймера без музыки: кольцо.
struct TimerEarRing: View {
    @ObservedObject var timer: CountdownTimer

    var body: some View {
        TimelineView(.periodic(from: .now, by: 1)) { context in
            TimerRing(fraction: timer.fraction(at: context.date), lineWidth: 2.5)
                .frame(width: 15, height: 15)
        }
        .accessibilityHidden(true)
    }
}

/// Правое ушко таймера: остаток.
struct TimerEarLabel: View {
    @ObservedObject var timer: CountdownTimer

    var body: some View {
        TimelineView(.periodic(from: .now, by: 1)) { context in
            Text(verbatim: CountdownTimer.label(timer.remaining(at: context.date)))
                .font(.system(size: 13, weight: .semibold).monospacedDigit())
                .foregroundStyle(timerTint)
                .lineLimit(1)
                .minimumScaleFactor(0.7)
        }
    }
}
