import SwiftUI

struct BrightnessOSDView: View {
    let level: Double
    let displayName: String
    var drawsBackground = false

    static let size = CGSize(width: 282, height: 67)
    static let cornerRadius: CGFloat = 24
    private let ticks = 16
    private let trackHeight: CGFloat = 4

    var body: some View {
        VStack(alignment: .leading, spacing: 13) {
            Text(displayName)
                .font(.system(size: 13, weight: .medium))
                .foregroundStyle(label)
                .lineLimit(1)
            HStack(spacing: 10) {
                Image(systemName: "sun.min.fill")
                    .font(.system(size: 14))
                    .foregroundStyle(label)
                    .frame(width: 16)
                track
                Image(systemName: "sun.max.fill")
                    .font(.system(size: 17))
                    .foregroundStyle(label)
                    .frame(width: 21)
            }
        }
        .padding(.horizontal, 16)
        .padding(.vertical, 15)
        .frame(width: Self.size.width, height: Self.size.height, alignment: .leading)
        .background {
            if drawsBackground {
                RoundedRectangle(cornerRadius: Self.cornerRadius, style: .continuous)
                    .fill(.regularMaterial)
            }
        }
    }

    private var track: some View {
        VStack(spacing: 1.5) {
            GeometryReader { proxy in
                ZStack(alignment: .leading) {
                    Capsule()
                        .fill(label.opacity(0.22))
                    Capsule()
                        .fill(label)
                        .frame(width: max(trackHeight, proxy.size.width * clampedLevel))
                }
            }
            .frame(height: trackHeight)
            HStack(spacing: 0) {
                ForEach(0..<ticks, id: \.self) { _ in
                    Circle()
                        .fill(label.opacity(0.45))
                        .frame(width: 1.5, height: 1.5)
                        .frame(maxWidth: .infinity)
                }
            }
            .frame(height: 1.5)
        }
    }

    private var label: Color {
        Color(nsColor: .labelColor)
    }

    private var clampedLevel: Double {
        min(max(level, 0), 1)
    }
}
