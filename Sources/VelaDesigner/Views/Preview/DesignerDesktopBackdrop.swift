import SwiftUI

struct DesignerDesktopBackdrop: View {
    var body: some View {
        ZStack {
            LinearGradient(
                colors: [
                    Color(red: 0.12, green: 0.15, blue: 0.23),
                    Color(red: 0.055, green: 0.065, blue: 0.105),
                ],
                startPoint: .topLeading,
                endPoint: .bottomTrailing
            )
            Circle()
                .fill(Color.blue.opacity(0.18))
                .frame(width: 360, height: 360)
                .blur(radius: 90)
                .offset(x: -160, y: -190)
            Circle()
                .fill(Color.purple.opacity(0.13))
                .frame(width: 420, height: 420)
                .blur(radius: 110)
                .offset(x: 220, y: 170)
            VStack(alignment: .leading, spacing: 12) {
                RoundedRectangle(cornerRadius: 6).fill(Color.white.opacity(0.055)).frame(width: 180, height: 11)
                RoundedRectangle(cornerRadius: 5).fill(Color.white.opacity(0.035)).frame(width: 240, height: 8)
                RoundedRectangle(cornerRadius: 5).fill(Color.white.opacity(0.035)).frame(width: 205, height: 8)
            }
            .offset(x: -180, y: -150)
            VStack(spacing: 7) {
                ForEach(0..<3, id: \.self) { _ in
                    RoundedRectangle(cornerRadius: 7)
                        .stroke(Color.white.opacity(0.045), lineWidth: 1)
                        .frame(width: 250, height: 42)
                }
            }
            .offset(x: 170, y: 130)
        }
    }
}
