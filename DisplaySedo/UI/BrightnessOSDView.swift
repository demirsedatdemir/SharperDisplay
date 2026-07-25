import SwiftUI

struct BrightnessOSDView: View {
    let level: Double
    let displayName: String

    private let ticks = 16
    private let trackHeight: CGFloat = 6

    var body: some View {
        VStack(alignment: .leading, spacing: 7) {
            Text(displayName)
                .font(.system(size: 11, weight: .medium))
                .foregroundStyle(.primary)
                .lineLimit(1)
            HStack(spacing: 9) {
                Image(systemName: "sun.min.fill")
                    .font(.system(size: 11))
                    .foregroundStyle(.primary)
                track
                Image(systemName: "sun.max.fill")
                    .font(.system(size: 14))
                    .foregroundStyle(.primary)
            }
        }
        .padding(.horizontal, 16)
        .padding(.vertical, 12)
        .frame(width: 280, height: 62, alignment: .leading)
        .background(.ultraThinMaterial, in: RoundedRectangle(cornerRadius: 17, style: .continuous))
    }

    private var track: some View {
        GeometryReader { proxy in
            ZStack(alignment: .leading) {
                Capsule()
                    .fill(Color.primary.opacity(0.18))
                    .frame(height: trackHeight)
                HStack(spacing: 0) {
                    ForEach(0..<ticks, id: \.self) { _ in
                        Circle()
                            .fill(Color.primary.opacity(0.35))
                            .frame(width: 1.5, height: 1.5)
                            .frame(maxWidth: .infinity)
                    }
                }
                Capsule()
                    .fill(Color.primary)
                    .frame(width: max(trackHeight, proxy.size.width * clampedLevel), height: trackHeight)
            }
            .frame(height: proxy.size.height, alignment: .center)
        }
        .frame(height: trackHeight)
    }

    private var clampedLevel: Double {
        min(max(level, 0), 1)
    }
}
