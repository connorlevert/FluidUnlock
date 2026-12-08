import Foundation

enum MethodCategory: String, CaseIterable, Identifiable {
    case classic = "Classic"
    case vision = "Camera & Vision"
    case audio = "Audio & Voice"
    case hardware = "Keyboard, Trackpad & Hardware"
    case games = "Mini-Games"
    case brain = "Brain & Captchas"
    case luck = "Luck & Mysticism"
    case conditional = "Conditional Passwords"
    var id: String { rawValue }
    var symbol: String {
        switch self {
        case .classic: return "lock.square.stack"
        case .vision: return "camera.viewfinder"
        case .audio: return "waveform"
        case .hardware: return "keyboard"
        case .games: return "gamecontroller"
        case .brain: return "brain.head.profile"
        case .luck: return "sparkles"
        case .conditional: return "cloud.sun"
        }
    }
}

/// How much real security a method provides. Used to warn when only "fun" methods guard the Mac.
enum MethodStrength: String {
    case secret      // you must know/hold something
    case biometric   // something you are
    case challenge   // anyone can pass with effort
    case luck        // literally random
    var label: String {
        switch self {
        case .secret: return "Secret"
        case .biometric: return "Biometric"
        case .challenge: return "Challenge"
        case .luck: return "Luck"
        }
    }
}

enum MethodID: String, Codable, CaseIterable, Identifiable {
    // Classic
    case pin, password, usbKey, pattern, emojiPassword, pianoMelody, safeDial, rotaryDial, simonSays, slideToUnlock, holdToUnlock, pressAnyKey
    // Vision
    case face, expression, handGesture, qrCode, objectKey, colorSequence, lightBlink, hydration, exercise, rockPaperScissors, winkCode, coverCode
    // Audio
    case passphrase, clapPattern, melody, scream, instrument
    // Hardware
    case touchID, morse, konami, doodle, forcePressure, lidAngle, brightnessVolume, keyboardSmash, chargerRhythm
    // Games
    case pong, flappy, snake, invaders, whackAMole, minesweeper
    // Brain
    case mathQuiz, trivia, typingTest, captcha, slidingPuzzle, steadiness, riddle, wordle
    // Luck
    case slotMachine, tarot, coinFlip, fortuneCookie
    // Conditional
    case weatherPassword, timePin, batteryPin, moonPhase

    var id: String { rawValue }

    var category: MethodCategory {
        switch self {
        case .pin, .password, .usbKey, .pattern, .emojiPassword, .pianoMelody, .safeDial, .rotaryDial, .simonSays, .slideToUnlock, .holdToUnlock, .pressAnyKey: return .classic
        case .face, .expression, .handGesture, .qrCode, .objectKey, .colorSequence, .lightBlink, .hydration, .exercise, .rockPaperScissors, .winkCode, .coverCode: return .vision
        case .passphrase, .clapPattern, .melody, .scream, .instrument: return .audio
        case .touchID, .morse, .konami, .doodle, .forcePressure, .lidAngle, .brightnessVolume, .keyboardSmash, .chargerRhythm: return .hardware
        case .pong, .flappy, .snake, .invaders, .whackAMole, .minesweeper: return .games
        case .mathQuiz, .trivia, .typingTest, .captcha, .slidingPuzzle, .steadiness, .riddle, .wordle: return .brain
        case .slotMachine, .tarot, .coinFlip, .fortuneCookie: return .luck
        case .weatherPassword, .timePin, .batteryPin, .moonPhase: return .conditional
        }
    }

