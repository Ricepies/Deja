import SwiftUI
import AppKit
import UniformTypeIdentifiers

public struct MainView: View {
    @ObservedObject var viewModel: AppViewModel
    @State private var isTargetedForDrop = false
    @State private var isSettingsSheetPresented = false
    @State private var columnVisibility: NavigationSplitViewVisibility = .all
    @FocusState private var isSearchFieldFocused: Bool

    public init(viewModel: AppViewModel = AppViewModel()) {
        self.viewModel = viewModel
    }

    public var body: some View {
        NavigationSplitView(columnVisibility: $columnVisibility) {
            SidebarView(viewModel: viewModel)
                .navigationTitle("Sidebar")
                .navigationSplitViewColumnWidth(min: 200, ideal: 240, max: 340)
        } detail: {
            VStack(spacing: 0) {
                // PDF2DjVu Conversion Status Bar (Isolated from MainView so progress never jitters the canvas)
                PDFConversionTopBannerHost(viewModel: viewModel, exportState: viewModel.exportState)

                // Expandable Page Note Taking Drawer (Floating Liquid Glass Card)
                if viewModel.isNoteTakingActive {
                    PageNoteTopDrawer(viewModel: viewModel)
                        .padding(.horizontal, 16)
                        .padding(.top, 10)
                        .transition(.move(edge: .top).combined(with: .opacity))
                }

                ZStack(alignment: .bottom) {
                    ZStack(alignment: .topTrailing) {
                        if viewModel.engine != nil {
                            Group {
                                switch viewModel.layoutMode {
                                case .continuous:
                                    ContinuousScrollView(viewModel: viewModel)
                                case .singlePage:
                                    SinglePageCanvasView(viewModel: viewModel)
                                case .manga:
                                    MangaPageView(viewModel: viewModel)
                                }
                            }
                            .contentShape(Rectangle())
                            .onTapGesture {
                                if viewModel.isNoteTakingActive {
                                    withAnimation(.easeInOut(duration: 0.2)) {
                                        viewModel.closeNoteTaking()
                                    }
                                }
                            }
                        } else {
                            EmptyStateView(
                                recentFiles: viewModel.recentFiles,
                                onOpen: selectAndOpenDocument,
                                onConvertPDF: selectAndConvertPDF,
                                onOpenRecent: { url in viewModel.openDocument(at: url) },
                                onClearRecents: { viewModel.clearRecentFiles() }
                            )
                        }

                        // Native macOS Preview-style Top-Right Liquid Glass Search Pill
                        if viewModel.isSearchPopupVisible {
                            NativeSearchPopupBar(viewModel: viewModel, isFocused: $isSearchFieldFocused)
                                .padding(.top, 12)
                                .padding(.trailing, 18)
                                .transition(.move(edge: .top).combined(with: .opacity))
                                .zIndex(100)
                        }
                    }

                    // Sleek Floating Liquid Glass Canvas Control Pill (Bottom-Center HUD)
                    if viewModel.engine != nil {
                        CanvasFloatingHUD(viewModel: viewModel)
                            .padding(.bottom, 20)
                            .transition(.move(edge: .bottom).combined(with: .opacity))
                            .zIndex(200)
                    }
                }
            }
            .animation(.easeInOut(duration: 0.2), value: viewModel.isNoteTakingActive)
            .animation(.easeInOut(duration: 0.18), value: viewModel.isSearchPopupVisible)
            .frame(maxWidth: .infinity, maxHeight: .infinity)
        }
        .onAppear {
            columnVisibility = viewModel.isSidebarVisible ? .all : .detailOnly
        }
        .onChange(of: viewModel.isSidebarVisible) { _, visible in
            withAnimation(.spring(response: 0.3, dampingFraction: 0.85)) {
                columnVisibility = visible ? .all : .detailOnly
            }
        }
        .onChange(of: columnVisibility) { _, newVisibility in
            let visible = (newVisibility != .detailOnly)
            if viewModel.isSidebarVisible != visible {
                viewModel.isSidebarVisible = visible
            }
        }
        .toolbar {
            CustomToolbar(
                viewModel: viewModel,
                onOpenDocument: selectAndOpenDocument,
                onOpenSettings: { isSettingsSheetPresented = true },
                onOpenExportModal: { viewModel.isExportModalPresented = true }
            )
        }
        .sheet(isPresented: $isSettingsSheetPresented) {
            SettingsView(viewModel: viewModel)
        }
        .sheet(isPresented: $viewModel.isExportModalPresented) {
            DocumentConversionSheet(viewModel: viewModel, exportState: viewModel.exportState)
        }
        .onDrop(of: [.fileURL], isTargeted: $isTargetedForDrop) { providers in
            guard let provider = providers.first else { return false }
            _ = provider.loadObject(ofClass: URL.self) { url, _ in
                if let url = url {
                    let ext = url.pathExtension.lowercased()
                    if ext == "djvu" || ext == "djv" {
                        DispatchQueue.main.async {
                            viewModel.openDocument(at: url)
                        }
                    }
                }
            }
            return true
        }
        .background(
            ZStack {
                // Page Flipping Shortcuts: Left/Right & Up/Down Arrows
                Button(action: {
                    withAnimation(.easeInOut(duration: 0.22)) {
                        viewModel.previousPage(vertical: false)
                    }
                }) { EmptyView() }.keyboardShortcut(.leftArrow, modifiers: [])

                Button(action: {
                    withAnimation(.easeInOut(duration: 0.22)) {
                        viewModel.nextPage(vertical: false)
                    }
                }) { EmptyView() }.keyboardShortcut(.rightArrow, modifiers: [])

                Button(action: {
                    withAnimation(.easeInOut(duration: 0.22)) {
                        viewModel.previousPage(vertical: true)
                    }
                }) { EmptyView() }.keyboardShortcut(.upArrow, modifiers: [])

                Button(action: {
                    withAnimation(.easeInOut(duration: 0.22)) {
                        viewModel.nextPage(vertical: true)
                    }
                }) { EmptyView() }.keyboardShortcut(.downArrow, modifiers: [])

                // Zoom Shortcuts: Cmd+ / Cmd= and Cmd-
                Button(action: { viewModel.zoomIn() }) { EmptyView() }.keyboardShortcut("=", modifiers: .command)
                Button(action: { viewModel.zoomIn() }) { EmptyView() }.keyboardShortcut("+", modifiers: .command)
                Button(action: { viewModel.zoomOut() }) { EmptyView() }.keyboardShortcut("-", modifiers: .command)
                Button(action: { viewModel.setZoomScale(1.0) }) { EmptyView() }.keyboardShortcut("0", modifiers: .command)

                // Cmd+F: Search & Focus
                Button(action: {
                    viewModel.activateSearch()
                    DispatchQueue.main.asyncAfter(deadline: .now() + 0.05) {
                        isSearchFieldFocused = true
                    }
                }) { EmptyView() }.keyboardShortcut("f", modifiers: .command)

                // Cmd+D: Bookmark Page
                Button(action: { viewModel.toggleBookmarkCurrentPage() }) { EmptyView() }.keyboardShortcut("d", modifiers: .command)

                // Cmd+Shift+N: Toggle Note Taking Mode
                Button(action: {
                    withAnimation(.easeInOut(duration: 0.2)) {
                        viewModel.toggleNoteTaking()
                    }
                }) { EmptyView() }.keyboardShortcut("n", modifiers: [.command, .shift])

                // Cmd+E: Open Document Conversion Modal
                Button(action: { viewModel.isExportModalPresented = true }) { EmptyView() }.keyboardShortcut("e", modifiers: [.command, .shift])

                // Cmd+Shift+S: Toggle Sidebar
                Button(action: {
                    withAnimation(.spring(response: 0.3, dampingFraction: 0.85)) {
                        viewModel.isSidebarVisible.toggle()
                    }
                }) { EmptyView() }.keyboardShortcut("s", modifiers: [.command, .shift])

                // Cmd+,: Open Settings
                Button(action: { isSettingsSheetPresented = true }) { EmptyView() }.keyboardShortcut(",", modifiers: .command)

                // Cmd+1/2/3: Layout Mode Switchers
                Button(action: { viewModel.layoutMode = .continuous }) { EmptyView() }.keyboardShortcut("1", modifiers: .command)
                Button(action: { viewModel.layoutMode = .singlePage }) { EmptyView() }.keyboardShortcut("2", modifiers: .command)
                Button(action: { viewModel.layoutMode = .manga }) { EmptyView() }.keyboardShortcut("3", modifiers: .command)
            }
            .opacity(0)
        )
    }

