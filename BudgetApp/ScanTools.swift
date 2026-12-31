import CoreImage
import CoreImage.CIFilterBuiltins
import SwiftUI
import Vision
#if os(iOS)
import VisionKit

/// The iPhone's own document camera. It finds the edges, straightens the page & lets you drag the corners.
struct PaperScanner: UIViewControllerRepresentable {
    static var isAvailable: Bool { VNDocumentCameraViewController.isSupported }
    /// Empty when it's cancelled.
    let done: ([Data]) -> Void

    func makeUIViewController(context: Context) -> VNDocumentCameraViewController {
        let camera = VNDocumentCameraViewController()
        camera.delegate = context.coordinator
        return camera
    }
    func updateUIViewController(_ controller: VNDocumentCameraViewController, context: Context) {}
    func makeCoordinator() -> Coordinator { Coordinator(done: done) }

    final class Coordinator: NSObject, VNDocumentCameraViewControllerDelegate {
        let done: ([Data]) -> Void
        init(done: @escaping ([Data]) -> Void) { self.done = done }
        func documentCameraViewController(_ controller: VNDocumentCameraViewController, didFinishWith scan: VNDocumentCameraScan) {
            done((0..<min(scan.pageCount, 6)).compactMap { scan.imageOfPage(at: $0).jpegData(compressionQuality: 0.9) })
        }
        func documentCameraViewControllerDidCancel(_ controller: VNDocumentCameraViewController) { done([]) }
        func documentCameraViewController(_ controller: VNDocumentCameraViewController, didFailWithError error: any Error) { done([]) }
    }
}
#endif

/// Four corners of a card in a photo, from 0 to 1 with the top left at zero.
struct CardCorners: Equatable, Sendable {
    var topLeft = CGPoint(x: 0.06, y: 0.06), topRight = CGPoint(x: 0.94, y: 0.06), bottomRight = CGPoint(x: 0.94, y: 0.94), bottomLeft = CGPoint(x: 0.06, y: 0.94)
}

enum CardCropper {
    /// Bank cards & licences are 85.6 by 54 mm.
    nonisolated static let cardShape = 1.586

    private nonisolated static func upright(_ data: Data) -> CIImage? {
        CIImage(data: data, options: [.applyOrientationProperty: true]).map { $0.transformed(by: CGAffineTransform(translationX: -$0.extent.minX, y: -$0.extent.minY)) }
    }

    /// Looks for the card on its own. `nil` when nothing in the photo looks like one.
    nonisolated static func find(_ data: Data) async -> CardCorners? {
        await Task.detached {
            guard let image = upright(data) else { return nil }
            let request = VNDetectRectanglesRequest()
            (request.minimumAspectRatio, request.maximumAspectRatio, request.minimumSize, request.minimumConfidence, request.maximumObservations) = (0.5, 0.85, 0.25, 0.6, 1)
            try? VNImageRequestHandler(ciImage: image).perform([request])
            guard let card = request.results?.first else { return nil }
            func flip(_ point: CGPoint) -> CGPoint { CGPoint(x: point.x, y: 1 - point.y) }
            return CardCorners(topLeft: flip(card.topLeft), topRight: flip(card.topRight), bottomRight: flip(card.bottomRight), bottomLeft: flip(card.bottomLeft))
        }.value
    }

    /// Straightens the picked area, like it was photographed from right above.
    nonisolated static func crop(_ data: Data, _ corners: CardCorners) async -> Data? {
        await Task.detached {
            guard let image = upright(data) else { return nil }
            let size = image.extent.size
            func point(_ place: CGPoint) -> CGPoint { CGPoint(x: place.x * size.width, y: (1 - place.y) * size.height) }
            let filter = CIFilter.perspectiveCorrection()
            filter.inputImage = image
            (filter.topLeft, filter.topRight, filter.bottomRight, filter.bottomLeft) = (point(corners.topLeft), point(corners.topRight), point(corners.bottomRight), point(corners.bottomLeft))
            filter.crop = true
            guard let output = filter.outputImage, output.extent.width > 40, output.extent.height > 40, let space = CGColorSpace(name: CGColorSpace.sRGB) else { return nil }
            return CIContext().jpegRepresentation(of: output, colorSpace: space, options: [kCGImageDestinationLossyCompressionQuality as CIImageRepresentationOption: 0.88])
        }.value
    }
}

