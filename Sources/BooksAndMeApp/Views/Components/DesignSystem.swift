import SwiftUI

// MARK: - Responsive Breakpoints

enum LayoutBreakpoint: Sendable {
    case compact   // < 700pt
    case regular   // 700–1100pt
    case expanded  // > 1100pt

    init(width: CGFloat) {
        if width < 700 {
            self = .compact
        } else if width < 1100 {
            self = .regular
        } else {
            self = .expanded
        }
    }
}

private struct LayoutBreakpointKey: EnvironmentKey {
    static let defaultValue: LayoutBreakpoint = .regular
}

extension EnvironmentValues {
    var layoutBreakpoint: LayoutBreakpoint {
        get { self[LayoutBreakpointKey.self] }
        set { self[LayoutBreakpointKey.self] = newValue }
    }
}

// MARK: - Design Tokens

enum DS {
    // Corner radii
    static let radiusSmall: CGFloat = 10
    static let radiusMedium: CGFloat = 16
    static let radiusLarge: CGFloat = 22

    // Spacing
    static let spacingXS: CGFloat = 4
    static let spacingSM: CGFloat = 8
    static let spacingMD: CGFloat = 14
    static let spacingLG: CGFloat = 20
    static let spacingXL: CGFloat = 28

    // Accent gradient
    static let accentGradient = LinearGradient(
        colors: [Color.accentColor, Color.accentColor.opacity(0.7)],
        startPoint: .topLeading,
        endPoint: .bottomTrailing
    )

    static let warmGradient = LinearGradient(
        colors: [
            Color(hue: 0.08, saturation: 0.85, brightness: 0.95),  // warm amber
            Color(hue: 0.05, saturation: 0.70, brightness: 0.88),  // orange-amber
            Color(hue: 0.02, saturation: 0.60, brightness: 0.80),  // deep amber
        ],
        startPoint: .topLeading,
        endPoint: .bottomTrailing
    )

    static let subtleGradient = LinearGradient(
        colors: [
            Color.accentColor.opacity(0.08),
            Color.accentColor.opacity(0.03),
        ],
        startPoint: .top,
        endPoint: .bottom
    )

    // Cover placeholder gradient
    static let coverPlaceholderGradient = LinearGradient(
        colors: [
            Color(hue: 0.08, saturation: 0.65, brightness: 0.92),
            Color(hue: 0.06, saturation: 0.55, brightness: 0.78),
            Color(hue: 0.04, saturation: 0.50, brightness: 0.65),
        ],
        startPoint: .topLeading,
        endPoint: .bottomTrailing
    )
}

// MARK: - Glassmorphic Card Modifier

struct GlassmorphicCard: ViewModifier {
    var isSelected: Bool = false
    var cornerRadius: CGFloat = DS.radiusLarge

    func body(content: Content) -> some View {
        content
            .background(
                RoundedRectangle(cornerRadius: cornerRadius)
                    .fill(.ultraThinMaterial)
                    .shadow(
                        color: .black.opacity(0.06),
                        radius: 8,
                        y: 4
                    )
            )
            .overlay(
                RoundedRectangle(cornerRadius: cornerRadius)
                    .stroke(
                        isSelected
                            ? Color.accentColor.opacity(0.6)
                            : Color.white.opacity(0.12),
                        lineWidth: isSelected ? 1.5 : 0.5
                    )
            )
    }
}

extension View {
    func glassmorphicCard(isSelected: Bool = false, cornerRadius: CGFloat = DS.radiusLarge) -> some View {
        modifier(GlassmorphicCard(isSelected: isSelected, cornerRadius: cornerRadius))
    }
}

// MARK: - Hover Scale Modifier

struct HoverScaleModifier: ViewModifier {
    @State private var isHovered = false
    var scale: CGFloat = 1.03

    func body(content: Content) -> some View {
        content
            .scaleEffect(isHovered ? scale : 1.0)
            .shadow(
                color: isHovered ? Color.accentColor.opacity(0.18) : .clear,
                radius: isHovered ? 14 : 0,
                y: isHovered ? 6 : 0
            )
            .animation(.spring(response: 0.35, dampingFraction: 0.7), value: isHovered)
            .onHover { hovering in
                isHovered = hovering
            }
    }
}