    private func selectAndOpenDocument() {
        let panel = NSOpenPanel()
        panel.title = "Open DjVu Document"
        panel.message = "Choose a DjVu file (.djvu, .djv) to read"
        panel.allowedContentTypes = [
            UTType(filenameExtension: "djvu") ?? .data,
            UTType(filenameExtension: "djv") ?? .data
        ]
        panel.allowsMultipleSelection = false
        panel.canChooseDirectories = false

        if panel.runModal() == .OK, let url = panel.url {
            viewModel.openDocument(at: url)
        }
    }

    private func selectAndConvertPDF() {
        let openPanel = NSOpenPanel()
        openPanel.title = "Select PDF / Manga Document to Convert"
        openPanel.message = "Choose a PDF file (.pdf) to encode into DjVu format with shared symbol dictionary"
        openPanel.allowedContentTypes = [.pdf]
        openPanel.allowsMultipleSelection = false
        openPanel.canChooseDirectories = false
        openPanel.prompt = "Select PDF"

        if openPanel.runModal() == .OK, let pdfURL = openPanel.url {
            promptSaveAndConvertPDF(pdfURL: pdfURL)
        }
    }

    private func promptSaveAndConvertPDF(pdfURL: URL) {
        let savePanel = NSSavePanel()
        savePanel.title = "Save Converted DjVu Document"
        savePanel.message = "Choose target destination for the encoded DjVu document"
        savePanel.nameFieldStringValue = pdfURL.deletingPathExtension().lastPathComponent + ".djvu"
        savePanel.directoryURL = pdfURL.deletingLastPathComponent()
        savePanel.prompt = "Save DjVu"

        if savePanel.runModal() == .OK, let targetURL = savePanel.url {
            viewModel.convertPDFToDjVu(pdfURL: pdfURL, targetURL: targetURL, qualityMode: 0) // 0 = Lossless JB2 Manga
        }
    }
}

