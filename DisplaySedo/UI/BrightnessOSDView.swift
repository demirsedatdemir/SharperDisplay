import SwiftUI

struct BrightnessOSDView: View {
    let level: Double
    let displayName: String

    static let size = CGSize(width: 296, height: 72)
    private let ticks = 16
    private let trackHeight: CGFloat = 6
    private let cornerRadius: CGFloat = 18

    var body: some View {
        VStack(alignment: .leading, spacing: 11) {
            Text(displayName)
                .font(.system(size: 12, weight: .medium))
                .foregroundStyle(.primary)
                .lineLimit(1)
            HStack(spacing: 10) {
                Image(systemName: "sun.min.fill")
                    .font(.system(size: 12))
                    .foregroundStyle(.primary)
                    .frame(width: 16)
                track
                Image(systemName: "sun.max.fill")
                    .font(.system(size: 16))
                    .foregroundStyle(.primary)
                    .frame(width: 20)
            }
        }
        .padding(.horizontal, 16)
        .padding(.vertical, 13)
        .frame(width: Self.size.width, height: Self.size.height, alignment: .leading)
        .background(.regularMaterial, in: RoundedRectangle(cornerRadius: cornerRadius, style: .continuous))
        .overlay(
            RoundedRectangle(cornerRadius: cornerRadius, style: .continuous)
                .strokeBorder(Color.primary.opacity(0.09), lineWidth: 0.5)
        )
    }

    private var track: some View {
        GeometryReader { proxy in
            ZStack(alignment: .leading) {
                Capsule()
                    .fill(Color.primary.opacity(0.16))
                HStack(spacing: 0) {
                    ForEach(0..<ticks, id: \.self) { _ in
                        Circle()
                            .fill(Color.primary.opacity(0.32))
                            .frame(width: 1.5, height: 1.5)
                            .frame(maxWidth: .infinity)
                    }
                }
                Capsule()
                    .fill(Color.primary)
                    .frame(width: max(trackHeight, proxy.size.width * clampedLevel))
            }
        }
        .frame(height: trackHeight)
    }

    private var clampedLevel: Double {
        min(max(level, 0), 1)
    }
}
