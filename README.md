# FluidUnlock

A macOS menu-bar app that puts a card of absurdly many unlock methods on the lock screen, in the empty band between the clock and the password field. Pass your chosen method(s) and FluidUnlock types your Mac password into the real lock screen and presses Return — exactly like you would.

Your normal Mac password and Touch ID always keep working.

**Requires:** macOS 14 Sonoma or later, Apple silicon Mac (for the prebuilt download).

## Screenshots

<p align="center"><img src="docs/screenshots/lock-screen.jpg" alt="FluidUnlock's method switcher on the macOS lock screen" width="900"><br><sub>The method switcher on the real lock screen</sub></p>

| | | |
|:-:|:-:|:-:|
| <img src="docs/screenshots/slideToUnlock_ios6.jpg" alt="Slide to Unlock — iOS 6" width="280"><br><sub>Slide to Unlock — iOS 6</sub> | <img src="docs/screenshots/pin_aqua.jpg" alt="PIN — Aqua" width="280"><br><sub>PIN — Aqua</sub> | <img src="docs/screenshots/pin_hacker.jpg" alt="PIN — Hacker" width="280"><br><sub>PIN — Hacker</sub> |
| <img src="docs/screenshots/holdToUnlock_scanner.jpg" alt="Hold to Unlock — Scanner rings" width="280"><br><sub>Hold to Unlock — Scanner rings</sub> | <img src="docs/screenshots/rotaryDial_bakelite.jpg" alt="Rotary Phone — Bakelite" width="280"><br><sub>Rotary Phone — Bakelite</sub> | <img src="docs/screenshots/safeDial.jpg" alt="Safe Combination" width="280"><br><sub>Safe Combination</sub> |
| <img src="docs/screenshots/pattern_retroOS.jpg" alt="Pattern — Retro" width="280"><br><sub>Pattern — Retro</sub> | <img src="docs/screenshots/pattern_ios26.jpg" alt="Pattern — iOS 26" width="280"><br><sub>Pattern — iOS 26</sub> | <img src="docs/screenshots/usbKey_radar.jpg" alt="USB Hardware Key — Radar" width="280"><br><sub>USB Hardware Key — Radar</sub> |
| <img src="docs/screenshots/weatherPassword.jpg" alt="Weather Pick" width="280"><br><sub>Weather Pick</sub> | <img src="docs/screenshots/emojiPassword.jpg" alt="Emoji Password" width="280"><br><sub>Emoji Password</sub> | <img src="docs/screenshots/wordle.jpg" alt="Word Guess" width="280"><br><sub>Word Guess</sub> |


---

## Install

### Option 1 — Download (easiest)