// MARK: - Isolated Top Status Banner Host (Prevents MainView/Canvas Re-renders During Export)
struct PDFConversionTopBannerHost: View {
    @ObservedObject var viewModel: AppViewModel
    @ObservedObject var exportState: ExportProgressState

    var body: some View {
        if exportState.isPDFConverting && !exportState.isPDFConversionMinimized {
            PDFConversionTopStatusBar(viewModel: viewModel, exportState: exportState)
                .padding(.horizontal, 16)
                .padding(.top, 10)
                .transition(.move(edge: .top).combined(with: .opacity))
                .animation(.easeInOut(duration: 0.2), value: exportState.isPDFConverting)
                .animation(.easeInOut(duration: 0.2), value: exportState.isPDFConversionMinimized)
        }
    }
}

// MARK: - Floating Liquid Glass Status Bar for PDF2DjVu Conversion
struct PDFConversionTopStatusBar: View {
    @ObservedObject var viewModel: AppViewModel
    @ObservedObject var exportState: ExportProgressState

    var body: some View {
        HStack(spacing: 12) {
            ProgressView(value: exportState.exportProgress)
                .progressViewStyle(.linear)
                .frame(maxWidth: 180)

            Text(exportState.exportStatusText)
                .font(.system(size: 13, weight: .medium))
                .foregroundColor(.primary)
                .lineLimit(1)

            Text("\(Int(exportState.exportProgress * 100))%")
                .font(.system(size: 13, weight: .bold))
                .monospacedDigit()
                .foregroundColor(.accentColor)

            Spacer()

            Button(action: {
                withAnimation(.easeInOut(duration: 0.2)) {
                    viewModel.togglePDFConversionMinimized()
                }
            }) {
                HStack(spacing: 4) {
                    Image(systemName: "arrow.down.right.and.arrow.up.left")
                        .font(.system(size: 12, weight: .medium))
                    Text("Minimize")
                        .font(.system(size: 12, weight: .medium))
                }
                .foregroundColor(.secondary)
            }
            .buttonStyle(.plain)

            Button(action: {
                viewModel.cancelPDFConversion()
            }) {
                Image(systemName: "xmark.circle.fill")
                    .font(.system(size: 15))
                    .foregroundColor(.secondary)
            }
            .buttonStyle(.plain)
        }
        .padding(.horizontal, 16)
        .padding(.vertical, 10)
        .liquidGlass(in: RoundedRectangle(cornerRadius: 14), interactive: true)
    }
}

// MARK: - Non-Intrusive Floating Liquid Glass Background Task Pill
struct PDFConversionMinimizedPill: View {
    @ObservedObject var viewModel: AppViewModel
    @ObservedObject var exportState: ExportProgressState

    var body: some View {
        HStack(spacing: 10) {
            ProgressView()
                .scaleEffect(0.7)
                .frame(width: 16, height: 16)

            Text("\(exportState.exportStatusText) (\(Int(exportState.exportProgress * 100))%)")
                .font(.system(size: 12, weight: .semibold))
                .monospacedDigit()

            Button(action: {
                withAnimation(.easeInOut(duration: 0.2)) {
                    viewModel.togglePDFConversionMinimized()
                }
            }) {
                Image(systemName: "arrow.up.left.and.arrow.down.right")
                    .font(.system(size: 11, weight: .bold))
                    .foregroundColor(.accentColor)
            }
            .buttonStyle(.plain)
        }
        .padding(.horizontal, 14)
        .padding(.vertical, 7)
        .liquidGlass(in: Capsule(), interactive: true, tint: Color.accentColor.opacity(0.12))
    }
}



// MARK: - Refined & Compact Document Conversion Popup (Zero Overflow)
struct DocumentConversionSheet: View {
    @ObservedObject var viewModel: AppViewModel
    @ObservedObject var exportState: ExportProgressState
    @Environment(\.dismiss) var dismiss

    @State private var selectedFormat: ExportDocumentFormat = .pdf
    @State private var rangeOption: Int = 0 // 0 = All, 1 = Current Page, 2 = Custom Range
    @State private var customStartPage: Int = 1
    @State private var customEndPage: Int = 1
    @State private var qualityScale: Double = 1.5

