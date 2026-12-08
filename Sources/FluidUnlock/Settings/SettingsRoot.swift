import SwiftUI
import Charts
import UniformTypeIdentifiers

enum SettingsSection: String, CaseIterable, Identifiable {
    case overview = "Overview"
    case methods = "Unlock Methods"
    case policy = "Security Policy"
    case presence = "Presence & Triggers"
    case intruders = "Intruders & Duress"
    case trolls = "Troll Reactions"
    case after = "After Unlock"
    case companion = "iPhone Companion"
    case appearance = "Appearance & Layout"
    case stats = "Stats"
    case advanced = "Advanced"
    var id: String { rawValue }
    var symbol: String {
        switch self {
        case .overview: return "gauge.with.dots.needle.67percent"
        case .methods: return "square.grid.3x3.fill"
        case .policy: return "shield.lefthalf.filled"
        case .presence: return "dot.radiowaves.left.and.right"
        case .intruders: return "person.fill.questionmark"
        case .trolls: return "theatermasks"
        case .after: return "sparkles"
        case .companion: return "iphone"
        case .appearance: return "paintbrush"
        case .stats: return "chart.bar"
        case .advanced: return "wrench.and.screwdriver"
        }
    }
}

struct SettingsRootView: View {
    @EnvironmentObject var store: SettingsStore
    @State private var section: SettingsSection? = .overview

    var body: some View {
        NavigationSplitView {
            List(SettingsSection.allCases, selection: $section) { s in
                Label(s.rawValue, systemImage: s.symbol).tag(s)
            }
            .navigationSplitViewColumnWidth(min: 200, ideal: 220)
            .onReceive(NotificationCenter.default.publisher(for: IntruderNotifier.openIntruders)) { _ in section = .intruders }
        } detail: {
            Group {
                switch section ?? .overview {
                case .overview: OverviewPane()
                case .methods: MethodsPane()
                case .policy: PolicyPane()
                case .presence: PresencePane()
                case .intruders: IntruderPane()
                case .trolls: TrollPane()
                case .after: AfterUnlockPane()
                case .companion: CompanionPane()
                case .appearance: AppearancePane()
                case .stats: StatsPane()
                case .advanced: AdvancedPane()
                }
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
        }
        .frame(minWidth: 900, minHeight: 600)
    }
}

// MARK: - Overview

struct OverviewPane: View {
    @EnvironmentObject var store: SettingsStore
    @ObservedObject private var stats = StatsStore.shared
    var body: some View {
        Form {
            Section {
                HStack(spacing: 16) {
                    Image(systemName: "lock.open.rotation").font(.system(size: 44)).foregroundStyle(.tint)
                    VStack(alignment: .leading) {
                        Text("FluidUnlock").font(.largeTitle.bold())
                        Text("\(store.s.factors.count) unlock methods active · \(stats.unlocksToday) unlocks today · \(stats.failuresToday) failed").foregroundStyle(.secondary)
                    }
                }
                Toggle("Show FluidUnlock on the lock screen", isOn: $store.s.overlayEnabled)
                HStack {
                    Button("Preview Overlay") { OverlayController.shared.openPreview() }
                    Button("Lock Now") { LockService.lockNow() }
                    Button("Run Setup Again") { (NSApp.delegate as? AppDelegate)?.openSetup() }
                }
            }
            Section("Health check") {
                check("Mac password saved in Keychain", Keychain.systemPassword != nil)
                check("At least one real (secret/biometric) method", store.secretFactorCount > 0)
                check("All active methods configured", store.s.factors.allSatisfy { store.isConfigured($0) })
                check("SkyLight lock-screen API available", SkyLight.available)
                PermissionRow(kind: .accessibility)
                PermissionRow(kind: .inputMonitoring)
            }
            Section("How it works") {
                Text("When your Mac locks, FluidUnlock shows a card in the empty space between the clock and the password field. Pass your methods and it types your Mac password into the real lock screen and presses Return — exactly like you would. Your Mac's own password and Touch ID always keep working.")
                    .foregroundStyle(.secondary)
            }
            Section("About") {
                LabeledContent("GitHub") {
                    Link("github.com/connorlevert/FluidUnlock", destination: URL(string: "https://github.com/connorlevert/FluidUnlock")!)
                }
                LabeledContent("Donate (Bitcoin)") {
                    HStack {
                        Text(Self.btc).font(.caption.monospaced()).textSelection(.enabled)
                        Button(copied ? "Copied" : "Copy") {
                            NSPasteboard.general.clearContents()
                            NSPasteboard.general.setString(Self.btc, forType: .string)
                            copied = true
                        }
                    }
                }
                Text("© 2026 Connor Le Vert").font(.footnote).foregroundStyle(.secondary).frame(maxWidth: .infinity, alignment: .center)
            }
        }
        .formStyle(.grouped)
    }
    static let btc = "bc1qas3dtu04kt4l5ty367gk6v5j0xe7rrajpwryzz"
    @State private var copied = false
    private func check(_ t: String, _ ok: Bool) -> some View {
        Label(t, systemImage: ok ? "checkmark.circle.fill" : "exclamationmark.triangle.fill").foregroundStyle(ok ? .green : .orange)
    }
}

// MARK: - Methods

struct MethodsPane: View {
    @EnvironmentObject var store: SettingsStore
    @State private var selected: MethodID?
    @State private var search = ""

