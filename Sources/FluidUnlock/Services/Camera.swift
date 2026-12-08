import Foundation
import AVFoundation
import Vision
import CoreImage
import AppKit
import SwiftUI

/// One shared webcam session; methods subscribe to frames.
final class CameraService: NSObject, AVCaptureVideoDataOutputSampleBufferDelegate {
    static let shared = CameraService()
    let session = AVCaptureSession()
    private let queue = DispatchQueue(label: "fluidunlock.camera")
    private var subscribers: [UUID: (CVPixelBuffer) -> Void] = [:]
    private let lock = NSLock()
    private var configured = false
    private(set) var latest: CVPixelBuffer?

    static var authorized: Bool { AVCaptureDevice.authorizationStatus(for: .video) == .authorized }

    static func requestAccess(_ done: @escaping (Bool) -> Void) {
        AVCaptureDevice.requestAccess(for: .video) { ok in onMain { done(ok) } }
    }

    private func configure() {
        guard !configured else { return }
        session.beginConfiguration()
        session.sessionPreset = .vga640x480
        let device = AVCaptureDevice.DiscoverySession(deviceTypes: [.builtInWideAngleCamera, .external, .continuityCamera],
                                                      mediaType: .video, position: .unspecified).devices.first
            ?? AVCaptureDevice.default(for: .video)
        if let device, let input = try? AVCaptureDeviceInput(device: device), session.canAddInput(input) {
            session.addInput(input)
        }
        let out = AVCaptureVideoDataOutput()
        out.alwaysDiscardsLateVideoFrames = true
        out.videoSettings = [kCVPixelBufferPixelFormatTypeKey as String: kCVPixelFormatType_32BGRA]
        out.setSampleBufferDelegate(self, queue: queue)
        if session.canAddOutput(out) { session.addOutput(out) }
        session.commitConfiguration()
        configured = true
    }

    @discardableResult
    func subscribe(_ handler: @escaping (CVPixelBuffer) -> Void) -> UUID {
        let id = UUID()
        lock.lock(); subscribers[id] = handler; let count = subscribers.count; lock.unlock()
        if count == 1 {
            queue.async {
                self.configure()
                if !self.session.isRunning { self.session.startRunning() }
            }
        }
        return id
    }

    func unsubscribe(_ id: UUID) {
        lock.lock(); subscribers[id] = nil; let empty = subscribers.isEmpty; lock.unlock()
        if empty {
            queue.async {
                self.lock.lock(); let stillEmpty = self.subscribers.isEmpty; self.lock.unlock()
                if stillEmpty, self.session.isRunning { self.session.stopRunning(); self.latest = nil }
            }
        }
    }

    func captureOutput(_ output: AVCaptureOutput, didOutput sampleBuffer: CMSampleBuffer, from connection: AVCaptureConnection) {
        guard let pb = CMSampleBufferGetImageBuffer(sampleBuffer) else { return }
        latest = pb
        lock.lock(); let subs = Array(subscribers.values); lock.unlock()
        for s in subs { s(pb) }
    }

    /// Grabs a JPEG after letting exposure settle.
    func snapshotJPEG(warmup: Double = 1.2, _ done: @escaping (Data?) -> Void) {
        var frames = 0
        var token: UUID?
        let start = Date()
        var finished = false
        token = subscribe { [weak self] pb in
            frames += 1
            guard !finished, Date().timeIntervalSince(start) > warmup || frames > 40 else { return }
            finished = true
            let ci = CIImage(cvPixelBuffer: pb)
            let data = VX.ciContext.jpegRepresentation(of: ci, colorSpace: CGColorSpace(name: CGColorSpace.sRGB)!, options: [:])
            if let t = token { self?.unsubscribe(t) }
            onMain { done(data) }
        }
        after(warmup + 4) { if !finished { finished = true; if let t = token { self.unsubscribe(t) }; done(nil) } }
    }
}

/// Base class for camera-driven challenge models.
class FrameModel: ObservableObject {
    private var token: UUID?
    private var lastRun = Date.distantPast
    var interval: Double = 0.12

    func start() {
        guard token == nil else { return }
        token = CameraService.shared.subscribe { [weak self] pb in
            guard let self else { return }
            let now = Date()
            guard now.timeIntervalSince(self.lastRun) >= self.interval else { return }
            self.lastRun = now
            self.process(pb)
        }
    }