    var body: some View {
        VStack(spacing: 16) {
            // Header Bar
            HStack(spacing: 10) {
                Image(systemName: "arrow.triangle.2.circlepath.doc.on.clipboard")
                    .font(.system(size: 24, weight: .bold))
                    .foregroundColor(.accentColor)

                VStack(alignment: .leading, spacing: 2) {
                    Text("Convert Document")
                        .font(.headline)
                        .bold()
                    Text("Export DjVu pages to PDF, EPUB, CBZ, TIFF, or PNG")
                        .font(.caption)
                        .foregroundColor(.secondary)
                }

                Spacer()

                Button(action: { dismiss() }) {
                    Image(systemName: "xmark.circle.fill")
                        .font(.system(size: 16))
                        .foregroundColor(.secondary)
                }
                .buttonStyle(.plain)
            }

            Divider()

            if exportState.isExporting {
                VStack(spacing: 14) {
                    ProgressView(value: exportState.exportProgress)
                        .progressViewStyle(.linear)

                    Text(exportState.exportStatusText)
                        .font(.system(size: 13, weight: .medium))
                        .foregroundColor(.secondary)
                }
                .padding(.vertical, 24)
            } else {
                VStack(spacing: 14) {
                    // Format Cards Selector
                    VStack(alignment: .leading, spacing: 6) {
                        Text("Export Format")
                            .font(.system(size: 12, weight: .bold))
                            .foregroundColor(.secondary)

                        LazyVGrid(columns: [GridItem(.flexible()), GridItem(.flexible())], spacing: 8) {
                            ForEach(ExportDocumentFormat.allCases) { fmt in
                                Button(action: { selectedFormat = fmt }) {
                                    HStack(spacing: 8) {
                                        Image(systemName: fmt.icon)
                                            .font(.system(size: 14))
                                            .foregroundColor(selectedFormat == fmt ? .accentColor : .primary)
                                        Text(fmt.id.components(separatedBy: " (").first ?? fmt.rawValue)
                                            .font(.system(size: 12, weight: selectedFormat == fmt ? .semibold : .regular))
                                            .lineLimit(1)
                                        Spacer()
                                    }
                                    .padding(.horizontal, 10)
                                    .padding(.vertical, 8)
                                    .liquidGlass(
                                        in: RoundedRectangle(cornerRadius: 10),
                                        interactive: true,
                                        tint: selectedFormat == fmt ? Color.accentColor.opacity(0.18) : nil
                                    )
                                }
                                .buttonStyle(.plain)
                            }
                        }
                    }

                    // Page Range Selection
                    VStack(alignment: .leading, spacing: 6) {
                        Text("Page Range")
                            .font(.system(size: 12, weight: .bold))
                            .foregroundColor(.secondary)

                        HStack(spacing: 12) {
                            Picker("", selection: $rangeOption) {
                                Text("All (\(viewModel.totalPages))").tag(0)
                                Text("Page \(viewModel.currentPageIndex + 1)").tag(1)
                                Text("Custom").tag(2)
                            }
                            .pickerStyle(.segmented)
                            .controlSize(.small)

                            if rangeOption == 2 {
                                HStack(spacing: 4) {
                                    TextField("1", value: $customStartPage, formatter: NumberFormatter())
                                        .frame(width: 44)
                                        .textFieldStyle(.roundedBorder)
                                        .controlSize(.small)
                                    Text("–")
                                        .font(.caption)
                                    TextField("\(viewModel.totalPages)", value: $customEndPage, formatter: NumberFormatter())
                                        .frame(width: 44)
                                        .textFieldStyle(.roundedBorder)
                                        .controlSize(.small)
                                }
                            }
                        }
                    }

                    // Quality / Resolution Scale
                    VStack(alignment: .leading, spacing: 6) {
                        Text("Image Resolution")
                            .font(.system(size: 12, weight: .bold))
                            .foregroundColor(.secondary)

                        Picker("", selection: $qualityScale) {
                            Text("1.0x Standard").tag(1.0)
                            Text("1.5x Crisp").tag(1.5)
                            Text("2.0x Retina").tag(2.0)
                        }
                        .pickerStyle(.segmented)
                        .controlSize(.small)
                    }
                }

                Divider()

                // Bottom Action Footer
                HStack {
                    Button("Cancel") {
                        dismiss()
                    }
                    .liquidGlassButtonStyle(prominent: false)

                    Spacer()

                    Button(action: triggerExportPanel) {
                        Label("Export…", systemImage: "square.and.arrow.up")
                            .font(.system(size: 13, weight: .medium))
                    }
                    .liquidGlassButtonStyle(prominent: true)
                    .controlSize(.regular)
                }
            }
        }
        .padding(18)
        .frame(width: 460)
        .onAppear {
            customStartPage = 1
            customEndPage = max(1, viewModel.totalPages)
        }
    }

    private func triggerExportPanel() {
        let docTitle = viewModel.documentURL?.deletingPathExtension().lastPathComponent ?? "Exported_Document"

        var sPage = 0
        var ePage = max(0, viewModel.totalPages - 1)

        if rangeOption == 1 {
            sPage = viewModel.currentPageIndex
            ePage = viewModel.currentPageIndex
        } else if rangeOption == 2 {
            sPage = max(0, min(viewModel.totalPages - 1, customStartPage - 1))
            ePage = max(sPage, min(viewModel.totalPages - 1, customEndPage - 1))
        }

        if selectedFormat == .pngFolder {
            let openPanel = NSOpenPanel()
            openPanel.canChooseDirectories = true
            openPanel.canChooseFiles = false
            openPanel.canCreateDirectories = true
            openPanel.prompt = "Export PNG Series To"
            openPanel.directoryURL = viewModel.documentURL?.deletingLastPathComponent()

            if openPanel.runModal() == .OK, let targetFolder = openPanel.url {
                let dest = targetFolder.appendingPathComponent("\(docTitle)_PNG_Series")
                viewModel.convertDocumentBatch(
                    format: selectedFormat,
                    startPage: sPage,
                    endPage: ePage,
                    qualityScale: qualityScale,
                    targetURL: dest
                )
            }
        } else {
            let savePanel = NSSavePanel()
            savePanel.nameFieldStringValue = "\(docTitle).\(selectedFormat.fileExtension)"
            savePanel.directoryURL = viewModel.documentURL?.deletingLastPathComponent()

            if savePanel.runModal() == .OK, let targetFile = savePanel.url {
                viewModel.convertDocumentBatch(
                    format: selectedFormat,
                    startPage: sPage,
                    endPage: ePage,
                    qualityScale: qualityScale,
                    targetURL: targetFile
                )
            }
        }
    }
}