    var body: some View {
        HSplitView {
            List(selection: $selected) {
                ForEach(MethodCategory.allCases) { cat in
                    let items = MethodID.inCategory(cat).filter { search.isEmpty || $0.title.localizedCaseInsensitiveContains(search) }
                    if !items.isEmpty {
                        Section(cat.rawValue) {
                            ForEach(items) { m in row(m).tag(m) }
                        }
                    }
                }
            }
            .searchable(text: $search, placement: .sidebar)
            .frame(minWidth: 300, idealWidth: 320)
            ScrollView {
                if let m = selected {
                    MethodConfigView(method: m).id(m)
                } else {
                    VStack(spacing: 10) {
                        Image(systemName: "hand.point.left").font(.largeTitle)
                        Text("Pick a method to configure it. Tick the box to make it an unlock method.").foregroundStyle(.secondary)
                    }.frame(maxWidth: .infinity).padding(60)
                }
            }
            .frame(minWidth: 520)
        }
    }

    private func row(_ m: MethodID) -> some View {
        HStack {
            Toggle("", isOn: Binding(get: { store.s.factors.contains(m) }, set: { on in
                if on { if !store.s.factors.contains(m) { store.s.factors.append(m) } } else { store.s.factors.removeAll { $0 == m } }
            })).labelsHidden().toggleStyle(.checkbox)
            Image(systemName: m.symbol).frame(width: 20)
            Text(m.title)
            Spacer()
            if store.s.gates.contains(m) { Image(systemName: "door.left.hand.closed").foregroundStyle(.purple).help("Gatekeeper") }
            if m.needsEnrollment && !store.isConfigured(m) { Image(systemName: "exclamationmark.circle").foregroundStyle(.orange).help("Needs setup") }
        }
    }
}

// MARK: - Policy

struct PolicyPane: View {
    @EnvironmentObject var store: SettingsStore
    @State private var reordering = false
    var body: some View {
        Form {
            Section("When the lock screen opens") {
                Toggle("Show the full card switcher instead of going straight to an unlock method", isOn: $store.s.showMethodPicker)
                if store.s.showMethodPicker && (store.s.mode != .anyOf || store.s.factors.count < 2) {
                    Text("Needs Mode \"Any one method\" and at least two methods enabled.").font(.caption).foregroundStyle(.orange)
                }
                Toggle("Show click / slide to unlock before the switcher or default method", isOn: $store.s.clickToStart)
                if store.s.clickToStart {
                    Picker("Style", selection: $store.s.startStyle) { Text("Click to unlock").tag("click"); Text("Slide to unlock").tag("slide") }
                        .pickerStyle(.segmented).frame(width: 300)
                    if store.s.startStyle == "click" {
                        Picker("Click theme", selection: $store.s.startClickSkin) {
                            ForEach(Skins.options(for: .pressAnyKey), id: \.id) { Text($0.title).tag($0.id) }
                        }
                        .frame(width: 320)
                    }
                    if store.s.startStyle == "slide" {
                        Picker("Slider theme", selection: $store.s.startSkin) {
                            ForEach(Skins.options(for: .slideToUnlock), id: \.id) { Text($0.title).tag($0.id) }
                        }
                        .frame(width: 320)
                    }
                }
            }
            Section("Unlock methods (factors)") {
                Picker("Mode", selection: $store.s.mode) { ForEach(UnlockMode.allCases) { Text($0.title).tag($0) } }
                if store.s.mode == .anyOf {
                    Picker("Shown first", selection: $store.s.defaultMethod) { ForEach(store.s.factors) { Text($0.title).tag($0) } }
                }
                if store.s.factors.isEmpty { Text("No methods enabled – tick some in Unlock Methods.").foregroundStyle(.orange) }
                List {
                    ForEach(store.s.factors) { m in
                        HStack { Image(systemName: m.symbol); Text(m.title); Spacer(); StrengthBadge(strength: m.strength) }
                    }
                    .onMove { store.s.factors.move(fromOffsets: $0, toOffset: $1); store.s.customMethodOrder = true }
                    .onDelete { store.s.factors.remove(atOffsets: $0) }
                }
                .frame(minHeight: 140)
                HStack {
                    Button("Reorder Methods…") { reordering = true }
                    Button("Reset to Default Order") {
                        store.s.factors.sort { (MethodID.allCases.firstIndex(of: $0) ?? 0) < (MethodID.allCases.firstIndex(of: $1) ?? 0) }
                        store.s.customMethodOrder = false
                    }
                    .disabled(!store.s.customMethodOrder)
                }
                Text(store.s.customMethodOrder ? "Using your own order on the lock screen switcher (and in Chain mode)."
                     : "Using the Unlock Methods order on the lock screen switcher. Reorder to choose your own.").font(.caption).foregroundStyle(.secondary)
                if store.s.factors.contains(where: { $0.isFun }) && store.s.mode != .chain {
                    Label("Some enabled methods are challenges or luck — anyone could pass them. Consider making them gatekeepers instead.", systemImage: "exclamationmark.triangle")
                        .foregroundStyle(.orange)
                }
            }
            Section("Gatekeepers (extra challenges after a successful unlock)") {
                Picker("Gatekeeper mode", selection: $store.s.gateMode) { ForEach(GateMode.allCases) { Text($0.title).tag($0) } }
                LazyVGrid(columns: [GridItem(.adaptive(minimum: 190), alignment: .leading)], alignment: .leading) {
                    ForEach(MethodID.active.filter(\.isFun)) { m in
                        Toggle(isOn: Binding(get: { store.s.gates.contains(m) }, set: { on in
                            if on { store.s.gates.append(m) } else { store.s.gates.removeAll { $0 == m } }
                        })) { Label(m.title, systemImage: m.symbol) }
                    }
                }
            }
            Section("Relaxed method (when a trusted network/device is present)") {
                Picker("Relaxed method", selection: $store.s.relaxedMethod) {
                    ForEach([MethodID.slideToUnlock, .pressAnyKey, .holdToUnlock, .pin, .pattern, .face]) { Text($0.title).tag($0) }
                }
            }
            Section("Lockout") {
                NumberControl(label: "Lock out after (0 = never)", value: $store.s.lockoutAfter, range: 0...100)
                Stepper("Lockout: \(store.s.lockoutSeconds)s (grows each time)", value: $store.s.lockoutSeconds, in: 5...600, step: 5)
            }
            Section("Geofence (anti-theft)") {
                Toggle("Disable FluidUnlock outside a safe zone", isOn: $store.s.geofenceEnabled)
                    .onChange(of: store.s.geofenceEnabled) { _, on in if on { LocationService.shared.requestAccess(); LocationService.shared.start() } }
                if store.s.geofenceEnabled {
                    PermissionRow(kind: .location)
                    HStack {
                        Text(String(format: "Centre: %.4f, %.4f", store.s.geoLat, store.s.geoLon)).monospacedDigit()
                        Button("Use current location") {
                            if let l = LocationService.shared.location { store.s.geoLat = l.coordinate.latitude; store.s.geoLon = l.coordinate.longitude }
                        }
                    }
                    LabeledSlider(label: "Radius", value: $store.s.geoRadius, range: 50...20000, format: "%.0f m")
                    Text("Outside the zone, only your real Mac password works.").font(.caption).foregroundStyle(.secondary)
                }
            }
        }
        .formStyle(.grouped)
        .sheet(isPresented: $reordering) { ReorderMethodsSheet() }
    }
}

// MARK: - Presence

struct PresencePane: View {
    @EnvironmentObject var store: SettingsStore
    @ObservedObject private var presence = PresenceManager.shared
    @State private var adding: TriggerKind?
    var body: some View {
        Form {
            Section("Triggers") {
                if store.s.triggers.isEmpty { Text("No triggers yet.").foregroundStyle(.secondary) }
                ForEach($store.s.triggers) { $t in TriggerRow(trigger: $t, present: presence.present[t.id] ?? false) }
                Menu("Add trigger…") {
                    ForEach(TriggerKind.allCases) { k in Button { adding = k } label: { Label(k.title, systemImage: k.symbol) } }
                }
            }
            Section("Auto-lock") {
                Toggle("Lock when my face leaves the webcam", isOn: $store.s.faceAwayLock)
                    .onChange(of: store.s.faceAwayLock) { _, _ in AutoLockMonitor.shared.update() }
                if store.s.faceAwayLock {
                    LabeledSlider(label: "Check every", value: $store.s.faceCheckInterval, range: 3...60, format: "%.0fs")
                    NumberControl(label: "Empty checks before lock", value: $store.s.faceAwayChecks, range: 1...100)
                    Text("The camera light will blink on briefly at each check.").font(.caption).foregroundStyle(.secondary)
                }
                Toggle("⌃⌥⌘L locks the Mac instantly", isOn: $store.s.hotkeyEnabled).onChange(of: store.s.hotkeyEnabled) { _, _ in HotKey.shared.register() }
                Text("Per-trigger 'lock when it goes away' is set on each trigger above.").font(.caption).foregroundStyle(.secondary)
            }
            Section("Notes") {
                Text("Apple Watch: macOS already has native Watch unlock (System Settings → Touch ID & Password). For FluidUnlock's RSSI mode, pick any BLE device that advertises a stable identity (phones, tags, some watches); Apple devices rotate addresses, so it may need re-picking.")
                    .font(.caption).foregroundStyle(.secondary)
            }
        }
        .formStyle(.grouped)
        .sheet(item: $adding) { k in AddTriggerSheet(kind: k) { t in store.s.triggers.append(t); PresenceManager.shared.start(); adding = nil } }
    }
}

struct TriggerRow: View {
    @Binding var trigger: TriggerConfig
    var present: Bool
    @EnvironmentObject var store: SettingsStore
    var body: some View {
        DisclosureGroup {
            Picker("When present", selection: $trigger.effect) { ForEach(TriggerEffect.allCases) { Text($0.title).tag($0) } }
            Toggle("Lock the Mac when it goes away", isOn: $trigger.lockOnLoss)
            if trigger.kind == .bleProximity {
                LabeledSlider(label: "Min signal", value: Binding(get: { Double(trigger.rssi) }, set: { trigger.rssi = Int($0) }), range: -100...(-30), format: "%.0f dBm", step: 1)
                Text(String(format: "≈ within %.1f m", BLEScanner.meters(Double(trigger.rssi)))).font(.caption)
            }
            Button("Remove", role: .destructive) { store.s.triggers.removeAll { $0.id == trigger.id } }
        } label: {
            HStack {
                Toggle("", isOn: $trigger.enabled).labelsHidden()
                Image(systemName: trigger.kind.symbol)
                Text(trigger.name)
                Spacer()
                Circle().fill(present ? .green : .gray).frame(width: 8)
                Text(present ? "present" : "away").font(.caption).foregroundStyle(.secondary)
            }
        }
    }
}

struct AddTriggerSheet: View {
    var kind: TriggerKind
    var onAdd: (TriggerConfig) -> Void
    @Environment(\.dismiss) var dismiss
    @ObservedObject private var ble = BLEScanner.shared
    @State private var devices: [DiscoveredDevice] = []
    @State private var manual = ""
    let timer = Timer.publish(every: 1.5, on: .main, in: .common).autoconnect()

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            Label(kind.title, systemImage: kind.symbol).font(.title3.bold())
            if kind == .wifi {
                Text("Current network: \(DeviceCatalog.currentSSID ?? "unknown (grant Location to read Wi-Fi names)")")
                HStack {
                    TextField("Network name (SSID)", text: $manual).textFieldStyle(.roundedBorder)
                    Button("Use current") { manual = DeviceCatalog.currentSSID ?? "" }
                }
                PermissionRow(kind: .location)
            } else {
                List(devices) { d in
                    Button { add(d.id, d.name) } label: {
                        VStack(alignment: .leading) { Text(d.name); Text(d.detail).font(.caption).foregroundStyle(.secondary) }
                    }.buttonStyle(.plain)
                }
                .frame(height: 260)
                if kind == .bleProximity { PermissionRow(kind: .bluetooth) }
                Text("Click a device to add it.").font(.caption).foregroundStyle(.secondary)
            }
            HStack {
                Spacer()
                Button("Cancel") { dismiss() }
                if kind == .wifi { Button("Add") { add(manual, "Wi-Fi: \(manual)") }.disabled(manual.isEmpty).keyboardShortcut(.defaultAction) }
            }
        }
        .padding(20)
        .frame(width: 480)
        .onAppear { if kind == .bleProximity { ble.start() }; refresh() }
        .onReceive(timer) { _ in refresh() }
    }

    private func refresh() {
        switch kind {
        case .bluetoothDevice: devices = DeviceCatalog.bluetoothDevices()
        case .bleProximity: devices = ble.list
        case .usbKey: devices = DeviceCatalog.usbDevices()
        case .ethernet: devices = DeviceCatalog.activeInterfaces()
        case .wifi: break
        }
    }

    private func add(_ target: String, _ name: String) {
        var t = TriggerConfig(kind: kind, name: name)
        t.target = target
        t.effect = kind == .wifi || kind == .ethernet ? .relax : .unlock
        t.lockOnLoss = kind == .usbKey || kind == .bleProximity
        onAdd(t)
    }
}

