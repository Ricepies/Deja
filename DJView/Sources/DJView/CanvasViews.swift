import SwiftUI
import AppKit

public struct ContinuousScrollView: View {
    @ObservedObject var viewModel: AppViewModel
    @State private var pinchStartScale: Double? = nil
    @State private var isProgrammaticScroll = false
    @State private var isZooming = false
    @State private var zoomAnchorPage: Int? = nil
    @State private var zoomSettleItem: DispatchWorkItem? = nil

    public init(viewModel: AppViewModel) {
        self.viewModel = viewModel
    }

    public var body: some View {
        GeometryReader { outerGeo in
            ScrollViewReader { proxy in
                ScrollView([.horizontal, .vertical], showsIndicators: true) {
                    LazyVStack(spacing: 20) {
                        ForEach(0..<viewModel.totalPages, id: \.self) { pageIndex in
                            let dim = viewModel.engine?.getPageDimension(pageIndex: pageIndex) ?? (600, 800, 72)
                            let pageW = CGFloat(dim.width) * CGFloat(viewModel.zoomScale)
                            let pageH = CGFloat(dim.height) * CGFloat(viewModel.zoomScale)

                            SinglePageContainerView(
                                pageIndex: pageIndex,
                                viewModel: viewModel
                            )
                            .frame(width: pageW, height: pageH)
                            .id(pageIndex)
                            .background(
                                GeometryReader { geo in
                                    Color.clear.preference(
                                        key: PagePositionPreferenceKey.self,
                                        value: [PagePositionData(pageIndex: pageIndex, minY: geo.frame(in: .named("scrollContainer")).minY, height: geo.size.height)]
                                    )
                                }
                            )
                        }
                    }
                    .padding(.vertical, 20)
                    .padding(.horizontal, 48)
                    .frame(minWidth: outerGeo.size.width)
                }
                .coordinateSpace(name: "scrollContainer")
            .onPreferenceChange(PagePositionPreferenceKey.self) { positions in
                guard !isProgrammaticScroll && !isZooming else { return }
                if let mostVisible = positions.filter({ ($0.minY + $0.height) > 20 && $0.minY < 300 }).min(by: { abs($0.minY) < abs($1.minY) }) {
                    if viewModel.currentPageIndex != mostVisible.pageIndex {
                        DispatchQueue.main.async {
                            viewModel.setCurrentPageFromScroll(mostVisible.pageIndex)
                        }
                    }
                }
            }
            .onChange(of: viewModel.zoomScale) { _, _ in
                if zoomAnchorPage == nil {
                    zoomAnchorPage = viewModel.currentPageIndex
                }
                isZooming = true
                if let anchor = zoomAnchorPage {
                    proxy.scrollTo(anchor, anchor: .center)
                }
                zoomSettleItem?.cancel()
                let item = DispatchWorkItem {
                    isZooming = false
                    zoomAnchorPage = nil
                }
                zoomSettleItem = item
                DispatchQueue.main.asyncAfter(deadline: .now() + 0.22, execute: item)
            }
            .gesture(
                MagnificationGesture()
                    .onChanged { value in
                        if pinchStartScale == nil {
                            pinchStartScale = viewModel.zoomScale
                            zoomAnchorPage = viewModel.currentPageIndex
                            isZooming = true
                        }
                        let start = pinchStartScale ?? viewModel.zoomScale
                        viewModel.setZoomScale(start * value, persist: false)
                    }
                    .onEnded { _ in
                        pinchStartScale = nil
                        viewModel.saveReadingPosition()
                    }
            )
            .onAppear {
                let target = viewModel.currentPageIndex
                isProgrammaticScroll = true
                proxy.scrollTo(target, anchor: .top)
                DispatchQueue.main.asyncAfter(deadline: .now() + 0.1) {
                    proxy.scrollTo(target, anchor: .top)
                    isProgrammaticScroll = false
                }
            }
            .onChange(of: viewModel.targetJumpPageIndex) { _, targetIndex in
                guard let targetIndex = targetIndex else { return }
                isProgrammaticScroll = true

                if viewModel.isDirectJump {
                    proxy.scrollTo(targetIndex, anchor: .top)
                    isProgrammaticScroll = false
                    viewModel.targetJumpPageIndex = nil
                    viewModel.isDirectJump = false
                } else {
                    withAnimation(.easeInOut(duration: 0.22)) {
                        proxy.scrollTo(targetIndex, anchor: .top)
                    }
                    DispatchQueue.main.asyncAfter(deadline: .now() + 0.25) {
                        isProgrammaticScroll = false
                        viewModel.targetJumpPageIndex = nil
                    }
                }
            }
        }
        }
    }
}

