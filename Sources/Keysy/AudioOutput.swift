import AppKit
import CoreAudio
import SwiftUI

/// A macOS audio output device reported by CoreAudio.
struct AudioOutputDevice: Identifiable, Hashable {
    let deviceID: AudioDeviceID
    let uid: String
    let name: String
    let transportType: UInt32

    var id: String { uid }

    var symbol: String {
        switch transportType {
        case kAudioDeviceTransportTypeBluetooth, kAudioDeviceTransportTypeBluetoothLE:
            return "headphones"
        case kAudioDeviceTransportTypeBuiltIn:
            return "speaker.wave.2"
        case kAudioDeviceTransportTypeDisplayPort, kAudioDeviceTransportTypeHDMI:
            return "display"
        case kAudioDeviceTransportTypeAirPlay:
            return "airplayaudio"
        case kAudioDeviceTransportTypeUSB:
            return "hifispeaker"
        case kAudioDeviceTransportTypeVirtual, kAudioDeviceTransportTypeAggregate:
            return "waveform"
        default:
            return "speaker.wave.2"
        }
    }
}

/// Persisted shortcut for one specific audio output device.
struct AudioDeviceBinding: Codable, Identifiable, Hashable {
    let uid: String
    var name: String
    var shortcut: KeyCombo

    var id: String { uid }
}

/// Action executed by Remapper when an audio shortcut fires.
enum AudioCommand: Hashable {
    case cycleNext
    case select(uid: String, name: String)

    func perform() {
        switch self {
        case .cycleNext:
            AudioOutputManager.shared.cycleNext()
        case .select(let uid, let name):
            AudioOutputManager.shared.select(uid: uid, fallbackName: name)
        }
    }
}

/// Backup payload for Audio Output shortcuts.
struct AudioBackup: Codable, Equatable {
    var cycleNext: KeyCombo?
    var devices: [AudioDeviceBinding]

    var count: Int { (cycleNext == nil ? 0 : 1) + devices.count }
}

// MARK: - CoreAudio manager

/// Reads/switches the macOS default audio output device and tracks hot-plug changes live.
final class AudioOutputManager: ObservableObject {
    static let shared = AudioOutputManager()

    @Published private(set) var devices: [AudioOutputDevice] = []
    @Published private(set) var currentUID: String?

    private var devicesListener: AudioObjectPropertyListenerBlock?
    private var defaultListener: AudioObjectPropertyListenerBlock?

    private init() {
        refresh()
        installListeners()
    }

    func refresh() {
        let list = Self.fetchOutputDevices()
        let curID = Self.defaultOutputDeviceID()
        let curUID = curID.flatMap { id in list.first { $0.deviceID == id }?.uid ?? Self.stringProperty(id, kAudioDevicePropertyDeviceUID) }
        devices = list
        currentUID = curUID
        AudioShortcutStore.shared.updateNames(from: list)
    }

    /// Switches macOS default output (and system alert output when supported) to `device`.
    @discardableResult
    func setDefaultOutput(_ device: AudioOutputDevice, showHUD: Bool = true) -> Bool {
        var devID = device.deviceID
        var addr = AudioObjectPropertyAddress(
            mSelector: kAudioHardwarePropertyDefaultOutputDevice,
            mScope: kAudioObjectPropertyScopeGlobal,
            mElement: kAudioObjectPropertyElementMain
        )
        let status = AudioObjectSetPropertyData(
            AudioObjectID(kAudioObjectSystemObject), &addr, 0, nil,
            UInt32(MemoryLayout<AudioDeviceID>.size), &devID
        )
        guard status == noErr else { return false }

        // Best-effort: keep system sound effects aligned with the chosen output device.
        var sysAddr = AudioObjectPropertyAddress(
            mSelector: kAudioHardwarePropertyDefaultSystemOutputDevice,
            mScope: kAudioObjectPropertyScopeGlobal,
            mElement: kAudioObjectPropertyElementMain
        )
        _ = AudioObjectSetPropertyData(
            AudioObjectID(kAudioObjectSystemObject), &sysAddr, 0, nil,
            UInt32(MemoryLayout<AudioDeviceID>.size), &devID
        )

        currentUID = device.uid
        if showHUD { AudioHUD.shared.show(symbol: device.symbol, title: device.name) }
        return true
    }

