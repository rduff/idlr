import AppKit
import IOKit.pwr_mgt
import ApplicationServices

class AppDelegate: NSObject, NSApplicationDelegate, NSMenuDelegate {
    private var statusItem: NSStatusItem!
    private var timer: Timer?
    private var deadlineTimer: Timer?
    private var isActive = true
    private var deadline: Date?
    private weak var toggleMenuItem: NSMenuItem?
    private weak var deadlineStatusItem: NSMenuItem?
    private weak var accessibilityMenuItem: NSMenuItem?
    private var pmAssertionID: IOPMAssertionID = 0

    func applicationDidFinishLaunching(_ notification: Notification) {
        NSApp.setActivationPolicy(.accessory)
        Self.diag("launch ax=\(AXIsProcessTrusted()) bundle=\(Bundle.main.bundlePath)")
        setupMenuBar()
        scheduleTimer()
        createPMAssertion()
    }

    // Off unless asked for: defaults write com.idlr.app DiagnosticLog -bool YES
    private static let diagEnabled = UserDefaults.standard.bool(forKey: "DiagnosticLog")
    private static let diagURL = URL(fileURLWithPath: "/tmp/idlr.log")
    private static let diagFormatter: ISO8601DateFormatter = {
        let f = ISO8601DateFormatter()
        f.formatOptions = [.withInternetDateTime, .withFractionalSeconds]
        return f
    }()
    static func diag(_ msg: String) {
        guard diagEnabled else { return }
        let line = "[\(diagFormatter.string(from: Date()))] \(msg)\n"
        guard let data = line.data(using: .utf8) else { return }
        if let handle = try? FileHandle(forWritingTo: diagURL) {
            defer { try? handle.close() }
            _ = try? handle.seekToEnd()
            try? handle.write(contentsOf: data)
        } else {
            try? data.write(to: diagURL)
        }
    }

    func applicationWillTerminate(_ notification: Notification) {
        timer?.invalidate()
        deadlineTimer?.invalidate()
        releasePMAssertion()
    }

    private func createPMAssertion() {
        guard pmAssertionID == 0 else { return }
        let result = IOPMAssertionCreateWithName(
            kIOPMAssertPreventUserIdleDisplaySleep as CFString,
            IOPMAssertionLevel(kIOPMAssertionLevelOn),
            "idlr preventing idle display sleep" as CFString,
            &pmAssertionID
        )
        Self.diag("createPMAssertion result=\(result) id=\(pmAssertionID)")
    }

    private func releasePMAssertion() {
        guard pmAssertionID != 0 else { return }
        IOPMAssertionRelease(pmAssertionID)
        pmAssertionID = 0
    }

