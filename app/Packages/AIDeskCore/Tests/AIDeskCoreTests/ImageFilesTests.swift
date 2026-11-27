import AIDeskCore
import Foundation
import Testing

/// The image viewer's rules (phase 22, F38): which files are pictures, the
/// zoom, the limits, and what an SVG preview may draw.
struct ImageFilesTests {
    @Test func whichFilesArePictures() {
        for name in ["a.png", "b.JPG", "c.jpeg", "d.gif", "e.webp", "f.HEIC", "g.tiff", "h.bmp", "favicon.ico"] {
            #expect(FileViewKind.of("/p/\(name)") == .picture, "\(name)")
        }
        #expect(FileViewKind.of("/p/icon.svg") == .svg)
        #expect(FileViewKind.of("/p/README.md") == .markdown)
        #expect(FileViewKind.of("/p/main.php") == .text)
        #expect(FileViewKind.of("/p/png") == .text)
        #expect(FileViewKind.svg.hasViewModes && FileViewKind.markdown.hasViewModes)
        #expect(!FileViewKind.picture.hasViewModes)
        #expect(FileViewKind.formatName(of: "/p/logo@2x.png") == "PNG")
        #expect(FileViewKind.formatName(of: "/p/photo.jpg") == "JPEG")
    }

    @Test func fitNeverEnlargesAPictureButEnlargesADrawing() {
        // The board: 1600 × 900 in a pane of about 620 × 330 is 62 % less the padding.
        let photo = ImageZoom.fit(
            width: 1600, height: 900, paneWidth: 1024, paneHeight: 600, padding: 16, enlarges: false)
        #expect(ImageZoom.percent(photo) == "62 %")
        let icon = ImageZoom.fit(width: 32, height: 32, paneWidth: 380, paneHeight: 300, padding: 16, enlarges: false)
        #expect(icon == 1)
        let drawing = ImageZoom.fit(width: 48, height: 48, paneWidth: 400, paneHeight: 300, padding: 16, enlarges: true)
        #expect(ImageZoom.percent(drawing) == "558 %")
        let capped = ImageZoom.fit(
            width: 48, height: 48, paneWidth: 400, paneHeight: 300, padding: 16, enlarges: true, maximum: 4)
        #expect(capped == 4)
    }

    @Test func zoomSteps() {
        #expect(ImageZoom.larger(than: 1) == 1.5)
        #expect(ImageZoom.smaller(than: 1) == 0.75)
        #expect(ImageZoom.larger(than: 0.62) == 2.0 / 3)
        #expect(ImageZoom.smaller(than: 0.62) == 0.5)
        #expect(ImageZoom.larger(than: 32) == 32)
        #expect(ImageZoom.larger(than: 3, maximum: 3.5) == 3.5)
        #expect(ImageZoom.smaller(than: 0.01) == 0.01)
        #expect(ImageZoom.percent(0.001) == "1 %")
        #expect(ImageZoom.percent(0.03) == "3 %")
    }

    @Test func aVeryLargePictureIsReduced() {
        #expect(!ImageLimits.needsReducing(width: 1600, height: 900))
        #expect(ImageLimits.needsReducing(width: 21_000, height: 14_000))
        #expect(ImageLimits.needsReducing(width: 16_001, height: 10))
        // 9 000 × 9 000 × 4 bytes is over 256 MB.
        #expect(ImageLimits.needsReducing(width: 9_000, height: 9_000))
        #expect(!ImageLimits.isRefused(width: 21_000, height: 14_000))
        #expect(ImageLimits.isRefused(width: 40_000, height: 40_000))
    }

    @Test func anSVGKeepsWhatIsDrawnAndItsOwnReferences() throws {
        let svg = """
            <svg xmlns="http://www.w3.org/2000/svg" xmlns:xlink="http://www.w3.org/1999/xlink" viewBox="0 0 48 48">
              <defs><linearGradient id="g"><stop offset="0" stop-color="#36d"/></linearGradient></defs>
              <rect x="7" y="14" width="34" height="28" rx="6" fill="url(#g)"/>
              <use xlink:href="#g"/>
              <image href="data:image/png;base64,iVBORw0KGgo=" width="4" height="4"/>
            </svg>
            """
        let prepared = try SVGSanitizer.prepare(svg).get()
        #expect(prepared.externalParts == 0)
        #expect(prepared.scripts == 0)
        let text = try #require(String(data: prepared.data, encoding: .utf8))
        #expect(text.contains("url(#g)"))
        #expect(text.contains("#g\""))
        #expect(text.contains("data:image/png"))
    }

