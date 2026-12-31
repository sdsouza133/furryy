import AppKit
import CoreImage
import Vision

/// Turns a photo into a pet sticker: finds the subject, removes the background and
/// adds a white sticker edge. Runs entirely on this Mac with Apple's Vision framework.
enum PhotoCutout {
    enum Failure: LocalizedError {
        case unreadable
        case noSubject
        case renderFailed

        var errorDescription: String? {
            switch self {
            case .unreadable: "That file could not be opened as a picture."
            case .noSubject: "No clear subject was found. Try a photo where your pet stands out from the background."
            case .renderFailed: "The cut-out could not be drawn."
            }
        }
    }

    static let maxInputSide: CGFloat = 1600
    static let outputSide: CGFloat = 640

    struct Sticker {
        /// PNG data of the cut-out, with a see-through background.
        var png: Data
        /// "cat" or "dog" when Vision recognises one in the photo.
        var animal: String?
    }

    static func makeSticker(from url: URL) throws -> Sticker {
        guard var image = CIImage(contentsOf: url, options: [.applyOrientationProperty: true]) else {
            throw Failure.unreadable
        }
        image = scaled(image, maxSide: maxInputSide)

        let handler = VNImageRequestHandler(ciImage: image, options: [:])
        let request = VNGenerateForegroundInstanceMaskRequest()
        let animals = VNRecognizeAnimalsRequest()
        try handler.perform([request, animals])
        let animal = animals.results?
            .flatMap(\.labels)
            .max { $0.confidence < $1.confidence }?
            .identifier.lowercased()
        guard let observation = request.results?.first, !observation.allInstances.isEmpty else {
            throw Failure.noSubject
        }
        let buffer = try observation.generateMaskedImage(
            ofInstances: observation.allInstances,
            from: handler,
            croppedToInstancesExtent: true)

        var subject = scaled(CIImage(cvPixelBuffer: buffer), maxSide: outputSide)
        subject = subject.transformed(by: CGAffineTransform(translationX: -subject.extent.minX, y: -subject.extent.minY))

        // White sticker edge: take the subject's silhouette, paint it white, grow it.
        let edge = max(subject.extent.width, subject.extent.height) * 0.022
        let silhouette = subject.applyingFilter("CIColorMatrix", parameters: [
            "inputRVector": CIVector(x: 0, y: 0, z: 0, w: 0),
            "inputGVector": CIVector(x: 0, y: 0, z: 0, w: 0),
            "inputBVector": CIVector(x: 0, y: 0, z: 0, w: 0),
            "inputAVector": CIVector(x: 0, y: 0, z: 0, w: 1),
            "inputBiasVector": CIVector(x: 1, y: 1, z: 1, w: 0),
        ])
        let outline = silhouette.applyingFilter("CIMorphologyMaximum", parameters: ["inputRadius": edge])
        let sticker = subject.composited(over: outline)
        let frame = subject.extent.insetBy(dx: -edge * 2, dy: -edge * 2)

        let context = CIContext()
        guard let cgImage = context.createCGImage(sticker, from: frame),
              let png = NSBitmapImageRep(cgImage: cgImage).representation(using: .png, properties: [:])
        else { throw Failure.renderFailed }
        return Sticker(png: png, animal: animal)
    }

    private static func scaled(_ image: CIImage, maxSide: CGFloat) -> CIImage {
        let side = max(image.extent.width, image.extent.height)
        guard side > maxSide else { return image }
        let factor = maxSide / side
        return image.transformed(by: CGAffineTransform(scaleX: factor, y: factor))
    }
}
