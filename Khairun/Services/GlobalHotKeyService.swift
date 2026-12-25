import Carbon.HIToolbox
import Foundation

/// Registers a system-wide Carbon hotkey (no Accessibility permission required)
/// to toggle the Khairun Quick Switcher Command Palette from any application.
final class GlobalHotKeyService {
    static let shared = GlobalHotKeyService()

    var onTrigger: (() -> Void)?

    private var eventHandlerRef: EventHandlerRef?
    private var hotKeyRef: EventHotKeyRef?
    private let hotKeySignature: OSType = 0x4B48524E // 'KHRN'
    private let hotKeyIDNumber: UInt32 = 1

    private init() {}

    deinit {
        unregister()
    }

    func updateFromSettings() {
        if AppSettings.isGlobalHotKeyEnabled {
            register(preset: AppSettings.globalHotKeyPreset)
        } else {
            unregister()
        }
    }

    func register(preset: GlobalHotKeyPreset) {
        unregister()
        installHandlerIfNeeded()

        let hotKeyID = EventHotKeyID(signature: hotKeySignature, id: hotKeyIDNumber)
        var ref: EventHotKeyRef?
        let status = RegisterEventHotKey(
            preset.keyCode,
            preset.carbonModifiers,
            hotKeyID,
            GetApplicationEventTarget(),
            0,
            &ref
        )
        if status == noErr {
            hotKeyRef = ref
        }
    }

    func unregister() {
        if let hotKeyRef {
            UnregisterEventHotKey(hotKeyRef)
            self.hotKeyRef = nil
        }
    }

    private func installHandlerIfNeeded() {
        guard eventHandlerRef == nil else { return }

        var eventType = EventTypeSpec(
            eventClass: OSType(kEventClassKeyboard),
            eventKind: UInt32(kEventHotKeyPressed)
        )

        let selfPtr = Unmanaged.passUnretained(self).toOpaque()
        let callback: EventHandlerUPP = { _, event, userData in
            guard let userData, let event else { return noErr }
            var hotKeyID = EventHotKeyID()
            let err = GetEventParameter(
                event,
                EventParamName(kEventParamDirectObject),
                EventParamType(typeEventHotKeyID),
                nil,
                MemoryLayout<EventHotKeyID>.size,
                nil,
                &hotKeyID
            )
            if err == noErr {
                let service = Unmanaged<GlobalHotKeyService>.fromOpaque(userData).takeUnretainedValue()
                if hotKeyID.signature == service.hotKeySignature && hotKeyID.id == service.hotKeyIDNumber {
                    DispatchQueue.main.async {
                        service.onTrigger?()
                    }
                }
            }
            return noErr
        }

        InstallEventHandler(
            GetApplicationEventTarget(),
            callback,
            1,
            &eventType,
            selfPtr,
            &eventHandlerRef
        )
    }
}