// MARK: - Intruders & duress

struct IntruderPane: View {
    @EnvironmentObject var store: SettingsStore
    @ObservedObject private var intruders = IntruderService.shared
    @State private var token = Keychain.telegramToken ?? ""
    @State private var duressA = ""
    var body: some View {
        Form {
            Section("Intruder capture") {
                NumberControl(label: "Capture after failures", value: $store.s.intruderAfter, range: 1...100)
                Toggle("Snap a webcam photo", isOn: $store.s.intruderPhoto)
                Toggle("Record audio", isOn: $store.s.intruderAudio)
                if store.s.intruderAudio { LabeledSlider(label: "Audio length", value: $store.s.intruderAudioSeconds, range: 1...100, format: "%.0fs") }
                Button("Test capture now") { IntruderService.shared.capture(reason: "Test capture") }
            }
            Section("Send alerts") {
                Toggle("Telegram", isOn: $store.s.telegramEnabled)
                if store.s.telegramEnabled {
                    SecureField("Bot token (from @BotFather)", text: $token).onChange(of: token) { _, v in Keychain.telegramToken = v }
                    TextField("Chat ID", text: $store.s.telegramChatID)
                    Button("Send test message") { IntruderService.shared.sendText("👋 FluidUnlock test alert") }
                }
                Toggle("Email via Mail.app", isOn: $store.s.emailEnabled)
                if store.s.emailEnabled { TextField("Send to", text: $store.s.emailTo) }
            }
            Section("Duress code (decoy unlock)") {
                Toggle("Enable duress code", isOn: $store.s.duressEnabled)
                if store.s.duressEnabled {
                    HStack {
                        SecureField("Duress PIN/password", text: $duressA)
                        Button("Save") { store.s.duressHash = Secret.digest(duressA, scope: "duress"); duressA = "" }.disabled(duressA.isEmpty)
                        SavedLabel(saved: !store.s.duressHash.isEmpty)
                    }
                    Text("Works in the PIN and Password methods. It unlocks normally, then does everything you turn on below.").font(.caption)
                }
            }
            if store.s.duressEnabled {
                Section("Duress: hide your stuff") {
                    Toggle("Hide every open app", isOn: $store.s.duressHideApps).disabled(store.s.duressQuitAll)
                    Toggle("Quit every open app instead (unsaved work may prompt)", isOn: $store.s.duressQuitAll)
                    Toggle("Quit browsers, Mail, Messages & Slack", isOn: $store.s.duressQuitBrowsers)
                    TextField("Also quit these apps (names, comma separated)", text: $store.s.duressExtraApps)
                    Toggle("Close all Finder windows", isOn: $store.s.duressCloseFinder)
                    Toggle("Clear the clipboard", isOn: $store.s.duressClearClipboard)
                    Toggle("Eject external drives", isOn: $store.s.duressEject)
                    Toggle("Hide FluidUnlock's menu bar icon (back after a normal unlock)", isOn: $store.s.duressHideMenuIcon)
                }
                Section("Duress: show a decoy") {
                    PathRow(label: "Decoy folder", path: $store.s.duressFolder, dirs: true)
                    PathRow(label: "Decoy wallpaper", path: $store.s.duressWallpaper, types: [.image])
                    TextField("Open a web page (https://…)", text: $store.s.duressURL)
                    VStack(alignment: .leading, spacing: 4) {
                        HStack {
                            Text("Open decoy apps")
                            Spacer()
                            Button("Add app…") { if let p = pickFile(types: [.application]) { store.s.duressOpenApps.append(p) } }
                        }
                        ForEach(store.s.duressOpenApps, id: \.self) { p in
                            HStack {
                                Text(URL(fileURLWithPath: p).deletingPathExtension().lastPathComponent)
                                Spacer()
                                Button { store.s.duressOpenApps.removeAll { $0 == p } } label: { Image(systemName: "minus.circle") }.buttonStyle(.borderless)
                            }
                        }
                    }
                }
                Section("Duress: cut it short") {
                    Toggle("Mute the sound", isOn: $store.s.duressMute)
                    Toggle("Turn Wi-Fi off", isOn: $store.s.duressWifiOff)
                    Toggle("Fake a crash, then brightness 0, keyboard light off and lock", isOn: $store.s.duressFakeCrash)
                    Toggle("Fake a low-battery warning, then lock (after about 30–50 s)", isOn: $store.s.duressFakeLowBattery).disabled(store.s.duressFakeCrash)
                    if store.s.duressFakeCrash { Text("The fake crash shows about a second after unlock and locks the Mac ~7 s later. Your brightness and keyboard light come back after your next normal unlock.").font(.caption).foregroundStyle(.secondary) }
                    Stepper(store.s.duressRelockMinutes == 0 ? "Lock again: never" : "Lock again after \(store.s.duressRelockMinutes) min",
                            value: $store.s.duressRelockMinutes, in: 0...120)
                    Toggle("Turn FluidUnlock off (plain macOS lock screen next time)", isOn: $store.s.duressDisableOverlay)
                }
                Section("Duress: alert & automate") {
                    Toggle("Silently capture photo/audio and send alerts", isOn: $store.s.duressAlert)
                    TextField("Run a Shortcut (name)", text: $store.s.duressShortcut)
                    PathRow(label: "Run a shell script", path: $store.s.duressScript)
                }
            }
            Section("Gallery (\(intruders.records.count))") {
                ScrollView(.horizontal) {
                    HStack {
                        ForEach(intruders.records) { r in
                            VStack {
                                if let p = r.photo, let img = NSImage(contentsOf: p) { Image(nsImage: img).resizable().aspectRatio(contentMode: .fill).frame(width: 140, height: 105).clipped().cornerRadius(8) }
                                Text(r.date.formatted(date: .abbreviated, time: .shortened)).font(.caption2)
                                if let a = r.audio { Button("▶︎ audio") { Synth.shared.playFile(a.path, volume: 1) }.font(.caption2) }
                            }
                        }
                    }
                }
                HStack {
                    Button("Show in Finder") { NSWorkspace.shared.open(intruders.folder) }
                    Button("Delete all", role: .destructive) { intruders.clear() }
                }
            }
        }
        .formStyle(.grouped)
        .onAppear { intruders.reload() }
    }
}