    func stop() {
        if let t = token { CameraService.shared.unsubscribe(t) }
        token = nil
    }

    /// Called on the camera queue.
    func process(_ pb: CVPixelBuffer) {}

    deinit { stop() }
}

struct CameraPreview: NSViewRepresentable {
    var mirrored = true
    func makeNSView(context: Context) -> NSView {
        let v = NSView()
        v.wantsLayer = true
        let layer = AVCaptureVideoPreviewLayer(session: CameraService.shared.session)
        layer.videoGravity = .resizeAspectFill
        if let c = layer.connection, c.isVideoMirroringSupported {
            c.automaticallyAdjustsVideoMirroring = false
            c.isVideoMirrored = mirrored
        }
        v.layer = layer
        return v
    }
    func updateNSView(_ nsView: NSView, context: Context) {}
}

/// Small circular live camera bubble used by the vision methods.
struct CameraBubble: View {
    var size: CGFloat = 150
    var tint: Color = .white
    var body: some View {
        LiveSlot(kind: .camera, radius: 18)
            .frame(width: size * 4 / 3, height: size)
            .overlay(RoundedRectangle(cornerRadius: 18, style: .continuous).stroke(tint.opacity(0.6), lineWidth: 2))
            .overlay {
                if !CameraService.authorized {
                    Text("Camera access needed").font(.caption).padding(6).background(.black.opacity(0.6), in: Capsule())
                }
            }
    }
}

// MARK: - Vision helpers

enum VX {
    static let ciContext = CIContext(options: [.workingColorSpace: NSNull()])

    static func perform(_ requests: [VNRequest], on pb: CVPixelBuffer) {
        let h = VNImageRequestHandler(cvPixelBuffer: pb, orientation: .up, options: [:])
        try? h.perform(requests)
    }

    static func faces(_ pb: CVPixelBuffer, landmarks: Bool = false) -> [VNFaceObservation] {
        let r: VNImageBasedRequest = landmarks ? VNDetectFaceLandmarksRequest() : VNDetectFaceRectanglesRequest()
        perform([r], on: pb)
        return (r.results as? [VNFaceObservation]) ?? []
    }

    static func featurePrint(_ pb: CVPixelBuffer, roi: CGRect? = nil) -> VNFeaturePrintObservation? {
        let r = VNGenerateImageFeaturePrintRequest()
        r.imageCropAndScaleOption = .scaleFill
        if let roi { r.regionOfInterest = roi.intersection(CGRect(x: 0, y: 0, width: 1, height: 1)) }
        perform([r], on: pb)
        return r.results?.first
    }

    static func distance(_ a: VNFeaturePrintObservation, _ b: VNFeaturePrintObservation) -> Float {
        var d: Float = .greatestFiniteMagnitude
        try? a.computeDistance(&d, to: b)
        return d
    }

    static func faceFeature(_ pb: CVPixelBuffer) -> (VNFeaturePrintObservation, CGRect)? {
        guard let face = faces(pb).max(by: { $0.boundingBox.width < $1.boundingBox.width }) else { return nil }
        let bb = face.boundingBox.insetBy(dx: -face.boundingBox.width * 0.12, dy: -face.boundingBox.height * 0.12)
        guard let fp = featurePrint(pb, roi: bb) else { return nil }
        return (fp, face.boundingBox)
    }

    static func hands(_ pb: CVPixelBuffer, max: Int = 2) -> [VNHumanHandPoseObservation] {
        let r = VNDetectHumanHandPoseRequest()
        r.maximumHandCount = max
        perform([r], on: pb)
        return r.results ?? []
    }

    static func body(_ pb: CVPixelBuffer) -> VNHumanBodyPoseObservation? {
        let r = VNDetectHumanBodyPoseRequest()
        perform([r], on: pb)
        return r.results?.first
    }

    static func barcodes(_ pb: CVPixelBuffer) -> [String] {
        let r = VNDetectBarcodesRequest()
        perform([r], on: pb)
        return (r.results ?? []).compactMap(\.payloadStringValue)
    }

    static func classify(_ pb: CVPixelBuffer) -> [(String, Float)] {
        let r = VNClassifyImageRequest()
        perform([r], on: pb)
        return (r.results ?? []).filter { $0.confidence > 0.05 }.prefix(25).map { ($0.identifier, $0.confidence) }
    }

