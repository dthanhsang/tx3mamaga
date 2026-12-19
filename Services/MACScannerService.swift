import Foundation
import UIKit
import Vision
import SwiftUI
import AVFoundation

enum MACScannerService {
    /// Quét ảnh nhãn thiết bị bằng Apple Vision OCR để tự động rút trích địa chỉ MAC
    static func scanMAC(from image: UIImage) async -> String? {
        guard let cgImage = image.cgImage else { return nil }
        return await withCheckedContinuation { continuation in
            let request = VNRecognizeTextRequest { req, _ in
                let observations = req.results as? [VNRecognizedTextObservation] ?? []
                let fullText = observations
                    .compactMap { $0.topCandidates(1).first?.string }
                    .joined(separator: "\n")
                continuation.resume(returning: extractMAC(from: fullText))
            }
            request.recognitionLevel = .accurate
            request.usesLanguageCorrection = false

            let handler = VNImageRequestHandler(cgImage: cgImage, options: [:])
            DispatchQueue.global(qos: .userInitiated).async {
                do {
                    try handler.perform([request])
                } catch {
                    continuation.resume(returning: nil)
                }
            }
        }
    }

    static func extractMAC(from text: String) -> String? {
        let upper = text.uppercased()
        // 1. Dạng có dấu phân cách (AA:BB:CC:DD:EE:FF hoặc AA-BB-CC-DD-EE-FF)
        let delimitedPattern = #"\b(?:[0-9A-F]{2}[:\-]){5}[0-9A-F]{2}\b"#
        if let regex = try? NSRegularExpression(pattern: delimitedPattern) {
            let range = NSRange(upper.startIndex..., in: upper)
            let matches = regex.matches(in: upper, range: range)
            for match in matches {
                if let r = Range(match.range, in: upper) {
                    let normalized = upper[r].replacingOccurrences(of: "-", with: ":")
                    if isValidMAC(normalized) {
                        return normalized
                    }
                }
            }
        }

        // 2. Dạng liền 12 ký tự hex (AABBCCDDEEFF) trên nhãn sản phẩm
        let compactPattern = #"\b([0-9A-F]{12})\b"#
        if let regex = try? NSRegularExpression(pattern: compactPattern) {
            let range = NSRange(upper.startIndex..., in: upper)
            let matches = regex.matches(in: upper, range: range)
            for match in matches {
                if let r = Range(match.range(at: 1), in: upper) {
                    let hex = Array(upper[r])
                    let formatted = stride(from: 0, to: 12, by: 2)
                        .map { String(hex[$0..<$0 + 2]) }
                        .joined(separator: ":")
                    if isValidMAC(formatted) {
                        return formatted
                    }
                }
            }
        }
        return nil
    }

    private static func isValidMAC(_ mac: String) -> Bool {
        mac != "00:00:00:00:00:00" && mac != "FF:FF:FF:FF:FF:FF"
    }
}

// MARK: - Quét MAC & QR trực tiếp (không cần bấm chụp ảnh)

struct LiveMACScannerSheet: View {
    let onDetected: (String) -> Void

    @Environment(\.dismiss) private var dismiss
    @State private var torchOn = false
    @State private var statusText = "Đưa camera vào mã QR hoặc dòng MAC trên nhãn…"
    @State private var detectedMAC: String?
    @State private var permissionDenied = false