// MARK: - Floating Liquid Glass Page Note Drawer
struct PageNoteTopDrawer: View {
    @ObservedObject var viewModel: AppViewModel
    @State private var selectedNoteId: UUID? = nil
    @State private var noteTitle: String = ""
    @State private var noteContent: String = ""

    var body: some View {
        let currentNotes = viewModel.getPageNotes(for: viewModel.currentPageIndex)

        VStack(alignment: .leading, spacing: 8) {
            HStack {
                Image(systemName: "pencil.tip.crop.circle")
                    .font(.system(size: 14, weight: .semibold))
                    .foregroundColor(.accentColor)
                Text("Notes for Page \(viewModel.currentPageIndex + 1)")
                    .font(.system(size: 13, weight: .bold))

                Spacer()

                // Add New Note for Current Page Button
                Button(action: {
                    let newNote = viewModel.createPageNote(pageIndex: viewModel.currentPageIndex)
                    selectedNoteId = newNote.id
                    noteTitle = newNote.title
                    noteContent = newNote.content
                }) {
                    Label("Add Note", systemImage: "plus.circle.fill")
                        .font(.system(size: 12, weight: .medium))
                }
                .buttonStyle(.borderless)

                if let selectedId = selectedNoteId, let note = currentNotes.first(where: { $0.id == selectedId }) {
                    Button(action: {
                        viewModel.deletePageNote(note)
                        loadCurrentNote()
                    }) {
                        Image(systemName: "trash")
                            .font(.system(size: 12))
                            .foregroundColor(.secondary)
                    }
                    .buttonStyle(.plain)
                    .help("Delete Note")
                }

                Button(action: {
                    withAnimation(.easeInOut(duration: 0.2)) {
                        viewModel.closeNoteTaking()
                    }
                }) {
                    Image(systemName: "xmark.circle.fill")
                        .font(.system(size: 15))
                        .foregroundColor(.secondary)
                }
                .buttonStyle(.plain)
                .help("Save & Close Note Drawer")
            }

            // Picker for Multiple Notes on Same Page
            if currentNotes.count > 1 {
                Picker("Page Notes", selection: Binding(
                    get: { selectedNoteId ?? currentNotes.first?.id },
                    set: { newId in
                        selectedNoteId = newId
                        if let note = currentNotes.first(where: { $0.id == newId }) {
                            noteTitle = note.title
                            noteContent = note.content
                        }
                    }
                )) {
                    ForEach(currentNotes) { note in
                        Text(note.title).tag(Optional(note.id))
                    }
                }
                .pickerStyle(.segmented)
                .controlSize(.small)
            }

            HStack(spacing: 10) {
                TextField("Note Title...", text: $noteTitle)
                    .textFieldStyle(.roundedBorder)
                    .font(.system(size: 13, weight: .medium))
                    .frame(width: 200)

                TextEditor(text: $noteContent)
                    .font(.system(size: 13))
                    .scrollContentBackground(.hidden)
                    .padding(4)
                    .frame(height: 60)
                    .background(Color.primary.opacity(0.05), in: RoundedRectangle(cornerRadius: 8))
                    .overlay(
                        RoundedRectangle(cornerRadius: 8)
                            .stroke(Color.primary.opacity(0.1), lineWidth: 1)
                    )
            }
        }
        .padding(.horizontal, 16)
        .padding(.vertical, 12)
        .liquidGlass(in: RoundedRectangle(cornerRadius: 14), interactive: true)
        .onAppear {
            loadCurrentNote()
        }
        .onChange(of: viewModel.currentPageIndex) { _, _ in
            loadCurrentNote()
        }
        .onChange(of: noteContent) { _, _ in
            saveCurrentNote()
        }
        .onChange(of: noteTitle) { _, _ in
            saveCurrentNote()
        }
    }

    private func loadCurrentNote() {
        let notes = viewModel.getPageNotes(for: viewModel.currentPageIndex)
        if let first = notes.first {
            selectedNoteId = first.id
            noteTitle = first.title
            noteContent = first.content
        } else {
            let newNote = viewModel.createPageNote(pageIndex: viewModel.currentPageIndex)
            selectedNoteId = newNote.id
            noteTitle = newNote.title
            noteContent = newNote.content
        }
    }

    private func saveCurrentNote() {
        if let selectedId = selectedNoteId {
            viewModel.updatePageNote(id: selectedId, title: noteTitle, content: noteContent)
        }
    }
}

// MARK: - Isolated Floating Export Progress Pill
struct ExportProgressHUDPill: View {
    @ObservedObject var viewModel: AppViewModel
    @ObservedObject var exportState: ExportProgressState