    /// Average colour of a normalised (lower-left origin) region.
    static func averageColor(_ pb: CVPixelBuffer, roi: CGRect = CGRect(x: 0.35, y: 0.3, width: 0.3, height: 0.4)) -> NSColor {
        let img = CIImage(cvPixelBuffer: pb)
        let e = img.extent
        let r = CGRect(x: e.width * roi.minX, y: e.height * roi.minY, width: e.width * roi.width, height: e.height * roi.height)
        guard let f = CIFilter(name: "CIAreaAverage", parameters: [kCIInputImageKey: img, kCIInputExtentKey: CIVector(cgRect: r)]),
              let out = f.outputImage else { return .black }
        var px = [UInt8](repeating: 0, count: 4)
        ciContext.render(out, toBitmap: &px, rowBytes: 4, bounds: CGRect(x: 0, y: 0, width: 1, height: 1), format: .RGBA8, colorSpace: nil)
        return NSColor(srgbRed: CGFloat(px[0]) / 255, green: CGFloat(px[1]) / 255, blue: CGFloat(px[2]) / 255, alpha: 1)
    }

    /// Luminance of the brightest region of the frame (shrunk first so single noisy pixels don't count).
    static func peakLuminance(_ pb: CVPixelBuffer) -> Double {
        let img = CIImage(cvPixelBuffer: pb)
        guard let small = CIFilter(name: "CILanczosScaleTransform", parameters: [kCIInputImageKey: img, kCIInputScaleKey: 0.04, kCIInputAspectRatioKey: 1])?.outputImage,
              let f = CIFilter(name: "CIAreaMaximum", parameters: [kCIInputImageKey: small, kCIInputExtentKey: CIVector(cgRect: small.extent)]),
              let out = f.outputImage else { return luminance(pb) }
        var px = [UInt8](repeating: 0, count: 4)
        ciContext.render(out, toBitmap: &px, rowBytes: 4, bounds: CGRect(x: 0, y: 0, width: 1, height: 1), format: .RGBA8, colorSpace: nil)
        return (0.2126 * Double(px[0]) + 0.7152 * Double(px[1]) + 0.0722 * Double(px[2])) / 255
    }

    static func luminance(_ pb: CVPixelBuffer) -> Double {
        let c = averageColor(pb, roi: CGRect(x: 0, y: 0, width: 1, height: 1))
        return 0.2126 * c.redComponent + 0.7152 * c.greenComponent + 0.0722 * c.blueComponent
    }
}

// MARK: - Enrolled feature stores (face / object)

class FeatureStore {
    private let file: URL
    private(set) var prints: [String: [VNFeaturePrintObservation]] = [:]

    init(name: String) {
        file = Paths.support.appendingPathComponent("\(name).dat")
        load()
    }

    var count: Int { prints.values.reduce(0) { $0 + $1.count } }
    var names: [String] { prints.keys.sorted() }

    func add(_ fp: VNFeaturePrintObservation, name: String = "default") {
        prints[name, default: []].append(fp)
        save()
    }

    func remove(name: String) { prints[name] = nil; save() }
    func clear() { prints = [:]; save() }

    /// Best (lowest) distance and the matching name.
    func best(_ fp: VNFeaturePrintObservation) -> (String, Float)? {
        var best: (String, Float)?
        for (n, list) in prints {
            for p in list {
                let d = VX.distance(fp, p)
                if best == nil || d < best!.1 { best = (n, d) }
            }
        }
        return best
    }

    private func save() {
        var dict: [String: [Data]] = [:]
        for (n, list) in prints {
            dict[n] = list.compactMap { try? NSKeyedArchiver.archivedData(withRootObject: $0, requiringSecureCoding: true) }
        }
        if let d = try? PropertyListEncoder().encode(dict) {
            try? d.write(to: file, options: [.atomic, .completeFileProtection])
        }
    }

    private func load() {
        guard let d = try? Data(contentsOf: file), let dict = try? PropertyListDecoder().decode([String: [Data]].self, from: d) else { return }
        for (n, list) in dict {
            prints[n] = list.compactMap { try? NSKeyedUnarchiver.unarchivedObject(ofClass: VNFeaturePrintObservation.self, from: $0) }
        }
    }
}

final class FaceStore: FeatureStore {
    static let shared = FaceStore(name: "faces")
}

final class ObjectStore: FeatureStore {
    static let shared = ObjectStore(name: "objects")
}
