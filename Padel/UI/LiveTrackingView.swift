import SwiftUI
import AVFoundation

/// Live camera screen with a glassy control overlay.
/// - Shows: camera preview, tracking status pill, live touch counter, quick actions, and a primary Stop button.
/// - Notes:
///   • The `touches` counter is a placeholder. Wire it to your TrackingSessionManager events (e.g. .hit).
///   • The tracking status pill animates when tracking is running.
///   • Back button now opens the save/exit confirmation (kept from previous step).
struct LiveTrackingView: View {
    @Environment(\.dismiss) private var dismiss

    // MARK: - UI State
    @State private var showResults = false
    @State private var showExitConfirm = false
    @State private var isSaving = false

    // MARK: - Session Data (dummy for now)
    @State private var summary = TrackingSummary.dummy

    // MARK: - Live telemetry (hook to your model)
    @State private var isTracking = true        // toggle this from your pipeline start/stop
    @State private var touches: Int = 0         // increment from your model on each "ball touch" event

    // Simple pulse animation for the status dot
    @State private var pulse = false

    var body: some View {
        ZStack {
            // 1) Camera preview (real device) / simulator stub
            CameraView().ignoresSafeArea()

            // 2) Top bar: Back on the left, Status Pill on the right
            HStack {
                // ---- Back (with confirmation on tap) ----
                Button { showExitConfirm = true } label: {
                    Circle()
                        .fill(.ultraThinMaterial)
                        .frame(width: 40, height: 40)
                        .overlay(Image(systemName: "chevron.backward")
                            .font(.headline)
                            .foregroundStyle(.white))
                        .overlay(Circle().stroke(.white.opacity(0.25), lineWidth: 1))
                        .shadow(color: .black.opacity(0.25), radius: 10, y: 6)
                }
                .padding(.leading)

                Spacer()

                // ---- Tracking status pill (glassy, animated) ----
                TrackingStatusPill(isTracking: isTracking, pulse: $pulse)
                    .padding(.trailing)
            }
            .padding(.top, 12)
            .ignoresSafeArea(edges: .top)

            // 3) Floating live counter (glassy card). Place it top-left for quick glance.
            VStack {
                HStack {
                    LiveCounterCard(title: "Touches", value: touches)
                        .padding(.leading, 12)
                        .padding(.top, 60)
                    Spacer()
                }
                Spacer()
            }

            // 4) Bottom control rail (glassy actions + primary CTA)
            VStack {
                Spacer()
                HStack(spacing: 14) {
                    // ---- Quick Action: LOCK ----
                    // Intended to lock tracking target or camera focus/exposure.
                    GlassIconButton(system: "lock.circle", accessibility: "Lock tracking") {
                        // TODO: implement lock. Example:
                        // NotificationCenter.default.post(name: .lockTracking, object: nil)
                    }

                    // ---- Quick Action: REACQUIRE ----
                    // Forces an immediate detector pass to re-acquire the ball.
                    GlassIconButton(system: "scope", accessibility: "Reacquire ball") {
                        // TODO: implement force detect. Example:
                        // NotificationCenter.default.post(name: .forceDetect, object: nil)
                    }

                    Spacer()

                    // Hidden navigation to Results (activated programmatically)
                    NavigationLink(isActive: $showResults) {
                        TrackingResultsView(summary: summary)
                    } label: { EmptyView() }

                    // ---- Primary CTA: Stop & View Results ----
                    Button {
                        // 1) Stop camera/tracking
                        NotificationCenter.default.post(name: .cameraToggle, object: false)
                        isTracking = false

                        // 2) TODO: obtain real summary from your manager before routing
                        // summary = await trackingManager.snapshotSummary()

                        // 3) Go to results
                        showResults = true
                    } label: {
                        HStack(spacing: 10) {
                            Image(systemName: "camera.fill")
                            Text("Stop & View Results").fontWeight(.semibold)
                        }
                        .foregroundStyle(.white)
                        .padding(.vertical, 16)
                        .padding(.horizontal, 18)
                        .background(.ultraThinMaterial, in: RoundedRectangle(cornerRadius: 18, style: .continuous))
                        .overlay(RoundedRectangle(cornerRadius: 18).stroke(.white.opacity(0.25), lineWidth: 1))
                        .shadow(color: .black.opacity(0.25), radius: 20, y: 10)
                    }
                    .disabled(isSaving)
                }
                .padding(.horizontal, 20)
                .padding(.bottom, 26)
            }
        }
        // Start/stop tracking lifecycle hooks
        .onAppear {
            NotificationCenter.default.post(name: .cameraToggle, object: true)
        }
        .onDisappear {
            NotificationCenter.default.post(name: .cameraToggle, object: false)
        }
        .onReceive(NotificationCenter.default.publisher(for: .ballTouch).receive(on: RunLoop.main)) { _ in
            // next tick avoids “Modifying state during view update”
            DispatchQueue.main.async { touches += 1 }
        }

        // Professional confirmation when leaving with Back
        .confirmationDialog("Leave Live Tracking?",
                            isPresented: $showExitConfirm,
                            titleVisibility: .visible) {
            Button("Save & Exit") {
                Task { await saveAndExit() }
            }
            Button("Exit Without Saving", role: .destructive) {
                NotificationCenter.default.post(name: .cameraToggle, object: false)
                dismiss()
            }
            Button("Cancel", role: .cancel) { }
        } message: {
            Text("Do you want to save this session’s tracking results before exiting?")
        }
    }

