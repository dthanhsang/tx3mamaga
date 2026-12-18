import SwiftUI
import UIKit
import AVFoundation

struct RemoteScreenView: View {
    let box: AndroidBox
    let onExit: () -> Void

    @StateObject private var stream = ScreenStreamService()
    @State private var showControls = true
    @State private var isLandscape = false
    @State private var showTextPrompt = false
    @State private var textInput = ""

    var body: some View {
        ZStack {
            Color.black.ignoresSafeArea()

            LiveVideoSurface(
                displayLayer: stream.displayLayer,
                onTap: { normalized in
                    stream.sendTap(normalized: normalized)
                },
                onSwipe: { start, end in
                    stream.sendSwipe(from: start, to: end)
                }
            )
            .ignoresSafeArea()

            if !stream.hasVideoFrame && stream.errorMessage == nil {
                VStack(spacing: 10) {
                    ProgressView()
                        .tint(.white)
                        .scaleEffect(1.25)
                    Text(stream.statusMessage)
                        .font(.system(size: 14, weight: .semibold))
                        .foregroundColor(.white)
                    if !stream.diagnosticText.isEmpty {
                        Text(stream.diagnosticText)
                            .font(.system(size: 11, design: .monospaced))
                            .foregroundColor(.green)
                            .multilineTextAlignment(.center)
                    }
                    Text("Xoay ngang điện thoại để điều khiển toàn màn hình")
                        .font(.system(size: 12))
                        .foregroundColor(.white.opacity(0.75))
                }
                .padding(20)
                .background(Color.black.opacity(0.75))
                .clipShape(RoundedRectangle(cornerRadius: 14))
                .padding(.horizontal, 20)
            }

            if let error = stream.errorMessage {
                VStack(spacing: 10) {
                    Image(systemName: "exclamationmark.triangle.fill")
                        .font(.system(size: 28))
                        .foregroundColor(.orange)
                    Text("Không phát được màn hình")
                        .font(.system(size: 15, weight: .bold))
                        .foregroundColor(.white)
                    Text(error)
                        .font(.system(size: 12))
                        .foregroundColor(.white.opacity(0.8))
                        .multilineTextAlignment(.center)
                    HStack(spacing: 10) {
                        Button("Thử lại") {
                            stream.start(box: box)
                        }
                        .font(.system(size: 13, weight: .bold))
                        .foregroundColor(.white)
                        .padding(.horizontal, 16)
                        .padding(.vertical, 8)
                        .background(Color(red: 0.094, green: 0.467, blue: 0.949))
                        .clipShape(Capsule())

                        Button("Thoát về ADB") {
                            exitToADB()
                        }
                        .font(.system(size: 13, weight: .bold))
                        .foregroundColor(.white)
                        .padding(.horizontal, 16)
                        .padding(.vertical, 8)
                        .background(Color(red: 0.980, green: 0.220, blue: 0.243))
                        .clipShape(Capsule())
                    }
                }
                .padding(20)
                .background(Color.black.opacity(0.85))
                .clipShape(RoundedRectangle(cornerRadius: 16))
                .padding(.horizontal, 24)
            }

            // Thanh điều khiển nổi (luôn có nút Thoát về ADB rõ ràng)
            VStack {
                topBar
                Spacer()
                if showControls {
                    bottomControlPill
                }
            }
            .padding(.horizontal, 14)
            .padding(.vertical, 10)
        }
        .statusBarHidden(true)
        .onAppear {
            stream.start(box: box)
        }
        .onDisappear {
            stream.stop()
            setOrientation(.portrait)
        }
        .alert("Gõ chữ vào Box", isPresented: $showTextPrompt) {
            TextField("Nhập văn bản cần gửi…", text: $textInput)
            Button("Hủy", role: .cancel) { textInput = "" }
            Button("Gửi") {
                stream.sendText(textInput)
                textInput = ""
            }
        }
    }

    private var topBar: some View {
        HStack(spacing: 8) {
            Button {
                exitToADB()
            } label: {
                HStack(spacing: 5) {
                    Image(systemName: "chevron.left")
                        .font(.system(size: 12, weight: .bold))
                    Text("Thoát về ADB")
                        .font(.system(size: 12, weight: .bold))
                }
                .foregroundColor(.white)
                .padding(.horizontal, 12)
                .padding(.vertical, 7)
                .background(Color(red: 0.980, green: 0.220, blue: 0.243).opacity(0.92))
                .clipShape(Capsule())
            }

            if stream.isStreaming {
                let fpsColor: Color = stream.fps >= 40 ? .green : (stream.fps >= 20 ? .orange : .red)
                HStack(spacing: 5) {
                    Circle()
                        .fill(fpsColor)
                        .frame(width: 7, height: 7)
                    Text("\(stream.fps) FPS")
                        .font(.system(size: 11, weight: .bold, design: .monospaced))
                        .foregroundColor(fpsColor)
                        .lineLimit(1)
                }
                .padding(.horizontal, 9)
                .padding(.vertical, 6)
                .background(Color.black.opacity(0.65))
                .clipShape(Capsule())

                Menu {
                    ForEach(ScrcpyQualityPreset.allCases) { preset in
                        Button {
                            stream.switchQuality(preset, box: box)
                        } label: {
                            HStack {
                                Text(preset.rawValue)
                                if stream.quality == preset {
                                    Image(systemName: "checkmark")
                                }
                            }
                        }
                    }
                } label: {
                    Text(stream.quality.rawValue)
                        .font(.system(size: 11, weight: .bold))
                        .foregroundColor(.white)
                        .padding(.horizontal, 9)
                        .padding(.vertical, 6)
                        .background(Color.black.opacity(0.65))
                        .clipShape(Capsule())
                }
            }

            Spacer()

            Button {
                isLandscape.toggle()
                setOrientation(isLandscape ? .landscapeRight : .portrait)
            } label: {
                Image(systemName: isLandscape ? "rectangle.portrait.rotate" : "rectangle.landscape.rotate")
                    .font(.system(size: 14, weight: .bold))
                    .foregroundColor(.white)
                    .padding(8)
                    .background(Color.black.opacity(0.6))
                    .clipShape(Circle())
            }

            Button {
                withAnimation(.easeOut(duration: 0.16)) { showControls.toggle() }
            } label: {
                Image(systemName: showControls ? "eye.slash.fill" : "slider.horizontal.3")
                    .font(.system(size: 13, weight: .bold))
                    .foregroundColor(.white)
                    .padding(8)
                    .background(Color.black.opacity(0.6))
                    .clipShape(Circle())
            }
        }
    }

