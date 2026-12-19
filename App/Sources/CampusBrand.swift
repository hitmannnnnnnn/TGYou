import SwiftUI

extension Color {
    static let campusViolet = Color(uiColor: UIColor { traits in
        traits.userInterfaceStyle == .dark
            ? UIColor(red: 0.73, green: 0.60, blue: 1, alpha: 1)
            : UIColor(red: 0.41, green: 0.19, blue: 0.81, alpha: 1)
    })
    static let campusButton = LinearGradient(
        colors: [Color(red: 0.47, green: 0.22, blue: 0.84), Color(red: 0.32, green: 0.15, blue: 0.72)],
        startPoint: .topLeading, endPoint: .bottomTrailing)
}

struct CampusMark: View {
    let size: CGFloat
    var body: some View {
        Image("AppIconPreview").resizable().scaledToFit()
            .frame(width: size, height: size)
            .clipShape(RoundedRectangle(cornerRadius: size * 0.235, style: .continuous))
            .shadow(color: .purple.opacity(0.25), radius: 16, y: 9)
            .accessibilityHidden(true)
    }
}

struct CampusLaunchView: View {
    @State private var appear = false

    var body: some View {
        ZStack {
            Color(uiColor: .systemBackground).ignoresSafeArea()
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