struct PagePositionData: Equatable {
    let pageIndex: Int
    let minY: CGFloat
    let height: CGFloat
}

struct PagePositionPreferenceKey: PreferenceKey {
    static var defaultValue: [PagePositionData] = []
    static func reduce(value: inout [PagePositionData], nextValue: () -> [PagePositionData]) {
        value.append(contentsOf: nextValue())
    }
}

public struct SinglePageCanvasView: View {
    @ObservedObject var viewModel: AppViewModel
    @State private var pinchStartScale: Double? = nil
    @State private var eventMonitor: Any? = nil
    @State private var hasTriggeredInCurrentGesture: Bool = false
    @State private var lastFlipTime: Date = .distantPast

    public init(viewModel: AppViewModel) {
        self.viewModel = viewModel
    }

    private var currentTransition: AnyTransition {
        switch viewModel.pageTurnDirection {
        case .forwardHorizontal:
            return .asymmetric(
                insertion: .move(edge: .trailing).combined(with: .opacity),
                removal: .move(edge: .leading).combined(with: .opacity)
            )
        case .backwardHorizontal:
            return .asymmetric(
                insertion: .move(edge: .leading).combined(with: .opacity),
                removal: .move(edge: .trailing).combined(with: .opacity)
            )
        case .forwardVertical:
            return .asymmetric(
                insertion: .move(edge: .bottom).combined(with: .opacity),
                removal: .move(edge: .top).combined(with: .opacity)
            )
        case .backwardVertical:
            return .asymmetric(
                insertion: .move(edge: .top).combined(with: .opacity),
                removal: .move(edge: .bottom).combined(with: .opacity)
            )
        }
    }

    public var body: some View {
        ScrollView([.horizontal, .vertical], showsIndicators: true) {
            ZStack {
                SinglePageContainerView(
                    pageIndex: viewModel.currentPageIndex,
                    viewModel: viewModel
                )
                .id("single_\(viewModel.currentPageIndex)")
                .transition(currentTransition)
            }
            .padding(20)
            .frame(maxWidth: .infinity, maxHeight: .infinity)
        }
        .gesture(
            MagnificationGesture()
                .onChanged { value in
                    if pinchStartScale == nil {
                        pinchStartScale = viewModel.zoomScale
                    }
                    let start = pinchStartScale ?? viewModel.zoomScale
                    viewModel.setZoomScale(start * value, persist: false)
                }
                .onEnded { _ in
                    pinchStartScale = nil
                    viewModel.saveReadingPosition()
                }
        )
        .onAppear {
            setupTrackpadMonitor()
        }
        .onDisappear {
            removeTrackpadMonitor()
        }
    }

    private func setupTrackpadMonitor() {
        guard eventMonitor == nil else { return }
        eventMonitor = NSEvent.addLocalMonitorForEvents(matching: .scrollWheel) { event in
            guard viewModel.layoutMode == .singlePage else { return event }

            if event.momentumPhase != [] {
                return nil
            }

            if event.phase == .ended || event.phase == .cancelled {
                hasTriggeredInCurrentGesture = false
                return event
            }

            if event.phase == .began {
                hasTriggeredInCurrentGesture = false
            }

            let now = Date()
            guard !hasTriggeredInCurrentGesture && now.timeIntervalSince(lastFlipTime) > 0.38 else {
                return nil
            }

            let dx = event.scrollingDeltaX
            let dy = event.scrollingDeltaY

            // Distinguish horizontal (dx) vs vertical (dy) swipe direction for matching animation
            if abs(dx) > abs(dy) {
                if dx < -5.0 {
                    hasTriggeredInCurrentGesture = true
                    lastFlipTime = now
                    DispatchQueue.main.async {
                        withAnimation(.easeInOut(duration: 0.22)) {
                            viewModel.nextPage(vertical: false)
                        }
                    }
                    return nil
                } else if dx > 5.0 {
                    hasTriggeredInCurrentGesture = true
                    lastFlipTime = now
                    DispatchQueue.main.async {
                        withAnimation(.easeInOut(duration: 0.22)) {
                            viewModel.previousPage(vertical: false)
                        }
                    }
                    return nil
                }
            } else {
                if dy < -5.0 {
                    hasTriggeredInCurrentGesture = true
                    lastFlipTime = now
                    DispatchQueue.main.async {
                        withAnimation(.easeInOut(duration: 0.22)) {
                            viewModel.nextPage(vertical: true)
                        }
                    }
                    return nil
                } else if dy > 5.0 {
                    hasTriggeredInCurrentGesture = true
                    lastFlipTime = now
                    DispatchQueue.main.async {
                        withAnimation(.easeInOut(duration: 0.22)) {
                            viewModel.previousPage(vertical: true)
                        }
                    }
                    return nil
                }
            }
            return event
        }
    }