func pickFile(dirs: Bool = false, types: [UTType] = []) -> String? {
    let p = NSOpenPanel()
    p.canChooseDirectories = dirs
    p.canChooseFiles = !dirs
    if !types.isEmpty { p.allowedContentTypes = types }
    return p.runModal() == .OK ? p.url?.path : nil
}

// MARK: - Trolls

struct TrollPane: View {
    @EnvironmentObject var store: SettingsStore
    var body: some View {
        Form {
            Section("On failed attempts, randomly pick one of:") {
                ForEach(TrollKind.allCases) { t in
                    HStack {
                        Toggle(isOn: Binding(get: { store.s.trolls.contains(t) }, set: { on in
                            if on { store.s.trolls.append(t) } else { store.s.trolls.removeAll { $0 == t } }
                        })) { Label(t.title, systemImage: t.symbol) }
                        Spacer()
                        Button("Test") { OverlayController.shared.openPreview(); after(0.5) { UnlockEngine.shared.startTroll(t) } }
                    }
                }
                NumberControl(label: "Start after failures", value: $store.s.trollAfter, range: 1...100)
            }
            Section("Siren") {
                TextField("Shout", text: $store.s.sirenText)
                HStack {
                    Button("Test airhorn") { Synth.shared.airhorn() }
                    Button("Test voice") { Synth.shared.say(store.s.sirenText) }
                    Button("Stop") { Synth.shared.stopAll() }
                }
                Text("The siren temporarily sets the volume to 100%.").font(.caption).foregroundStyle(.secondary)
            }
        }
        .formStyle(.grouped)
    }
}

