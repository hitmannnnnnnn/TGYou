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
    static let campusTeal = adaptive(0x157875, 0x71D4C6)
    static let campusAmber = adaptive(0xA75312, 0xFFBC7C)
    static let campusButton = LinearGradient(
        colors: [Color(red: 0.45, green: 0.30, blue: 0.81), Color(red: 0.34, green: 0.22, blue: 0.69)],
        startPoint: .topLeading, endPoint: .bottomTrailing)

    static func serviceTint(_ icon: String) -> Color {
        switch icon {
        case "washer", "drop.fill", "qrcode.viewfinder": return .campusTeal
        case "shippingbox", "bolt.fill", "chair.lounge", "books.vertical.fill": return .campusAmber
        default: return .campusViolet
        }
    }
}

struct CampusBackdrop: View {
    var body: some View {
        ZStack {
            Color.campusCanvas
            RadialGradient(colors: [Color.campusMist, .clear],
                           center: .topLeading, startRadius: 20, endRadius: 490)
        }.ignoresSafeArea()
    }
}

extension View {
    func campusCard(featured: Bool = false, radius: CGFloat = 20) -> some View {
        let shape = RoundedRectangle(cornerRadius: radius, style: .continuous)
        return background {
            shape.fill(LinearGradient(
                colors: [featured ? Color.campusMist : Color.campusSurface, Color.campusSurface],
                startPoint: .topLeading, endPoint: .bottomTrailing))
                .overlay(shape.strokeBorder(Color.campusViolet.opacity(featured ? 0.17 : 0.075)))
                .shadow(color: Color.black.opacity(0.055), radius: 9, y: 4)
        }
    }

    func campusBadge(_ tint: Color, size: CGFloat) -> some View {
        self.foregroundStyle(tint)
            .frame(width: size, height: size)
            .background(tint.opacity(0.12), in: RoundedRectangle(cornerRadius: size * 0.32))
    }
}

struct CampusMark: View {
    let size: CGFloat
    var body: some View {
        Image("AppIconPreview").resizable().scaledToFit()
            .frame(width: size, height: size)
            .clipShape(RoundedRectangle(cornerRadius: size * 0.235, style: .continuous))
            .shadow(color: Color.campusViolet.opacity(0.2), radius: 16, y: 9)
            .accessibilityHidden(true)
    }
}

struct CampusLaunchView: View {
    @State private var appear = false

    var body: some View {
        ZStack {
            CampusBackdrop()
            RadialGradient(colors: [Color.campusViolet.opacity(0.2), .clear],
                           center: .center, startRadius: 0, endRadius: 290).ignoresSafeArea()
            VStack(spacing: 24) {
                CampusMark(size: 96)
                    .background {
                        ForEach(0..<2, id: \.self) { ring in
                            Circle().stroke(Color.campusViolet, lineWidth: 1.2)
                                .scaleEffect(appear ? 3.4 : 1)
                                .opacity(appear ? 0 : 0.55)
                                .animation(.easeOut(duration: 0.7).delay(Double(ring) * 0.16), value: appear)
                        }
                    }
                    .scaleEffect(appear ? 1 : 0.68)
                    .animation(.spring(duration: 0.62, bounce: 0.24), value: appear)
                Text("TGYou").font(.system(.largeTitle, design: .rounded, weight: .bold))
                    .opacity(appear ? 1 : 0).offset(y: appear ? 0 : 10)
                    .animation(.easeOut(duration: 0.35).delay(0.15), value: appear)
            }
        }
        .onAppear { appear = true }
    }
}