    private func removeTrackpadMonitor() {
        if let monitor = eventMonitor {
            NSEvent.removeMonitor(monitor)
            eventMonitor = nil
        }
    }
}

public struct MangaPageView: View {
    @ObservedObject var viewModel: AppViewModel
    @State private var pinchStartScale: Double? = nil
    @State private var eventMonitor: Any? = nil
    @State private var hasTriggeredInCurrentGesture: Bool = false
    @State private var lastFlipTime: Date = .distantPast

    public init(viewModel: AppViewModel) {
        self.viewModel = viewModel
    }

    private var currentTransition: AnyTransition {
        switch viewModel.pageTurnDirection {
        case .forwardHorizontal:
            return .asymmetric(
                insertion: .move(edge: .trailing).combined(with: .opacity),
                removal: .move(edge: .leading).combined(with: .opacity)
            )
        case .backwardHorizontal:
            return .asymmetric(
                insertion: .move(edge: .leading).combined(with: .opacity),
                removal: .move(edge: .trailing).combined(with: .opacity)
            )
        case .forwardVertical:
            return .asymmetric(
                insertion: .move(edge: .bottom).combined(with: .opacity),
                removal: .move(edge: .top).combined(with: .opacity)
            )
        case .backwardVertical:
            return .asymmetric(
                insertion: .move(edge: .top).combined(with: .opacity),
                removal: .move(edge: .bottom).combined(with: .opacity)
            )
        }
    }

    public var body: some View {
        ScrollView([.horizontal, .vertical], showsIndicators: true) {
            HStack(spacing: 16) {
                // Right-to-Left Manga Layout: right page is index, left page is index + 1
                let rightIndex = viewModel.currentPageIndex
                let leftIndex = viewModel.currentPageIndex + 1

                if leftIndex < viewModel.totalPages {
                    SinglePageContainerView(pageIndex: leftIndex, viewModel: viewModel)
                        .id("manga_left_\(leftIndex)")
                }

                SinglePageContainerView(pageIndex: rightIndex, viewModel: viewModel)
                    .id("manga_right_\(rightIndex)")
            }
            .transition(currentTransition)
            .padding(20)
            .frame(maxWidth: .infinity, maxHeight: .infinity)
        }
        .gesture(
            MagnificationGesture()
                .onChanged { value in
                    if pinchStartScale == nil {
                        pinchStartScale = viewModel.zoomScale
                    }
                    let start = pinchStartScale ?? viewModel.zoomScale
                    viewModel.setZoomScale(start * value, persist: false)
                }
                .onEnded { _ in
                    pinchStartScale = nil
                    viewModel.saveReadingPosition()
                }
        )
        .onAppear {
            setupTrackpadMonitor()
        }
        .onDisappear {
            removeTrackpadMonitor()
        }
    }

