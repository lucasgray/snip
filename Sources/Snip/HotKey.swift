import Carbon.HIToolbox

struct KeyCombo {
    let keyCode: Int
    let modifiers: Int
    let label: String
}

final class HotKeys {
    private var references: [EventHotKeyRef] = []
    private var handler: EventHandlerRef?
    private let action: () -> Void

    private(set) var unavailable: [KeyCombo] = []

    init(_ combos: [KeyCombo], action: @escaping () -> Void) {
        self.action = action

        var event = EventTypeSpec(
            eventClass: OSType(kEventClassKeyboard),
            eventKind: UInt32(kEventHotKeyPressed)
        )
        let owner = Unmanaged.passUnretained(self).toOpaque()

        InstallEventHandler(GetApplicationEventTarget(), { _, _, owner in
            guard let owner else { return noErr }

            Unmanaged<HotKeys>.fromOpaque(owner).takeUnretainedValue().action()

            return noErr
        }, 1, &event, owner, &handler)

        for (index, combo) in combos.enumerated() {
            var reference: EventHotKeyRef?
            let status = RegisterEventHotKey(
                UInt32(combo.keyCode),
                UInt32(combo.modifiers),
                EventHotKeyID(signature: 0x534E_4950, id: UInt32(index + 1)),
                GetApplicationEventTarget(),
                0,
                &reference
            )

            if status == noErr, let reference {
                references.append(reference)
            } else {
                unavailable.append(combo)
            }
        }
    }

    deinit {
        references.forEach { UnregisterEventHotKey($0) }
        if let handler { RemoveEventHandler(handler) }
    }
}