    func select(uid: String, fallbackName: String) {
        refresh()
        if let dev = devices.first(where: { $0.uid == uid }) ?? devices.first(where: { $0.name == fallbackName }) {
            _ = setDefaultOutput(dev, showHUD: true)
        } else {
            AudioHUD.shared.show(symbol: "speaker.slash", title: fallbackName, subtitle: "Not connected")
        }
    }

    func cycleNext() {
        refresh()
        guard !devices.isEmpty else {
            AudioHUD.shared.show(symbol: "speaker.slash", title: "No output devices")
            return
        }
        let next: AudioOutputDevice
        if let cur = currentUID, let idx = devices.firstIndex(where: { $0.uid == cur }) {
            next = devices[(idx + 1) % devices.count]
        } else {
            next = devices[0]
        }
        _ = setDefaultOutput(next, showHUD: true)
    }

    // MARK: Listeners

    private func installListeners() {
        let sys = AudioObjectID(kAudioObjectSystemObject)
        var devAddr = AudioObjectPropertyAddress(
            mSelector: kAudioHardwarePropertyDevices,
            mScope: kAudioObjectPropertyScopeGlobal,
            mElement: kAudioObjectPropertyElementMain
        )
        let devBlock: AudioObjectPropertyListenerBlock = { [weak self] _, _ in
            DispatchQueue.main.async { self?.refresh() }
        }
        devicesListener = devBlock
        AudioObjectAddPropertyListenerBlock(sys, &devAddr, DispatchQueue.main, devBlock)

        var defAddr = AudioObjectPropertyAddress(
            mSelector: kAudioHardwarePropertyDefaultOutputDevice,
            mScope: kAudioObjectPropertyScopeGlobal,
            mElement: kAudioObjectPropertyElementMain
        )
        let defBlock: AudioObjectPropertyListenerBlock = { [weak self] _, _ in
            DispatchQueue.main.async { self?.refresh() }
        }
        defaultListener = defBlock
        AudioObjectAddPropertyListenerBlock(sys, &defAddr, DispatchQueue.main, defBlock)
    }

    // MARK: CoreAudio queries

    private static func defaultOutputDeviceID() -> AudioDeviceID? {
        var addr = AudioObjectPropertyAddress(
            mSelector: kAudioHardwarePropertyDefaultOutputDevice,
            mScope: kAudioObjectPropertyScopeGlobal,
            mElement: kAudioObjectPropertyElementMain
        )
        var id = AudioDeviceID(0)
        var size = UInt32(MemoryLayout<AudioDeviceID>.size)
        guard AudioObjectGetPropertyData(AudioObjectID(kAudioObjectSystemObject), &addr, 0, nil, &size, &id) == noErr,
              id != kAudioObjectUnknown else { return nil }
        return id
    }

    private static func fetchOutputDevices() -> [AudioOutputDevice] {
        var addr = AudioObjectPropertyAddress(
            mSelector: kAudioHardwarePropertyDevices,
            mScope: kAudioObjectPropertyScopeGlobal,
            mElement: kAudioObjectPropertyElementMain
        )
        var size: UInt32 = 0
        guard AudioObjectGetPropertyDataSize(AudioObjectID(kAudioObjectSystemObject), &addr, 0, nil, &size) == noErr,
              size > 0 else { return [] }
        let count = Int(size) / MemoryLayout<AudioDeviceID>.size
        var ids = [AudioDeviceID](repeating: 0, count: count)
        guard AudioObjectGetPropertyData(AudioObjectID(kAudioObjectSystemObject), &addr, 0, nil, &size, &ids) == noErr
        else { return [] }

        return ids.compactMap { id -> AudioOutputDevice? in
            guard isAlive(id), hasOutputChannels(id),
                  let uid = stringProperty(id, kAudioDevicePropertyDeviceUID),
                  let name = stringProperty(id, kAudioObjectPropertyName) else { return nil }
            let transport = uint32Property(id, kAudioDevicePropertyTransportType) ?? 0
            return AudioOutputDevice(deviceID: id, uid: uid, name: name, transportType: transport)
        }
        .sorted { $0.name.localizedCaseInsensitiveCompare($1.name) == .orderedAscending }
    }

    private static func isAlive(_ id: AudioDeviceID) -> Bool {
        (uint32Property(id, kAudioDevicePropertyDeviceIsAlive) ?? 1) != 0
    }