extension View {
    func hoverScale(_ scale: CGFloat = 1.03) -> some View {
        modifier(HoverScaleModifier(scale: scale))
    }
}

// MARK: - Shimmer Effect

struct ShimmerModifier: ViewModifier {
    @State private var phase: CGFloat = -1

    func body(content: Content) -> some View {
        content
            .overlay(
                LinearGradient(
                    stops: [
                        .init(color: .clear, location: max(0, phase - 0.3)),
                        .init(color: .white.opacity(0.25), location: phase),
                        .init(color: .clear, location: min(1, phase + 0.3)),
                    ],
                    startPoint: .topLeading,
                    endPoint: .bottomTrailing
                )
                .blendMode(.softLight)
            )
            .onAppear {
                withAnimation(
                    .easeInOut(duration: 1.8)
                    .repeatForever(autoreverses: false)
                ) {
                    phase = 1.3
                }
            }
    }
}

extension View {
    func shimmer() -> some View {
        modifier(ShimmerModifier())
    }
}

// MARK: - Pill Button Style

struct PillButtonStyle: ButtonStyle {
    var isProminent: Bool = false

    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .font(.system(.body, design: .rounded, weight: .semibold))
            .padding(.horizontal, 18)
            .padding(.vertical, 9)
            .background(
                Capsule()
                    .fill(isProminent ? AnyShapeStyle(DS.warmGradient) : AnyShapeStyle(.ultraThinMaterial))
            )
            .foregroundStyle(isProminent ? .white : .primary)
            .overlay(
                Capsule()
                    .stroke(
                        isProminent ? .clear : Color.white.opacity(0.15),
                        lineWidth: 0.5
                    )
            )
            .scaleEffect(configuration.isPressed ? 0.96 : 1.0)
            .animation(.spring(response: 0.25, dampingFraction: 0.7), value: configuration.isPressed)
    }
}

// MARK: - Progress Ring

struct ProgressRing: View {
    var progress: Double
    var lineWidth: CGFloat = 3
    var size: CGFloat = 32

    var body: some View {
        ZStack {
            Circle()
                .stroke(Color.white.opacity(0.2), lineWidth: lineWidth)

            Circle()
                .trim(from: 0, to: CGFloat(min(progress, 1.0)))
                .stroke(
                    DS.warmGradient,
                    style: StrokeStyle(lineWidth: lineWidth, lineCap: .round)
                )
                .rotationEffect(.degrees(-90))

            Text("\(Int(progress * 100))%")
                .font(.system(size: size * 0.28, weight: .bold, design: .rounded))
                .foregroundStyle(.secondary)
        }
        .frame(width: size, height: size)
    }
}

// MARK: - Staggered Fade-In

struct StaggeredFadeIn: ViewModifier {
    let index: Int
    @State private var isVisible = false

    func body(content: Content) -> some View {
        content
            .opacity(isVisible ? 1 : 0)
            .offset(y: isVisible ? 0 : 12)
            .animation(
                .spring(response: 0.5, dampingFraction: 0.8)
                    .delay(Double(index) * 0.06),
                value: isVisible
            )
            .onAppear {
                isVisible = true
            }
    }
}

extension View {
    func staggeredFadeIn(index: Int) -> some View {
        modifier(StaggeredFadeIn(index: index))
    }
}

// MARK: - Custom Empty State View

struct StyledEmptyState: View {
    let title: String
    let systemImage: String
    let description: String
    var actionLabel: String?
    var action: (() -> Void)?

    var body: some View {
        VStack(spacing: 20) {
            Image(systemName: systemImage)
                .font(.system(size: 52, weight: .light))
                .foregroundStyle(DS.warmGradient)
                .symbolEffect(.pulse, options: .repeating)

            VStack(spacing: 8) {
                Text(title)
                    .font(.system(.title2, design: .rounded, weight: .semibold))

                Text(description)
                    .font(.system(.subheadline, design: .default))
                    .foregroundStyle(.secondary)
                    .multilineTextAlignment(.center)
                    .frame(maxWidth: 320)
            }

            if let actionLabel, let action {
                Button(actionLabel, action: action)
                    .buttonStyle(PillButtonStyle(isProminent: true))
                    .padding(.top, 4)
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }
}
