import SwiftUI

struct HomeView: View {
    @State private var animate = false
    @State private var navLive = false
    @State private var navHistory = false

    var body: some View {
        NavigationStack {
            ZStack {
                AnimatedGradientBackground()

                VStack(spacing: 28) {
                    VStack(spacing: 6) {
                        Text("Padel Tracker")
                            .font(.system(size: 34, weight: .bold, design: .rounded))
                            .foregroundStyle(.white)
                            .shadow(radius: 12)
                        Text("Detect • Track • Analyze")
                            .font(.callout)
                            .foregroundStyle(.white.opacity(0.85))
                    }
                    .padding(.top, 28)

                    Spacer()

                    // Live tracking
                    NavigationLink(value: Route.live) {
                        GlassButton(title: "Live Tracking", systemImage: "bolt.fill")
                    }

                    // History (for now this goes to the same results view with dummy data)
                    NavigationLink(value: Route.history) {
                        GlassButton(title: "Tracking History", systemImage: "clock.arrow.circlepath")
                    }

                    Spacer()
                }
                .padding(.horizontal, 24)
            }
            .navigationDestination(for: Route.self) { route in
                switch route {
                case .live: LiveTrackingView()
                case .history:
                    TrackingResultsView(summary: .dummy) // open dummy for now
                }
            }
        }
    }

    enum Route: Hashable { case live, history }
}

struct GlassButton: View {
    let title: String
    let systemImage: String
    var body: some View {
        HStack(spacing: 12) {
            Image(systemName: systemImage)
                .font(.system(size: 20, weight: .semibold))
            Text(title)
                .font(.headline)
        }
        .foregroundStyle(.white)
        .padding(.vertical, 16)
        .frame(maxWidth: .infinity)
        .background(.ultraThinMaterial, in: RoundedRectangle(cornerRadius: 20, style: .continuous))
        .overlay {
            RoundedRectangle(cornerRadius: 20).stroke(.white.opacity(0.25), lineWidth: 1)
        }
        .shadow(color: .black.opacity(0.25), radius: 20, y: 10)
    }
}

/// Soft animated gradient background
struct AnimatedGradientBackground: View {
    var body: some View {
        TimelineView(.animation) { timeline in
            let t = timeline.date.timeIntervalSinceReferenceDate

            Canvas { ctx, size in
                let colors: [Color] = [.blue, .cyan, .teal, .indigo, .mint]
                for i in 0..<5 {
                    let px = size.width  * (0.5 + 0.45 * cos(t + Double(i)))
                    let py = size.height * (0.5 + 0.45 * sin(t * 0.9 + Double(i) * 1.4))
                    let circle = Path(ellipseIn: CGRect(x: px-200, y: py-200, width: 400, height: 400))
                    ctx.fill(circle, with: .radialGradient(
                        .init(colors: [colors[i].opacity(0.9), .clear]),
                        center: CGPoint(x: px, y: py),
                        startRadius: 10,
                        endRadius: 260
                    ))
                }
            }
            .ignoresSafeArea()
            .background(Color.black)
        }
    }
}