    var body: some View {
        ZStack {
            Color.black.ignoresSafeArea()

            if permissionDenied {
                VStack(spacing: 14) {
                    Image(systemName: "camera.fill")
                        .font(.system(size: 40))
                        .foregroundColor(.white.opacity(0.7))
                    Text("Chưa có quyền Camera")
                        .font(.headline)
                        .foregroundColor(.white)
                    Text("Hãy vào Cài đặt iPhone → DTS → bật Camera để quét trực tiếp.")
                        .font(.subheadline)
                        .foregroundColor(.white.opacity(0.75))
                        .multilineTextAlignment(.center)
                        .padding(.horizontal, 28)
                    Button("Đóng") { dismiss() }
                        .font(.headline)
                        .foregroundColor(.white)
                        .padding(.horizontal, 28)
                        .padding(.vertical, 10)
                        .background(Color.blue)
                        .clipShape(Capsule())
                }
            } else {
                LiveMACCameraPreview(
                    torchOn: $torchOn,
                    onPermissionDenied: {
                        DispatchQueue.main.async { permissionDenied = true }
                    },
                    onCandidate: { mac, fromBarcode in
                        guard detectedMAC == nil else { return }
                        detectedMAC = mac
                        statusText = fromBarcode ? "Đã đọc mã QR/vạch: \(mac)" : "Đã nhận diện MAC: \(mac)"
                        let gen = UINotificationFeedbackGenerator()
                        gen.notificationOccurred(.success)
                        DispatchQueue.main.asyncAfter(deadline: .now() + 0.35) {
                            onDetected(mac)
                            dismiss()
                        }
                    }
                )
                .ignoresSafeArea()

                // Khung ngắm + thanh điều khiển
                VStack {
                    HStack {
                        Button {
                            dismiss()
                        } label: {
                            HStack(spacing: 4) {
                                Image(systemName: "xmark")
                                Text("Đóng")
                            }
                            .font(.system(size: 14, weight: .bold))
                            .foregroundColor(.white)
                            .padding(.horizontal, 14)
                            .padding(.vertical, 8)
                            .background(.black.opacity(0.55))
                            .clipShape(Capsule())
                        }

                        Spacer()

                        Button {
                            torchOn.toggle()
                        } label: {
                            HStack(spacing: 4) {
                                Image(systemName: torchOn ? "flashlight.on.fill" : "flashlight.off.fill")
                                Text(torchOn ? "Tắt đèn" : "Đèn pin")
                            }
                            .font(.system(size: 14, weight: .bold))
                            .foregroundColor(torchOn ? .yellow : .white)
                            .padding(.horizontal, 14)
                            .padding(.vertical, 8)
                            .background(.black.opacity(0.55))
                            .clipShape(Capsule())
                        }
                    }
                    .padding(.horizontal, 16)
                    .padding(.top, 16)

                    Spacer()

                    RoundedRectangle(cornerRadius: 18)
                        .stroke(detectedMAC != nil ? Color.green : Color.white.opacity(0.9), lineWidth: 3)
                        .frame(width: 280, height: 150)
                        .overlay(
                            RoundedRectangle(cornerRadius: 18)
                                .fill(detectedMAC != nil ? Color.green.opacity(0.18) : Color.clear)
                        )
                        .shadow(color: (detectedMAC != nil ? Color.green : Color.black).opacity(0.5), radius: 10)

                    Spacer()

                    VStack(spacing: 6) {
                        Text(detectedMAC ?? "Tự động đọc MAC / QR")
                            .font(.system(size: 16, weight: .bold, design: detectedMAC != nil ? .monospaced : .default))
                            .foregroundColor(detectedMAC != nil ? .green : .white)
                        Text(statusText)
                            .font(.system(size: 12.5))
                            .foregroundColor(.white.opacity(0.88))
                            .multilineTextAlignment(.center)
                    }
                    .padding(.horizontal, 18)
                    .padding(.vertical, 12)
                    .background(.black.opacity(0.6))
                    .clipShape(RoundedRectangle(cornerRadius: 16))
                    .padding(.horizontal, 20)
                    .padding(.bottom, 32)
                }
            }
        }
    }
}

private struct LiveMACCameraPreview: UIViewControllerRepresentable {
    @Binding var torchOn: Bool
    let onPermissionDenied: () -> Void
    let onCandidate: (String, Bool) -> Void

    func makeUIViewController(context: Context) -> LiveMACCameraViewController {
        let vc = LiveMACCameraViewController()
        vc.onPermissionDenied = onPermissionDenied
        vc.onCandidate = onCandidate
        return vc
    }