    var body: some View {
        if exportState.isExporting || (exportState.isPDFConverting && exportState.isPDFConversionMinimized) {
            HStack(spacing: 10) {
                ProgressView(value: exportState.exportProgress)
                    .progressViewStyle(.linear)
                    .frame(width: 130)

                Text("\(exportState.exportStatusText) (\(Int(exportState.exportProgress * 100))%)")
                    .font(.system(size: 11, weight: .semibold))
                    .monospacedDigit()
                    .lineLimit(1)

                Button(action: {
                    withAnimation(.easeInOut(duration: 0.2)) {
                        viewModel.isExportModalPresented = true
                    }
                }) {
                    Image(systemName: "arrow.up.left.and.arrow.down.right")
                        .font(.system(size: 10, weight: .bold))
                        .foregroundColor(.accentColor)
                }
                .buttonStyle(.plain)
                .help("Expand Conversion Dialog")
            }
            .padding(.horizontal, 14)
            .padding(.vertical, 6)
            .liquidGlass(in: Capsule(), interactive: true, tint: Color.accentColor.opacity(0.12))
            .transition(.move(edge: .bottom).combined(with: .opacity))
        }
    }
}

// MARK: - Floating Liquid Glass Canvas HUD Control Pill (Bottom-Center)
struct CanvasFloatingHUD: View {
    @ObservedObject var viewModel: AppViewModel

    var body: some View {
        LiquidGlassContainer(spacing: 10) {
            VStack(spacing: 8) {
                // Refined Non-Intrusive Export Progress Banner (Isolated from Canvas)
                ExportProgressHUDPill(viewModel: viewModel, exportState: viewModel.exportState)

                // Canvas Control Bar (Page Stepper, Zoom, Layout Switcher, Visual Filters)
                HStack(spacing: 14) {
                    // Page Navigation Stepper
                    HStack(spacing: 8) {
                        Button(action: {
                            withAnimation(.easeInOut(duration: 0.22)) {
                                viewModel.previousPage(vertical: false)
                            }
                        }) {
                            Image(systemName: "chevron.left")
                                .font(.system(size: 13, weight: .semibold))
                        }
                        .buttonStyle(.plain)
                        .disabled(viewModel.currentPageIndex <= 0)

                        Text("\(viewModel.currentPageIndex + 1) / \(viewModel.totalPages)")
                            .font(.system(size: 13, weight: .semibold))
                            .monospacedDigit()

                        Button(action: {
                            withAnimation(.easeInOut(duration: 0.22)) {
                                viewModel.nextPage(vertical: false)
                            }
                        }) {
                            Image(systemName: "chevron.right")
                                .font(.system(size: 13, weight: .semibold))
                        }
                        .buttonStyle(.plain)
                        .disabled(viewModel.currentPageIndex >= viewModel.totalPages - 1)
                    }

                    Divider()
                        .frame(height: 16)

                    // Zoom Controls (Apple Preview style icons)
                    HStack(spacing: 8) {
                        Button(action: { viewModel.zoomOut() }) {
                            Image(systemName: "minus.magnifyingglass")
                                .font(.system(size: 13, weight: .medium))
                        }
                        .buttonStyle(.plain)
                        .help("Zoom Out (⌘-)")

                        Text("\(Int(viewModel.zoomScale * 100))%")
                            .font(.system(size: 13, weight: .semibold))
                            .monospacedDigit()
                            .frame(width: 44)
                            .onTapGesture {
                                viewModel.setZoomScale(1.0)
                            }
                            .help("Actual Size (⌘0)")

                        Button(action: { viewModel.zoomIn() }) {
                            Image(systemName: "plus.magnifyingglass")
                                .font(.system(size: 13, weight: .medium))
                        }
                        .buttonStyle(.plain)
                        .help("Zoom In (⌘+)")
                    }

                    Divider()
                        .frame(height: 16)

                    // Layout Mode Switcher Segment
                    HStack(spacing: 8) {
                        ForEach(ViewLayoutMode.allCases) { mode in
                            Button(action: { viewModel.layoutMode = mode }) {
                                Image(systemName: mode.icon)
                                    .font(.system(size: 13, weight: viewModel.layoutMode == mode ? .semibold : .regular))
                                    .foregroundColor(viewModel.layoutMode == mode ? .accentColor : .primary)
                            }
                            .buttonStyle(.plain)
                            .help(mode.rawValue)
                        }
                    }

                    Divider()
                        .frame(height: 16)

                    // Visual Settings & Filters Menu
                    Menu {
                        Section("DjVu Layer Mode") {
                            ForEach(LayerMode.allCases) { layer in
                                Button(action: { viewModel.layerMode = layer }) {
                                    Label(layer.title, systemImage: layer.icon)
                                }
                            }
                        }
                        Section("Metal Color Shader") {
                            ForEach(ColorShaderMode.allCases) { mode in
                                Button(action: { viewModel.shaderMode = mode }) {
                                    Label(mode.rawValue, systemImage: mode.icon)
                                }
                            }
                        }
                    } label: {
                        HStack(spacing: 4) {
                            Image(systemName: "slider.horizontal.3")
                                .font(.system(size: 13, weight: .medium))
                            Image(systemName: "chevron.up.chevron.down")
                                .font(.system(size: 9, weight: .bold))
                        }
                    }
                    .buttonStyle(.plain)
                    .help("Layer & Color Filter Controls")
                }
                .padding(.horizontal, 16)
                .padding(.vertical, 9)
                .liquidGlass(in: Capsule(), interactive: true)
            }
        }
    }
}

