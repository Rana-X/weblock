import SwiftUI
import UIKit

// WebLock design system. Source of truth: brand/DESIGN.md.
// Calm, white, one blue. Big type, few words.

// MARK: - Color

enum Theme {
    /// Screen background.
    static let bg = Color(light: 0xFFFFFF, dark: 0x0F1115)
    /// Cards, rows, secondary buttons.
    static let surface = Color(light: 0xF5F6F8, dark: 0x181B21)
    /// Dividers.
    static let hairline = Color(light: 0xE6E8EC, dark: 0x262A31)
    /// Main text.
    static let ink = Color(light: 0x1C1F24, dark: 0xF2F4F7)
    /// Second text.
    static let muted = Color(light: 0x6B7280, dark: 0x9AA3B2)
    /// The one color: status, primary button, progress.
    static let accent = Color(light: 0x3B71FE, dark: 0x5B8BFF)
    /// Lock glyph shackle.
    static let lockInk = Color(light: 0x2B2F36, dark: 0xE6E8EC)

    // MARK: Space (8 pt grid)

    static let margin: CGFloat = 24
    static let cardPadding: CGFloat = 20
    static let blockGap: CGFloat = 28
    static let cardRadius: CGFloat = 20
    static let buttonRadius: CGFloat = 16
    static let chipRadius: CGFloat = 12
    static let buttonHeight: CGFloat = 56

    // MARK: Motion

    static let spring = Animation.spring(response: 0.35, dampingFraction: 0.85)
    static let hop = Animation.easeOut(duration: 0.12)
}

extension Color {
    /// A light / dark pair from hex values.
    init(light: UInt32, dark: UInt32) {
        self.init(uiColor: UIColor { traits in
            UIColor(hex: traits.userInterfaceStyle == .dark ? dark : light)
        })
    }
}

private extension UIColor {
    convenience init(hex: UInt32) {
        self.init(
            red: CGFloat((hex >> 16) & 0xFF) / 255,
            green: CGFloat((hex >> 8) & 0xFF) / 255,
            blue: CGFloat(hex & 0xFF) / 255,
            alpha: 1
        )
    }
}

// MARK: - Type

/// Type roles from DESIGN.md. All scale with Dynamic Type.
enum TextRole {
    case hero, title, body, label, counter

    var size: CGFloat {
        switch self {
        case .hero: 40
        case .title: 28
        case .body: 19
        case .label: 15
        case .counter: 88
        }
    }

    var weight: Font.Weight {
        switch self {
        case .hero: .bold
        case .title: .semibold
        case .body: .regular
        case .label: .medium
        case .counter: .light
        }
    }

    var relativeTo: Font.TextStyle {
        switch self {
        case .hero, .counter: .largeTitle
        case .title: .title
        case .body: .body
        case .label: .subheadline
        }
    }

    var lineSpacing: CGFloat { self == .body ? 4 : 0 }
}

private struct ThemedFont: ViewModifier {
    let role: TextRole
    let weight: Font.Weight?
    @ScaledMetric private var size: CGFloat

    init(role: TextRole, weight: Font.Weight?) {
        self.role = role
        self.weight = weight
        _size = ScaledMetric(wrappedValue: role.size, relativeTo: role.relativeTo)
    }

    func body(content: Content) -> some View {
        content
            .font(.system(size: size, weight: weight ?? role.weight))
            .monospacedDigit()
            .lineSpacing(role.lineSpacing)
            .tracking(role == .hero ? -0.6 : 0)
    }
}

extension View {
    /// Applies a DESIGN.md type role. Scales with Dynamic Type.
    func textRole(_ role: TextRole, weight: Font.Weight? = nil) -> some View {
        modifier(ThemedFont(role: role, weight: weight))
    }

    /// Never clip: wrap instead.
    func wraps() -> some View {
        fixedSize(horizontal: false, vertical: true)
    }
}

// MARK: - Buttons

/// Accent fill, white 19 semibold, full width, 56 tall.
struct PrimaryButtonStyle: ButtonStyle {
    @Environment(\.isEnabled) private var isEnabled

    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .textRole(.body, weight: .semibold)
            .multilineTextAlignment(.center)
            .foregroundStyle(.white)
            .padding(.horizontal, 20)
            .padding(.vertical, 12)
            .frame(maxWidth: .infinity, minHeight: Theme.buttonHeight)
            .background(Theme.accent, in: RoundedRectangle(cornerRadius: Theme.buttonRadius, style: .continuous))
            .opacity(isEnabled ? (configuration.isPressed ? 0.85 : 1) : 0.4)
            .scaleEffect(configuration.isPressed ? 0.98 : 1)
            .animation(Theme.spring, value: configuration.isPressed)
            .contentShape(Rectangle())
    }
}

