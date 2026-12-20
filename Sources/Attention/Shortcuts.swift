import AppKit
import Carbon.HIToolbox

enum Shortcut: UInt32, CaseIterable {
    case create, find, hide, clickThrough

    var binding: (key: String, code: Int, control: Bool) {
        switch self {
        case .create: ("n", kVK_ANSI_N, false)
        case .find: ("j", kVK_ANSI_J, false)
        case .hide: ("h", kVK_ANSI_H, true)
        case .clickThrough: ("p", kVK_ANSI_P, true)
        }
    }
}

@MainActor
final class Shortcuts {
    private var handler: EventHandlerRef?
    private var hotKeys: [EventHotKeyRef] = []
    private let handle: (Shortcut) -> Void
    init(_ handle: @escaping (Shortcut) -> Void) { self.handle = handle }

    func unregister() {
        for key in hotKeys { UnregisterEventHotKey(key) }
        hotKeys.removeAll()
        if let handler { RemoveEventHandler(handler) }
        handler = nil
    }

    func register() -> Bool {
        unregister()
        var spec = EventTypeSpec(eventClass: OSType(kEventClassKeyboard), eventKind: UInt32(kEventHotKeyPressed))
        let result = InstallEventHandler(
            GetApplicationEventTarget(),
            { _, event, data in
                guard let event, let data else { return OSStatus(eventNotHandledErr) }
                var value = EventHotKeyID()
                let status = GetEventParameter(
                    event, EventParamName(kEventParamDirectObject),
                    EventParamType(typeEventHotKeyID), nil,
                    MemoryLayout<EventHotKeyID>.size, nil, &value)
                guard status == noErr, value.signature == 0x4174_746E, let shortcut = Shortcut(rawValue: value.id)
                else { return OSStatus(eventNotHandledErr) }
                let controller = Unmanaged<Shortcuts>.fromOpaque(data).takeUnretainedValue()
                MainActor.assumeIsolated { controller.handle(shortcut) }
                return noErr
            }, 1, &spec, Unmanaged.passUnretained(self).toOpaque(), &handler)
        guard result == noErr else { return false }
        for shortcut in Shortcut.allCases {
            var ref: EventHotKeyRef?
            let id = EventHotKeyID(signature: 0x4174_746E, id: shortcut.rawValue)
            let binding = shortcut.binding
            let mods = binding.control ? controlKey | optionKey | cmdKey : optionKey | cmdKey
            let status = RegisterEventHotKey(UInt32(binding.code), UInt32(mods), id, GetApplicationEventTarget(), 0, &ref)
            if status == noErr, let ref { hotKeys.append(ref) }
        }
        return hotKeys.count == Shortcut.allCases.count
    }
}
