import SwiftUI

struct TrackingResultsView: View {
    let summary: TrackingSummary

    var body: some View {
        ZStack {
            AnimatedGradientBackground()

            ScrollView {
                VStack(spacing: 18) {
                    Text("Session Results")
                        .font(.title2.bold())
                        .foregroundStyle(.white)
                        .padding(.top, 12)

                    StatCard(title: "Ball touches", value: "\(summary.touches)")
                    StatCard(title: "Average speed", value: "\(summary.avgSpeed) km/h")
                    StatCard(title: "Max speed", value: "\(summary.maxSpeed) km/h")
                    StatCard(title: "Bounces detected", value: "\(summary.bounces)")
                    StatCard(title: "Rallies", value: "\(summary.rallies)")

                    Spacer(minLength: 24)
                }
                .padding(20)
            }
        }
        .navigationBarTitleDisplayMode(.inline)
    }
}

struct StatCard: View {
    let title: String
    let value: String

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            Text(title).font(.subheadline).foregroundStyle(.white.opacity(0.8))
            Text(value).font(.system(size: 28, weight: .bold, design: .rounded)).foregroundStyle(.white)
        }
        .padding(18)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(.ultraThinMaterial, in: RoundedRectangle(cornerRadius: 18, style: .continuous))
        .overlay(RoundedRectangle(cornerRadius: 18).stroke(.white.opacity(0.25), lineWidth: 1))
        .shadow(color: .black.opacity(0.25), radius: 20, y: 10)
    }
}

struct TrackingSummary: Hashable {
    var touches: Int
    var avgSpeed: Int
    var maxSpeed: Int
    var bounces: Int
    var rallies: Int

    static let dummy = TrackingSummary(touches: 128, avgSpeed: 74, maxSpeed: 118, bounces: 36, rallies: 12)
}