/// Surface fill, ink text, full width, 56 tall.
struct SecondaryButtonStyle: ButtonStyle {
    @Environment(\.isEnabled) private var isEnabled

    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .textRole(.body, weight: .semibold)
            .multilineTextAlignment(.center)
            .foregroundStyle(Theme.ink)
            .padding(.horizontal, 20)
            .padding(.vertical, 12)
            .frame(maxWidth: .infinity, minHeight: Theme.buttonHeight)
            .background(Theme.surface, in: RoundedRectangle(cornerRadius: Theme.buttonRadius, style: .continuous))
            .opacity(isEnabled ? (configuration.isPressed ? 0.7 : 1) : 0.4)
            .scaleEffect(configuration.isPressed ? 0.98 : 1)
            .animation(Theme.spring, value: configuration.isPressed)
            .contentShape(Rectangle())
    }
}

/// Plain muted text button. 44 pt tap target.
struct QuietButtonStyle: ButtonStyle {
    var color: Color = Theme.muted
    var role: TextRole = .body

    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .textRole(role, weight: .medium)
            .foregroundStyle(color)
            .frame(minHeight: 44)
            .contentShape(Rectangle())
            .opacity(configuration.isPressed ? 0.5 : 1)
    }
}

extension ButtonStyle where Self == PrimaryButtonStyle {
    static var primary: PrimaryButtonStyle { PrimaryButtonStyle() }
}

extension ButtonStyle where Self == SecondaryButtonStyle {
    static var secondary: SecondaryButtonStyle { SecondaryButtonStyle() }
}

extension ButtonStyle where Self == QuietButtonStyle {
    static var quiet: QuietButtonStyle { QuietButtonStyle() }
}

// MARK: - Card

extension View {
    /// Surface card, radius 20, padding 20. `raised` adds the one soft shadow (status hero only).
    func card(padding: CGFloat = Theme.cardPadding, raised: Bool = false) -> some View {
        self
            .padding(padding)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background {
                RoundedRectangle(cornerRadius: Theme.cardRadius, style: .continuous)
                    .fill(raised ? Theme.bg : Theme.surface)
                    .shadow(color: .black.opacity(raised ? 0.06 : 0), radius: 12, x: 0, y: 8)
                    .overlay {
                        if raised {
                            RoundedRectangle(cornerRadius: Theme.cardRadius, style: .continuous)
                                .strokeBorder(Theme.hairline, lineWidth: 1)
                        }
                    }
            }
    }

    /// Fade + 8 pt rise on appear.
    func riseIn(delay: Double = 0) -> some View {
        modifier(RiseIn(delay: delay))
    }
}

private struct RiseIn: ViewModifier {
    let delay: Double
    @State private var shown = false
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    func body(content: Content) -> some View {
        content
            .opacity(shown ? 1 : 0)
            .offset(y: shown || reduceMotion ? 0 : 8)
            .onAppear {
                withAnimation(Theme.spring.delay(delay)) { shown = true }
            }
    }
}

/// Small rounded chip. Muted by default.
struct Chip: View {
    let text: String
    var systemImage: String?
    var tint: Color = Theme.muted

    var body: some View {
        HStack(spacing: 6) {
            if let systemImage {
                Image(systemName: systemImage).imageScale(.small)
            }
            Text(text).wraps()
        }
        .textRole(.label)
        .foregroundStyle(tint)
        .padding(.horizontal, 12)
        .padding(.vertical, 6)
        .background(Theme.surface, in: RoundedRectangle(cornerRadius: Theme.chipRadius, style: .continuous))
    }
}

/// Section heading: Title role, optional muted label on the right.
struct SectionHeader: View {
    let title: String
    var detail: String?

    var body: some View {
        ViewThatFits(in: .horizontal) {
            HStack(alignment: .firstTextBaseline) {
                Text(title).textRole(.title).foregroundStyle(Theme.ink)
                Spacer(minLength: 12)
                if let detail { Text(detail).textRole(.label).foregroundStyle(Theme.muted) }
            }
            VStack(alignment: .leading, spacing: 4) {
                Text(title).textRole(.title).foregroundStyle(Theme.ink).wraps()
                if let detail { Text(detail).textRole(.label).foregroundStyle(Theme.muted).wraps() }
            }
        }
        .accessibilityElement(children: .combine)
        .accessibilityAddTraits(.isHeader)
    }
}

