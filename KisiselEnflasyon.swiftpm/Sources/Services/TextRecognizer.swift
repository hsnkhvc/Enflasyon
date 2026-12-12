import UIKit
import Vision

/// Apple Vision ile cihaz üzerinde metin tanıma. İnternet gerekmez.
enum TextRecognizer {
    static func lines(in image: UIImage) async throws -> [String] {
        guard let cgImage = image.cgImage else { return [] }
        let orientation = CGImagePropertyOrientation(image.imageOrientation)
        return try await Task.detached(priority: .userInitiated) {
            let request = VNRecognizeTextRequest()
            request.recognitionLevel = .accurate
            // Fiş kısaltmaları sözlükte olmadığından otomatik düzeltme zarar verir.
            request.usesLanguageCorrection = false
            if let supported = try? request.supportedRecognitionLanguages(), supported.contains("tr-TR") {
                request.recognitionLanguages = ["tr-TR", "en-US"]
            }
            let handler = VNImageRequestHandler(cgImage: cgImage, orientation: orientation, options: [:])
            try handler.perform([request])
            let boxes = (request.results ?? []).compactMap { obs -> OCRTextBox? in
                guard let text = obs.topCandidates(1).first?.string else { return nil }
                let box = obs.boundingBox
                return OCRTextBox(text: text, minX: box.minX, midY: box.midY, height: box.height)
            }
            return OCRLineGrouper.lines(from: boxes)
        }.value
    }

    static func lines(in images: [UIImage]) async throws -> [String] {
        var all: [String] = []
        for image in images {
            all += try await lines(in: image)
        }
        return all
    }
}

extension CGImagePropertyOrientation {
    init(_ orientation: UIImage.Orientation) {
        switch orientation {
        case .up: self = .up
        case .upMirrored: self = .upMirrored
        case .down: self = .down
        case .downMirrored: self = .downMirrored
        case .left: self = .left
        case .leftMirrored: self = .leftMirrored
        case .right: self = .right
        case .rightMirrored: self = .rightMirrored
        @unknown default: self = .up
        }
    }
}

extension UIImage {
    /// Saklamak için küçültülmüş JPEG.
    func receiptJPEG(maxDimension: CGFloat = 1600) -> Data? {
        let longest = max(size.width, size.height)
        guard longest > maxDimension else { return jpegData(compressionQuality: 0.6) }
        let scale = maxDimension / longest
        let target = CGSize(width: size.width * scale, height: size.height * scale)
        let format = UIGraphicsImageRendererFormat()
        format.scale = 1
        let resized = UIGraphicsImageRenderer(size: target, format: format).image { _ in
            draw(in: CGRect(origin: .zero, size: target))
        }
        return resized.jpegData(compressionQuality: 0.6)
    }
}