    func updateUIViewController(_ uiViewController: LiveMACCameraViewController, context: Context) {
        uiViewController.setTorch(torchOn)
    }
}

private final class LiveMACCameraViewController: UIViewController, AVCaptureVideoDataOutputSampleBufferDelegate {
    var onPermissionDenied: (() -> Void)?
    var onCandidate: ((String, Bool) -> Void)?

    private let session = AVCaptureSession()
    private let sessionQueue = DispatchQueue(label: "dts.live.mac.camera.session")
    private let visionQueue = DispatchQueue(label: "dts.live.mac.camera.vision")
    private var previewLayer: AVCaptureVideoPreviewLayer?
    private var videoDevice: AVCaptureDevice?
    private var isProcessingFrame = false
    private var lastAnalyzeTime: TimeInterval = 0
    private var lastOCRMatch: String = ""
    private var ocrHitCount: Int = 0
    private var hasDelivered = false

    override func viewDidLoad() {
        super.viewDidLoad()
        view.backgroundColor = .black
        checkPermissionAndConfigure()
    }

    override func viewDidLayoutSubviews() {
        super.viewDidLayoutSubviews()
        previewLayer?.frame = view.bounds
    }

    override func viewWillAppear(_ animated: Bool) {
        super.viewWillAppear(animated)
        sessionQueue.async { [weak self] in
            guard let self, !self.session.isRunning, !self.session.inputs.isEmpty else { return }
            self.session.startRunning()
        }
    }

    override func viewWillDisappear(_ animated: Bool) {
        super.viewWillDisappear(animated)
        setTorch(false)
        sessionQueue.async { [weak self] in
            guard let self, self.session.isRunning else { return }
            self.session.stopRunning()
        }
    }

    func setTorch(_ on: Bool) {
        guard let device = videoDevice, device.hasTorch else { return }
        sessionQueue.async {
            do {
                try device.lockForConfiguration()
                device.torchMode = on ? .on : .off
                device.unlockForConfiguration()
            } catch {}
        }
    }

    private func checkPermissionAndConfigure() {
        switch AVCaptureDevice.authorizationStatus(for: .video) {
        case .authorized:
            configureSession()
        case .notDetermined:
            AVCaptureDevice.requestAccess(for: .video) { [weak self] granted in
                if granted {
                    self?.configureSession()
                } else {
                    self?.onPermissionDenied?()
                }
            }
        default:
            onPermissionDenied?()
        }
    }

    private func configureSession() {
        sessionQueue.async { [weak self] in
            guard let self else { return }
            self.session.beginConfiguration()
            self.session.sessionPreset = .hd1280x720

            guard let device = AVCaptureDevice.default(.builtInWideAngleCamera, for: .video, position: .back),
                  let input = try? AVCaptureDeviceInput(device: device),
                  self.session.canAddInput(input) else {
                self.session.commitConfiguration()
                self.onPermissionDenied?()
                return
            }
            self.videoDevice = device
            self.session.addInput(input)

            // Tự động lấy nét gần để đọc nhãn nhỏ rõ nét
            if device.isFocusModeSupported(.continuousAutoFocus) {
                try? device.lockForConfiguration()
                device.focusMode = .continuousAutoFocus
                if device.isAutoFocusRangeRestrictionSupported {
                    device.autoFocusRangeRestriction = .near
                }
                device.unlockForConfiguration()
            }

            let output = AVCaptureVideoDataOutput()
            output.alwaysDiscardsLateVideoFrames = true
            output.setSampleBufferDelegate(self, queue: self.visionQueue)
            if self.session.canAddOutput(output) {
                self.session.addOutput(output)
            }
            if let conn = output.connection(with: .video), conn.isVideoOrientationSupported {
                conn.videoOrientation = .portrait
            }

            self.session.commitConfiguration()

            DispatchQueue.main.async {
                let layer = AVCaptureVideoPreviewLayer(session: self.session)
                layer.videoGravity = .resizeAspectFill
                layer.frame = self.view.bounds
                self.view.layer.insertSublayer(layer, at: 0)
                self.previewLayer = layer
            }

            self.session.startRunning()
        }
    }