// MARK: - After unlock

struct AfterUnlockPane: View {
    @EnvironmentObject var store: SettingsStore
    var body: some View {
        Form {
            Section("Entrance music") {
                Picker("Jingle", selection: $store.s.music) { ForEach(EntranceMusic.allCases) { Text($0.title).tag($0) } }
                if store.s.music == .custom {
                    HStack {
                        Text(store.s.customMusicPath.isEmpty ? "No file" : (store.s.customMusicPath as NSString).lastPathComponent)
                        Button("Choose…") { if let p = pickFile(types: [.audio]) { store.s.customMusicPath = p } }
                    }
                }
                LabeledSlider(label: "Volume", value: $store.s.musicVolume, range: 0...1, format: "%.2f")
                Button("▶︎ Preview") { Synth.shared.entrance(store.s.music, volume: store.s.musicVolume, customPath: store.s.customMusicPath) }
            }
            Section("Spoken greeting") {
                Toggle("Greet me after unlocking", isOn: $store.s.greeting)
                Toggle("Include weather", isOn: $store.s.greetingWeather)
                Toggle("Include battery health", isOn: $store.s.greetingBattery)
                Toggle("Include today's unlock count", isOn: $store.s.greetingCount)
                Button("▶︎ Preview greeting") { WeatherService.shared.refresh { Synth.shared.say(PostUnlock.greetingText(profile: nil)) } }
            }
            Section("Profiles (left hand → Work, right hand → Chill…)") {
                ForEach($store.s.profiles) { $p in ProfileEditor(profile: $p) }
                Button("Add profile") { store.s.profiles.append(Profile(name: "Profile \(store.s.profiles.count + 1)")) }
                Text("Hand Signs and Rock-Paper-Scissors detect which hand you used. Use a Shortcut to switch Focus modes.").font(.caption).foregroundStyle(.secondary)
            }
            Section("Other") {
                Toggle("Tarot unlock sets the wallpaper", isOn: $store.s.tarotWallpaper)
                Toggle("Also run music/greeting when I unlock with my normal password", isOn: $store.s.postActionsForManualUnlock)
            }
        }
        .formStyle(.grouped)
    }
}