// MARK: - Native Preview-style Search Bar with Larger Fonts & Focus
struct NativeSearchPopupBar: View {
    @ObservedObject var viewModel: AppViewModel
    var isFocused: FocusState<Bool>.Binding

    var body: some View {
        HStack(spacing: 8) {
            Image(systemName: "magnifyingglass")
                .foregroundColor(.secondary)
                .font(.system(size: 14, weight: .medium))

            TextField("Search", text: $viewModel.searchQuery)
                .textFieldStyle(.plain)
                .font(.system(size: 14))
                .frame(width: 180)
                .focused(isFocused)
                .onSubmit {
                    viewModel.nextSearchMatch()
                }
                .onExitCommand {
                    isFocused.wrappedValue = false
                    viewModel.dismissSearchPopup()
                }

            if !viewModel.searchResults.isEmpty {
                Text("\(viewModel.currentMatchIndex + 1) of \(viewModel.searchResults.count)")
                    .font(.system(size: 12, weight: .medium))
                    .monospacedDigit()
                    .foregroundColor(.secondary)
            } else if viewModel.isSearching {
                ProgressView()
                    .scaleEffect(0.6)
                    .frame(width: 16, height: 16)
            }

            Divider()
                .frame(height: 16)

            HStack(spacing: 4) {
                Button(action: { viewModel.previousSearchMatch() }) {
                    Image(systemName: "chevron.left")
                        .font(.system(size: 12, weight: .semibold))
                }
                .buttonStyle(.plain)
                .disabled(viewModel.searchResults.isEmpty)

                Button(action: { viewModel.nextSearchMatch() }) {
                    Image(systemName: "chevron.right")
                        .font(.system(size: 12, weight: .semibold))
                }
                .buttonStyle(.plain)
                .disabled(viewModel.searchResults.isEmpty)
            }

            Button(action: {
                isFocused.wrappedValue = false
                viewModel.dismissSearchPopup()
            }) {
                Image(systemName: "xmark.circle.fill")
                    .font(.system(size: 14))
                    .foregroundColor(.secondary)
            }
            .buttonStyle(.plain)
        }
        .padding(.horizontal, 14)
        .padding(.vertical, 8)
        .liquidGlass(in: Capsule(), interactive: true)
        .onKeyPress(.escape) {
            isFocused.wrappedValue = false
            viewModel.dismissSearchPopup()
            return .handled
        }
        .onAppear {
            isFocused.wrappedValue = true
        }
        .onChange(of: viewModel.shouldFocusSearchField) { _, newValue in
            if newValue {
                isFocused.wrappedValue = true
                viewModel.shouldFocusSearchField = false
            }
        }
    }
}

// MARK: - Settings Sheet
struct SettingsView: View {
    @ObservedObject var viewModel: AppViewModel
    @Environment(\.dismiss) var dismiss

    var body: some View {
        VStack(spacing: 18) {
            Text("Deja Preferences")
                .font(.title3)
                .bold()

            Form {
                Toggle("Use Metal GPU Renderer", isOn: $viewModel.useMetalRenderer)
                    .font(.body)
                Picker("Default Layout Mode", selection: $viewModel.layoutMode) {
                    ForEach(ViewLayoutMode.allCases) { mode in
                        Text(mode.rawValue).tag(mode)
                    }
                }
                .font(.body)
                Picker("Default Layer", selection: $viewModel.layerMode) {
                    ForEach(LayerMode.allCases) { layer in
                        Text(layer.title).tag(layer)
                    }
                }
                .font(.body)
            }
            .padding()

            Button("Done") {
                dismiss()
            }
            .liquidGlassButtonStyle(prominent: true)
            .controlSize(.large)
            .keyboardShortcut(.defaultAction)
        }
        .padding(20)
        .frame(width: 400, height: 250)
    }
}

// MARK: - Empty State & Recently Opened System Welcome Screen with PDF2DjVu
struct EmptyStateView: View {
    let recentFiles: [URL]
    let onOpen: () -> Void
    let onConvertPDF: () -> Void
    let onOpenRecent: (URL) -> Void
    let onClearRecents: () -> Void