/// Finds the card, then lets you drag the corners if it isn't quite right.
struct CropView: View {
    @EnvironmentObject private var store: AppDataStore
    @Environment(\.dismiss) private var dismiss
    let photo: Data
    let done: (Data) -> Void
    @State private var corners = CardCorners()
    @State private var found: Bool?
    @State private var isWorking = false

    var body: some View {
        NavigationStack {
            VStack(spacing: 18) {
                Text(store.l(found == nil ? "Looking for the card…" : found == true ? "Found it. Drag a corner if it's off." : "Drag the corners to the edges of the card.")).font(.headline).multilineTextAlignment(.center)
                if let image = Image(vaultData: photo) {
                    image.resizable().scaledToFit()
                        .overlay {
                            GeometryReader { space in
                                let size = space.size
                                Path { path in
                                    path.addLines([corners.topLeft, corners.topRight, corners.bottomRight, corners.bottomLeft].map { CGPoint(x: $0.x * size.width, y: $0.y * size.height) })
                                    path.closeSubpath()
                                }
                                .stroke(store.activeAccent.primary, style: StrokeStyle(lineWidth: 4, lineJoin: .round))
                                handle(\.topLeft, size, "Top left corner")
                                handle(\.topRight, size, "Top right corner")
                                handle(\.bottomRight, size, "Bottom right corner")
                                handle(\.bottomLeft, size, "Bottom left corner")
                            }
                            .coordinateSpace(name: "photo")
                        }
                        .padding(24)
                }
                Spacer(minLength: 0)
                Button { use() } label: { Text(store.l("Use this")).font(.system(.title3, design: .rounded, weight: .heavy)).frame(maxWidth: .infinity, minHeight: 58) }
                    .buttonStyle(.borderedProminent).buttonBorderShape(.capsule).tint(store.activeAccent.primary).disabled(isWorking)
                Button(store.l("Keep the whole photo")) { done(photo); dismiss() }.font(.headline).buttonStyle(.plain)
            }
            .padding()
            .environment(\.layoutDirection, .leftToRight)
            .background(H2Theme.obsidianBackdrop(accent: store.activeAccent))
            .navigationTitle(store.l("Crop the card"))
            .h2InlineNavigationTitle()
            .toolbar { ToolbarItem(placement: .cancellationAction) { Button(store.l("Cancel")) { dismiss() } } }
        }
        .task {
            let card = await CardCropper.find(photo)
            withAnimation(.snappy) { if let card { corners = card }; found = card != nil }
            if card != nil { H2Haptic.success() }
        }
    }

    private func handle(_ corner: WritableKeyPath<CardCorners, CGPoint>, _ size: CGSize, _ name: String) -> some View {
        Circle().fill(.white).frame(width: 26, height: 26).overlay(Circle().stroke(store.activeAccent.primary, lineWidth: 5)).shadow(radius: 4)
            .frame(width: 56, height: 56).contentShape(.circle)
            .position(x: corners[keyPath: corner].x * size.width, y: corners[keyPath: corner].y * size.height)
            .gesture(DragGesture(coordinateSpace: .named("photo")).onChanged { corners[keyPath: corner] = CGPoint(x: min(1, max(0, $0.location.x / size.width)), y: min(1, max(0, $0.location.y / size.height))) })
            .accessibilityLabel(store.l(name))
    }

    private func use() {
        isWorking = true
        Task {
            if let card = await CardCropper.crop(photo, corners) { H2Haptic.success(); done(card); dismiss() } else { H2Haptic.failure() }
            isWorking = false
        }
    }
}

// MARK: - Cards that feel like their place

/// Colours & a drawing for well-known places. These are BUDget's own designs, not anyone's logo.
struct CardStyle: Equatable {
    var top: String, bottom: String, icon: String