    @Test func anSVGRunsNothingAndLoadsNothingOutside() throws {
        let svg = """
            <svg xmlns="http://www.w3.org/2000/svg" xmlns:xlink="http://www.w3.org/1999/xlink" width="120" height="40"
                 onload="alert(1)">
              <style>@import url("https://fonts.example/a.css"); .b { fill: url('other.svg#p'); }</style>
              <script>alert(2)</script>
              <SCRIPT type="text/javascript">alert(3)</SCRIPT>
              <image href="https://cdn.example/logo.png" width="10" height="10"/>
              <image xlink:href="../secret.png" width="10" height="10"/>
              <use href="sprite.svg#icon"/>
              <image href="data:image/svg+xml;base64,PHN2Zy8+" width="1" height="1"/>
              <rect width="10" height="10" style="fill: url(http://x.example/f.svg#a)" onclick="go()"/>
              <a href="https://lumen.example"><text>link</text></a>
              <foreignObject><div xmlns="http://www.w3.org/1999/xhtml">html</div></foreignObject>
            </svg>
            """
        let prepared = try SVGSanitizer.prepare(svg).get()
        let text = try #require(String(data: prepared.data, encoding: .utf8)).lowercased()
        // Two scripts and two event handlers.
        #expect(prepared.scripts == 4)
        // @import, url(other.svg), the remote, the relative and the sprite
        // references, the SVG data URL and the style's url().
        #expect(prepared.externalParts == 7)
        for gone in [
            "<script", "alert", "onload", "onclick", "@import", "fonts.example", "cdn.example", "secret.png",
            "sprite.svg", "other.svg", "x.example", "foreignobject", "lumen.example", "svg+xml",
        ] {
            #expect(!text.contains(gone), "\(gone)")
        }
        #expect(text.contains("<rect"))
        #expect(text.contains("<text>link</text>"))
    }

    @Test func entitiesAndOtherFilesAreNotDrawn() {
        let entities = """
            <?xml version="1.0"?>
            <!DOCTYPE svg [<!ENTITY a "aaaaaaaa"><!ENTITY b "&a;&a;&a;&a;">]>
            <svg xmlns="http://www.w3.org/2000/svg"><text>&b;</text></svg>
            """
        #expect(SVGSanitizer.prepare(entities) == .failure(.declaresEntities))
        #expect(SVGSanitizer.prepare("<svg><rect></svg>") == .failure(.notSVG("It is not well-formed XML.")))
        #expect(SVGSanitizer.prepare("<html><body/></html>") == .failure(.notSVG("Its root element is not <svg>.")))
    }

    @Test func plainEntitiesOfAnExporterAreDrawn() throws {
        // Adobe Illustrator declares its namespaces as entities.
        let illustrator = """
            <?xml version="1.0" encoding="utf-8"?>
            <!-- Generator: Adobe Illustrator 27.0.0 -->
            <!DOCTYPE svg PUBLIC "-//W3C//DTD SVG 1.1//EN" "http://www.w3.org/Graphics/SVG/1.1/DTD/svg11.dtd" [
                <!ENTITY ns_extend "http://ns.adobe.com/Extensibility/1.0/">
                <!ENTITY ns_ai "http://ns.adobe.com/AdobeIllustrator/10.0/">
                <!-- a comment ] with a bracket -->
                <!ATTLIST svg x CDATA "a>b">
            ]>
            <svg xmlns="http://www.w3.org/2000/svg" xmlns:x="&ns_extend;" xmlns:i="&ns_ai;" width="4" height="4">
            <rect width="4" height="4"/></svg>
            """
        let prepared = try SVGSanitizer.prepare(illustrator).get()
        let text = String(decoding: prepared.data, as: UTF8.self)
        #expect(text.contains("http://ns.adobe.com/Extensibility/1.0/"))
        #expect(!text.contains("DOCTYPE") && !text.contains("ENTITY"))
        // `<!ENTITY` in a comment of a file without a DOCTYPE is only text.
        let commented = #"<svg xmlns="http://www.w3.org/2000/svg"><!-- <!ENTITY x "y"> --><rect/></svg>"#
        #expect((try? SVGSanitizer.prepare(commented).get()) != nil)
        // Still refused: one entity in another's value, a parameter entity, a SYSTEM one, markup in a value.
        for subset in [
            #"<!ENTITY a "x"><!ENTITY b "&a;&a;">"#, #"<!ENTITY % p "x">"#, #"<!ENTITY e SYSTEM "file:///etc/passwd">"#,
            #"<!ENTITY m "<rect/>">"#, "%p;",
        ] {
            let svg = #"<!DOCTYPE svg [\#(subset)]><svg xmlns="http://www.w3.org/2000/svg"><rect/></svg>"#
            #expect(SVGSanitizer.prepare(svg) == .failure(.declaresEntities), "\(subset)")
        }
        // A DOCTYPE the scanner does not reach (after an element) with an entity: refused all the same.
        let late = #"<svg xmlns="http://www.w3.org/2000/svg"/><!DOCTYPE svg [<!ENTITY a "x">]>"#
        #expect(SVGSanitizer.prepare(late) == .failure(.declaresEntities))
    }
}