    var body: some View {
        VStack(spacing: 24) {
            Image(systemName: "doc.richtext.fill")
                .font(.system(size: 76))
                .foregroundColor(.accentColor)

            VStack(spacing: 6) {
                Text("Deja")
                    .font(.largeTitle)
                    .bold()
                Text("High-performance native macOS DjVu viewer with Metal acceleration")
                    .font(.title3)
                    .foregroundColor(.secondary)
            }

            HStack(spacing: 14) {
                Button(action: onOpen) {
                    Label("Open DjVu File…", systemImage: "folder")
                        .font(.title3)
                        .padding(.horizontal, 16)
                        .padding(.vertical, 8)
                }
                .liquidGlassButtonStyle(prominent: true)
                .controlSize(.large)

                Button(action: onConvertPDF) {
                    Label("Convert PDF to DjVu…", systemImage: "doc.badge.gearshape")
                        .font(.title3)
                        .padding(.horizontal, 16)
                        .padding(.vertical, 8)
                }
                .liquidGlassButtonStyle(prominent: false)
                .controlSize(.large)
            }

            if !recentFiles.isEmpty {
                VStack(alignment: .leading, spacing: 10) {
                    HStack {
                        Text("Recently Opened")
                            .font(.system(size: 13, weight: .bold))
                            .foregroundColor(.secondary)
                        Spacer()
                        Button("Clear", action: onClearRecents)
                            .font(.system(size: 12))
                            .buttonStyle(.plain)
                            .foregroundColor(.secondary)
                    }

                    VStack(alignment: .leading, spacing: 6) {
                        ForEach(recentFiles, id: \.self) { url in
                            HStack(spacing: 10) {
                                Image(systemName: "doc.fill")
                                    .foregroundColor(.accentColor)
                                Text(url.lastPathComponent)
                                    .font(.system(size: 13, weight: .medium))
                                Spacer()
                                Text(url.deletingLastPathComponent().path)
                                    .font(.system(size: 11))
                                    .foregroundColor(.secondary)
                                    .lineLimit(1)
                                    .truncationMode(.head)
                            }
                            .padding(.horizontal, 12)
                            .padding(.vertical, 8)
                            .liquidGlass(in: RoundedRectangle(cornerRadius: 10), interactive: true)
                            .contentShape(RoundedRectangle(cornerRadius: 10))
                            .onTapGesture {
                                onOpenRecent(url)
                            }
                        }
                    }
                }
                .frame(maxWidth: 480)
                .padding(.top, 10)
            }

            Text("Or drag and drop a .djvu / .pdf file anywhere")
                .font(.body)
                .foregroundColor(.secondary)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .background(.background)
    }
}

struct CustomToolbar: ToolbarContent {
    @ObservedObject var viewModel: AppViewModel
    let onOpenDocument: () -> Void
    let onOpenSettings: () -> Void
    let onOpenExportModal: () -> Void

    var body: some ToolbarContent {
        // NavigationSplitView automatically provides the native Liquid Glass sidebar toggle on the left
        ToolbarItemGroup(placement: .navigation) {
            Button(action: onOpenDocument) {
                Label("Open", systemImage: "folder")
            }
            .help("Open DjVu File (⌘O)")
        }

        if viewModel.engine != nil {
            // Zoom Group (exact Apple Preview icons)
            ToolbarItemGroup(placement: .primaryAction) {
                Button(action: { viewModel.zoomOut() }) {
                    Label("Zoom Out", systemImage: "minus.magnifyingglass")
                }
                .help("Zoom Out (⌘-)")

                Button(action: { viewModel.zoomIn() }) {
                    Label("Zoom In", systemImage: "plus.magnifyingglass")
                }
                .help("Zoom In (⌘+)")
            }

            if #available(macOS 26.0, *) {
                ToolbarSpacer(.fixed)
            }

            // Annotation, Bookmark & Search Group (exact Apple Preview icons)
            ToolbarItemGroup(placement: .primaryAction) {
                Button(action: { viewModel.toggleBookmarkCurrentPage() }) {
                    Label(
                        "Bookmark",
                        systemImage: viewModel.isPageBookmarked(viewModel.currentPageIndex) ? "bookmark.fill" : "bookmark"
                    )
                    .foregroundColor(viewModel.isPageBookmarked(viewModel.currentPageIndex) ? .red : .primary)
                }
                .help("Bookmark Current Page (⌘D)")

                Button(action: {
                    withAnimation(.easeInOut(duration: 0.2)) {
                        viewModel.toggleNoteTaking()
                    }
                }) {
                    Label("Markup & Notes", systemImage: "pencil.tip.crop.circle")
                        .symbolVariant(viewModel.isNoteTakingActive ? .fill : .none)
                        .foregroundColor(viewModel.isNoteTakingActive ? .accentColor : .primary)
                }
                .help("Toggle Page Note Drawer (⇧⌘N)")

                Button(action: {
                    withAnimation(.easeInOut(duration: 0.18)) {
                        if viewModel.isSearchPopupVisible {
                            viewModel.dismissSearchPopup()
                        } else {
                            viewModel.activateSearch()
                        }
                    }
                }) {
                    Label("Search", systemImage: "magnifyingglass")
                }
                .help("Search Document (⌘F)")
            }

            if #available(macOS 26.0, *) {
                ToolbarSpacer(.fixed)
            }

            // Share / Export & Preferences Group (exact Apple Preview icons)
            ToolbarItemGroup(placement: .primaryAction) {
                Button(action: onOpenExportModal) {
                    Label("Export", systemImage: "square.and.arrow.up")
                }
                .help("Convert & Export Document (⇧⌘E)")

                Button(action: onOpenSettings) {
                    Label("Preferences", systemImage: "gearshape")
                }
                .help("Preferences (⌘,)")
            }
        }
    }
}