    static func of(_ item: VaultItem) -> CardStyle? {
        let name = "\(item.title) \(item.issuer)".lowercased()
        func has(_ words: String...) -> Bool { words.contains(where: name.contains) }
        if has("scene", "cineplex", "movie", "cinema", "imax") { return .init(top: "2B2B33", bottom: "0E0E12", icon: "popcorn.fill") }
        if has("optimum", "shoppers", "loblaw", "no frills", "superstore") { return .init(top: "E4572E", bottom: "9E2A14", icon: "basket.fill") }
        if has("tim horton", "tims") { return .init(top: "9C2B2E", bottom: "5C1517", icon: "cup.and.saucer.fill") }
        if has("starbucks") { return .init(top: "1F7A55", bottom: "0C4630", icon: "cup.and.heat.waves.fill") }
        if has("mcdonald", "burger", "a&w", "popeyes", "wendy") { return .init(top: "F2A516", bottom: "C2570C", icon: "takeoutbag.and.cup.and.straw.fill") }
        if has("costco", "walmart", "metro", "sobeys", "freshco", "farm boy", "grocery", "food basics") { return .init(top: "2F6FB5", bottom: "173F73", icon: "cart.fill") }
        if has("triangle", "canadian tire", "home depot", "rona", "lowe") { return .init(top: "3E8E4E", bottom: "1D4F2A", icon: "wrench.and.screwdriver.fill") }
        if has("petro", "esso", "shell", "gas", "ultramar", "journie") { return .init(top: "D6493B", bottom: "7F211B", icon: "fuelpump.fill") }
        if has("aeroplan", "air miles", "airmiles", "westjet", "porter", "flying", "avion") { return .init(top: "3A6EA8", bottom: "14274A", icon: "airplane") }
        if has("presto", "transit", "ttc", "miway", "go train") { return .init(top: "3D9A5F", bottom: "14532D", icon: "tram.fill") }
        if has("indigo", "chapters", "plum", "library", "book") { return .init(top: "4C4A9E", bottom: "27245C", icon: "books.vertical.fill") }
        if has("gym", "fitness", "goodlife", "ymca", "crunch") { return .init(top: "3F3F46", bottom: "18181B", icon: "dumbbell.fill") }
        if has("sephora", "beauty", "salon", "nails") { return .init(top: "B0578D", bottom: "5F2A4B", icon: "sparkles") }
        if has("sheridan", "college", "university", "student", "school") { return .init(top: "2B5C9E", bottom: "14305A", icon: "graduationcap.fill") }
        if has("best buy", "apple", "game", "steam", "playstation", "xbox") { return .init(top: "3949AB", bottom: "1A237E", icon: "gamecontroller.fill") }
        if has("hotel", "marriott", "hilton", "bonvoy") { return .init(top: "8C6B3F", bottom: "4A3518", icon: "bed.double.fill") }
        if has("ikea", "furniture") { return .init(top: "2A62B8", bottom: "123A78", icon: "chair.lounge.fill") }
        if has("pizza") { return .init(top: "D9682B", bottom: "8A3310", icon: "fork.knife") }
        return nil
    }

    /// A colour someone picked themselves always wins.
    static func colors(_ item: VaultItem) -> [Color] {
        if let second = item.secondaryColorHex, !second.isEmpty,
           let c1 = Color(hex: item.colorHex), let c2 = Color(hex: second) {
            return [c1, c2]
        }
        if item.colorHex == item.kind.defaultColorHex, let style = of(item), let top = Color(hex: style.top), let bottom = Color(hex: style.bottom) { return [top, bottom] }
        let base = Color(hex: item.colorHex) ?? .gray
        return [base, base.mix(with: .black, by: 0.28)]
    }
    static func icon(_ item: VaultItem) -> String {
        if let custom = item.customIcon, !custom.isEmpty { return custom }
        return of(item)?.icon ?? item.kind.icon
    }
}

/// Shared custom card background supporting gradients, finishes (matte, metal, holo, carbon, aurora), watermark icon or emoji.
struct CardSurfaceArt: View {
    let colors: [Color]
    var finish: CardVisualFinish = .gloss
    var watermarkSymbol: String? = nil
    var watermarkEmoji: String? = nil

