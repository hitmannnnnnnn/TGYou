import SwiftUI

extension Color {
    static let campusViolet = Color("AccentColor")

    private static func adaptive(_ light: UInt32, _ dark: UInt32) -> Color {
        Color(uiColor: UIColor { traits in
            let rgb = traits.userInterfaceStyle == .dark ? dark : light
            return UIColor(red: CGFloat(rgb >> 16) / 255, green: CGFloat((rgb >> 8) & 255) / 255,
                           blue: CGFloat(rgb & 255) / 255, alpha: 1)
        })
    }

    static let campusCanvas = adaptive(0xF6F5FA, 0x111016)
    static let campusSurface = adaptive(0xFFFFFF, 0x211F2A)
    static let campusMist = adaptive(0xEAE5FB, 0x312942)
    static let campusButton = LinearGradient(
        colors: [Color(red: 0.45, green: 0.30, blue: 0.81), Color(red: 0.34, green: 0.22, blue: 0.69)],
        startPoint: .topLeading, endPoint: .bottomTrailing)
}

private struct CampusThemeKey: EnvironmentKey {
    static let defaultValue = AppTheme.system
}

extension EnvironmentValues {
    var campusTheme: AppTheme {
        get { self[CampusThemeKey.self] }
        set { self[CampusThemeKey.self] = newValue }
    }
}

struct CampusBackdrop: View {
    @Environment(\.campusTheme) private var theme

    var body: some View {
        ZStack {
            if theme == .system {
                Color.campusCanvas
                RadialGradient(colors: [Color.campusMist, .clear],
                               center: .topLeading, startRadius: 20, endRadius: 490)
            } else {
                Color(uiColor: .systemGroupedBackground)
            }
        }.ignoresSafeArea()
    }
}

private struct CampusPage: ViewModifier {
    @Environment(\.campusTheme) private var theme

    func body(content: Content) -> some View {
        content
            .scrollContentBackground(theme == .system ? .hidden : .automatic)
            .background {
                if theme == .system { CampusBackdrop() }
            }
            // 让系统随滚动处理导航栏边缘，避免纯色栏截断页面渐变。
            .toolbarBackground(.automatic, for: .navigationBar)
    }
}

struct CampusRowBackground: View {
    @Environment(\.campusTheme) private var theme

    var body: some View { theme.surface }
}

private struct CampusCardBackground: View {
    @Environment(\.campusTheme) private var theme
    let featured: Bool
    let radius: CGFloat

    var body: some View {
        let shape = RoundedRectangle(cornerRadius: radius, style: .continuous)
        if theme == .system {
            shape.fill(LinearGradient(
                colors: [featured ? Color.campusMist : theme.surface, theme.surface],
                startPoint: .topLeading, endPoint: .bottomTrailing))
                .overlay(shape.strokeBorder(theme.accent.opacity(featured ? 0.17 : 0.075)))
                .shadow(color: Color.black.opacity(0.055), radius: 9, y: 4)
        } else {
            RoundedRectangle(cornerRadius: 14).fill(theme.surface)
        }
    }
}

extension View {
    func campusPage() -> some View {
        modifier(CampusPage())
    }

    func campusCard(featured: Bool = false, radius: CGFloat = 20) -> some View {
        background { CampusCardBackground(featured: featured, radius: radius) }
    }

    func campusIcon(size: CGFloat) -> some View {
        symbolRenderingMode(.monochrome)
            .foregroundStyle(Color.accentColor)
            .frame(width: size, height: size)
    }
}

struct CampusMark: View {
    @Environment(\.campusTheme) private var theme
    let size: CGFloat
    var body: some View {
        Image("AppIconPreview").resizable().scaledToFit()
            .frame(width: size, height: size)
            .clipShape(RoundedRectangle(cornerRadius: size * 0.235, style: .continuous))
            .shadow(color: theme.accent.opacity(0.2), radius: 16, y: 9)
            .accessibilityHidden(true)
    }
}

struct CampusLaunchView: View {
    @Environment(\.campusTheme) private var theme
    @State private var entered = false

    var body: some View {
        ZStack {
            CampusBackdrop()
            RadialGradient(colors: [theme.accent.opacity(0.28), .clear],
                           center: .center, startRadius: 0, endRadius: 320)
                .scaleEffect(entered ? 1.25 : 0.45)
                .ignoresSafeArea()
                .animation(.easeOut(duration: 0.65), value: entered)

            CampusMark(size: 112)
                .overlay {
                    LinearGradient(colors: [.clear, .white.opacity(0.33), .clear],
                                   startPoint: .leading, endPoint: .trailing)
                        .frame(width: 60, height: 170)
                        .rotationEffect(.degrees(24))
                        .offset(x: entered ? 130 : -130)
                        .animation(.easeInOut(duration: 0.48).delay(0.12), value: entered)
                }
                .clipShape(RoundedRectangle(cornerRadius: 26, style: .continuous))
                .shadow(color: theme.accent.opacity(0.25), radius: 24, y: 14)
                .scaleEffect(entered ? 1 : 0.74)
                .offset(y: entered ? -22 : 10)
                .opacity(entered ? 1 : 0)
                .animation(.smooth(duration: 0.4), value: entered)

            Text("TGYou")
                .font(.system(size: 28, weight: .bold, design: .rounded))
                .tracking(2)
                .opacity(entered ? 1 : 0)
                .offset(y: entered ? 0 : 12)
                .animation(.easeOut(duration: 0.28).delay(0.12), value: entered)
                .frame(maxHeight: .infinity, alignment: .bottom)
                .padding(.bottom, 46)
        }
        .onAppear { entered = true }
    }
}
