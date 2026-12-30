import SwiftUI
import MetalKit

/// The header owns its own drawing clock. No SwiftUI state changes per frame.
struct LunarArtwork: View {
    let width: CGFloat
    let visible: Bool
    @Environment(\.scenePhase) private var scene
    @Environment(\.accessibilityReduceMotion) private var reduced
    @State private var rendererReady = false
    private var s: CGFloat { width / 426 }

    // Resolve each layer in source coordinates before SwiftUI scales and clips the scene.
    private static func region(_ r: CGRect) -> UIImage {
        guard let image = UIImage(named: "LunarCamellia")?.cgImage else { return UIImage() }
        let k = CGFloat(image.width) / 426
        guard let piece = image.cropping(to: r.applying(CGAffineTransform(scaleX: k, y: k)).integral)
        else { return UIImage() }
        return UIImage(cgImage: piece)
    }
    private static let moon = region(CGRect(x: 173.4, y: 72.5, width: 208.2, height: 202))
    private static let sea = region(CGRect(x: 0, y: 245, width: 426, height: 181))

    var body: some View {
        ZStack(alignment: .topLeading) {
            LinearGradient(colors: [Color(hex: 0xFCF9F9), Color(hex: 0xF3EDF1), Color(hex: 0xFFF8F5)],
                           startPoint: .topLeading, endPoint: .bottomTrailing)
                .frame(width: width, height: 254*s)
            Image(uiImage: Self.moon).resizable().interpolation(.high)
                .frame(width: 458*s, height: 458*s)
                .rotationEffect(.degrees(180))
                .clipShape(Circle())
                .overlay(Circle().strokeBorder(.white.opacity(0.65), lineWidth: 1.6*s))
                .opacity(0.9)
                .shadow(color: Color(hex: 0xFFFAF1).opacity(0.8), radius: 25*s)
                .offset(x: 214.5*s, y: -217.5*s)
            ZStack(alignment: .topLeading) {
                Image(uiImage: Self.sea).resizable().frame(width: width, height: 181*s)
                if rendererReady {
                    LunarSurface(active: visible && scene == .active && !reduced)
                        .frame(width: width, height: 181*s)
                }
            }
            .frame(width: width, height: 181*s, alignment: .topLeading)
            .clipped()
            .scaleEffect(0.99, anchor: UnitPoint(x: 0.36, y: 0))
            .mask(LinearGradient(stops: [.init(color: .clear, location: 0),
                                        .init(color: .black, location: 0.02),
                                        .init(color: .black, location: 0.80),
                                        .init(color: .clear, location: 1)],
                                 startPoint: .top, endPoint: .bottom))
            .background(LinearGradient(colors: [Color(hex: 0xF5E8E8),Color(hex: 0xECD9D6),Color(hex: 0xF8EDED)],
                                       startPoint: .top, endPoint: .bottom))
            .offset(y: 253*s)
        }
        .frame(width: width, height: 434*s, alignment: .topLeading)
        .clipped()
        .saturation(0.82).contrast(0.99)
        .overlay { Rectangle().fill(KeColor.accent).opacity(0.33).blendMode(.color) }
        .compositingGroup()
        .mask(LinearGradient(stops: [.init(color: .black, location: 0.78), .init(color: .clear, location: 1)],
                             startPoint: .top, endPoint: .bottom))
        .allowsHitTesting(false).accessibilityHidden(true)
        .task(id: reduced) {
            guard !reduced, !rendererReady else { return }
            // Keep the original still visible during cold compilation rather than blocking the tab transition.
            let ready = await Task.detached(priority: .userInitiated) { LunarPipeline.shared != nil }.value
            if !Task.isCancelled { rendererReady = ready }
        }
    }
}

final class LunarPipeline {
    static let shared = LunarPipeline()
    let state: MTLRenderPipelineState
    let texture: MTLTexture
    let queue: MTLCommandQueue
    init?() {
        guard let gpu = MTLCreateSystemDefaultDevice(), let commands = gpu.makeCommandQueue(),
              let art = UIImage(named: "LunarCamellia")?.cgImage else { return nil }
        do {
            let library = try gpu.makeLibrary(source: LunarShader.source, options: nil)
            let descriptor = MTLRenderPipelineDescriptor()
            descriptor.vertexFunction = library.makeFunction(name: "tideVertex")
            descriptor.fragmentFunction = library.makeFunction(name: "tideSurface")
            descriptor.colorAttachments[0].pixelFormat = .bgra8Unorm
            state = try gpu.makeRenderPipelineState(descriptor: descriptor)
            texture = try MTKTextureLoader(device: gpu).newTexture(cgImage: art, options: [.SRGB: false])
            queue = commands
        } catch {
            #if DEBUG
            print("Lunar surface unavailable:", error)
            #endif
            return nil
        }
    }
}

private struct LunarSurface: UIViewRepresentable {
    let active: Bool

    func makeUIView(context: Context) -> MTKView {
        let view = MTKView(frame: .zero, device: LunarPipeline.shared?.state.device)
        view.isUserInteractionEnabled = false
        view.isPaused = true
        view.autoResizeDrawable = false
        view.drawableSize = CGSize(width: 852, height: 362)
        view.preferredFramesPerSecond = 30
        view.delegate = context.coordinator
        view.isOpaque = false
        view.clearColor = MTLClearColorMake(0, 0, 0, 0)
        view.isHidden = LunarPipeline.shared == nil
        return view
    }
    func makeCoordinator() -> Renderer { Renderer() }

    func updateUIView(_ view: MTKView, context: Context) {
        let play = active && LunarPipeline.shared != nil
        if view.isPaused == play {
            context.coordinator.last = nil
            view.isPaused = !play
        }
    }
    static func dismantleUIView(_ view: MTKView, coordinator: Renderer) {
        view.isPaused = true
        view.delegate = nil
    }
    final class Renderer: NSObject, MTKViewDelegate {
        var last: CFTimeInterval?
        private var phase: Float = 0
        func mtkView(_ view: MTKView, drawableSizeWillChange size: CGSize) {}
        func draw(in view: MTKView) {
            guard view.window != nil, let pipeline = LunarPipeline.shared,
                  let command = pipeline.queue.makeCommandBuffer(),
                  let pass = view.currentRenderPassDescriptor, let frame = view.currentDrawable,
                  let encoder = command.makeRenderCommandEncoder(descriptor: pass) else { return }
            let now = CACurrentMediaTime()
            if let last { phase += Float(min(now - last, 0.067)) }
            last = now
            encoder.setRenderPipelineState(pipeline.state)
            encoder.setFragmentTexture(pipeline.texture, index: 0)
            encoder.setFragmentBytes(&phase, length: MemoryLayout<Float>.size, index: 0)
            encoder.drawPrimitives(type: .triangle, vertexStart: 0, vertexCount: 3)
            encoder.endEncoding()
            command.present(frame)
            command.commit()
        }
    }
}
