import SwiftUI

// MARK: - Native Apple Liquid Glass Helpers (macOS 26+ with graceful fallback)

extension View {
    /// Applies native Apple Liquid Glass (`glassEffect`) on macOS 26+,
    /// falling back to `.regularMaterial` on earlier macOS versions.
    @ViewBuilder
    func liquidGlass<S: Shape>(
        in shape: S,
        interactive: Bool = false,
        tint: Color? = nil
    ) -> some View {
        if #available(macOS 26.0, *) {
            let base = Glass.regular
            let tinted = tint != nil ? base.tint(tint) : base
            let configured = interactive ? tinted.interactive() : tinted
            self.glassEffect(configured, in: shape)
        } else {
            self
                .background(.regularMaterial, in: shape)
                .overlay(
                    shape
                        .stroke(Color.primary.opacity(0.12), lineWidth: 1)
                )
        }
    }

    /// Applies `.buttonStyle(.glassProminent)` or `.buttonStyle(.glass)` on macOS 26+,
    /// falling back to `.borderedProminent` / `.bordered` on earlier macOS versions.
    @ViewBuilder
    func liquidGlassButtonStyle(prominent: Bool = false) -> some View {
        if #available(macOS 26.0, *) {
            if prominent {
                self.buttonStyle(.glassProminent)
            } else {
                self.buttonStyle(.glass)
            }
        } else {
            if prominent {
                self.buttonStyle(.borderedProminent)
            } else {
                self.buttonStyle(.bordered)
            }
        }
    }
}

/// Groups multiple Liquid Glass views so they morph and share sampling regions on macOS 26+.
struct LiquidGlassContainer<Content: View>: View {
    let spacing: CGFloat?
    @ViewBuilder let content: () -> Content

    init(spacing: CGFloat? = nil, @ViewBuilder content: @escaping () -> Content) {
        self.spacing = spacing
        self.content = content
    }

    var body: some View {
        if #available(macOS 26.0, *) {
            GlassEffectContainer(spacing: spacing) {
                content()
            }
        } else {
            content()
        }
    }
}
