import SwiftUI
import FurryyCore

/// Draws a pet with vector shapes. Everything is laid out in a 200 x 200 design
/// space with the ground at y = 186, then scaled to the canvas.
enum PetPainter {
    static let design: CGFloat = 200
    static let ground: CGFloat = 186

    private struct Palette {
        let base: Color, belly: Color, accent: Color, inner: Color
        init(_ coat: Coat) {
            base = Color(hex: coat.base)
            belly = Color(hex: coat.belly)
            accent = Color(hex: coat.accent)
            inner = Color(hex: coat.inner)
        }
    }

    // MARK: Entry points

    static func draw(_ context: inout GraphicsContext, size: CGSize, species: Species, coat: Coat, pose: PetPose) {
        context.scaleBy(x: size.width / design, y: size.height / design)
        drawShadow(&context, pose: pose)
        var body = context
        applyBodyTransform(&body, pose: pose)
        drawBody(&body, species: species, palette: Palette(coat), striped: coat.striped, pose: pose)
        drawEffects(&context, pose: pose)
    }

    /// Shadow and floating effects only, for pets whose body is a photo.
    static func drawBackdrop(_ context: inout GraphicsContext, size: CGSize, pose: PetPose) {
        context.scaleBy(x: size.width / design, y: size.height / design)
        drawShadow(&context, pose: pose)
    }

    static func drawOverlay(_ context: inout GraphicsContext, size: CGSize, pose: PetPose) {
        context.scaleBy(x: size.width / design, y: size.height / design)
        if pose.laptop { drawLaptop(&context) }
        drawEffects(&context, pose: pose)
    }

    // MARK: Layers

    private static func drawShadow(_ context: inout GraphicsContext, pose: PetPose) {
        let shrink = 1 + pose.lift / 60 // a lifted pet casts a smaller shadow
        let radius = 50 * max(0.6, shrink)
        var shadow = context
        shadow.addFilter(.blur(radius: 3))
        shadow.fill(
            Path(ellipseIn: CGRect(x: 100 - radius, y: ground - 5, width: radius * 2, height: 12)),
            with: .color(.black.opacity(0.14)))
    }

    private static func applyBodyTransform(_ context: inout GraphicsContext, pose: PetPose) {
        context.translateBy(x: 100, y: ground + pose.lift)
        context.rotate(by: .radians(pose.tilt))
        context.scaleBy(x: 1 / pose.squash.squareRoot(), y: pose.squash)
        context.translateBy(x: -100, y: -ground)
    }

    private static func drawBody(_ context: inout GraphicsContext, species: Species, palette: Palette, striped: Bool, pose: PetPose) {
        drawTail(context, species: species, palette: palette, pose: pose)

        // Torso
        let swell = pose.breath * 0.8
        shape(&context, Path(ellipseIn: CGRect(x: 56 - swell, y: 114, width: 88 + swell * 2, height: 72)), fill: palette.base)
        context.fill(Path(ellipseIn: CGRect(x: 74, y: 132, width: 52, height: 48)), with: .color(palette.belly))

        // Feet
        let footColor = species == .bird ? Color(hex: "F5A75B") : palette.base
        let footDrop: CGFloat = pose.sweat ? 4 : 0
        for x in [80.0, 120.0] {
            shape(&context, Path(ellipseIn: CGRect(x: x - 13, y: 174 + footDrop, width: 26, height: 14)), fill: footColor)
        }

        if pose.laptop { drawLaptop(&context) }
        drawArms(&context, species: species, palette: palette, pose: pose)

        var head = context
        head.translateBy(x: 0, y: pose.headDrop - pose.breath * 1.5)
        head.translateBy(x: 100, y: 130)
        head.rotate(by: .radians(pose.headTilt))
        head.translateBy(x: -100, y: -130)
        drawHead(&head, species: species, palette: palette, striped: striped, pose: pose)
    }