    private func setupTrackpadMonitor() {
        guard eventMonitor == nil else { return }
        eventMonitor = NSEvent.addLocalMonitorForEvents(matching: .scrollWheel) { event in
            guard viewModel.layoutMode == .manga else { return event }

            if event.momentumPhase != [] {
                return nil
            }

            if event.phase == .ended || event.phase == .cancelled {
                hasTriggeredInCurrentGesture = false
                return event
            }

            if event.phase == .began {
                hasTriggeredInCurrentGesture = false
            }

            let now = Date()
            guard !hasTriggeredInCurrentGesture && now.timeIntervalSince(lastFlipTime) > 0.38 else {
                return nil
            }

            let dx = event.scrollingDeltaX
            let dy = event.scrollingDeltaY

            if abs(dx) > abs(dy) {
                if dx < -5.0 {
                    hasTriggeredInCurrentGesture = true
                    lastFlipTime = now
                    DispatchQueue.main.async {
                        withAnimation(.easeInOut(duration: 0.22)) {
                            viewModel.nextPage(vertical: false)
                        }
                    }
                    return nil
                } else if dx > 5.0 {
                    hasTriggeredInCurrentGesture = true
                    lastFlipTime = now
                    DispatchQueue.main.async {
                        withAnimation(.easeInOut(duration: 0.22)) {
                            viewModel.previousPage(vertical: false)
                        }
                    }
                    return nil
                }
            } else {
                if dy < -5.0 {
                    hasTriggeredInCurrentGesture = true
                    lastFlipTime = now
                    DispatchQueue.main.async {
                        withAnimation(.easeInOut(duration: 0.22)) {
                            viewModel.nextPage(vertical: true)
                        }
                    }
                    return nil
                } else if dy > 5.0 {
                    hasTriggeredInCurrentGesture = true
                    lastFlipTime = now
                    DispatchQueue.main.async {
                        withAnimation(.easeInOut(duration: 0.22)) {
                            viewModel.previousPage(vertical: true)
                        }
                    }
                    return nil
                }
            }
            return event
        }
    }

    private func removeTrackpadMonitor() {
        if let monitor = eventMonitor {
            NSEvent.removeMonitor(monitor)
            eventMonitor = nil
        }
    }
}

public struct SinglePageContainerView: View {
    let pageIndex: Int
    @ObservedObject var viewModel: AppViewModel

    @State private var image: NSImage? = nil
    @State private var rawData: Data? = nil
    @State private var renderWidth: Int = 0
    @State private var renderHeight: Int = 0
    @State private var renderedTier: Int = 0
    @State private var zoomDebounceItem: DispatchWorkItem? = nil

    public init(pageIndex: Int, viewModel: AppViewModel) {
        self.pageIndex = pageIndex
        self.viewModel = viewModel
    }