    var title: String {
        switch self {
        case .pin: return "PIN"
        case .password: return "Password"
        case .pattern: return "Pattern"
        case .emojiPassword: return "Emoji Password"
        case .pianoMelody: return "Piano Melody"
        case .safeDial: return "Safe Combination"
        case .rotaryDial: return "Rotary Phone"
        case .simonSays: return "Simon Says"
        case .slideToUnlock: return "Slide to Unlock"
        case .holdToUnlock: return "Hold to Unlock"
        case .pressAnyKey: return "Click to Unlock"
        case .face: return "Face Recognition"
        case .expression: return "Expression Unlock"
        case .handGesture: return "Hand Signs"
        case .qrCode: return "QR / Barcode Badge"
        case .objectKey: return "Object Key"
        case .colorSequence: return "Color Sequence"
        case .lightBlink: return "Flashlight Blink Code"
        case .hydration: return "Hydration Check"
        case .exercise: return "Push-Ups / Squats"
        case .rockPaperScissors: return "Rock, Paper, Scissors"
        case .passphrase: return "Secret Passphrase"
        case .clapPattern: return "Clap / Snap Rhythm"
        case .melody: return "Melody"
        case .scream: return "Scream to Unlock"
        case .instrument: return "Instrument Chord / Note"
        case .touchID: return "Touch ID"
        case .morse: return "Morse Code"
        case .konami: return "Konami Code"
        case .doodle: return "Drawing"
        case .forcePressure: return "Force Touch Pressure Code"
        case .lidAngle: return "Lid Angle Code"
        case .brightnessVolume: return "Brightness + Volume Code"
        case .keyboardSmash: return "Spam Click"
        case .usbKey: return "USB Hardware Key"
        case .winkCode: return "Blink / Wink Code"
        case .coverCode: return "Shadow Code"
        case .chargerRhythm: return "Charger Plug Rhythm"
        case .wordle: return "Word Guess"
        case .pong: return "Pong"
        case .flappy: return "Flappy Thing"
        case .snake: return "Snake"
        case .invaders: return "Space Intruders"
        case .whackAMole: return "Whack-a-Mole"
        case .minesweeper: return "Minesweeper"
        case .mathQuiz: return "Math Quiz"
        case .trivia: return "Trivia"
        case .typingTest: return "Typing Speed Test"
        case .captcha: return "Captcha from Hell"
        case .slidingPuzzle: return "Sliding Puzzle"
        case .steadiness: return "Steadiness Test"
        case .riddle: return "Riddle Me This"
        case .slotMachine: return "Slot Machine"
        case .tarot: return "Tarot Card"
        case .coinFlip: return "Coin Flip"
        case .fortuneCookie: return "Fortune Cookie"
        case .weatherPassword: return "Weather Pick"
        case .timePin: return "Time-of-Day PIN"
        case .batteryPin: return "Battery PIN"
        case .moonPhase: return "Moon Phase"
        }
    }

    var symbol: String {
        switch self {
        case .pin: return "circle.grid.3x3.fill"
        case .password: return "character.cursor.ibeam"
        case .pattern: return "point.3.connected.trianglepath.dotted"
        case .emojiPassword: return "face.smiling"
        case .pianoMelody: return "pianokeys"
        case .safeDial: return "dial.medium"
        case .rotaryDial: return "phone"
        case .simonSays: return "square.grid.2x2"
        case .slideToUnlock: return "arrow.right.circle"
        case .holdToUnlock: return "hand.point.up.left"
        case .pressAnyKey: return "cursorarrow.click"
        case .face: return "faceid"
        case .expression: return "face.dashed"
        case .handGesture: return "hand.raised"
        case .qrCode: return "qrcode.viewfinder"
        case .objectKey: return "cube"
        case .colorSequence: return "paintpalette"
        case .lightBlink: return "flashlight.on.fill"
        case .hydration: return "drop"
        case .exercise: return "figure.strengthtraining.traditional"
        case .rockPaperScissors: return "scissors"
        case .passphrase: return "mic"
        case .clapPattern: return "hands.clap"
        case .melody: return "music.note"
        case .scream: return "speaker.wave.3"
        case .instrument: return "guitars"
        case .touchID: return "touchid"
        case .morse: return "ellipsis.rectangle"
        case .konami: return "arrowkeys"
        case .doodle: return "signature"
        case .forcePressure: return "hand.tap"
        case .lidAngle: return "laptopcomputer"
        case .brightnessVolume: return "sun.max"
        case .keyboardSmash: return "cursorarrow.click.2"
        case .usbKey: return "key.horizontal.fill"
        case .winkCode: return "eye.half.closed"
        case .coverCode: return "hand.raised.fill"
        case .chargerRhythm: return "powerplug.fill"
        case .wordle: return "character.textbox"
        case .pong: return "circle.and.line.horizontal"
        case .flappy: return "bird"
        case .snake: return "scribble"
        case .invaders: return "ant"
        case .whackAMole: return "hammer.circle"
        case .minesweeper: return "flag.fill"
        case .mathQuiz: return "function"
        case .trivia: return "questionmark.bubble"
        case .typingTest: return "speedometer"
        case .captcha: return "checkmark.shield"
        case .slidingPuzzle: return "square.grid.3x3"
        case .steadiness: return "scope"
        case .riddle: return "puzzlepiece"
        case .slotMachine: return "dollarsign.circle"
        case .tarot: return "suit.spade"
        case .coinFlip: return "centsign.circle"
        case .fortuneCookie: return "takeoutbag.and.cup.and.straw"
        case .weatherPassword: return "cloud.rain"
        case .timePin: return "clock"
        case .batteryPin: return "battery.75"
        case .moonPhase: return "moon.stars"
        }
    }