    func captureOutput(_ output: AVCaptureOutput, didOutput sampleBuffer: CMSampleBuffer, from connection: AVCaptureConnection) {
        guard !hasDelivered, !isProcessingFrame else { return }
        let now = CACurrentMediaTime()
        guard now - lastAnalyzeTime >= 0.25 else { return }
        guard let pixelBuffer = CMSampleBufferGetImageBuffer(sampleBuffer) else { return }

        lastAnalyzeTime = now
        isProcessingFrame = true
        defer { isProcessingFrame = false }

        // 1. Ưu tiên đọc mã QR / Barcode trước (nhanh & chính xác tuyệt đối)
        var barcodeMAC: String?
        let barcodeReq = VNDetectBarcodesRequest { req, _ in
            let results = req.results as? [VNBarcodeObservation] ?? []
            for obs in results {
                if let payload = obs.payloadStringValue,
                   let found = MACScannerService.extractMAC(from: payload) {
                    barcodeMAC = found
                    break
                }
            }
        }

        // 2. Đọc chữ OCR trực tiếp trên nhãn thiết bị (không cần chụp)
        var ocrMAC: String?
        let textReq = VNRecognizeTextRequest { req, _ in
            let obs = req.results as? [VNRecognizedTextObservation] ?? []
            let joined = obs.compactMap { $0.topCandidates(1).first?.string }.joined(separator: "\n")
            ocrMAC = MACScannerService.extractMAC(from: joined)
        }
        textReq.recognitionLevel = .accurate
        textReq.usesLanguageCorrection = false

        let handler = VNImageRequestHandler(cvPixelBuffer: pixelBuffer, orientation: .up, options: [:])
        try? handler.perform([barcodeReq, textReq])

        if let found = barcodeMAC {
            hasDelivered = true
            DispatchQueue.main.async { [weak self] in
                self?.onCandidate?(found, true)
            }
            return
        }

        if let found = ocrMAC {
            if found == lastOCRMatch {
                ocrHitCount += 1
            } else {
                lastOCRMatch = found
                ocrHitCount = 1
            }
            if ocrHitCount >= 2 {
                hasDelivered = true
                DispatchQueue.main.async { [weak self] in
                    self?.onCandidate?(found, false)
                }
            }
        }
    }
}

struct ImagePickerSheet: UIViewControllerRepresentable {
    let sourceType: UIImagePickerController.SourceType
    let onPicked: (UIImage) -> Void

    @Environment(\.dismiss) private var dismiss

    func makeCoordinator() -> Coordinator {
        Coordinator(self)
    }

    func makeUIViewController(context: Context) -> UIImagePickerController {
        let picker = UIImagePickerController()
        picker.sourceType = UIImagePickerController.isSourceTypeAvailable(sourceType) ? sourceType : .photoLibrary
        picker.delegate = context.coordinator
        return picker
    }

    func updateUIViewController(_ uiViewController: UIImagePickerController, context: Context) {}

    final class Coordinator: NSObject, UINavigationControllerDelegate, UIImagePickerControllerDelegate {
        let parent: ImagePickerSheet

        init(_ parent: ImagePickerSheet) {
            self.parent = parent
        }

        func imagePickerController(_ picker: UIImagePickerController, didFinishPickingMediaWithInfo info: [UIImagePickerController.InfoKey: Any]) {
            if let image = info[.originalImage] as? UIImage {
                parent.onPicked(image)
            }
            parent.dismiss()
        }

        func imagePickerControllerDidCancel(_ picker: UIImagePickerController) {
            parent.dismiss()
        }
    }
}