1. Download **FluidUnlock.zip** from the [latest release](https://github.com/connorlevert/FluidUnlock/releases/latest).
2. Unzip it and drag **FluidUnlock.app** into your **Applications** folder.
3. Open it. Because the app isn't notarized by Apple, macOS will block it the first time:
   - Open **System Settings → Privacy & Security**, scroll down and click **Open Anyway** next to the FluidUnlock message, then confirm.
   - Or run this once in Terminal:
     ```bash
     xattr -dr com.apple.quarantine /Applications/FluidUnlock.app
     ```
4. The setup wizard opens. Follow it (see [First-time setup](#first-time-setup)).

### Option 2 — Build from source

Needs Xcode 16+ (or the Xcode command-line tools with Swift 6).

```bash
git clone https://github.com/connorlevert/FluidUnlock.git
cd FluidUnlock
./build.sh install    # builds, copies to /Applications and launches
```

`./build.sh` on its own only builds `build/FluidUnlock.app`.

**Signing:** `build.sh` uses, in order: the identity in `$FLUIDUNLOCK_SIGN_IDENTITY`, a local self-signed keychain in `signing/` (not in this repo — create your own if you want permissions to survive rebuilds), or ad-hoc signing. With ad-hoc signing macOS may ask for Accessibility/Camera/Mic permission again after each rebuild.

### First-time setup

The wizard walks you through:

1. **Mac password** — verified with macOS and stored only in your Keychain. It's used solely to type into the lock screen.
2. **Permissions** — Accessibility (required, to type the password), plus Camera, Microphone, Bluetooth and Location only if you use methods that need them.
3. **Methods** — pick your unlock method(s) and enrol them (set a PIN, draw a pattern, scan your face, register a USB key…).
4. **Placement** — line the card up between the clock and the password field.

Then lock your Mac (⌃⌘Q or ⌃⌥⌘L) and try it. Use **Preview Overlay** in Settings → Overview to test without locking.

### Uninstall

Quit FluidUnlock from the menu bar, delete `/Applications/FluidUnlock.app`, and optionally delete `~/Library/Application Support/FluidUnlock` and the "FluidUnlock" item in Keychain Access.

---

## Unlock methods

Every method can be the main unlock, part of a chain, a gatekeeper challenge or the relaxed method. Methods marked 🎨 have themes.

### Classic
| Method | What you do |
|---|---|
| PIN 🎨 | Numeric PIN, 4–12 digits. Optional scrambled keypad, "require pressing OK" and duress code. |
| Password | A separate FluidUnlock password (not your Mac password). |
| USB Hardware Key 🎨 | Plug in a registered USB drive or device. Theme "None" unlocks instantly; other themes play a verifying animation. Adjustable delay if the key is already plugged in. |
| Pattern 🎨 | Android-style pattern on a 3×3 up to 9×9 grid. |
| Emoji Password | Pick your secret emojis in order. |
| Piano Melody | Play a secret tune on an on-screen piano. |
| Safe Combination | Spin a bank-vault dial to a 3-number combination. |
| Rotary Phone 🎨 | Dial your number on a vintage rotary phone. |
| Simon Says | Repeat a flashing colour sequence. |
| Slide to Unlock 🎨 | The classic slider. |
| Hold to Unlock 🎨 | Hold the button for a set time (1 s – 10 000 s). |
| Click to Unlock 🎨 | One click. Best as a relaxed method. |

### Camera & Vision
| Method | What you do |
|---|---|
| Face Recognition | Webcam face match (Apple Vision). Not Face ID — pair it with something else. |
| Expression Unlock | Perform a secret sequence of facial expressions (liveness check). |
| Hand Signs | Flash a secret sequence of hand signs (👍 ✌️ 🤘 👌 🖐 ✊ 🖕 …). Left/right hand can pick a profile. |
| QR / Barcode Badge | Show a specific QR code or barcode to the camera. |
| Object Key | Hold up an enrolled object (mug, Rubik's cube, book…). |
| Color Sequence | Show coloured objects to the camera in order. |
| Flashlight Blink Code | Blink your phone's flashlight at the camera in a pattern (works relative to room light). |
| Hydration Check | Hold up a drink and take a sip. |
| Push-Ups / Squats | Do squats, push-ups or jumping jacks for the webcam. |
| Rock, Paper, Scissors | Beat the Mac best-of-three using hand signs. |
| Blink / Wink Code | Left winks, right winks and double blinks in a secret order. Hands-free, so it works while you're holding a coffee. |
| Shadow Code | Cover and uncover the camera in a secret pattern, like a shadow-puppet code. Quick cover = dot, longer = dash. |

### Audio & Voice
| Method | What you do |
|---|---|
| Secret Passphrase | Say a secret phrase (on-device speech recognition). |
| Melody | Whistle or hum a secret melody (key-independent). |
| Scream to Unlock | Get loud enough to pass the decibel threshold. |
| Instrument Chord / Note | Play a chord on a MIDI keyboard or a note on a real instrument. |

### Trackpad & Hardware
| Method | What you do |
|---|---|
| Konami Code | ↑ ↑ ↓ ↓ ← → ← → B A on an on-screen pad. |
| Drawing | Click and drag to draw your secret shape. |
| Force Touch Pressure Code | A rhythm of light taps and hard Force Clicks. |
| Lid Angle Code | Move your MacBook lid through a secret sequence of angles. |
| Brightness + Volume Code | Set brightness and volume to secret levels. |
| Spam Click | Click like crazy: 30 clicks in 3 seconds. |
| Charger Plug Rhythm | Plug and unplug the MagSafe or USB-C charger in a secret rhythm, or just be charging above a set battery level. |

### Mini-Games
| Method | What you do |
|---|---|
| Pong | Score 3 points against the Mac. |
| Flappy Thing | Flap through 5 pipes. |
| Snake | Eat 5 apples. |
| Space Intruders | Clear the wave. |
| Whack-a-Mole | Whack 10 moles before time runs out. |
| Minesweeper | Clear the minefield without hitting a mine. First click is always safe; adjustable grid size and mine count. |

### Brain & Captchas
| Method | What you do |
|---|---|
| Math Quiz | Solve mental maths problems. |
| Trivia | Answer trivia questions. |
| Captcha from Hell | Select all squares with traffic lights. Suffer. |
| Sliding Puzzle | Solve a sliding tile puzzle. |
| Steadiness Test | Keep the cursor in a moving circle (breathalyzer mode). |
| Riddle Me This | Answer a riddle. |
| Word Guess | Wordle-style: guess the 5-letter word in 6 tries on an on-screen keyboard. |

### Luck & Mysticism
| Method | What you do |
|---|---|
| Slot Machine | Hit the jackpot. |
| Tarot Card | Draw your daily card; optionally sets your wallpaper. |
| Coin Flip | Call it in the air. |
| Fortune Cookie | Crack a cookie, receive wisdom, enter. |

### Conditional Passwords
| Method | What you do |
|---|---|
| Weather Pick | Pick the current weather from a set of tiles. |
| Time-of-Day PIN | The PIN is the current time (HHmm), with optional offset. |
| Battery PIN | The PIN is the battery percentage × a multiplier. |
| Moon Phase | Pick tonight's moon phase. |

---

## Themes

- **Era themes** on Slide, Hold, Click, PIN, Pattern, Rotary Phone, USB Key and the start screen: iOS 6, iOS 7, iOS 26 (Liquid Glass), Aqua, Frutiger Aero, Android, Retro (90s desktop) and Hacker terminal.
- **Hold / Click / USB Key extras:** Fingerprint scanner, Scanner rings, Radar sweep, Energy orb, Heartbeat (ECG) and Big red button. iOS 6 Hold is a Home button.
- **PIN extras:** ATM, Retro phone. **Pattern extras:** Neon, Constellation. **Rotary extras:** Black Bakelite, Candy red 60s.
- **Test all themes** button on every themed method: steps through every theme with test codes (PIN 1234, an L-shaped pattern, rotary 12, 2-second hold) without touching your real secrets.
- App-wide card theme, accent colour, sounds and haptics.

## Extra features

**Lock-screen flow**
- Optional click/slide-to-start screen (shown again on every wake, lid open or display wake), with its own theme.
- Optional full method switcher card, or go straight to your default method. The switcher wraps to fit any number of methods.
- Policies: any-of, chain (pass several in a row) or roulette (random method each time).
- Gatekeepers: extra challenges after a successful unlock.
- Relaxed method when a trusted device or network is present.
- Escalating lockouts after failures, and a geofence (stricter away from home).

**Presence & triggers**
- Trusted Bluetooth devices with BLE signal-strength proximity, USB devices, and Wi-Fi/Ethernet networks.
- iPhone Shortcuts companion (local HTTP server with a token — no app needed).
- Auto-lock when your face leaves the camera, and a ⌃⌥⌘L lock hotkey.
- Edge light: the screen edges glow white to light your face when it's too dark for camera methods.

**Intruder capture**
- Photo (and optional audio) of anyone who fails to unlock, in a gallery.
- Notification after you unlock if an intruder was recorded while you were away.
- Optional Telegram / Mail alerts.

**Duress code** — a special code that "unlocks" into a safe state. Options include:
- Hide your stuff: quit all apps or listed apps, close Finder windows, mute, clear the clipboard, eject drives, turn off Wi-Fi.
- Show a decoy: open chosen apps or a URL, swap the wallpaper, fake low-battery warning.
- Cut it short: fake crash (screen and keyboard backlight off, then locks), re-lock after N minutes, hide the menu-bar icon, disable the overlay.
- Alert & automate: run a Shortcut or a script.

**Trolls on failed attempts** — randomly pick from a siren, hacker terminal, self-destruct countdown, fake update, glitch screen and more.

**After unlock**
- Entrance music (synthesised jingles or your own file).
- Spoken greeting with weather, battery health and unlock count.
- Profiles (e.g. left hand → Work, right hand → Chill) that run Shortcuts, open apps and set wallpaper.
- Tarot wallpapers.

**Other**
- Stats: unlocks over the last 14 days, by method, and recent history.
- Health check and Preview Overlay in Settings → Overview.

---

## Honest limitations

- macOS doesn't officially allow third-party UI on the lock screen. The card uses a private SkyLight API, and typing the password uses synthetic key events (needs Accessibility). Apple can break either in any update; if that happens, adjust Settings → Advanced.
- The lock screen may not give the card keyboard focus, so methods use on-screen, mouse, trackpad, camera or mic input.
- Face matching uses generic Vision feature prints. It is **not** Face ID.
- Fun methods (games, luck, click/slide) are not security. The app warns you if only fun methods guard your Mac.
- Your Mac password is stored in your Keychain and never leaves your Mac.

---

## Support

If you enjoy FluidUnlock, Bitcoin donations are welcome:

`bc1qas3dtu04kt4l5ty367gk6v5j0xe7rrajpwryzz`

---

## License

Free and open source under the [MIT License](LICENSE).

© 2026 Connor Le Vert
