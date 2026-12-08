// TrueScroll — a menu-bar app that cleans up scroll events from third-party mice.
//
// 1. Drops stray "wrong-way" wheel ticks (encoder bounce) in the middle of a scroll.
// 2. Removes macOS scroll acceleration so every notch scrolls the same amount.
// 3. Optionally reverses wheel direction for the mouse only (trackpad untouched).
// 4. Minecraft mode: exactly 1 hotbar slot per notch while Minecraft is in front.
// 5. Shift fix: keeps Shift + wheel vertical, so Minecraft's hotbar doesn't reverse while sneaking.
//
// Only "non-continuous" scroll events (real mouse wheels) are touched.
// Trackpad and Magic Mouse events are continuous and pass straight through.

import Cocoa
import ServiceManagement

// MARK: - Settings

enum Key {
    static let filterOn = "filterOn"
    static let strength = "filterStrength"     // wrong-way ticks needed to accept a real reversal
    static let windowMs = "filterWindowMs"
    static let linear = "linear"
    static let lines = "linesPerNotch"
    static let minecraft = "minecraftMode"
    static let reverse = "reverse"
    static let clickGuard = "clickGuard"
    static let clickGuardMs = "clickGuardMs"
    static let shiftFix = "shiftFix"
}

let defaults = UserDefaults.standard
defaults.register(defaults: [
    Key.filterOn: true,
    Key.strength: 3,
    Key.windowMs: 1000.0,
    Key.linear: true,
    Key.lines: 3,
    Key.minecraft: true,
    Key.reverse: false,
    Key.clickGuard: true,
    Key.clickGuardMs: 200,
    Key.shiftFix: true,
])

// Cached copies read from the event tap (cheap, no UserDefaults lookups per event).
struct Config {
    var filterOn = defaults.bool(forKey: Key.filterOn)
    var strength = defaults.integer(forKey: Key.strength)
    var windowNs = UInt64(defaults.double(forKey: Key.windowMs) * 1_000_000)
    var linear = defaults.bool(forKey: Key.linear)
    var lines = defaults.integer(forKey: Key.lines)
    var minecraft = defaults.bool(forKey: Key.minecraft)
    var reverse = defaults.bool(forKey: Key.reverse)
    var clickGuard = defaults.bool(forKey: Key.clickGuard)
    var clickGuardNs = UInt64(defaults.integer(forKey: Key.clickGuardMs)) * 1_000_000
    var shiftFix = defaults.bool(forKey: Key.shiftFix)
}
var config = Config()
var minecraftInFront = false

// MARK: - Wrong-way tick filter

var lastDir = 0             // +1 / -1 direction of the last accepted tick
var lastTickNs: UInt64 = 0  // when the last tick (accepted or dropped) arrived
var oppositeCount = 0       // consecutive wrong-way ticks seen during a scroll
var blockedCount = 0        // shown in the menu
var clickBlockedCount = 0   // shown in the menu

// Click guard: pressing a button on cheap mice can wobble the wheel and send fake ticks.
var buttonsDown = 0
var lastButtonNs: UInt64 = 0

func noteButton(down: Bool) {
    let now = DispatchTime.now().uptimeNanoseconds
    buttonsDown = down ? buttonsDown + 1 : max(0, buttonsDown - 1)
    lastButtonNs = now
}

func inClickGuard(now: UInt64) -> Bool {
    config.clickGuard && (buttonsDown > 0 || now &- lastButtonNs < config.clickGuardNs)
}

/// Burst-aware direction lock.
/// After scrolling one way, that direction stays locked for `windowNs`. A wrong-way tick inside
/// the lock is held. It becomes a real reversal when either:
///   - the next wrong-way tick follows within `burstNs` (a deliberate flick: real flicks come
///     as rapid bursts, 12–60 ms apart; the wheel's stray ticks never do), or
///   - `strength` wrong-way ticks arrive in a row (a slow, deliberate reversal).
/// Otherwise the held ticks are thrown away. Confirmed reversals replay the held ticks.
/// Returns how many ticks to send now (0 = hold/drop this one).
let burstNs: UInt64 = 100_000_000
func filterTick(dir: Int, now: UInt64) -> Int {
    let gap = now &- lastTickNs
    let inLock = lastDir != 0 && gap < config.windowNs
    lastTickNs = now
    if !inLock || dir == lastDir {
        if oppositeCount > 0 { blockedCount += oppositeCount }   // held ticks turned out to be strays
        oppositeCount = 0
        lastDir = dir
        return 1
    }
    let burst = oppositeCount >= 1 && gap < burstNs
    oppositeCount += 1
    if oppositeCount < config.strength && !burst { return 0 }
    let n = oppositeCount                  // confirmed real reversal
    oppositeCount = 0
    lastDir = dir
    return n
}

