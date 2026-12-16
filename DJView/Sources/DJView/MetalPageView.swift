import SwiftUI
import MetalKit
import QuartzCore

public struct MetalPageView: NSViewRepresentable {
    public let rawData: Data?
    public let width: Int
    public let height: Int
    public let shaderMode: ColorShaderMode

    public init(rawData: Data?, width: Int, height: Int, shaderMode: ColorShaderMode) {
        self.rawData = rawData
        self.width = width
        self.height = height
        self.shaderMode = shaderMode
    }

    public class Coordinator {
        var renderer: MetalPageRenderer?
        var lastRawData: Data?
        var lastWidth: Int = 0
        var lastHeight: Int = 0
        var lastShaderMode: ColorShaderMode = .normal
    }

    public func makeCoordinator() -> Coordinator {
        Coordinator()
    }

    public func makeNSView(context: Context) -> MTKView {
        let mtkView = MTKView()
        mtkView.clearColor = MTLClearColor(red: 0.1, green: 0.1, blue: 0.1, alpha: 1.0)
        mtkView.enableSetNeedsDisplay = true
        mtkView.isPaused = true
        if let metalLayer = mtkView.layer as? CAMetalLayer {
            metalLayer.presentsWithTransaction = false
        }

        if let renderer = MetalPageRenderer(metalView: mtkView) {
            context.coordinator.renderer = renderer
            renderer.shaderMode = shaderMode
            context.coordinator.lastShaderMode = shaderMode
            if let data = rawData, width > 0, height > 0 {
                renderer.updateTexture(rgbaData: data, width: width, height: height, metalView: mtkView)
                context.coordinator.lastRawData = data
                context.coordinator.lastWidth = width
                context.coordinator.lastHeight = height
            }
        }

        return mtkView
    }

    public func updateNSView(_ nsView: MTKView, context: Context) {
        guard let renderer = context.coordinator.renderer else { return }
        var needsRedraw = false

        if context.coordinator.lastShaderMode != shaderMode {
            renderer.shaderMode = shaderMode
            context.coordinator.lastShaderMode = shaderMode
            needsRedraw = true
        }

        if let data = rawData, width > 0, height > 0 {
            let dataChanged = (context.coordinator.lastWidth != width ||
                               context.coordinator.lastHeight != height ||
                               context.coordinator.lastRawData != data)
            if dataChanged {
                renderer.updateTexture(rgbaData: data, width: width, height: height, metalView: nsView)
                context.coordinator.lastRawData = data
                context.coordinator.lastWidth = width
                context.coordinator.lastHeight = height
                needsRedraw = true
            }
        }

        if needsRedraw {
            nsView.needsDisplay = true
        }
    }
}