    var blurb: String {
        switch self {
        case .pin: return "Numeric PIN, 4–12 digits, optional scrambled keypad and duress code."
        case .password: return "A separate FluidUnlock password (not your Mac password)."
        case .pattern: return "Android-style pattern on a 3×3 up to 9×9 grid."
        case .emojiPassword: return "Pick your secret emojis in order."
        case .pianoMelody: return "Play a secret tune on an on-screen piano."
        case .safeDial: return "Spin a bank-vault dial to a 3-number combination."
        case .rotaryDial: return "Dial your code on a vintage rotary phone."
        case .simonSays: return "Repeat a flashing colour sequence."
        case .slideToUnlock: return "The classic. Great as a 'trusted network' relaxed method."
        case .holdToUnlock: return "Hold the button for 3 seconds."
        case .pressAnyKey: return "One click. Use only as a relaxed method."
        case .face: return "Webcam face match using Apple's Vision framework."
        case .expression: return "Perform a secret sequence of facial expressions (liveness check)."
        case .handGesture: return "Flash a secret sequence of hand signs. Left/right hand can pick a profile."
        case .qrCode: return "Show a specific QR code or barcode to the camera."
        case .objectKey: return "Hold up a specific enrolled object (mug, Rubik's cube, book...)."
        case .colorSequence: return "Show coloured objects to the camera in order."
        case .lightBlink: return "Blink your phone flashlight at the camera in a pattern."
        case .hydration: return "Hold up a drink and take a sip."
        case .exercise: return "Do squats, push-ups or jumping jacks for the webcam."
        case .rockPaperScissors: return "Beat the Mac at best-of-three using hand signs."
        case .passphrase: return "Say a secret phrase (on-device speech recognition)."
        case .clapPattern: return "Clap or snap a secret rhythm."
        case .melody: return "Whistle or hum a secret melody (key-independent)."
        case .scream: return "Get loud enough to pass the decibel threshold."
        case .instrument: return "Play a chord on a MIDI keyboard or a note on a real instrument."
        case .touchID: return "Native macOS biometrics via LocalAuthentication."
        case .morse: return "Tap a secret word in Morse with the spacebar or a tap pad."
        case .konami: return "↑ ↑ ↓ ↓ ← → ← → B A"
        case .doodle: return "Click and drag to draw your secret shape."
        case .forcePressure: return "A rhythm of light taps and hard Force Clicks."
        case .lidAngle: return "Move your MacBook lid through a secret sequence of angles."
        case .brightnessVolume: return "Set brightness and volume to secret levels with the function keys."
        case .keyboardSmash: return "Click like crazy: 30 clicks in 3 seconds."
        case .usbKey: return "Plug in a USB drive or device you've registered as a key."
        case .winkCode: return "Left winks, right winks and double blinks in a secret order. Hands-free."
        case .coverCode: return "Cover and uncover the camera in a secret pattern, like a shadow-puppet code."
        case .chargerRhythm: return "Plug and unplug the charger in a secret rhythm, or be charging above a set level."
        case .wordle: return "Guess the 5-letter word in 6 tries."
        case .pong: return "Score 3 points against the Mac."
        case .flappy: return "Flap through 5 pipes."
        case .snake: return "Eat 5 apples."
        case .invaders: return "Clear the wave of space intruders."
        case .whackAMole: return "Whack 10 moles before time runs out."
        case .minesweeper: return "Clear the minefield without hitting a mine."
        case .mathQuiz: return "Solve mental maths problems."
        case .trivia: return "Answer trivia questions correctly."
        case .typingTest: return "Type a pangram faster than your target WPM."
        case .captcha: return "Select all squares with traffic lights. Suffer."
        case .slidingPuzzle: return "Solve a sliding tile puzzle."
        case .steadiness: return "Keep the cursor in a moving circle (breathalyzer mode)."
        case .riddle: return "Answer a riddle."
        case .slotMachine: return "Hit the jackpot."
        case .tarot: return "Draw your daily card. Optionally sets your wallpaper."
        case .coinFlip: return "Call it in the air."
        case .fortuneCookie: return "Crack a cookie, receive wisdom, enter."
        case .weatherPassword: return "Pick the current weather from a set of conditions."
        case .timePin: return "PIN is the current time (HHmm), with optional offset."
        case .batteryPin: return "PIN is the battery percentage × multiplier."
        case .moonPhase: return "Pick tonight's moon phase."
        }
    }