    private static func drawTail(_ base: GraphicsContext, species: Species, palette: Palette, pose: PetPose) {
        var context = base
        let pivot = CGPoint(x: 138, y: 170)
        context.translateBy(x: pivot.x, y: pivot.y)
        context.rotate(by: .radians(pose.tail))
        context.translateBy(x: -pivot.x, y: -pivot.y)

        switch species {
        case .cat:
            var path = Path()
            path.move(to: CGPoint(x: 136, y: 172))
            path.addCurve(to: CGPoint(x: 166, y: 122), control1: CGPoint(x: 178, y: 176), control2: CGPoint(x: 180, y: 140))
            tube(&context, path, width: 12, fill: palette.base)
        case .dog:
            var path = Path()
            path.move(to: CGPoint(x: 136, y: 166))
            path.addQuadCurve(to: CGPoint(x: 160, y: 138), control: CGPoint(x: 160, y: 162))
            tube(&context, path, width: 10, fill: palette.accent)
        case .fox:
            var path = Path()
            path.move(to: CGPoint(x: 134, y: 172))
            path.addCurve(to: CGPoint(x: 172, y: 124), control1: CGPoint(x: 182, y: 178), control2: CGPoint(x: 186, y: 142))
            tube(&context, path, width: 22, fill: palette.base)
            context.fill(Path(ellipseIn: CGRect(x: 162, y: 114, width: 20, height: 20)), with: .color(palette.belly))
        case .rabbit:
            shape(&context, Path(ellipseIn: CGRect(x: 134, y: 158, width: 22, height: 22)), fill: palette.belly)
        case .bear:
            shape(&context, Path(ellipseIn: CGRect(x: 136, y: 164, width: 14, height: 14)), fill: palette.accent)
        case .bird:
            var path = Path()
            path.move(to: CGPoint(x: 132, y: 166))
            path.addLine(to: CGPoint(x: 164, y: 172))
            path.addLine(to: CGPoint(x: 138, y: 182))
            path.closeSubpath()
            shape(&context, path, fill: palette.accent)
        }
    }

    private static func drawArms(_ context: inout GraphicsContext, species: Species, palette: Palette, pose: PetPose) {
        guard !pose.armsTucked else { return }
        let isBird = species == .bird
        let fill = isBird ? palette.accent : palette.base
        let width: CGFloat = isBird ? 22 : 18
        let height: CGFloat = isBird ? 36 : 24
        let rest: CGFloat = pose.laptop ? 164 : (pose.sweat ? 156 : 150)
        let spread: CGFloat = pose.laptop ? 36 : (isBird ? 40 : 30)

        let left = Path(ellipseIn: CGRect(x: 100 - spread - width / 2, y: rest - height / 2 + pose.armLeft, width: width, height: height))
        shape(&context, rotated(left, by: isBird ? 0.25 : 0.12, about: CGPoint(x: 100 - spread, y: rest - height / 2)), fill: fill)

        if let wave = pose.wave {
            let raised = Path(ellipseIn: CGRect(x: 100 + spread + 2 - width / 2, y: 118, width: width, height: height))
            shape(&context, rotated(raised, by: 0.7 + wave, about: CGPoint(x: 100 + spread - 4, y: 142)), fill: fill)
        } else {
            let right = Path(ellipseIn: CGRect(x: 100 + spread - width / 2, y: rest - height / 2 + pose.armRight, width: width, height: height))
            shape(&context, rotated(right, by: isBird ? -0.25 : -0.12, about: CGPoint(x: 100 + spread, y: rest - height / 2)), fill: fill)
        }
    }

    private static func drawLaptop(_ context: inout GraphicsContext) {
        let lid = Path(roundedRect: CGRect(x: 68, y: 152, width: 64, height: 35), cornerRadius: 6, style: .continuous)
        shape(&context, lid, fill: Color(hex: "E6EAEF"))
        context.fill(Path(ellipseIn: CGRect(x: 96, y: 165, width: 8, height: 8)), with: .color(Theme.accent.opacity(0.85)))
    }