    private static func hasOutputChannels(_ id: AudioDeviceID) -> Bool {
        var addr = AudioObjectPropertyAddress(
            mSelector: kAudioDevicePropertyStreamConfiguration,
            mScope: kAudioDevicePropertyScopeOutput,
            mElement: kAudioObjectPropertyElementMain
        )
        var size: UInt32 = 0
        guard AudioObjectGetPropertyDataSize(id, &addr, 0, nil, &size) == noErr, size > 0 else { return false }
        let raw = UnsafeMutableRawPointer.allocate(byteCount: Int(size), alignment: MemoryLayout<AudioBufferList>.alignment)
        defer { raw.deallocate() }
        guard AudioObjectGetPropertyData(id, &addr, 0, nil, &size, raw) == noErr else { return false }
        let list = UnsafeMutableAudioBufferListPointer(raw.assumingMemoryBound(to: AudioBufferList.self))
        return list.contains { $0.mNumberChannels > 0 }
    }

    private static func stringProperty(_ id: AudioDeviceID, _ selector: AudioObjectPropertySelector) -> String? {
        var addr = AudioObjectPropertyAddress(
            mSelector: selector,
            mScope: kAudioObjectPropertyScopeGlobal,
            mElement: kAudioObjectPropertyElementMain
        )
        var cf: Unmanaged<CFString>?
        var size = UInt32(MemoryLayout<Unmanaged<CFString>?>.size)
        guard AudioObjectGetPropertyData(id, &addr, 0, nil, &size, &cf) == noErr else { return nil }
        return cf?.takeRetainedValue() as String?
    }

    private static func uint32Property(_ id: AudioDeviceID, _ selector: AudioObjectPropertySelector) -> UInt32? {
        var addr = AudioObjectPropertyAddress(
            mSelector: selector,
            mScope: kAudioObjectPropertyScopeGlobal,
            mElement: kAudioObjectPropertyElementMain
        )
        var value: UInt32 = 0
        var size = UInt32(MemoryLayout<UInt32>.size)
        guard AudioObjectGetPropertyData(id, &addr, 0, nil, &size, &value) == noErr else { return nil }
        return value
    }
}

// MARK: - Shortcut store

/// User-chosen global shortcuts for audio output switching. Nothing is assigned by default.
final class AudioShortcutStore: ObservableObject {
    static let shared = AudioShortcutStore()
    private static let key = "audioOutputShortcuts"

    @Published private(set) var cycleNextShortcut: KeyCombo?
    @Published private(set) var bindings: [AudioDeviceBinding] = []

    private init() {
        if let data = UserDefaults.standard.data(forKey: Self.key),
           let saved = try? JSONDecoder().decode(AudioBackup.self, from: data) {
            cycleNextShortcut = saved.cycleNext
            bindings = saved.devices
        }
    }

    var activeCount: Int { (cycleNextShortcut == nil ? 0 : 1) + bindings.count }

    func shortcut(forDeviceUID uid: String) -> KeyCombo? {
        bindings.first { $0.uid == uid }?.shortcut
    }

    func setCycleNext(_ combo: KeyCombo?) {
        cycleNextShortcut = combo
        persist()
    }

    func set(_ combo: KeyCombo?, forDeviceUID uid: String, name: String) {
        if let combo {
            if let i = bindings.firstIndex(where: { $0.uid == uid }) {
                bindings[i].shortcut = combo
                bindings[i].name = name
            } else {
                bindings.append(AudioDeviceBinding(uid: uid, name: name, shortcut: combo))
            }
        } else {
            bindings.removeAll { $0.uid == uid }
        }
        persist()
    }

    /// Keeps saved display names in sync if a device was renamed in macOS.
    func updateNames(from connected: [AudioOutputDevice]) {
        let byUID = Dictionary(uniqueKeysWithValues: connected.map { ($0.uid, $0.name) })
        var changed = false
        for i in bindings.indices {
            if let latest = byUID[bindings[i].uid], bindings[i].name != latest {
                bindings[i].name = latest
                changed = true
            }
        }
        if changed { persist() }
    }

    /// Bindings whose devices are not currently connected.
    func disconnectedBindings(connectedUIDs: Set<String>) -> [AudioDeviceBinding] {
        bindings.filter { !connectedUIDs.contains($0.uid) }
    }

    func exportSettings() -> AudioBackup {
        AudioBackup(cycleNext: cycleNextShortcut, devices: bindings)
    }

    func replaceAll(_ backup: AudioBackup) {
        cycleNextShortcut = backup.cycleNext
        bindings = backup.devices
        persist()
    }