struct ProfileEditor: View {
    @Binding var profile: Profile
    @EnvironmentObject var store: SettingsStore
    var body: some View {
        DisclosureGroup(profile.name) {
            TextField("Name", text: $profile.name)
            Picker("Triggered by", selection: $profile.hand) {
                Text("Left hand").tag("left"); Text("Right hand").tag("right"); Text("Manual only").tag("none")
            }
            TextField("Shortcut to run (e.g. 'Work Focus')", text: $profile.shortcut)
            HStack {
                Text(profile.apps.isEmpty ? "No apps" : profile.apps.map { ($0 as NSString).lastPathComponent }.joined(separator: ", ")).lineLimit(1)
                Button("Add app…") { if let p = pickFile(types: [.application]) { profile.apps.append(p) } }
                Button("Clear") { profile.apps = [] }
            }
            HStack {
                Text(profile.wallpaper.isEmpty ? "No wallpaper" : (profile.wallpaper as NSString).lastPathComponent)
                Button("Wallpaper…") { if let p = pickFile(types: [.image]) { profile.wallpaper = p } }
            }
            Picker("Music", selection: $profile.music) { ForEach(EntranceMusic.allCases) { Text($0.title).tag($0) } }
            HStack {
                Button("Test profile") { PostUnlock.apply(profile) }
                Button("Delete", role: .destructive) { store.s.profiles.removeAll { $0.id == profile.id } }
            }
        }
    }
}

// MARK: - Companion

struct CompanionPane: View {
    @EnvironmentObject var store: SettingsStore
    @ObservedObject private var server = CompanionServer.shared
    @State private var refresh = 0
    var body: some View {
        Form {
            Section("Local unlock server") {
                Toggle("Enable iPhone / iPad companion", isOn: $store.s.companionEnabled).onChange(of: store.s.companionEnabled) { _, _ in server.restart() }
                Stepper("Port \(store.s.companionPort)", value: $store.s.companionPort, in: 1024...65000).onChange(of: store.s.companionPort) { _, _ in server.restart() }
                Picker("On request while locked", selection: $store.s.companionEffect) { ForEach(TriggerEffect.allCases) { Text($0.title).tag($0) } }
                Label(server.running ? "Listening on \(server.baseURL)" : "Not running", systemImage: server.running ? "antenna.radiowaves.left.and.right" : "antenna.radiowaves.left.and.right.slash")
                if !server.lastEvent.isEmpty { Text(server.lastEvent).font(.caption) }
            }
            if store.s.companionEnabled {
                Section("Set up on your iPhone (no app needed)") {
                    HStack(alignment: .top, spacing: 20) {
                        if let img = QRImage.make(server.unlockURL) { Image(nsImage: img).interpolation(.none).resizable().frame(width: 150, height: 150) }
                        VStack(alignment: .leading, spacing: 6) {
                            Text("1. Open Shortcuts → New Shortcut → add “Get Contents of URL”.")
                            Text("2. Paste the unlock URL (or scan the QR with the Camera app to copy it).")
                            Text("3. Add it to your Home Screen, a widget, the Action Button or Control Center.")
                            Text("4. Your iPhone's own Face ID / passcode protects access to the shortcut.")
                            Text("Make a second shortcut with the lock URL for one-tap locking.")
                        }.font(.callout)
                    }
                    urlRow("Unlock", server.unlockURL)
                    urlRow("Lock", server.lockURL)
                    Button("Regenerate secret token") { Keychain.regenerateCompanionToken(); refresh += 1 }
                    Text("Works on your local network only. The token is the key – regenerate it if it leaks.").font(.caption).foregroundStyle(.secondary)
                }
                .id(refresh)
            }
        }
        .formStyle(.grouped)
    }
    private func urlRow(_ label: String, _ url: String) -> some View {
        HStack {
            Text(label).frame(width: 50, alignment: .leading)
            Text(url).font(.caption.monospaced()).textSelection(.enabled).lineLimit(1).truncationMode(.middle)
            Button("Copy") { NSPasteboard.general.clearContents(); NSPasteboard.general.setString(url, forType: .string) }
        }
    }
}

// MARK: - Appearance

