import Foundation
import IOKit.ps

/// Calls `onChange` when the power source changes, between `start()` and `stop()`.
@MainActor
final class PowerSourceObserver {
    private let onChange: @MainActor () -> Void
    private var source: CFRunLoopSource?

    init(onChange: @escaping @MainActor () -> Void) { self.onChange = onChange }

    func start() {
        guard source == nil else { return }
        // The C callback holds a raw pointer: self stays retained until stop().
        let context = Unmanaged.passRetained(self)
        source = IOPSNotificationCreateRunLoopSource({ context in
            guard let context else { return }
            let observer = Unmanaged<PowerSourceObserver>.fromOpaque(context).takeUnretainedValue()
            MainActor.assumeIsolated { observer.onChange() }
        }, context.toOpaque())?.takeRetainedValue()
        if let source {
            CFRunLoopAddSource(CFRunLoopGetMain(), source, .commonModes)
        } else {
            context.release()
        }
    }

    func stop() {
        guard let source else { return }
        CFRunLoopSourceInvalidate(source)
        self.source = nil
        Unmanaged.passUnretained(self).release()
    }
}

/// Calls `onChange` with true when the screen is locked, false when it is unlocked.
@MainActor
final class ScreenLockObserver: NSObject {
    private let onChange: @MainActor (Bool) -> Void

    init(onChange: @escaping @MainActor (Bool) -> Void) { self.onChange = onChange }

    func start() {
        stop()
        // AppKit may suspend distributed notifications while the app is inactive, which is the
        // usual state of a menu bar app; only the selector API can ask for immediate delivery.
        let center = DistributedNotificationCenter.default()
        center.addObserver(
            self, selector: #selector(locked), name: Notification.Name("com.apple.screenIsLocked"),
            object: nil, suspensionBehavior: .deliverImmediately)
        center.addObserver(
            self, selector: #selector(unlocked), name: Notification.Name("com.apple.screenIsUnlocked"),
            object: nil, suspensionBehavior: .deliverImmediately)
    }

    func stop() { DistributedNotificationCenter.default().removeObserver(self) }

    deinit { DistributedNotificationCenter.default().removeObserver(self) }

    @objc private func locked() { onChange(true) }
    @objc private func unlocked() { onChange(false) }
}