    private static func drawHead(_ context: inout GraphicsContext, species: Species, palette: Palette, striped: Bool, pose: PetPose) {
        // Ears that sit behind the head
        switch species {
        case .cat, .fox:
            let fox = species == .fox
            var ear = Path()
            ear.move(to: CGPoint(x: fox ? 50 : 52, y: fox ? 78 : 76))
            ear.addQuadCurve(to: CGPoint(x: fox ? 48 : 54, y: fox ? 18 : 28), control: CGPoint(x: fox ? 38 : 44, y: fox ? 42 : 46))
            ear.addQuadCurve(to: CGPoint(x: fox ? 94 : 92, y: 56), control: CGPoint(x: 76, y: fox ? 26 : 32))
            ear.closeSubpath()
            var inner = Path()
            inner.move(to: CGPoint(x: 60, y: 68))
            inner.addQuadCurve(to: CGPoint(x: fox ? 56 : 60, y: fox ? 34 : 42), control: CGPoint(x: 52, y: 52))
            inner.addQuadCurve(to: CGPoint(x: 82, y: 58), control: CGPoint(x: 72, y: 42))
            inner.closeSubpath()
            for flip in [false, true] {
                shape(&context, flip ? mirrored(ear) : ear, fill: fox ? palette.accent : palette.base)
                context.fill(flip ? mirrored(inner) : inner, with: .color(fox ? palette.belly : palette.inner))
            }
        case .rabbit:
            let pivot = CGPoint(x: 80, y: 70)
            let ear = rotated(Path(ellipseIn: CGRect(x: 66, y: 6, width: 24, height: 66)), by: -0.16, about: pivot)
            let inner = rotated(Path(ellipseIn: CGRect(x: 72, y: 16, width: 12, height: 46)), by: -0.16, about: pivot)
            for flip in [false, true] {
                shape(&context, flip ? mirrored(ear) : ear, fill: palette.base)
                context.fill(flip ? mirrored(inner) : inner, with: .color(palette.inner))
            }
        case .bear:
            for x in [58.0, 142.0] {
                shape(&context, Path(ellipseIn: CGRect(x: x - 17, y: 45, width: 34, height: 34)), fill: palette.base)
                context.fill(Path(ellipseIn: CGRect(x: x - 9, y: 53, width: 18, height: 18)), with: .color(palette.belly))
            }
        case .bird:
            for tip in [CGPoint(x: 90, y: 38), CGPoint(x: 100, y: 32), CGPoint(x: 110, y: 38)] {
                var feather = Path()
                feather.move(to: CGPoint(x: 100, y: 56))
                feather.addLine(to: tip)
                tube(&context, feather, width: 6, fill: palette.accent)
            }
        case .dog:
            break
        }

        // Head
        shape(&context, Path(ellipseIn: CGRect(x: 44, y: 52, width: 112, height: 92)), fill: palette.base)

        if striped {
            for (x, top) in [(90.0, 58.0), (100.0, 55.0), (110.0, 58.0)] {
                var stripe = Path()
                stripe.move(to: CGPoint(x: x, y: top))
                stripe.addLine(to: CGPoint(x: x, y: top + 10))
                context.stroke(stripe, with: .color(palette.accent), style: StrokeStyle(lineWidth: 4, lineCap: .round))
            }
        }

        if species == .dog {
            // Floppy ears hang in front of the head.
            let ear = rotated(Path(ellipseIn: CGRect(x: 32, y: 66, width: 26, height: 52)), by: 0.2, about: CGPoint(x: 52, y: 70))
            shape(&context, ear, fill: palette.accent)
            shape(&context, mirrored(ear), fill: palette.accent)
        }

        if [.dog, .bear, .fox].contains(species) {
            let wide: CGFloat = species == .fox ? 30 : 21
            context.fill(Path(ellipseIn: CGRect(x: 100 - wide, y: 101, width: wide * 2, height: 30)), with: .color(palette.belly))
        }

        // Blush
        for x in [62.0, 138.0] {
            context.fill(Path(ellipseIn: CGRect(x: x - 9, y: 110, width: 18, height: 10)), with: .color(Theme.blush.opacity(0.75 * pose.blush)))
        }

        drawEye(&context, at: CGPoint(x: 78, y: 100), pose: pose)
        drawEye(&context, at: CGPoint(x: 122, y: 100), pose: pose)

        if species == .bird {
            var beak = Path()
            beak.move(to: CGPoint(x: 90, y: 106))
            beak.addQuadCurve(to: CGPoint(x: 110, y: 106), control: CGPoint(x: 100, y: 100))
            beak.addQuadCurve(to: CGPoint(x: 100, y: 119), control: CGPoint(x: 109, y: 114))
            beak.addQuadCurve(to: CGPoint(x: 90, y: 106), control: CGPoint(x: 91, y: 114))
            shape(&context, beak, fill: Color(hex: "F5A75B"), line: 2.5)
            return
        }

        // Nose
        if species == .cat || species == .rabbit {
            context.fill(Path(ellipseIn: CGRect(x: 96.5, y: 105, width: 7, height: 5)), with: .color(Theme.blush))
        } else {
            context.fill(Path(ellipseIn: CGRect(x: 94, y: 103, width: 12, height: 9)), with: .color(Theme.inkDark))
        }

        // Mouth
        let stroke = StrokeStyle(lineWidth: 2.5, lineCap: .round, lineJoin: .round)
        switch pose.mouth {
        case .smile:
            var mouth = Path()
            mouth.move(to: CGPoint(x: 92, y: 113))
            mouth.addQuadCurve(to: CGPoint(x: 100, y: 113), control: CGPoint(x: 96, y: 119))
            mouth.addQuadCurve(to: CGPoint(x: 108, y: 113), control: CGPoint(x: 104, y: 119))
            context.stroke(mouth, with: .color(Theme.ink), style: stroke)
        case .open:
            var mouth = Path()
            mouth.move(to: CGPoint(x: 93, y: 113))
            mouth.addQuadCurve(to: CGPoint(x: 107, y: 113), control: CGPoint(x: 100, y: 111))
            mouth.addQuadCurve(to: CGPoint(x: 93, y: 113), control: CGPoint(x: 100, y: 128))
            context.fill(mouth, with: .color(Color(hex: "B5524A")))
            context.fill(Path(ellipseIn: CGRect(x: 96.5, y: 117, width: 7, height: 4.5)), with: .color(Theme.blush))
            context.stroke(mouth, with: .color(Theme.ink), style: StrokeStyle(lineWidth: 2, lineJoin: .round))
        case .flat:
            var mouth = Path()
            mouth.move(to: CGPoint(x: 96, y: 115))
            mouth.addLine(to: CGPoint(x: 104, y: 115))
            context.stroke(mouth, with: .color(Theme.ink), style: stroke)
        }

        if species == .rabbit, pose.mouth == .smile {
            let teeth = Path(roundedRect: CGRect(x: 97, y: 116, width: 6, height: 5), cornerRadius: 1.5)
            context.fill(teeth, with: .color(.white))
            context.stroke(teeth, with: .color(Theme.ink), lineWidth: 1.2)
        }

        if species == .cat {
            for (from, to) in [(CGPoint(x: 56, y: 106), CGPoint(x: 40, y: 103)), (CGPoint(x: 56, y: 112), CGPoint(x: 40, y: 115))] {
                var whisker = Path()
                whisker.move(to: from)
                whisker.addLine(to: to)
                let style = StrokeStyle(lineWidth: 1.5, lineCap: .round)
                context.stroke(whisker, with: .color(Theme.ink.opacity(0.55)), style: style)
                context.stroke(mirrored(whisker), with: .color(Theme.ink.opacity(0.55)), style: style)
            }
        }
    }

