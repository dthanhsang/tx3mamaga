import Foundation
import UIKit
import Vision
import SwiftUI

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