    // MARK: - Save flow (stub)
    private func saveAndExit() async {
        guard !isSaving else { return }
        isSaving = true
        NotificationCenter.default.post(name: .cameraToggle, object: false)

        // TODO:
        // 1) summary = await trackingManager.snapshotSummary()
        // 2) try? await sessionRepository.save(summary)

        dismiss()
        isSaving = false
    }
}

//
// MARK: - Subviews (glassy, reusable)
//

/// Glassy tracking status badge shown on the top-right.
/// Shows a pulsing green dot when tracking; gray when paused.
private struct TrackingStatusPill: View {
    let isTracking: Bool
    @Binding var pulse: Bool

    var body: some View {
        HStack(spacing: 8) {
            ZStack {
                Circle()
                    .fill((isTracking ? Color.green : Color.gray).opacity(0.28))
                    .frame(width: 18, height: 18)
                    .scaleEffect(isTracking && pulse ? 1.15 : 0.95)  // subtle pulse

                Circle()
                    .fill(isTracking ? Color.green : Color.gray)
                    .frame(width: 10, height: 10)
            }
            Text(isTracking ? "Tracking…" : "Paused")
                .font(.subheadline.weight(.semibold))
        }
        .foregroundStyle(.white)
        .padding(.vertical, 8)
        .padding(.horizontal, 12)
        .background(.ultraThinMaterial, in: Capsule())
        .overlay(Capsule().stroke(.white.opacity(0.25), lineWidth: 1))
        .shadow(color: .black.opacity(0.25), radius: 10, y: 6)
        .accessibilityElement(children: .combine)
        .accessibilityLabel(isTracking ? "Tracking is active" : "Tracking is paused")
    }
}

/// Small glassy round icon button used for quick actions (Lock / Reacquire).
private struct GlassIconButton: View {
    let system: String
    let accessibility: String
    var action: () -> Void

    var body: some View {
        Button(action: action) {
            Circle()
                .fill(.ultraThinMaterial)
                .frame(width: 56, height: 56)
                .overlay(Image(systemName: system)
                    .font(.system(size: 22, weight: .semibold))
                    .foregroundStyle(.white))
                .overlay(Circle().stroke(.white.opacity(0.25), lineWidth: 1))
                .shadow(color: .black.opacity(0.25), radius: 12, y: 8)
        }
        .accessibilityLabel(accessibility)
    }
}

/// Compact glass card for a single metric (e.g., touches).
private struct LiveCounterCard: View {
    let title: String
    let value: Int

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            Text(title.uppercased())
                .font(.caption2.weight(.semibold))
                .foregroundStyle(.white.opacity(0.8))
            Text("\(value)")
                .font(.system(size: 28, weight: .bold, design: .rounded))
                .foregroundStyle(.white)
        }
        .padding(14)
        .background(.ultraThinMaterial, in: RoundedRectangle(cornerRadius: 14, style: .continuous))
        .overlay(RoundedRectangle(cornerRadius: 14).stroke(.white.opacity(0.25), lineWidth: 1))
        .shadow(color: .black.opacity(0.25), radius: 12, y: 8)
    }
}