struct AppearancePane: View {
    @EnvironmentObject var store: SettingsStore
    var body: some View {
        Form {
            Section("Theme") {
                Picker("Theme", selection: $store.s.theme) { ForEach(OverlayTheme.allCases) { Text($0.title).tag($0) } }.pickerStyle(.segmented)
                ColorPicker("Accent colour", selection: Binding(get: { Color(hex: store.s.accentHex) }, set: { store.s.accentHex = $0.hexString }))
                LabeledSlider(label: "Card opacity", value: $store.s.cardOpacity, range: 0.4...1, format: "%.2f")
                Picker("Glass", selection: $store.s.clearGlass) { Text("Clear (sharp wallpaper)").tag(true); Text("Frosted (blurred)").tag(false) }
                    .pickerStyle(.segmented).frame(width: 360)
                Toggle("Show the method switcher", isOn: $store.s.showSwitcher)
                Toggle("Show hints (live match scores, transcripts)", isOn: $store.s.showHints)
            }
            Section("Feel") {
                LabeledSlider(label: "Show \"Unlocked\" for", value: $store.s.successHold, range: 0...30, format: "%.1fs")
                Text("How long the unlocked screen stays before your Mac actually unlocks. 0 = straight away.").font(.caption).foregroundStyle(.secondary)
                Toggle("Edge light when it's too dark for the camera", isOn: $store.s.edgeLight)
                Text("Glows the screen edges white to light your face for camera methods (not Flashlight Blink or Shadow Code, which read light levels).").font(.caption).foregroundStyle(.secondary)
                Toggle("Trackpad haptics", isOn: $store.s.haptics)
                Picker("Haptic strength", selection: $store.s.hapticStrength) { Text("Light").tag(1); Text("Medium").tag(2); Text("Strong").tag(3) }
                    .pickerStyle(.segmented).frame(width: 300)
                Toggle("Interface sounds", isOn: $store.s.uiSounds)
                LabeledSlider(label: "Sound volume", value: $store.s.soundVolume, range: 0...1, format: "%.2f")
                HStack {
                    Button("Test tap") { Synth.shared.click() }
                    Button("Test success") { Haptics.success(); Synth.shared.unlockChime() }
                    Button("Test failure") { Haptics.failure(); Synth.shared.failure() }
                }
            }
            Section("Placement — the band between the clock and the password field") {
                HStack(alignment: .top, spacing: 24) {
                    LayoutDiagram(top: store.s.bandTop, bottom: store.s.bandBottom).frame(width: 180, height: 120)
                    VStack {
                        LabeledSlider(label: "Top edge", value: $store.s.bandTop, range: 0.02...0.6, format: "%.2f")
                        LabeledSlider(label: "Bottom edge", value: $store.s.bandBottom, range: 0.4...0.98, format: "%.2f")
                        LabeledSlider(label: "Card width", value: $store.s.cardWidthFraction, range: 0.2...0.98, format: "%.2f of screen")
                        LabeledSlider(label: "Method size", value: $store.s.contentFill, range: 0.1...1.0, format: "%.2f of card")
                    }
                }
                Toggle("Show on every display", isOn: $store.s.allScreens)
                Button("Preview on screen") { OverlayController.shared.openPreview() }
            }
        }
        .formStyle(.grouped)
    }
}

struct LayoutDiagram: View {
    var top: Double
    var bottom: Double
    var body: some View {
        GeometryReader { g in
            ZStack(alignment: .top) {
                RoundedRectangle(cornerRadius: 8).fill(LinearGradient(colors: [.indigo, .purple], startPoint: .top, endPoint: .bottom))
                Text("12:34").font(.system(size: 18, weight: .bold)).foregroundStyle(.white).offset(y: g.size.height * 0.08)
                RoundedRectangle(cornerRadius: 4).fill(.white.opacity(0.35))
                    .frame(width: g.size.width * 0.6, height: g.size.height * (bottom - top))
                    .offset(y: g.size.height * top)
                Capsule().fill(.white.opacity(0.5)).frame(width: 50, height: 8).offset(y: g.size.height * 0.85)
            }
        }
    }
}

// MARK: - Stats

struct StatsPane: View {
    @ObservedObject private var stats = StatsStore.shared
    var body: some View {
        Form {
            Section {
                HStack(spacing: 30) {
                    stat("\(stats.unlocksToday)", "unlocks today")
                    stat("\(stats.failuresToday)", "failed today")
                    stat("\(stats.events.filter(\.success).count)", "all-time unlocks")
                    stat(stats.favouriteMethod ?? "–", "favourite")
                }
            }
            Section("Last 14 days") {
                Chart {
                    ForEach(stats.perDay(14), id: \.0) { d in
                        BarMark(x: .value("Day", d.0, unit: .day), y: .value("Unlocks", d.1)).foregroundStyle(by: .value("Result", "Unlocked"))
                        BarMark(x: .value("Day", d.0, unit: .day), y: .value("Failed", d.2)).foregroundStyle(by: .value("Result", "Failed"))
                    }
                }
                .frame(height: 200)
            }
            Section("By method") {
                ForEach(stats.methodBreakdown.prefix(12), id: \.0) { m in
                    HStack { Text(m.0); Spacer(); Text("\(m.1)").monospacedDigit() }
                }
            }
            Section("Recent") {
                ForEach(stats.events.suffix(25).reversed()) { e in
                    HStack {
                        Image(systemName: e.success ? "checkmark.circle.fill" : "xmark.circle.fill").foregroundStyle(e.success ? .green : .red)
                        Text(e.method)
                        Spacer()
                        Text(e.date.formatted(date: .abbreviated, time: .shortened)).foregroundStyle(.secondary)
                    }
                }
                Button("Clear stats", role: .destructive) { stats.clear() }
            }
        }
        .formStyle(.grouped)
    }
    private func stat(_ v: String, _ l: String) -> some View {
        VStack { Text(v).font(.title.bold()).lineLimit(1); Text(l).font(.caption).foregroundStyle(.secondary) }
    }
}

// MARK: - Advanced