    public var body: some View {
        let dim = viewModel.engine?.getPageDimension(pageIndex: pageIndex) ?? (600, 800, 72)
        let scaledWidth = CGFloat(dim.width) * CGFloat(viewModel.zoomScale)
        let scaledHeight = CGFloat(dim.height) * CGFloat(viewModel.zoomScale)

        ZStack {
            // Use native CoreAnimation Image compositing for normal shader mode (zero tearing, zero flashes),
            // and Metal GPU shader only when a color filter (Invert, Sepia, Grayscale, High Contrast) is active.
            if viewModel.useMetalRenderer && viewModel.shaderMode != .normal {
                MetalPageView(
                    rawData: rawData,
                    width: renderWidth,
                    height: renderHeight,
                    shaderMode: viewModel.shaderMode
                )
                .frame(width: scaledWidth, height: scaledHeight)
                .cornerRadius(4)
                .shadow(color: Color.black.opacity(0.2), radius: 6, x: 0, y: 3)
            } else {
                Group {
                    if let img = image {
                        NativePageLayerView(image: img)
                    } else {
                        Rectangle()
                            .fill(Color(NSColor.controlBackgroundColor))
                            .overlay(ProgressView())
                    }
                }
                .frame(width: scaledWidth, height: scaledHeight)
                .cornerRadius(4)
                .shadow(color: Color.black.opacity(0.2), radius: 6, x: 0, y: 3)
            }

            // Interactive Text Selection & Search Match Highlights
            TextSelectionOverlayView(
                pageIndex: pageIndex,
                scaledSize: CGSize(width: scaledWidth, height: scaledHeight),
                originalSize: CGSize(width: CGFloat(dim.width), height: CGFloat(dim.height)),
                viewModel: viewModel
            )
            .frame(width: scaledWidth, height: scaledHeight)

            // Annotation Drawing Layer
            AnnotationOverlayView(
                pageIndex: pageIndex,
                scaledSize: CGSize(width: scaledWidth, height: scaledHeight),
                viewModel: viewModel
            )
            .frame(width: scaledWidth, height: scaledHeight)
        }
        .onAppear {
            loadPageData()
            let (targetW, targetH, _) = computeRenderDimensions()
            viewModel.engine?.prefetchPages(around: pageIndex, targetWidth: targetW, targetHeight: targetH, layerMode: viewModel.layerMode)
        }
        .onChange(of: pageIndex) { _, _ in
            renderedTier = 0
            loadPageData()
        }
        .onChange(of: viewModel.layerMode) { _, _ in
            renderedTier = 0
            loadPageData()
        }
        .onChange(of: viewModel.shaderMode) { _, _ in
            loadPageData()
        }
        .onChange(of: viewModel.zoomScale) { [weak viewModel] _, newScale in
            guard let viewModel else { return }
            let targetTier = newScale > 1.5 ? 2 : 1
            guard targetTier != renderedTier else { return }
            zoomDebounceItem?.cancel()
            let item = DispatchWorkItem { [weak viewModel] in
                guard viewModel != nil else { return }
                loadPageData()
            }
            zoomDebounceItem = item
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.18, execute: item)
        }
    }

    private func computeRenderDimensions() -> (Int, Int, Int) {
        let dim = viewModel.engine?.getPageDimension(pageIndex: pageIndex) ?? (600, 800, 72)
        let tier = viewModel.zoomScale > 1.5 ? 2 : 1
        let maxDim: CGFloat = tier == 2 ? 4096.0 : 2400.0

        let nativeW = max(4.0, CGFloat(dim.width))
        let nativeH = max(1.0, CGFloat(dim.height))
        let scale = min(1.0, maxDim / max(nativeW, nativeH))

        let rawTargetW = max(4, Int(nativeW * scale))
        let targetW = (rawTargetW / 4) * 4
        let targetH = max(1, Int(nativeH * scale))
        return (targetW, targetH, tier)
    }

    private func loadPageData() {
        let (targetW, targetH, tier) = computeRenderDimensions()
        renderedTier = tier

        if viewModel.useMetalRenderer && viewModel.shaderMode != .normal {
            viewModel.engine?.renderPageRawRGBA(pageIndex: pageIndex, targetWidth: targetW, targetHeight: targetH, layerMode: viewModel.layerMode) { data, w, h in
                self.rawData = data
                self.renderWidth = w
                self.renderHeight = h
            }
        } else {
            viewModel.engine?.renderPage(pageIndex: pageIndex, targetWidth: targetW, targetHeight: targetH, layerMode: viewModel.layerMode) { img in
                self.image = img
            }
        }
    }
}

// MARK: - Native CoreAnimation CALayer Image View (Trilinear Mipmap Filtering + Retina Support)
private struct NativePageLayerView: NSViewRepresentable {
    let image: NSImage

    class Coordinator {
        weak var lastImage: NSImage?
    }

    func makeCoordinator() -> Coordinator {
        Coordinator()
    }

    func makeNSView(context: Context) -> NSView {
        let view = NSView()
        view.wantsLayer = true
        if let layer = view.layer {
            layer.contentsGravity = .resizeAspect
            layer.minificationFilter = .trilinear
            layer.magnificationFilter = .linear
            layer.contentsScale = NSScreen.main?.backingScaleFactor ?? 2.0
            layer.isOpaque = true
            layer.backgroundColor = NSColor.white.cgColor
            if let cg = image.cgImage(forProposedRect: nil, context: nil, hints: nil) {
                layer.contents = cg
                context.coordinator.lastImage = image
            }
        }
        return view
    }

    func updateNSView(_ nsView: NSView, context: Context) {
        guard context.coordinator.lastImage !== image, let layer = nsView.layer else { return }
        layer.contentsScale = NSScreen.main?.backingScaleFactor ?? 2.0
        if let cg = image.cgImage(forProposedRect: nil, context: nil, hints: nil) {
            CATransaction.begin()
            CATransaction.setDisableActions(true)
            layer.contents = cg
            CATransaction.commit()
            context.coordinator.lastImage = image
        }
    }
}
