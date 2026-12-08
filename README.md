# FluidUnlock

A menu-bar app that puts a card of absurdly many unlock methods on the macOS lock screen, in the empty band between the clock and the password field. When you pass, it types your Mac password into the real lock screen and presses Return.

## Build & install

```bash
./build.sh            # builds build/FluidUnlock.app
./build.sh install    # copies to /Applications and launches
```

First launch opens the setup wizard: Mac password (verified with macOS, stored in Keychain), permissions, methods, enrolment, placement.

**Signing:** `build.sh` signs with the self-signed "FluidUnlock Local Signing" identity in `signing/` (a standalone keychain; your login Keychain is untouched). The signature's identity stays the same across rebuilds, so macOS keeps Accessibility/Camera/Mic permissions. Delete `signing/` to fall back to ad-hoc signing, or set `FLUIDUNLOCK_SIGN_IDENTITY` to use your own certificate.

## What's in it

- **Skins:** Slide to Unlock (classic iPhone, flat iPhone, Android ring, Aqua), PIN (iPhone passcode, ATM, retro phone), Pattern (classic Android, neon, constellation) and Hold (fingerprint, big red button). Pick them in each method's settings.
- **~55 unlock methods** across Classic, Camera & Vision, Audio, Hardware, Mini-Games, Brain, Luck and Conditional (see Settings → Unlock Methods).
- **Policy:** any-of / chain / roulette, plus gatekeeper challenges, a relaxed method for trusted presence, escalating lockouts and a geofence.
- **Presence:** Bluetooth devices, BLE RSSI proximity, USB hardware keys, trusted Wi-Fi/Ethernet, iPhone Shortcuts companion (local HTTP + token), auto-lock when your face leaves, ⌃⌥⌘L hotkey.
- **Security & trolls:** intruder photo/audio with Telegram/Mail alerts, a duress code with a decoy desktop, a fake crash, a hacker terminal, a self-destruct countdown, a siren, a fake update and a glitch screen.
- **After unlock:** synthesised entrance jingles or a custom file, a spoken greeting (weather, battery health, unlock count), left/right-hand profiles (Shortcuts, apps, wallpaper), and tarot wallpapers.

## Honest limitations

- macOS doesn't officially allow third-party UI on the lock screen. The card uses a private SkyLight API, and typing the password uses synthetic key events (needs Accessibility). Apple can break either in any update. If that happens, adjust Settings → Advanced.
- The lock screen may not give the card real keyboard focus, so most methods also have on-screen or mouse/trackpad input.
- Webcam face matching uses generic Vision feature prints. It is **not** Face ID. Pair it with Expression Unlock or a secret method.
- Your normal password and Touch ID always keep working.
