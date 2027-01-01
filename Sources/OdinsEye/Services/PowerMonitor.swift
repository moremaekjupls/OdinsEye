import Foundation
import IOKit.ps

/// Отчёты о питании из IOKit: приходят сами при смене, разрешений не требуют.
/// На Mac без батареи молчит.
@MainActor
final class PowerMonitor {
    private let onChange: (PowerReading) -> Void
    // Пишется только в init, читается в deinit.
    private nonisolated(unsafe) var source: CFRunLoopSource?

    init(onChange: @escaping (PowerReading) -> Void) {
        self.onChange = onChange
        let context = Unmanaged.passUnretained(self).toOpaque()
        source = IOPSNotificationCreateRunLoopSource({ context in
            guard let context else { return }
            // Источник стоит на главном цикле, значит и вызов на главном потоке.
            MainActor.assumeIsolated {
                Unmanaged<PowerMonitor>.fromOpaque(context).takeUnretainedValue().report()
            }
        }, context)?.takeRetainedValue()
        if let source { CFRunLoopAddSource(CFRunLoopGetMain(), source, .commonModes) }
        report()
    }

    deinit {
        if let source { CFRunLoopSourceInvalidate(source) }
    }

    private func report() {
        if let reading = Self.read() { onChange(reading) }
    }

    static func read() -> PowerReading? {
        guard let blob = IOPSCopyPowerSourcesInfo()?.takeRetainedValue(),
              let list = IOPSCopyPowerSourcesList(blob)?.takeRetainedValue() as? [CFTypeRef] else { return nil }
        for item in list {
            guard let info = IOPSGetPowerSourceDescription(blob, item)?.takeUnretainedValue() as? [String: Any],
                  info[kIOPSTypeKey] as? String == kIOPSInternalBatteryType,
                  let capacity = info[kIOPSCurrentCapacityKey] as? Int,
                  let maximum = info[kIOPSMaxCapacityKey] as? Int, maximum > 0 else { continue }
            return PowerReading(
                percent: Int((Double(capacity) / Double(maximum) * 100).rounded()),
                onAC: info[kIOPSPowerSourceStateKey] as? String == kIOPSACPowerValue)
        }
        return nil
    }
}