// MARK: - Event tap

var eventTap: CFMachPort?

func handleScroll(_ event: CGEvent) -> CGEvent? {
    let now = DispatchTime.now().uptimeNanoseconds
    let cont = event.getIntegerValueField(.scrollWheelEventIsContinuous)
    let phase = event.getIntegerValueField(.scrollWheelEventScrollPhase)
    let mom = event.getIntegerValueField(.scrollWheelEventMomentumPhase)
    var fixed = event.getDoubleValueField(.scrollWheelEventFixedPtDeltaAxis1)
    var raw = event.getIntegerValueField(.scrollWheelEventDeltaAxis1)
    let shift = event.flags.contains(.maskShift)

    // Trackpads and Magic Mouse send gesture phases; leave those alone.
    // Some cheap mice mark wheel events "continuous" but with no phase, so still treat them as a wheel.
    if cont != 0 && (phase != 0 || mom != 0) { return event }

    // Shift fix: macOS turns Shift + mouse wheel into a sideways scroll, and Minecraft runs the
    // hotbar backwards for sideways scrolls, so it flips while you sneak. Remove Shift from the
    // scroll event (the game still sees Shift held via the keyboard) so it stays vertical.
    if config.shiftFix && shift {
        event.flags = event.flags.subtracting(.maskShift)
        if raw == 0 && fixed == 0 {   // already turned sideways: move it back to vertical
            raw = event.getIntegerValueField(.scrollWheelEventDeltaAxis2)
            fixed = event.getDoubleValueField(.scrollWheelEventFixedPtDeltaAxis2)
            let pt = event.getIntegerValueField(.scrollWheelEventPointDeltaAxis2)
            event.setIntegerValueField(.scrollWheelEventDeltaAxis1, value: raw)
            event.setDoubleValueField(.scrollWheelEventFixedPtDeltaAxis1, value: fixed)
            event.setIntegerValueField(.scrollWheelEventPointDeltaAxis1, value: pt)
            event.setIntegerValueField(.scrollWheelEventDeltaAxis2, value: 0)
            event.setDoubleValueField(.scrollWheelEventFixedPtDeltaAxis2, value: 0)
            event.setIntegerValueField(.scrollWheelEventPointDeltaAxis2, value: 0)
        }
    }

    let value = fixed != 0 ? fixed : Double(raw)
    if value == 0 { return event }   // horizontal-only scroll: untouched

    let dir = value > 0 ? 1 : -1
    if inClickGuard(now: now) {
        clickBlockedCount += 1
        return nil
    }
    var mult = 1
    if config.filterOn {
        mult = filterTick(dir: dir, now: now)
        if mult == 0 { return nil }
    }

    let outDir = config.reverse ? -dir : dir
    let useOne = config.minecraft && minecraftInFront

    if config.linear || useOne || config.reverse || mult > 1 {
        let lines = useOne ? 1 : (config.linear ? config.lines : max(1, Int(abs(value).rounded())))
        let amount = outDir * lines * mult
        event.setIntegerValueField(.scrollWheelEventDeltaAxis1, value: Int64(amount))
        event.setDoubleValueField(.scrollWheelEventFixedPtDeltaAxis1, value: Double(amount))
        event.setIntegerValueField(.scrollWheelEventPointDeltaAxis1, value: Int64(amount * 10))
    }
    return event
}

let tapCallback: CGEventTapCallBack = { _, type, event, _ in
    if type == .tapDisabledByTimeout || type == .tapDisabledByUserInput {
        if let tap = eventTap { CGEvent.tapEnable(tap: tap, enable: true) }
        return Unmanaged.passUnretained(event)
    }
    switch type {
    case .leftMouseDown, .rightMouseDown, .otherMouseDown:
        noteButton(down: true); return Unmanaged.passUnretained(event)
    case .leftMouseUp, .rightMouseUp, .otherMouseUp:
        noteButton(down: false); return Unmanaged.passUnretained(event)
    default: break
    }
    guard type == .scrollWheel else { return Unmanaged.passUnretained(event) }
    guard let out = handleScroll(event) else { return nil }
    return Unmanaged.passUnretained(out)
}

