//import SwiftUI
//
//struct ContentView: View {
//    @State private var isRunning = true    // auto-start; toggle with button
//
//    var body: some View {
//        ZStack {
//            CameraView()
//                .ignoresSafeArea()
//
//            // Glassy control bar
//            VStack {
//                Spacer()
//                HStack {
//                    Spacer()
//                    Button {
//                        isRunning.toggle()
//                        NotificationCenter.default.post(
//                            name: .cameraToggle,
//                            object: isRunning
//                        )
//                    } label: {
//                        Image(systemName: isRunning ? "camera.fill" : "camera.slash")
//                            .font(.system(size: 22, weight: .semibold))
//                            .padding(16)
//                            .background(.ultraThinMaterial, in: RoundedRectangle(cornerRadius: 18, style: .continuous))
//                    }
//                    .padding(.bottom, 24)
//                    .padding(.trailing, 20)
//                }
//            }
//        }
//    }
//}
//
