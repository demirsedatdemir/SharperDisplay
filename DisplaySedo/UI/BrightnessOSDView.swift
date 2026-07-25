import SwiftUI

struct BrightnessOSDView: View {
    let level: Double
    private let segments = 16

    private var filled: Int {
        Int((min(max(level, 0), 1) * Double(segments)).rounded())
    }

    var body: some View {
        VStack(spacing: 22) {
            Image(systemName: "sun.max.fill")
                .font(.system(size: 62, weight: .regular))
                .foregroundStyle(.primary)
            HStack(spacing: 3) {
                ForEach(0..<segments, id: \.self) { index in
                    RoundedRectangle(cornerRadius: 1.5)
                        .fill(index < filled ? Color.primary : Color.primary.opacity(0.22))
                        .frame(width: 8, height: 7)
                }
            }
        }
        .padding(26)
        .frame(width: 200, height: 200)
        .background(.ultraThickMaterial, in: RoundedRectangle(cornerRadius: 22, style: .continuous))
    }
}