/// Hairline divider.
struct Hairline: View {
    var body: some View {
        Rectangle().fill(Theme.hairline).frame(height: 1)
    }
}

/// Text field on a surface pill with an accent "Add" button.
struct AddField: View {
    let placeholder: String
    @Binding var text: String
    var keyboard: UIKeyboardType = .default
    var isDisabled = false
    let onAdd: () -> Void

    var body: some View {
        HStack(spacing: 12) {
            TextField(placeholder, text: $text)
                .textRole(.body)
                .foregroundStyle(Theme.ink)
                .textInputAutocapitalization(.never)
                .autocorrectionDisabled()
                .keyboardType(keyboard)
                .submitLabel(.done)
                .onSubmit(onAdd)
                .frame(minHeight: 44)
            Button("Add", action: onAdd)
                .buttonStyle(QuietButtonStyle(color: Theme.accent))
                .fontWeight(.semibold)
                .disabled(isDisabled)
        }
        .padding(.leading, Theme.cardPadding)
        .padding(.trailing, 16)
        .padding(.vertical, 6)
        .background(Theme.surface, in: RoundedRectangle(cornerRadius: Theme.buttonRadius, style: .continuous))
    }
}

// MARK: - Lock glyph

/// The WebLock lock, drawn from the icon geometry (brand/make_icons.swift, 1024 grid).
/// Crop box: x 316...708, y 250...780 of the 1024 grid.
private enum LockGrid {
    static let minX: CGFloat = 316
    static let minY: CGFloat = 250
    static let width: CGFloat = 392
    static let height: CGFloat = 530
    static let aspect = width / height

    static func scale(_ rect: CGRect) -> CGFloat { rect.height / height }

    static func point(_ x: CGFloat, _ y: CGFloat, in rect: CGRect) -> CGPoint {
        let s = scale(rect)
        return CGPoint(x: rect.minX + (x - minX) * s, y: rect.minY + (y - minY) * s)
    }
}

/// Shackle: rounded arch. `lift` raises it (open lock), in grid units.
struct LockShackleShape: Shape {
    var lift: CGFloat = 0

    var animatableData: CGFloat {
        get { lift }
        set { lift = newValue }
    }

    func path(in rect: CGRect) -> Path {
        let s = LockGrid.scale(rect)
        var path = Path()
        path.move(to: LockGrid.point(400, 480 - lift, in: rect))
        path.addLine(to: LockGrid.point(400, 392 - lift, in: rect))
        path.addRelativeArc(
            center: LockGrid.point(512, 392 - lift, in: rect),
            radius: 112 * s,
            startAngle: .degrees(180),
            delta: .degrees(180)
        )
        path.addLine(to: LockGrid.point(624, 480 - lift, in: rect))
        return path
    }
}

/// Lock body: rounded rectangle.
struct LockBodyShape: Shape {
    func path(in rect: CGRect) -> Path {
        let s = LockGrid.scale(rect)
        let origin = LockGrid.point(316, 460, in: rect)
        let body = CGRect(x: origin.x, y: origin.y, width: 392 * s, height: 320 * s)
        return Path(roundedRect: body, cornerRadius: 96 * s, style: .continuous)
    }
}

/// Keyhole: a single calm dot.
struct LockKeyholeShape: Shape {
    func path(in rect: CGRect) -> Path {
        let s = LockGrid.scale(rect)
        let c = LockGrid.point(512, 620, in: rect)
        let r = 36 * s
        return Path(ellipseIn: CGRect(x: c.x - r, y: c.y - r, width: 2 * r, height: 2 * r))
    }
}

/// The lock glyph. Same as the app icon. `height` is the glyph height in points.
struct LockGlyph: View {
    var height: CGFloat = 96
    var isOpen = false
    var bodyColor: Color = Theme.accent

    var body: some View {
        let s = height / LockGrid.height
        ZStack {
            LockShackleShape(lift: isOpen ? 84 : 0)
                .stroke(Theme.lockInk, style: StrokeStyle(lineWidth: 60 * s, lineCap: .round))
            LockBodyShape().fill(bodyColor)
            LockKeyholeShape().fill(.white)
        }
        .frame(width: height * LockGrid.aspect, height: height)
        .padding(.top, isOpen ? 84 * s : 0)
        .animation(Theme.spring, value: isOpen)
        .accessibilityHidden(true)
    }
}

#Preview("Glyph") {
    HStack(spacing: 32) {
        LockGlyph(height: 120)
        LockGlyph(height: 120, isOpen: true)
    }
    .padding()
    .background(Theme.bg)
}