    var table: [KeyCombo: AudioCommand] {
        var t: [KeyCombo: AudioCommand] = [:]
        if let k = cycleNextShortcut { t[k] = .cycleNext }
        for b in bindings where t[b.shortcut] == nil {
            t[b.shortcut] = .select(uid: b.uid, name: b.name)
        }
        return t
    }

    /// Shortcuts assigned to more than one audio action.
    var duplicateTriggers: Set<KeyCombo> {
        var seen: Set<KeyCombo> = [], dup: Set<KeyCombo> = []
        if let k = cycleNextShortcut { seen.insert(k) }
        for b in bindings { if !seen.insert(b.shortcut).inserted { dup.insert(b.shortcut) } }
        return dup
    }

    private func persist() {
        let payload = AudioBackup(cycleNext: cycleNextShortcut, devices: bindings)
        if let data = try? JSONEncoder().encode(payload) {
            UserDefaults.standard.set(data, forKey: Self.key)
        }
        NotificationCenter.default.post(name: RuleStore.changed, object: nil)
    }
}

// MARK: - On-screen HUD

/// Brief non-activating toast shown when a shortcut switches the audio output device.
final class AudioHUD {
    static let shared = AudioHUD()

    private var panel: NSPanel?
    private var dismissWork: DispatchWorkItem?
    private var showToken = 0

    private init() {}

    func show(symbol: String, title: String, subtitle: String? = nil) {
        dismissWork?.cancel()
        showToken &+= 1
        let token = showToken

        let content = AudioHUDView(symbol: symbol, title: title, subtitle: subtitle)
        let hosting = NSHostingView(rootView: content)
        let size = hosting.fittingSize
        let width = max(210, min(size.width, 420))
        let height = size.height

        let screen = NSScreen.main ?? NSScreen.screens.first
        let visible = screen?.visibleFrame ?? NSRect(x: 0, y: 0, width: 1280, height: 800)
        let origin = NSPoint(
            x: visible.midX - width / 2,
            y: visible.minY + 96
        )
        let frame = NSRect(origin: origin, size: NSSize(width: width, height: height))

        let p = panel ?? makePanel()
        p.contentView = hosting
        p.setFrame(frame, display: true)
        NSAnimationContext.runAnimationGroup { ctx in
            ctx.duration = 0
            p.animator().alphaValue = 1
        }
        p.orderFrontRegardless()
        panel = p

        let work = DispatchWorkItem { [weak self] in
            guard let self, self.showToken == token, let panel = self.panel else { return }
            NSAnimationContext.runAnimationGroup { ctx in
                ctx.duration = 0.25
                panel.animator().alphaValue = 0
            } completionHandler: {
                if self.showToken == token { panel.orderOut(nil) }
            }
        }
        dismissWork = work
        DispatchQueue.main.asyncAfter(deadline: .now() + 1.3, execute: work)
    }

    private func makePanel() -> NSPanel {
        let p = NSPanel(
            contentRect: .zero,
            styleMask: [.borderless, .nonactivatingPanel],
            backing: .buffered,
            defer: false
        )
        p.isOpaque = false
        p.backgroundColor = .clear
        p.level = .statusBar
        p.hasShadow = true
        p.ignoresMouseEvents = true
        p.collectionBehavior = [.canJoinAllSpaces, .transient, .ignoresCycle]
        return p
    }
}

private struct AudioHUDView: View {
    let symbol: String
    let title: String
    let subtitle: String?

    var body: some View {
        HStack(spacing: 12) {
            Image(systemName: symbol)
                .font(.system(size: 20, weight: .medium))
                .foregroundStyle(.primary)
                .frame(width: 26)
            VStack(alignment: .leading, spacing: 2) {
                Text(title)
                    .font(.system(size: 14, weight: .semibold))
                    .lineLimit(1)
                if let subtitle {
                    Text(subtitle)
                        .font(.system(size: 12))
                        .foregroundStyle(.secondary)
                        .lineLimit(1)
                }
            }
        }
        .padding(.horizontal, 18)
        .padding(.vertical, 12)
        .background(.ultraThinMaterial, in: RoundedRectangle(cornerRadius: 14, style: .continuous))
        .overlay(
            RoundedRectangle(cornerRadius: 14, style: .continuous)
                .strokeBorder(Color.primary.opacity(0.12), lineWidth: 0.5)
        )
    }
}