    private var bottomControlPill: some View {
        HStack(spacing: 8) {
            navBtn("arrow.uturn.backward", label: "Back") { stream.sendKey(4) }
            navBtn("house.fill", label: "Home") { stream.sendKey(3) }
            navBtn("square.on.square", label: "Đa nhiệm") { stream.sendKey(187) }
            navBtn("speaker.minus.fill", label: "Vol-") { stream.sendKey(25) }
            navBtn("speaker.plus.fill", label: "Vol+") { stream.sendKey(24) }
            navBtn("speaker.slash.fill", label: "Mute") { stream.sendKey(164) }
            navBtn("keyboard", label: "Gõ chữ") { showTextPrompt = true }
        }
        .padding(.horizontal, 10)
        .padding(.vertical, 7)
        .background(Color.black.opacity(0.68))
        .clipShape(Capsule())
    }

    private func navBtn(_ icon: String, label: String, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            VStack(spacing: 2) {
                Image(systemName: icon)
                    .font(.system(size: 14, weight: .semibold))
                Text(label)
                    .font(.system(size: 9, weight: .medium))
            }
            .foregroundColor(.white)
            .frame(minWidth: 38)
            .padding(.vertical, 2)
        }
    }

    private func exitToADB() {
        stream.stop()
        setOrientation(.portrait)
        onExit()
    }

    private func setOrientation(_ mask: UIInterfaceOrientationMask) {
        guard let scene = UIApplication.shared.connectedScenes.first as? UIWindowScene else { return }
        if #available(iOS 16.0, *) {
            scene.requestGeometryUpdate(.iOS(interfaceOrientations: mask)) { _ in }
        }
    }
}

private struct LiveVideoSurface: UIViewRepresentable {
    let displayLayer: AVSampleBufferDisplayLayer
    let onTap: (CGPoint) -> Void
    let onSwipe: (CGPoint, CGPoint) -> Void

    func makeCoordinator() -> Coordinator {
        Coordinator(onTap: onTap, onSwipe: onSwipe)
    }

    func makeUIView(context: Context) -> VideoContainerView {
        let view = VideoContainerView(displayLayer: displayLayer)
        let tap = UITapGestureRecognizer(target: context.coordinator, action: #selector(Coordinator.handleTap(_:)))
        let pan = UIPanGestureRecognizer(target: context.coordinator, action: #selector(Coordinator.handlePan(_:)))
        view.addGestureRecognizer(tap)
        view.addGestureRecognizer(pan)
        return view
    }

    func updateUIView(_ uiView: VideoContainerView, context: Context) {
        context.coordinator.onTap = onTap
        context.coordinator.onSwipe = onSwipe
    }

    final class VideoContainerView: UIView {
        let videoLayer: AVSampleBufferDisplayLayer

        init(displayLayer: AVSampleBufferDisplayLayer) {
            self.videoLayer = displayLayer
            super.init(frame: .zero)
            backgroundColor = .black
            layer.addSublayer(displayLayer)
        }

        required init?(coder: NSCoder) {
            fatalError("init(coder:) has not been implemented")
        }

        override func layoutSubviews() {
            super.layoutSubviews()
            videoLayer.frame = bounds
        }
    }

    final class Coordinator: NSObject {
        var onTap: (CGPoint) -> Void
        var onSwipe: (CGPoint, CGPoint) -> Void
        private var panStart: CGPoint?

        init(onTap: @escaping (CGPoint) -> Void, onSwipe: @escaping (CGPoint, CGPoint) -> Void) {
            self.onTap = onTap
            self.onSwipe = onSwipe
        }

        @objc func handleTap(_ gesture: UITapGestureRecognizer) {
            guard let view = gesture.view, view.bounds.width > 0, view.bounds.height > 0 else { return }
            let loc = gesture.location(in: view)
            let norm = CGPoint(
                x: max(0, min(1, loc.x / view.bounds.width)),
                y: max(0, min(1, loc.y / view.bounds.height))
            )
            onTap(norm)
        }

        @objc func handlePan(_ gesture: UIPanGestureRecognizer) {
            guard let view = gesture.view, view.bounds.width > 0, view.bounds.height > 0 else { return }
            let loc = gesture.location(in: view)
            let norm = CGPoint(
                x: max(0, min(1, loc.x / view.bounds.width)),
                y: max(0, min(1, loc.y / view.bounds.height))
            )
            switch gesture.state {
            case .began:
                panStart = norm
            case .ended:
                if let start = panStart {
                    let dx = abs(norm.x - start.x)
                    let dy = abs(norm.y - start.y)
                    if dx > 0.02 || dy > 0.02 {
                        onSwipe(start, norm)
                    } else {
                        onTap(norm)
                    }
                }
                panStart = nil
            default:
                break
            }
        }
    }
}
