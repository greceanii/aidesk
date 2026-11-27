import AIDeskCore
import AppKit
import Foundation
import ImageIO
import Testing
import UniformTypeIdentifiers

@testable import AIDesk

/// The image viewer (phase 22, F38): pictures read with ImageIO from the
/// file, a reduced copy of a very large one, an animation's frames, a
/// broken file, and an SVG drawn without what it refers to outside.
final class ImageViewerTests {
    private let root: URL

    init() throws {
        root = try FixturePaths.makeTemporaryDirectory(named: "images")
    }

    deinit {
        try? FileManager.default.removeItem(at: root)
    }

    private func write(
        _ name: String, type: UTType, width: Int, height: Int, frames: Int = 1,
        properties: [CFString: Any] = [:], frameProperties: [CFString: Any] = [:]
    ) throws -> String {
        let url = root.appending(path: name)
        let destination = try #require(
            CGImageDestinationCreateWithURL(url as CFURL, type.identifier as CFString, frames, nil))
        CGImageDestinationSetProperties(destination, properties as CFDictionary)
        for frame in 0..<frames {
            let context = try #require(
                CGContext(
                    data: nil, width: width, height: height, bitsPerComponent: 8, bytesPerRow: 0,
                    space: CGColorSpace(name: CGColorSpace.sRGB)!,
                    bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue))
            context.setFillColor(CGColor(red: Double(frame) / Double(frames), green: 0.4, blue: 0.8, alpha: 1))
            context.fill(CGRect(x: 0, y: 0, width: width, height: height))
            CGImageDestinationAddImage(destination, try #require(context.makeImage()), frameProperties as CFDictionary)
        }
        #expect(CGImageDestinationFinalize(destination))
        return url.path
    }

    private func picture(_ load: PictureLoad) throws -> LoadedPicture {
        guard case .picture(let picture) = load else {
            Issue.record("not a picture: \(load)")
            throw CancellationError()
        }
        return picture
    }

    @Test func aPictureIsReadWhole() throws {
        let path = try write("hero-spring.png", type: .png, width: 160, height: 90)
        let picture = try picture(PictureReader.read(path))
        #expect(picture.facts == ImageFacts(width: 160, height: 90))
        #expect(picture.image.width == 160 && picture.image.height == 90)
        #expect(picture.delays.isEmpty && picture.source == nil)
    }

    @Test func aTurnedPhotoIsShownUpright() throws {
        // EXIF orientation 6: stored 40 × 20, seen 20 × 40.
        let path = try write(
            "photo.jpg", type: .jpeg, width: 40, height: 20, frameProperties: [kCGImagePropertyOrientation: 6])
        let picture = try picture(PictureReader.read(path))
        #expect(picture.facts == ImageFacts(width: 20, height: 40))
        #expect(picture.image.width == 20 && picture.image.height == 40)
    }

    @Test func aVeryLargePictureIsAReducedCopy() throws {
        let path = try write("site-map-full.png", type: .png, width: 17_000, height: 4)
        let picture = try picture(PictureReader.read(path))
        #expect(picture.facts.isReduced)
        #expect(picture.facts.width == 17_000)
        #expect(picture.image.width <= ImageLimits.reducedSide)
    }

    @Test func anAnimationHasItsFramesAndDelays() throws {
        let path = try write(
            "spinner.gif", type: .gif, width: 8, height: 8, frames: 3,
            frameProperties: [kCGImagePropertyGIFDictionary: [kCGImagePropertyGIFDelayTime: 0.05]])
        let picture = try picture(PictureReader.read(path))
        #expect(picture.facts.frames == 3)
        #expect(picture.delays.count == 3)
        #expect(picture.delays.allSatisfy { abs($0 - 0.05) < 0.001 })
        #expect(PictureReader.frame(of: picture, at: 2)?.width == 8)
    }

    @Test func aStillGIFIsNotAnAnimation() throws {
        let path = try write("dot.gif", type: .gif, width: 4, height: 4)
        let picture = try picture(PictureReader.read(path))
        #expect(picture.facts.frames == 1)
        #expect(picture.source == nil)
    }

    @Test func aBrokenFileSaysSo() throws {
        let path = root.appending(path: "logo@2x.png").path
        try Data("not a picture at all".utf8).write(to: URL(filePath: path))
        guard case .problem(let title, _) = PictureReader.read(path) else {
            Issue.record("a broken file was read as a picture")
            return
        }
        #expect(title == "This file is not a valid PNG image")
        // A PNG cut short after its header.
        let whole = try write("cut.png", type: .png, width: 64, height: 64)
        let data = try Data(contentsOf: URL(filePath: whole))
        try data.prefix(40).write(to: URL(filePath: whole))
        guard case .problem = PictureReader.read(whole) else {
            Issue.record("a cut PNG was read as a picture")
            return
        }
        let missing = PictureReader.read(root.appending(path: "gone.png").path)
        guard case .problem = missing else {
            Issue.record("a missing file was read as a picture")
            return
        }
    }

    @Test func anSVGIsDrawnWithoutWhatItRefersToOutside() throws {
        let svg = """
            <svg xmlns="http://www.w3.org/2000/svg" width="120" height="40" onload="alert(1)">
              <image href="https://cdn.example/logo.png" width="10" height="10"/>
              <image href="../secret.png" width="10" height="10"/>
              <rect width="120" height="40" fill="#36d"/>
            </svg>
            """
        let drawing = try SVGDrawing.make(svg).get()
        #expect(drawing.image.size == CGSize(width: 120, height: 40))
        #expect(drawing.note == "2 external parts not loaded · 1 script not run")
        let icon = try SVGDrawing.make(
            #"<svg xmlns="http://www.w3.org/2000/svg" viewBox="0 0 48 48"><rect width="34" height="28"/></svg>"#
        ).get()
        #expect(icon.image.size == CGSize(width: 48, height: 48))
        #expect(icon.note == nil)
        #expect(throws: SVGDrawing.Problem.self) { try SVGDrawing.make("<svg><rect></svg>").get() }
    }

    @MainActor
    @Test func theZoomStepsStopAtTheLargestScale() {
        let state = ImageViewState()
        #expect(!state.canZoomIn)
        state.show(ImageFacts(width: 48, height: 48))
        state.fitScale = 0.62
        state.zoomIn()
        #expect(state.zoom == .scale(2.0 / 3))
        state.maximumScale = 0.7
        state.zoomIn()
        #expect(state.zoom == .scale(0.7))
        #expect(!state.canZoomIn)
        state.actualSize()
        #expect(state.zoom == .scale(0.7))
        state.fit()
        #expect(state.scale == 0.62)
    }
}
