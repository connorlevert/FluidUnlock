import SwiftUI

struct SetupWizard: View {
    var onFinish: () -> Void
    @EnvironmentObject var store: SettingsStore
    @State private var step = 0
    @State private var macPw = ""
    @State private var pwStatus = ""
    @State private var pwOK = Keychain.systemPassword != nil
    @State private var picked: Set<MethodID> = [.pin]
    @State private var duressCode = ""
    private let steps = ["Welcome", "Mac Password", "Permissions", "Pick Methods", "Set Up Methods", "Placement", "Lock Screen & Security", "Done"]

    var body: some View {
        VStack(spacing: 0) {
            HStack(spacing: 6) {
                ForEach(steps.indices, id: \.self) { i in
                    Capsule().fill(i <= step ? Color.accentColor : Color.secondary.opacity(0.25)).frame(height: 4)
                }
            }
            .padding(.horizontal, 30).padding(.top, 34)
            ScrollView {
                VStack(alignment: .leading, spacing: 16) {
                    Text(steps[step]).font(.largeTitle.bold())
                    content
                }
                .padding(30)
                .frame(maxWidth: .infinity, alignment: .leading)
            }
            Divider()
            HStack {
                if step > 0 { Button("Back") { step -= 1 } }
                Spacer()
                if step == 1 && !pwOK { Text("Save your password to continue").font(.caption).foregroundStyle(.secondary) }
                Button(step == steps.count - 1 ? "Finish" : "Continue") { next() }
                    .keyboardShortcut(.defaultAction)
                    .disabled(step == 1 && !pwOK)
            }
            .padding(16)
        }
        .frame(width: 720, height: 600)
    }

    @ViewBuilder
    private var content: some View {
        switch step {
        case 0:
            VStack(alignment: .leading, spacing: 12) {
                Image(systemName: "lock.open.rotation").font(.system(size: 60)).foregroundStyle(.tint)
                Text("FluidUnlock adds a card of unlock methods to your Mac's lock screen: face, hand signs, patterns, claps, mini-games, weather passwords and far too much else.")
                Text("When you pass, it types your Mac password into the real lock screen and presses Return, just like you would. The lock screen clock and password field stay where they are, and your normal password and Touch ID keep working.")
                    .foregroundStyle(.secondary)
                Label("This takes about 2 minutes.", systemImage: "clock")
            }
        case 1:
            VStack(alignment: .leading, spacing: 12) {
                Text("FluidUnlock needs your Mac login password to actually unlock the Mac. It is checked against macOS, then stored only in your login Keychain on this Mac.")
                HStack {
                    SecureField("Mac login password for \(NSUserName())", text: $macPw).textFieldStyle(.roundedBorder).frame(width: 320).onSubmit(savePw)
                    Button("Verify & Save", action: savePw).disabled(macPw.isEmpty)
                }
                if pwOK { Label("Password saved to Keychain", systemImage: "checkmark.seal.fill").foregroundStyle(.green) }
                if !pwStatus.isEmpty { Text(pwStatus).foregroundStyle(pwOK ? .green : .red) }
                Text("If you change your Mac password later, update it in Settings → Advanced.").font(.caption).foregroundStyle(.secondary)
            }
        case 2:
            VStack(alignment: .leading, spacing: 10) {
                Text("Accessibility is required, so FluidUnlock can type into the lock screen. The others are only needed for the methods that use them, and you can grant them later.")
                PermissionRow(kind: .accessibility)
                PermissionRow(kind: .inputMonitoring)
                PermissionRow(kind: .camera)
                PermissionRow(kind: .microphone)
                PermissionRow(kind: .speech)
                PermissionRow(kind: .bluetooth)
                PermissionRow(kind: .location)
                Text("After granting Accessibility, macOS may ask you to relaunch FluidUnlock.").font(.caption).foregroundStyle(.secondary)
            }
        case 3:
            VStack(alignment: .leading, spacing: 10) {
                Text("Pick a few to start with. You can add all ~55 later under Unlock Methods.").foregroundStyle(.secondary)
                LazyVGrid(columns: [GridItem(.adaptive(minimum: 200), alignment: .leading)], alignment: .leading, spacing: 8) {
                    ForEach([MethodID.pin, .pattern, .face, .handGesture, .expression, .doodle, .passphrase, .weatherPassword, .timePin, .konami, .qrCode, .emojiPassword, .safeDial]) { m in
                        Toggle(isOn: Binding(get: { picked.contains(m) }, set: { if $0 { picked.insert(m) } else { picked.remove(m) } })) {
                            Label(m.title, systemImage: m.symbol)
                        }
                    }
                }
                Divider()
                Text("Add a fun gatekeeper after unlocking?").font(.headline)
                Picker("Gatekeeper", selection: Binding(get: { store.s.gates.first }, set: { g in
                    store.s.gates = g.map { [$0] } ?? []
                    store.s.gateMode = g == nil ? .none : .all
                })) {
                    Text("None").tag(MethodID?.none)
                    ForEach([MethodID.mathQuiz, .flappy, .pong, .captcha, .slotMachine, .trivia, .tarot]) { Text($0.title).tag(MethodID?.some($0)) }
                }.frame(width: 300)
            }
        case 4:
            VStack(alignment: .leading, spacing: 16) {
                let needs = store.s.factors.filter(\.needsEnrollment)
                if needs.isEmpty { Text("Nothing to set up. Nice.") }
                ForEach(needs) { m in
                    GroupBox {
                        MethodConfigView(method: m).frame(minHeight: 0)
                    }
                }
            }
        case 5:
            VStack(alignment: .leading, spacing: 12) {
                Text("The card sits between the lock screen clock and the password field. Adjust the band if it overlaps anything on your display.")
                AppearancePane().frame(height: 330)
            }
        case 6:
            securityStep
        default:
            VStack(alignment: .leading, spacing: 12) {
                Image(systemName: "checkmark.circle.fill").font(.system(size: 60)).foregroundStyle(.green)
                Text("You're all set. Lock your Mac with ⌃⌥⌘L or the menu bar icon to try it.")
                Toggle("Launch FluidUnlock at login (recommended)", isOn: Binding(get: { store.s.launchAtLogin }, set: { store.s.launchAtLogin = $0; AppDelegate.setLaunchAtLogin($0) }))
                Button("Preview the overlay now") { OverlayController.shared.openPreview() }
                if store.secretFactorCount == 0 {
                    Label("You haven't enabled any secret or biometric method, so anyone at your Mac could unlock it.", systemImage: "exclamationmark.triangle.fill").foregroundStyle(.orange)
                }
            }
        }
    }