    var strength: MethodStrength {
        switch self {
        case .pin, .password, .pattern, .emojiPassword, .pianoMelody, .safeDial, .rotaryDial,
             .handGesture, .qrCode, .objectKey, .colorSequence, .lightBlink,
             .passphrase, .clapPattern, .melody, .instrument,
             .morse, .doodle, .forcePressure, .lidAngle, .brightnessVolume, .usbKey,
             .winkCode, .coverCode, .chargerRhythm, .timePin, .batteryPin:
            return .secret
        case .face, .touchID, .expression:
            return .biometric
        case .slotMachine, .coinFlip, .fortuneCookie, .tarot:
            return .luck
        default:
            return .challenge
        }
    }

    var needsCamera: Bool { category == .vision || self == .face }
    var needsMic: Bool { category == .audio }
    var needsKeyboard: Bool { false }
    /// Methods typed with the real keyboard: on the lock screen the card takes keyboard focus for these automatically.
    var wantsTyping: Bool { [.password, .riddle].contains(self) }
    /// Methods that can't be rasterised for crisp scaling. Camera feeds are drawn outside the raster (see LiveSlot).
    var usesLiveView: Bool { false }

    /// Methods removed from the app. Kept as cases so old settings files still decode.
    static let retired: Set<MethodID> = [.touchID, .clapPattern, .morse, .typingTest]
    var isRetired: Bool { Self.retired.contains(self) }
    /// Every method the app offers.
    static var active: [MethodID] { allCases.filter { !$0.isRetired } }

    /// Whether this method can be used as a final "gatekeeper" challenge after the real factor.
    var isFun: Bool { strength == .challenge || strength == .luck }

    /// Methods that need setup before they can work.
    var needsEnrollment: Bool {
        switch self {
        case .pin, .password, .pattern, .emojiPassword, .pianoMelody, .safeDial, .rotaryDial, .face, .handGesture, .qrCode, .objectKey,
             .colorSequence, .lightBlink, .passphrase, .clapPattern, .melody, .instrument, .morse, .doodle, .forcePressure, .lidAngle,
             .brightnessVolume, .expression, .usbKey, .winkCode, .coverCode, .chargerRhythm:
            return true
        default: return false
        }
    }

    static func inCategory(_ c: MethodCategory) -> [MethodID] { active.filter { $0.category == c } }
}
