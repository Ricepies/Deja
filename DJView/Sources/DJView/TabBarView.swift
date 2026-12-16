import SwiftUI
import AppKit
import UniformTypeIdentifiers

// MARK: - Native Liquid Glass Tab Strip
struct TabBarView: View {
    @ObservedObject var tabManager: TabManager
    let onNewTab: () -> Void

    var body: some View {
        LiquidGlassContainer(spacing: 6) {
            HStack(spacing: 6) {
                ScrollView(.horizontal, showsIndicators: false) {
                    HStack(spacing: 6) {
                        ForEach(tabManager.tabs) { tab in
                            TabItemView(
                                tab: tab,
                                isActive: tab.id == tabManager.activeTabID,
                                canClose: tabManager.tabs.count > 1,
                                onActivate: { tabManager.activeTabID = tab.id },
                                onClose: {
                                    withAnimation(.easeInOut(duration: 0.18)) {
                                        tabManager.closeTab(id: tab.id)
                                    }
                                }
                            )
                        }
                    }
                    .padding(.horizontal, 8)
                    .padding(.vertical, 4)
                }

                Button(action: onNewTab) {
                    Image(systemName: "plus")
                        .font(.system(size: 12, weight: .semibold))
                        .foregroundColor(.primary)
                        .frame(width: 26, height: 26)
                        .contentShape(Circle())
                }
                .buttonStyle(.plain)
                .liquidGlass(in: Circle(), interactive: true)
                .help("New Tab (⌘T)")
                .padding(.trailing, 8)
            }
        }
        .frame(height: 38)
    }
}

// MARK: - Single Liquid Glass Tab Pill
private struct TabItemView: View {
    @ObservedObject var tab: DocumentTab
    let isActive: Bool
    let canClose: Bool
    let onActivate: () -> Void
    let onClose: () -> Void

    @State private var isHovered = false

    var body: some View {
        HStack(spacing: 6) {
            Image(systemName: tab.viewModel.engine != nil ? "doc.text" : "doc")
                .font(.system(size: 11, weight: .medium))
                .foregroundColor(isActive ? .accentColor : .secondary)

            Text(tab.title)
                .font(.system(size: 12, weight: isActive ? .semibold : .regular))
                .foregroundColor(isActive ? .primary : .secondary)
                .lineLimit(1)
                .truncationMode(.middle)
                .frame(maxWidth: 160)

            Button(action: onClose) {
                Image(systemName: "xmark")
                    .font(.system(size: 9, weight: .bold))
                    .foregroundColor(.secondary)
                    .frame(width: 16, height: 16)
                    .background(Color.primary.opacity(isHovered ? 0.12 : 0.0), in: Circle())
            }
            .buttonStyle(.plain)
            .opacity((isHovered || isActive) && canClose ? 1 : 0)
            .frame(width: 16, height: 16)
        }
        .padding(.horizontal, 12)
        .padding(.vertical, 5)
        .frame(minWidth: 100, maxWidth: 220)
        .liquidGlass(
            in: Capsule(),
            interactive: true,
            tint: isActive ? Color.accentColor.opacity(0.14) : nil
        )
        .opacity(isActive || isHovered ? 1.0 : 0.72)
        .contentShape(Capsule())
        .onTapGesture(perform: onActivate)
        .onHover { isHovered = $0 }
        .animation(.easeInOut(duration: 0.14), value: isHovered)
        .animation(.easeInOut(duration: 0.14), value: isActive)
    }
}