    private var securityStep: some View {
        VStack(alignment: .leading, spacing: 14) {
            Text("A few choices for how the lock screen behaves. Everything here can be changed later in Settings.").foregroundStyle(.secondary)
            GroupBox("Lock screen") {
                VStack(alignment: .leading, spacing: 8) {
                    Toggle("Show the full card switcher instead of going straight to an unlock method", isOn: $store.s.showMethodPicker)
                    Toggle("Show click / slide to unlock first", isOn: $store.s.clickToStart)
                    if store.s.clickToStart {
                        Picker("Style", selection: $store.s.startStyle) { Text("Click").tag("click"); Text("Slide").tag("slide") }
                            .pickerStyle(.segmented).frame(width: 220)
                    }
                }
                .frame(maxWidth: .infinity, alignment: .leading).padding(6)
            }
            GroupBox("Intruder capture") {
                VStack(alignment: .leading, spacing: 8) {
                    Toggle("Snap a webcam photo of anyone who fails to unlock", isOn: $store.s.intruderPhoto)
                    Toggle("Record a few seconds of audio too", isOn: $store.s.intruderAudio)
                    if store.s.intruderPhoto || store.s.intruderAudio {
                        NumberControl(label: "Capture after failed attempts", value: $store.s.intruderAfter, range: 1...100)
                    }
                    Text("You'll get a notification after you unlock if someone was caught. Telegram/Mail alerts are in Settings → Intruders & Duress.")
                        .font(.caption).foregroundStyle(.secondary)
                }
                .frame(maxWidth: .infinity, alignment: .leading).padding(6)
            }
            GroupBox("Duress code") {
                VStack(alignment: .leading, spacing: 8) {
                    Toggle("Enable a duress code (a decoy code for when you're forced to unlock)", isOn: $store.s.duressEnabled)
                    if store.s.duressEnabled {
                        HStack {
                            SecureField("Duress PIN/password", text: $duressCode).textFieldStyle(.roundedBorder).frame(width: 220)
                            Button("Save") { store.s.duressHash = Secret.digest(duressCode, scope: "duress"); duressCode = "" }.disabled(duressCode.isEmpty)
                            SavedLabel(saved: !store.s.duressHash.isEmpty)
                        }
                        Toggle("Hide every open app", isOn: $store.s.duressHideApps)
                        Toggle("Quit web browsers", isOn: $store.s.duressQuitBrowsers)
                        Toggle("Silently capture photo/audio and send alerts", isOn: $store.s.duressAlert)
                        Toggle("Fake a crash, then go dark and lock again", isOn: $store.s.duressFakeCrash)
                        Text("Works in the PIN and Password methods. Many more duress actions are in Settings → Intruders & Duress.")
                            .font(.caption).foregroundStyle(.secondary)
                    }
                }
                .frame(maxWidth: .infinity, alignment: .leading).padding(6)
            }
        }
    }

    private func savePw() {
        if Keychain.verifyMacPassword(macPw) {
            Keychain.systemPassword = macPw
            pwOK = true
            pwStatus = "Verified ✓"
        } else {
            pwStatus = "That doesn't match your Mac login password."
        }
        macPw = ""
    }

    private func next() {
        if step == 3 {
            store.s.factors = MethodID.allCases.filter { picked.contains($0) }
            if let first = store.s.factors.first { store.s.defaultMethod = first }
        }
        if step == steps.count - 1 {
            store.s.setupComplete = true
            store.saveNow()
            onFinish()
        } else {
            step += 1
        }
    }
}