func startTap() -> Bool {
    if eventTap != nil { return true }
    let types: [CGEventType] = [.scrollWheel, .leftMouseDown, .leftMouseUp, .rightMouseDown,
                                .rightMouseUp, .otherMouseDown, .otherMouseUp]
    let mask = types.reduce(CGEventMask(0)) { $0 | (CGEventMask(1) << $1.rawValue) }
    guard let tap = CGEvent.tapCreate(tap: .cgSessionEventTap, place: .headInsertEventTap,
                                      options: .defaultTap, eventsOfInterest: mask,
                                      callback: tapCallback, userInfo: nil) else { return false }
    let source = CFMachPortCreateRunLoopSource(kCFAllocatorDefault, tap, 0)
    CFRunLoopAddSource(CFRunLoopGetMain(), source, .commonModes)
    CGEvent.tapEnable(tap: tap, enable: true)
    eventTap = tap
    return true
}

// MARK: - Minecraft detection

func isMinecraft(_ app: NSRunningApplication?) -> Bool {
    guard let app else { return false }
    let name = (app.localizedName ?? "").lowercased()
    let bundle = (app.bundleIdentifier ?? "").lowercased()
    let path = (app.executableURL?.path ?? "").lowercased()
    // Minecraft Java Edition runs as a "java" process; also match launchers like Prism / MultiMC.
    return name.contains("minecraft") || name == "java" || bundle.contains("java")
        || bundle.contains("minecraft") || path.contains("minecraft") || path.hasSuffix("/java")
}

// MARK: - Menu bar UI

final class AppDelegate: NSObject, NSApplicationDelegate, NSMenuDelegate {
    var statusItem: NSStatusItem!
    let menu = NSMenu()
    var permissionTimer: Timer?

    func applicationDidFinishLaunching(_ note: Notification) {
        statusItem = NSStatusBar.system.statusItem(withLength: NSStatusItem.variableLength)
        statusItem.button?.image = NSImage(systemSymbolName: "computermouse", accessibilityDescription: "TrueScroll")
        menu.delegate = self
        statusItem.menu = menu

        NSWorkspace.shared.notificationCenter.addObserver(
            forName: NSWorkspace.didActivateApplicationNotification, object: nil, queue: .main) { note in
            let app = note.userInfo?[NSWorkspace.applicationUserInfoKey] as? NSRunningApplication
            minecraftInFront = isMinecraft(app)
        }
        minecraftInFront = isMinecraft(NSWorkspace.shared.frontmostApplication)

        // Ask for Accessibility permission (shows the system prompt the first time).
        let opts = [kAXTrustedCheckOptionPrompt.takeUnretainedValue() as String: true] as CFDictionary
        if AXIsProcessTrustedWithOptions(opts), startTap() { return }
        statusItem.button?.appearsDisabled = true
        permissionTimer = Timer.scheduledTimer(withTimeInterval: 1, repeats: true) { [weak self] t in
            if AXIsProcessTrusted(), startTap() {
                t.invalidate()
                self?.statusItem.button?.appearsDisabled = false
            }
        }
    }