    private func setupMenuBar() {
        statusItem = NSStatusBar.system.statusItem(withLength: NSStatusItem.squareLength)
        updateIcon()

        let menu = NSMenu()

        let toggle = NSMenuItem(title: "Pause", action: #selector(toggleActive), keyEquivalent: "")
        toggle.target = self
        toggleMenuItem = toggle
        menu.addItem(toggle)

        let deadlineStatus = NSMenuItem(title: "", action: nil, keyEquivalent: "")
        deadlineStatus.isHidden = true
        deadlineStatus.isEnabled = false
        deadlineStatusItem = deadlineStatus
        menu.addItem(deadlineStatus)

        menu.addItem(.separator())

        let untilSub = NSMenu()
        untilSub.addItem(makePresetItem(title: "1 Hour", action: #selector(setDeadline1Hour)))
        untilSub.addItem(makePresetItem(title: "2 Hours", action: #selector(setDeadline2Hours)))
        untilSub.addItem(makePresetItem(title: "5:00 PM", action: #selector(setDeadline5PM)))
        untilSub.addItem(makePresetItem(title: "Midnight", action: #selector(setDeadlineMidnight)))
        untilSub.addItem(.separator())
        untilSub.addItem(makePresetItem(title: "Other…", action: #selector(pickCustomDeadline)))
        untilSub.addItem(.separator())
        untilSub.addItem(makePresetItem(title: "Clear Deadline", action: #selector(clearDeadline)))

        let untilHeader = NSMenuItem(title: "Active Until", action: nil, keyEquivalent: "")
        untilHeader.submenu = untilSub
        menu.addItem(untilHeader)

        menu.addItem(.separator())

        let axItem = NSMenuItem(title: "", action: nil, keyEquivalent: "")
        axItem.target = self
        accessibilityMenuItem = axItem
        menu.addItem(axItem)

        menu.addItem(.separator())

        let quit = NSMenuItem(title: "Quit idlr", action: #selector(NSApplication.terminate(_:)), keyEquivalent: "q")
        menu.addItem(quit)

        menu.delegate = self
        statusItem.menu = menu
        updateAccessibilityMenuItem()
    }

    func menuWillOpen(_ menu: NSMenu) {
        updateAccessibilityMenuItem()
    }

    private func updateAccessibilityMenuItem() {
        guard let item = accessibilityMenuItem else { return }
        if AXIsProcessTrusted() {
            item.title = "Accessibility: Active"
            item.action = nil
            item.isEnabled = false
        } else {
            item.title = "Enable Accessibility Access…"
            item.action = #selector(requestAccessibility)
            item.isEnabled = true
        }
    }

    @objc private func requestAccessibility() {
        // Opens System Settings > Privacy & Security > Accessibility
        let options = [kAXTrustedCheckOptionPrompt.takeUnretainedValue() as String: true]
        AXIsProcessTrustedWithOptions(options as CFDictionary)
    }

    private func makePresetItem(title: String, action: Selector) -> NSMenuItem {
        let item = NSMenuItem(title: title, action: action, keyEquivalent: "")
        item.target = self
        return item
    }

    @objc private func setDeadline1Hour() {
        setDeadline(Date().addingTimeInterval(3600))
    }

    @objc private func setDeadline2Hours() {
        setDeadline(Date().addingTimeInterval(7200))
    }

    @objc private func setDeadline5PM() {
        setDeadlineAt(hour: 17, minute: 0)
    }

    @objc private func setDeadlineMidnight() {
        setDeadlineAt(hour: 0, minute: 0)
    }

    @objc private func pickCustomDeadline() {
        let picker = NSDatePicker(frame: NSRect(x: 0, y: 0, width: 180, height: 24))
        picker.datePickerStyle = .textFieldAndStepper
        picker.datePickerElements = [.hourMinute]
        picker.dateValue = Date().addingTimeInterval(3600)

        let alert = NSAlert()
        alert.messageText = "Stay active until…"
        alert.informativeText = "If the time has already passed today, idlr uses the same time tomorrow."
        alert.addButton(withTitle: "OK")
        alert.addButton(withTitle: "Cancel")
        alert.accessoryView = picker

        NSApp.activate(ignoringOtherApps: true)

        guard alert.runModal() == .alertFirstButtonReturn else { return }

        let comps = Calendar.current.dateComponents([.hour, .minute], from: picker.dateValue)
        setDeadlineAt(hour: comps.hour ?? 0, minute: comps.minute ?? 0)
    }

    @objc private func clearDeadline() {
        deadline = nil
        deadlineTimer?.invalidate()
        deadlineTimer = nil
        updateDeadlineUI()
        updateIcon()
    }

    private func setDeadlineAt(hour: Int, minute: Int) {
        let cal = Calendar.current
        let now = Date()
        var components = cal.dateComponents([.year, .month, .day], from: now)
        components.hour = hour
        components.minute = minute
        components.second = 0
        guard var target = cal.date(from: components) else { return }
        if target <= now {
            target = cal.date(byAdding: .day, value: 1, to: target) ?? target
        }
        setDeadline(target)
    }

    private func setDeadline(_ date: Date) {
        deadline = date
        if !isActive {
            isActive = true
            toggleMenuItem?.title = "Pause"
            scheduleTimer()
            createPMAssertion()
        }
        deadlineTimer?.invalidate()
        let interval = date.timeIntervalSinceNow
        if interval > 0 {
            let t = Timer.scheduledTimer(withTimeInterval: interval, repeats: false) { [weak self] _ in
                self?.deadlineReached()
            }
            RunLoop.main.add(t, forMode: .common)
            deadlineTimer = t
        }
        updateIcon()
        updateDeadlineUI()
    }

    private func deadlineReached() {
        deadline = nil
        deadlineTimer = nil
        if isActive {
            isActive = false
            toggleMenuItem?.title = "Resume"
            timer?.invalidate()
            timer = nil
            releasePMAssertion()
        }
        updateIcon()
        updateDeadlineUI()
    }

    private func updateDeadlineUI() {
        guard let item = deadlineStatusItem else { return }
        if let deadline = deadline {
            item.title = "Active until \(Self.timeFormatter.string(from: deadline))"
            item.isHidden = false
        } else {
            item.isHidden = true
        }
    }

    private static let timeFormatter: DateFormatter = {
        let f = DateFormatter()
        f.timeStyle = .short
        f.dateStyle = .none
        return f
    }()

    private func updateIcon() {
        let description = isActive ? "idlr, active" : "idlr, paused"
        // cup.and.heat.waves needs macOS 15; without a fallback the menu bar item is blank on 13 and 14.
        let symbolNames = isActive ? ["cup.and.heat.waves", "cup.and.saucer.fill"] : ["moon.zzz"]
        statusItem.button?.image = symbolNames.lazy
            .compactMap { NSImage(systemSymbolName: $0, accessibilityDescription: description) }
            .first
        let tip: String
        if isActive {
            if let deadline = deadline {
                tip = "idlr: active until \(Self.timeFormatter.string(from: deadline))"
            } else {
                tip = "idlr: active"
            }
        } else {
            tip = "idlr: paused"
        }
        statusItem.button?.toolTip = tip
    }

    private func scheduleTimer() {
        timer?.invalidate()
        let t = Timer.scheduledTimer(withTimeInterval: 60, repeats: true) { [weak self] _ in
            self?.nudgeIdleTimer()
        }
        t.tolerance = 5
        RunLoop.main.add(t, forMode: .common)
        timer = t
        nudgeIdleTimer()
    }

    // Zero-delta mouseMoved at the current cursor position: invisible to the user, and
    // meant to reset the idle counters that Electron-based apps (Teams 2.0) read via
    // CGEventSourceSecondsSinceLastEventType. This needs Accessibility permission, to post
    // at the HID tap. Without it we fall back to the annotated session tap, but on macOS 27
    // that leaves both counters running, so only the power assertion has any effect.
    private func nudgeIdleTimer() {
        let axTrusted = AXIsProcessTrusted()
        let src = CGEventSource(stateID: .hidSystemState)
        let loc = CGEvent(source: src)?.location ?? .zero
        let tap: CGEventTapLocation = axTrusted ? .cghidEventTap : .cgAnnotatedSessionEventTap
        let evt = CGEvent(
            mouseEventSource: src,
            mouseType: .mouseMoved,
            mouseCursorPosition: loc,
            mouseButton: .left
        )
        let anyEvent = CGEventType(rawValue: ~0)!
        let hidIdleBefore = CGEventSource.secondsSinceLastEventType(.hidSystemState, eventType: anyEvent)
        let combinedBefore = CGEventSource.secondsSinceLastEventType(.combinedSessionState, eventType: anyEvent)
        evt?.post(tap: tap)
        let hidIdleAfter = CGEventSource.secondsSinceLastEventType(.hidSystemState, eventType: anyEvent)
        let combinedAfter = CGEventSource.secondsSinceLastEventType(.combinedSessionState, eventType: anyEvent)
        Self.diag(String(format: "nudge ax=%@ tap=%@ src=%@ evt=%@ loc=(%.0f,%.0f) hidIdle=%.1f→%.1f combined=%.1f→%.1f",
            axTrusted ? "yes" : "no",
            tap == .cghidEventTap ? "hid" : "annotated",
            src == nil ? "nil" : "ok",
            evt == nil ? "nil" : "ok",
            loc.x, loc.y,
            hidIdleBefore, hidIdleAfter,
            combinedBefore, combinedAfter))
    }

    @objc private func toggleActive() {
        isActive.toggle()
        toggleMenuItem?.title = isActive ? "Pause" : "Resume"
        if isActive {
            scheduleTimer()
            createPMAssertion()
        } else {
            timer?.invalidate()
            timer = nil
            deadline = nil
            deadlineTimer?.invalidate()
            deadlineTimer = nil
            releasePMAssertion()
        }
        updateIcon()
        updateDeadlineUI()
    }
}