struct AdvancedPane: View {
    @EnvironmentObject var store: SettingsStore
    @State private var newPw = ""
    @State private var pwMsg = ""
    @State private var launch = false
    var body: some View {
        Form {
            Section("Mac password") {
                SavedLabel(saved: Keychain.systemPassword != nil)
                HStack {
                    SecureField("Mac login password", text: $newPw)
                    Button("Verify & save") {
                        if Keychain.verifyMacPassword(newPw) { Keychain.systemPassword = newPw; pwMsg = "Saved to Keychain ✓" } else { pwMsg = "That isn't your Mac password" }
                        newPw = ""
                    }
                }
                if !pwMsg.isEmpty { Text(pwMsg).font(.caption) }
                Text("Stored only in your login Keychain (this device only). Update it here whenever you change your Mac password.").font(.caption).foregroundStyle(.secondary)
            }
            Section("Typing the password into the lock screen") {
                Picker("Method", selection: $store.s.injection) { ForEach(InjectionStyle.allCases) { Text($0.title).tag($0) } }
                LabeledSlider(label: "Key delay", value: $store.s.keyDelayMs, range: 3...120, format: "%.0f ms")
                LabeledSlider(label: "Wake delay", value: $store.s.wakeDelayMs, range: 0...2000, format: "%.0f ms")
                Toggle("Press Shift first to wake the password field", isOn: $store.s.preWakeKey)
                LabeledSlider(label: "Give up after", value: $store.s.unlockTimeout, range: 1...100, format: "%.0fs")
                PermissionRow(kind: .accessibility)
                PermissionRow(kind: .inputMonitoring)
            }
            Section("Lock-screen window") {
                Toggle("Use SkyLight to place the card on the lock screen", isOn: $store.s.useSkyLight)
                Picker("Lock-screen space level", selection: $store.s.lockSpaceLevel) {
                    Text("100 – Setup Assistant").tag(100); Text("200 – Security Agent").tag(200); Text("300 – Screen Lock").tag(300)
                    Text("400 – Above lock screen (default)").tag(400); Text("500 – Boot progress").tag(500)
                }
                Button("Open debug log") { NSWorkspace.shared.open(Paths.support.appendingPathComponent("debug.log")) }
                Text(SkyLight.available ? "SkyLight private API found." : "SkyLight API not found on this macOS version.").font(.caption).foregroundStyle(.secondary)
            }
            Section("App") {
                Toggle("Launch at login", isOn: $launch).onChange(of: launch) { _, v in store.s.launchAtLogin = v; AppDelegate.setLaunchAtLogin(v) }
                Button("Open data folder") { NSWorkspace.shared.open(Paths.support) }
                Button("Reset all settings…", role: .destructive) {
                    let a = NSAlert(); a.messageText = "Reset all FluidUnlock settings?"; a.informativeText = "Methods, secrets and triggers are cleared. Your Mac password in Keychain is kept."
                    a.addButton(withTitle: "Reset"); a.addButton(withTitle: "Cancel")
                    if a.runModal() == .alertFirstButtonReturn { store.s = AppSettings() }
                }
            }
        }
        .formStyle(.grouped)
        .onAppear { launch = store.s.launchAtLogin }
    }
}

/// A chosen file/folder path with Choose… and Clear buttons.
struct PathRow: View {
    var label: String
    @Binding var path: String
    var dirs = false
    var types: [UTType] = []
    var body: some View {
        HStack {
            Text(label)
            Spacer()
            Text(path.isEmpty ? "None" : URL(fileURLWithPath: path).lastPathComponent).foregroundStyle(.secondary).lineLimit(1)
            Button("Choose…") { if let p = pickFile(dirs: dirs, types: types) { path = p } }
            if !path.isEmpty { Button { path = "" } label: { Image(systemName: "xmark.circle.fill") }.buttonStyle(.borderless) }
        }
    }
}


/// Drag (or use the arrows) to set the order methods appear in on the lock screen switcher.
struct ReorderMethodsSheet: View {
    @EnvironmentObject var store: SettingsStore
    @Environment(\.dismiss) private var dismiss
    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text("Reorder Methods").font(.title2.bold())
            Text("Drag methods, or use the arrows. This is the order on the lock screen switcher and in Chain mode.").foregroundStyle(.secondary)
            List {
                ForEach(Array(store.s.factors.enumerated()), id: \.element) { i, m in
                    HStack {
                        Text("\(i + 1).").monospacedDigit().foregroundStyle(.secondary).frame(width: 26, alignment: .trailing)
                        Image(systemName: m.symbol).frame(width: 22)
                        Text(m.title)
                        Spacer()
                        Button { move(i, by: -1) } label: { Image(systemName: "chevron.up") }.buttonStyle(.borderless).disabled(i == 0)
                        Button { move(i, by: 1) } label: { Image(systemName: "chevron.down") }.buttonStyle(.borderless).disabled(i == store.s.factors.count - 1)
                    }
                }
                .onMove { store.s.factors.move(fromOffsets: $0, toOffset: $1); store.s.customMethodOrder = true }
            }
            .frame(minHeight: 320)
            HStack {
                Button("Reset to Default Order") {
                    store.s.factors.sort { (MethodID.allCases.firstIndex(of: $0) ?? 0) < (MethodID.allCases.firstIndex(of: $1) ?? 0) }
                    store.s.customMethodOrder = false
                }
                Spacer()
                Button("Done") { dismiss() }.keyboardShortcut(.defaultAction)
            }
        }
        .padding(20)
        .frame(width: 440, height: 520)
    }
    private func move(_ i: Int, by d: Int) {
        let j = i + d
        guard store.s.factors.indices.contains(j) else { return }
        store.s.factors.swapAt(i, j)
        store.s.customMethodOrder = true
    }
}