    // Rebuild the menu each time it opens so state is always current.
    func menuNeedsUpdate(_ menu: NSMenu) {
        menu.removeAllItems()
        if eventTap == nil {
            menu.addItem(info("⚠️ Needs Accessibility permission"))
            menu.addItem(action("Open Accessibility Settings…", #selector(openAX)))
            menu.addItem(.separator())
        }

        // Main menu: only what matters day to day.
        menu.addItem(toggle("Fix Shift scrolling", Key.shiftFix))
        menu.addItem(toggle("Block wrong-way ticks", Key.filterOn))

        // Everything else lives under "More".
        let more = NSMenu()
        if eventTap != nil {
            more.addItem(info("Blocked: \(blockedCount) stray, \(clickBlockedCount) from clicks"))
            more.addItem(.separator())
        }
        more.addItem(submenu("Ticks to change direction",
                             [("2 (light)", 2), ("3 (normal)", 3), ("4 (strong)", 4)], Key.strength))
        more.addItem(submenu("Direction lock time",
                             [500, 750, 1000, 1500].map { ("\($0) ms", $0) }, Key.windowMs))
        more.addItem(toggle("Ignore wheel while clicking", Key.clickGuard))
        more.addItem(submenu("Click guard time",
                             [100, 150, 200, 300, 400].map { ("\($0) ms", $0) }, Key.clickGuardMs))
        more.addItem(.separator())
        more.addItem(toggle("Steady speed", Key.linear))
        more.addItem(submenu("Lines per notch", (1...8).map { ("\($0)", $0) }, Key.lines))
        more.addItem(toggle("Minecraft: 1 slot per notch", Key.minecraft))
        more.addItem(toggle("Reverse wheel direction", Key.reverse))
        more.addItem(.separator())
        let login = action("Open at login", #selector(toggleLogin))
        login.state = SMAppService.mainApp.status == .enabled ? .on : .off
        more.addItem(login)
        let moreItem = NSMenuItem(title: "More", action: nil, keyEquivalent: "")
        moreItem.submenu = more
        menu.addItem(moreItem)

        menu.addItem(.separator())
        menu.addItem(action("Quit", #selector(quit), key: "q"))
    }

    func submenu(_ title: String, _ choices: [(String, Int)], _ key: String) -> NSMenuItem {
        let item = NSMenuItem(title: title, action: nil, keyEquivalent: "")
        let sub = NSMenu()
        for (label, v) in choices { sub.addItem(choice(label, key, v)) }
        item.submenu = sub
        return item
    }

    func info(_ title: String) -> NSMenuItem {
        let item = NSMenuItem(title: title, action: nil, keyEquivalent: "")
        item.isEnabled = false
        return item
    }
    func action(_ title: String, _ sel: Selector, key: String = "") -> NSMenuItem {
        let item = NSMenuItem(title: title, action: sel, keyEquivalent: key)
        item.target = self
        return item
    }
    func toggle(_ title: String, _ key: String) -> NSMenuItem {
        let item = action(title, #selector(flip(_:)))
        item.representedObject = key
        item.state = defaults.bool(forKey: key) ? .on : .off
        return item
    }
    func choice(_ title: String, _ key: String, _ value: Int) -> NSMenuItem {
        let item = action(title, #selector(pick(_:)))
        item.representedObject = [key, value] as [Any]
        item.state = defaults.integer(forKey: key) == value ? .on : .off
        return item
    }

    @objc func flip(_ sender: NSMenuItem) {
        guard let key = sender.representedObject as? String else { return }
        defaults.set(!defaults.bool(forKey: key), forKey: key)
        config = Config()
    }
    @objc func pick(_ sender: NSMenuItem) {
        guard let pair = sender.representedObject as? [Any], let key = pair[0] as? String else { return }
        defaults.set(pair[1], forKey: key)
        config = Config()
    }
    @objc func openAX() {
        NSWorkspace.shared.open(URL(string: "x-apple.systempreferences:com.apple.preference.security?Privacy_Accessibility")!)
    }
    @objc func toggleLogin() {
        do {
            if SMAppService.mainApp.status == .enabled { try SMAppService.mainApp.unregister() }
            else { try SMAppService.mainApp.register() }
        } catch {
            let alert = NSAlert()
            alert.messageText = "Couldn't change Open at login"
            alert.informativeText = "Move TrueScroll.app into your Applications folder and try again.\n\n\(error.localizedDescription)"
            alert.runModal()
        }
    }
    @objc func quit() { NSApp.terminate(nil) }
}

// Startup: the uninstaller runs the app with --unregister to remove it from Login Items.
if CommandLine.arguments.contains("--unregister") { try? SMAppService.mainApp.unregister(); exit(0) }
let others = NSRunningApplication.runningApplications(withBundleIdentifier: Bundle.main.bundleIdentifier ?? "")
    .filter { $0.processIdentifier != getpid() }
if !others.isEmpty { exit(0) }   // already running: two copies would filter every scroll twice
if !defaults.bool(forKey: "loginItemSet") {   // start at login by default, once; the menu can turn it off
    try? SMAppService.mainApp.register()
    defaults.set(true, forKey: "loginItemSet")
}

let app = NSApplication.shared
let delegate = AppDelegate()
app.delegate = delegate
app.setActivationPolicy(.accessory)
app.run()
