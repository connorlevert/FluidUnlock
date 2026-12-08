import SwiftUI

struct MethodRouter: View {
    var method: MethodID

    var body: some View {
        Group { router }
            .buttonStyle(CardButtonStyle())
            .environment(\.methodSkin, UnlockEngine.shared.debugSkin ?? SettingsStore.shared.p(method, "skin", "default"))
    }

    @ViewBuilder private var router: some View {
        switch method {
        case .pin: PinMethod()
        case .password: PasswordMethod()
        case .pattern: PatternMethod()
        case .emojiPassword: EmojiMethod()
        case .pianoMelody: PianoMethod()
        case .safeDial: SafeMethod()
        case .rotaryDial: RotaryMethod()
        case .simonSays: SimonMethod()
        case .slideToUnlock: SlideMethod()
        case .holdToUnlock: HoldMethod()
        case .pressAnyKey: AnyKeyMethod()
        case .face: FaceMethod()
        case .expression: ExpressionMethod()
        case .handGesture: HandGestureMethod()
        case .qrCode: QRMethod()
        case .objectKey: ObjectMethod()
        case .colorSequence: ColorSequenceMethod()
        case .lightBlink: LightBlinkMethod()
        case .hydration: HydrationMethod()
        case .exercise: ExerciseMethod()
        case .rockPaperScissors: RPSMethod()
        case .passphrase: PassphraseMethod()
        case .clapPattern: ClapMethod()
        case .melody: MelodyMethod()
        case .scream: ScreamMethod()
        case .instrument: InstrumentMethod()
        case .touchID: TouchIDMethod()
        case .morse: MorseMethod()
        case .konami: KonamiMethod()
        case .doodle: DoodleMethod()
        case .forcePressure: ForcePressureMethod()
        case .lidAngle: LidAngleMethod()
        case .brightnessVolume: BrightnessVolumeMethod()
        case .keyboardSmash: SmashMethod()
        case .usbKey: USBKeyMethod()
        case .pong: PongMethod()
        case .flappy: FlappyMethod()
        case .snake: SnakeMethod()
        case .invaders: InvadersMethod()
        case .whackAMole: WhackMethod()
        case .mathQuiz: MathMethod()
        case .trivia: TriviaMethod()
        case .typingTest: TypingMethod()
        case .captcha: CaptchaMethod()
        case .slidingPuzzle: SlidingPuzzleMethod()
        case .steadiness: SteadinessMethod()
        case .riddle: RiddleMethod()
        case .slotMachine: SlotMethod()
        case .tarot: TarotMethod()
        case .coinFlip: CoinMethod()
        case .fortuneCookie: FortuneMethod()
        case .weatherPassword: WeatherMethod()
        case .timePin: TimePinMethod()
        case .batteryPin: BatteryPinMethod()
        case .moonPhase: MoonMethod()
        }
    }
}