    private static func drawEye(_ context: inout GraphicsContext, at center: CGPoint, pose: PetPose) {
        let stroke = StrokeStyle(lineWidth: 3, lineCap: .round)
        switch pose.eyes {
        case .closed:
            var lid = Path()
            lid.move(to: CGPoint(x: center.x - 7, y: center.y))
            lid.addQuadCurve(to: CGPoint(x: center.x + 7, y: center.y), control: CGPoint(x: center.x, y: center.y + 6))
            context.stroke(lid, with: .color(Theme.inkDark), style: stroke)
        case .happy:
            var arc = Path()
            arc.move(to: CGPoint(x: center.x - 7, y: center.y + 3))
            arc.addQuadCurve(to: CGPoint(x: center.x + 7, y: center.y + 3), control: CGPoint(x: center.x, y: center.y - 8))
            context.stroke(arc, with: .color(Theme.inkDark), style: stroke)
        case .open, .wide:
            let wide = pose.eyes == .wide
            let rx: CGFloat = wide ? 8.5 : 7, ry: CGFloat = wide ? 10 : 8.5
            let x = center.x + pose.lookX, y = center.y + pose.lookY
            context.fill(Path(ellipseIn: CGRect(x: x - rx, y: y - ry, width: rx * 2, height: ry * 2)), with: .color(Theme.inkDark))
            context.fill(Path(ellipseIn: CGRect(x: x - 5, y: y - 6, width: 5.6, height: 5.6)), with: .color(.white))
            context.fill(Path(ellipseIn: CGRect(x: x + 1.5, y: y + 2, width: 2.6, height: 2.6)), with: .color(.white.opacity(0.85)))
        }
    }