    var body: some View {
        ZStack {
            LinearGradient(
                colors: colors.isEmpty ? [H2Theme.royalPurple, H2Theme.obsidianSurface] : colors,
                startPoint: .topLeading,
                endPoint: .bottomTrailing
            )

            finishOverlay
        }
        .overlay(alignment: .bottomTrailing) {
            if let emoji = watermarkEmoji, !emoji.isEmpty {
                Text(emoji)
                    .font(.system(size: 112))
                    .opacity(0.18)
                    .rotationEffect(.degrees(-12))
                    .offset(x: 18, y: 24)
            } else if let icon = watermarkSymbol, !icon.isEmpty {
                Image(systemName: icon)
                    .font(.system(size: 144, weight: .black))
                    .foregroundStyle(.white.opacity(0.13))
                    .rotationEffect(.degrees(-14))
                    .offset(x: 34, y: 42)
            }
        }
        .clipped()
        .accessibilityHidden(true)
    }

    @ViewBuilder
    private var finishOverlay: some View {
        switch finish {
        case .gloss:
            ZStack {
                Circle()
                    .fill(.white.opacity(0.10))
                    .frame(width: 210)
                    .offset(x: 68, y: -102)
                LinearGradient(
                    colors: [.white.opacity(0.16), .clear, .black.opacity(0.18)],
                    startPoint: .topLeading,
                    endPoint: .bottomTrailing
                )
            }
        case .matte:
            Color.black.opacity(0.14)
                .overlay(
                    LinearGradient(
                        colors: [.white.opacity(0.04), .clear, .black.opacity(0.22)],
                        startPoint: .top,
                        endPoint: .bottom
                    )
                )
        case .metallic:
            Canvas { context, size in
                let step: CGFloat = 5
                var y: CGFloat = -size.width
                while y < size.height + size.width {
                    var line = Path()
                    line.move(to: CGPoint(x: 0, y: y))
                    line.addLine(to: CGPoint(x: size.width, y: y - size.width * 0.25))
                    context.stroke(line, with: .color(.white.opacity(0.06)), lineWidth: 1)
                    y += step
                }
            }
            .overlay(
                LinearGradient(
                    colors: [.white.opacity(0.20), .clear, .white.opacity(0.10), .black.opacity(0.18)],
                    startPoint: .topLeading,
                    endPoint: .bottomTrailing
                )
            )
        case .holographic:
            LinearGradient(
                colors: [
                    Color(red: 0.45, green: 0.95, blue: 1.0).opacity(0.28),
                    Color(red: 0.95, green: 0.48, blue: 0.96).opacity(0.24),
                    Color(red: 1.0, green: 0.92, blue: 0.45).opacity(0.22),
                    Color(red: 0.42, green: 0.98, blue: 0.72).opacity(0.26)
                ],
                startPoint: .topLeading,
                endPoint: .bottomTrailing
            )
            .blendMode(.plusLighter)
        case .aurora:
            ZStack {
                RadialGradient(
                    colors: [.white.opacity(0.24), .clear],
                    center: .topTrailing,
                    startRadius: 8,
                    endRadius: 190
                )
                RadialGradient(
                    colors: [.cyan.opacity(0.22), .clear],
                    center: .bottomLeading,
                    startRadius: 10,
                    endRadius: 170
                )
            }
        case .carbon:
            Canvas { context, size in
                let cell: CGFloat = 10
                var x: CGFloat = 0
                while x < size.width {
                    var y: CGFloat = 0
                    while y < size.height {
                        let rect = CGRect(x: x, y: y, width: cell * 0.5, height: cell * 0.5)
                        context.fill(Path(rect), with: .color(.black.opacity(0.16)))
                        let rect2 = CGRect(x: x + cell * 0.5, y: y + cell * 0.5, width: cell * 0.5, height: cell * 0.5)
                        context.fill(Path(rect2), with: .color(.white.opacity(0.05)))
                        y += cell
                    }
                    x += cell
                }
            }
        case .minimal:
            EmptyView()
        }
    }
}

struct CardArt: View {
    let item: VaultItem
    var body: some View {
        CardSurfaceArt(
            colors: CardStyle.colors(item),
            finish: item.finishStyle,
            watermarkSymbol: CardStyle.icon(item),
            watermarkEmoji: item.customEmoji
        )
    }
}
