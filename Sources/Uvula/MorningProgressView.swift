import SwiftUI

/// Thin capsule filled up to the run's progress.
struct MorningProgressBar: View {
    let progress: MorningProgress
    let height: CGFloat

    var body: some View {
        GeometryReader { proxy in
            ZStack(alignment: .leading) {
                Capsule().fill(.white.opacity(0.14))
                Capsule()
                    .fill(progress.color)
                    .frame(width: max(height, proxy.size.width * progress.fraction))
            }
        }
        .frame(height: height)
        // The file is rewritten once a second: glide between readings instead of jumping.
        .animation(.linear(duration: 0.9), value: progress.fraction)
        .animation(.easeInOut(duration: 0.3), value: progress.state)
    }
}

/// Collapsed island: the bar along the band under the notch.
struct MorningProgressStrip: View {
    let progress: MorningProgress
    let inset: CGFloat

    var body: some View {
        MorningProgressBar(progress: progress, height: 3)
            .padding(.horizontal, inset)
            .padding(.bottom, 2)
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .bottom)
            .allowsHitTesting(false)
    }
}

/// Expanded island: the run as a process along the bottom — name, step, ETA, percent and the bar.
struct MorningProgressRow: View {
    static let height: CGFloat = 22

    let progress: MorningProgress

    var body: some View {
        VStack(spacing: 5) {
            HStack(spacing: 6) {
                Image(systemName: "newspaper.fill")
                    .foregroundStyle(progress.color)
                Text(tr("Morning News", "Morning News"))
                    .fontWeight(.semibold)
                    .foregroundStyle(.white.opacity(0.9))
                    .fixedSize()
                Text(progress.detail)
                    .foregroundStyle(.white.opacity(0.55))
                    .lineLimit(1)
                    .truncationMode(.tail)
                Spacer(minLength: 8)
                if let eta = progress.etaText {
                    Text(eta)
                        .monospacedDigit()
                        .foregroundStyle(.white.opacity(0.55))
                        .fixedSize()
                }
                Text(progress.percentText)
                    .monospacedDigit()
                    .fontWeight(.semibold)
                    .foregroundStyle(.white.opacity(0.9))
                    .fixedSize()
            }
            .font(.system(size: 11))
            MorningProgressBar(progress: progress, height: 4)
        }
        .frame(height: Self.height)
    }
}