    private static func drawEffects(_ context: inout GraphicsContext, pose: PetPose) {
        if let since = pose.zzz {
            for index in 0..<3 {
                let phase = (since * 0.32 + Double(index) / 3).truncatingRemainder(dividingBy: 1)
                let text = Text("z")
                    .font(.system(size: 12 + 12 * phase, weight: .heavy, design: .rounded))
                    .foregroundStyle(Theme.ink.opacity(0.75 * sin(.pi * phase)))
                context.draw(text, at: CGPoint(x: 146 + 30 * phase, y: 66 - 48 * phase))
            }
        }
        if let since = pose.hearts {
            var heart = context.resolve(Image(systemName: "heart.fill"))
            for index in 0..<4 {
                let phase = (since * 0.8 + Double(index) * 0.25).truncatingRemainder(dividingBy: 1)
                let size = 10 + 6 * phase
                heart.shading = .color(Theme.heart.opacity(1 - phase))
                let x = 64 + Double(index) * 24 + sin(phase * 6 + Double(index)) * 4
                context.draw(heart, in: CGRect(x: x - size / 2, y: 52 - 44 * phase, width: size, height: size))
            }
        }
        if pose.sweat {
            var drop = Path()
            drop.move(to: CGPoint(x: 152, y: 52))
            drop.addQuadCurve(to: CGPoint(x: 152, y: 70), control: CGPoint(x: 162, y: 68))
            drop.addQuadCurve(to: CGPoint(x: 152, y: 52), control: CGPoint(x: 142, y: 68))
            context.fill(drop, with: .color(Color(hex: "9CCDEB")))
            context.stroke(drop, with: .color(Theme.ink.opacity(0.6)), lineWidth: 1.5)
        }
    }

    // MARK: Helpers

    /// Fill plus a soft ink outline: the hand-drawn sticker look.
    private static func shape(_ context: inout GraphicsContext, _ path: Path, fill: Color, line: CGFloat = 3) {
        context.fill(path, with: .color(fill))
        context.stroke(path, with: .color(Theme.ink), style: StrokeStyle(lineWidth: line, lineCap: .round, lineJoin: .round))
    }

    /// A thick rounded line with an outline, for tails and feathers.
    private static func tube(_ context: inout GraphicsContext, _ path: Path, width: CGFloat, fill: Color) {
        context.stroke(path, with: .color(Theme.ink), style: StrokeStyle(lineWidth: width + 6, lineCap: .round, lineJoin: .round))
        context.stroke(path, with: .color(fill), style: StrokeStyle(lineWidth: width, lineCap: .round, lineJoin: .round))
    }

    private static func mirrored(_ path: Path) -> Path {
        path.applying(CGAffineTransform(a: -1, b: 0, c: 0, d: 1, tx: design, ty: 0))
    }

    private static func rotated(_ path: Path, by angle: CGFloat, about point: CGPoint) -> Path {
        let transform = CGAffineTransform(translationX: point.x, y: point.y)
            .rotated(by: angle)
            .translatedBy(x: -point.x, y: -point.y)
        return path.applying(transform)
    }
}
