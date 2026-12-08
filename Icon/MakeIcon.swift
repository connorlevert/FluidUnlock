// Renders FluidUnlock's app icon: swift Icon/MakeIcon.swift Icon/AppIcon-1024.png
import SwiftUI
import AppKit

struct IconView: View {
    var body: some View {
        let s: CGFloat = 1024, inset: CGFloat = 100, side = s - inset * 2, r = side * 0.225
        let shape = RoundedRectangle(cornerRadius: r, style: .continuous)
        ZStack {
            // Tile: deep ocean → aqua gradient
            shape.fill(LinearGradient(colors: [Color(red: 0.05, green: 0.16, blue: 0.42), Color(red: 0.0, green: 0.55, blue: 0.85),
                                               Color(red: 0.35, green: 0.9, blue: 0.95)],
                                      startPoint: .bottomLeading, endPoint: .topTrailing))
            // Soft caustic blobs
            Circle().fill(Color.white.opacity(0.22)).frame(width: 520).blur(radius: 90).offset(x: -170, y: -230)
            Circle().fill(Color(red: 0.3, green: 0.2, blue: 0.9).opacity(0.45)).frame(width: 560).blur(radius: 110).offset(x: 220, y: 260)
            // Glass droplet with a keyhole
            ZStack {
                Drop().fill(LinearGradient(colors: [.white.opacity(0.5), .white.opacity(0.1)], startPoint: .top, endPoint: .bottom))
                    .overlay(Drop().stroke(LinearGradient(colors: [.white.opacity(0.95), .white.opacity(0.15), .white.opacity(0.6)],
                                                          startPoint: .topLeading, endPoint: .bottomTrailing), lineWidth: 9))
                    .frame(width: 400, height: 560)
                    .shadow(color: Color(red: 0, green: 0.1, blue: 0.35).opacity(0.45), radius: 30, y: 24)
                // Keyhole
                VStack(spacing: -16) {
                    Circle().frame(width: 104)
                    Trapezoid().frame(width: 92, height: 140)
                }
                .foregroundStyle(LinearGradient(colors: [Color(red: 0.03, green: 0.2, blue: 0.5), Color(red: 0.02, green: 0.1, blue: 0.3)], startPoint: .top, endPoint: .bottom))
                .offset(y: 90)
                // Specular highlight
                Ellipse().fill(LinearGradient(colors: [.white.opacity(0.9), .white.opacity(0)], startPoint: .top, endPoint: .bottom))
                    .frame(width: 80, height: 150).rotationEffect(.degrees(28)).offset(x: -95, y: 20).blur(radius: 6)
            }
            .offset(y: 10)
            // Glass rim: top-edge sheen and a fine inner stroke
            shape.fill(LinearGradient(colors: [.white.opacity(0.35), .clear], startPoint: .top, endPoint: .center)).blendMode(.screen)
            shape.strokeBorder(LinearGradient(colors: [.white.opacity(0.85), .white.opacity(0.1), .white.opacity(0.35)], startPoint: .top, endPoint: .bottom), lineWidth: 5)
        }
        .frame(width: side, height: side)
        .clipShape(shape)
        .shadow(color: .black.opacity(0.35), radius: 22, y: 14)
        .frame(width: s, height: s)
    }
}

/// Teardrop: round base, pointed tip.
struct Drop: Shape {
    func path(in r: CGRect) -> Path {
        let rad = r.width / 2, c = CGPoint(x: r.midX, y: r.maxY - rad)
        let tip = CGPoint(x: r.midX, y: r.minY)
        let a = asin(rad / (c.y - tip.y))          // tangent angle from the tip
        // Arc from the right tangent point, round the bottom, to the left one (y points down).
        return Path { p in
            p.move(to: tip)
            for i in 0...120 {
                let t = -a + (Double.pi + 2 * a) * Double(i) / 120
                p.addLine(to: CGPoint(x: c.x + rad * cos(t), y: c.y + rad * sin(t)))
            }
            p.closeSubpath()
        }
    }
}

struct Trapezoid: Shape {
    func path(in r: CGRect) -> Path {
        Path { p in
            p.move(to: CGPoint(x: r.midX - r.width * 0.22, y: r.minY))
            p.addLine(to: CGPoint(x: r.midX + r.width * 0.22, y: r.minY))
            p.addLine(to: CGPoint(x: r.maxX, y: r.maxY))
            p.addLine(to: CGPoint(x: r.minX, y: r.maxY))
            p.closeSubpath()
        }
    }
}

@MainActor func render() {
    let out = CommandLine.arguments.count > 1 ? CommandLine.arguments[1] : "AppIcon-1024.png"
    let r = ImageRenderer(content: IconView())
    r.scale = 1
    guard let cg = r.cgImage else { fatalError("render failed") }
    let rep = NSBitmapImageRep(cgImage: cg)
    try! rep.representation(using: .png, properties: [:])!.write(to: URL(fileURLWithPath: out))
    print("wrote \(out) \(cg.width)x\(cg.height)")
}
MainActor.assumeIsolated { render() }
