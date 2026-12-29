import Foundation

/// Geometry for front-facing file books in the room artwork's 2528 × 1680
/// coordinate space. Coordinates exposed by placements are normalized to that
/// artwork so callers can multiply them by the rendered image size.
struct ShelfTier: Equatable, Sendable {
    let index: Int
    let bottomY: CGFloat
    let slots: [ShelfBookSlot]
}

struct ShelfBookSlot: Equatable, Sendable {
    /// Top-left corner, width, and height, all normalized to the artwork.
    let x: CGFloat
    let y: CGFloat
    let width: CGFloat
    let height: CGFloat
}

struct ShelfBookPlacement: Equatable, Sendable {
    let file: LibraryFile
    /// Visible tier index from zero through three.
    let shelf: Int
    let slot: ShelfBookSlot
    /// Zero-based page and number of pages for this visible shelf.
    let page: Int
    let pageCount: Int
    let rotation: Double
}

extension LibraryFile {
    var shelfCoverName: String {
        switch fileExtension {
        case "pdf": return "crimson-cutout"
        case "png", "jpg", "jpeg", "heic", "webp": return "green"
        case "txt", "md", "docx", "pages": return "purple"
        case "csv", "xlsx", "numbers": return "blue"
        default: return "red"
        }
    }

    // Horizontal transparent margins as fractions of the cover canvas.
    var shelfMargins: (left: CGFloat, right: CGFloat) {
        switch shelfCoverName {
        case "green": return (0.10, 0.08)
        case "purple", "crimson-cutout": return (0.07, 0.06)
        case "blue": return (0.12, 0.10)
        default: return (0.01, 0.03)
        }
    }
}

enum ShelfLayout {
    static let imageWidth: CGFloat = 2528
    static let imageHeight: CGFloat = 1680

    /// Tier 3 combines legacy shelf values 3 and 4. The stored model remains
    /// unchanged, so older files retain their saved shelf assignments.
    static let tiers: [ShelfTier] = [
        makeTier(index: 0, bottom: 690, frames: [
            (500, 530, 120, 160), (650, 530, 120, 160), (800, 530, 120, 160)
        ]),
        makeTier(index: 1, bottom: 690, frames: [
            (350, 530, 120, 160)
        ]),
        makeTier(index: 2, bottom: 745, frames: [
            (300, 585, 120, 160), (600, 585, 120, 160), (900, 585, 120, 160)
        ]),
        makeTier(index: 3, bottom: 925, frames: [
            (600, 765, 120, 160)
        ])
    ]

    // Top edge of each board measured at x = 360 and 1090 in room-final.
    private static let boards: [(left: CGFloat, right: CGFloat)] = [
        (426, 475), (615, 635), (799, 794), (985, 948)
    ]

    static func boardY(_ index: Int, at x: CGFloat) -> CGFloat {
        let board = boards[index]
        return board.left + (board.right - board.left) * (x - 360) / 730
    }

    static let roomTiers: [ShelfTier] = boards.indices.map { index in
        var frames: [(CGFloat, CGFloat, CGFloat, CGFloat)] = []
        for column in 0..<5 {
            let x = CGFloat(index == 3 ? 460 : 404) + CGFloat(column) * 108
            let height: CGFloat = [136, 128, 134, 124, 130][column]
            let width = height * 0.75
            let base = boardY(index, at: x + width / 2)
            frames.append((x, base - height, width, height))
        }
        return makeTier(index: index, bottom: boardY(index, at: 720), frames: frames)
    }

    /// Maps old persisted shelf numbers to one of the four visible tiers.
    static func visibleTier(forLegacyShelf shelf: Int) -> Int {
        min(3, max(0, shelf))
    }

    /// Returns the visible tier under a normalized artwork point. This is
    /// intended for drops within the shelf area and rejects points elsewhere.
    static func isFire(_ point: CGPoint, artwork: CGSize) -> Bool {
        guard artwork.width > 0, artwork.height > 0 else { return false }
        let x = point.x * 1264 / artwork.width
        let y = point.y * 840 / artwork.height
        return (1004...1156).contains(x) && (405...556).contains(y)
    }

    static func shelf(at x: CGFloat, y: CGFloat) -> Int? {
        // Accept the entire cabinet interior, including shelf boards and the
        // carved side edges. Map gaps to the closest usable shelf.
        guard x >= 300 / imageWidth, x <= 1145 / imageWidth,
              y >= 275 / imageHeight, y <= 1190 / imageHeight else { return nil }
        let pixelY = y * imageHeight
        for index in 0..<3 where pixelY <= boardY(index, at: x * imageWidth) + 20 {
            return index
        }
        return 3
    }

    /// Converts a top-left viewport drop point into the same aspect-fill
    /// artwork coordinates used to render the room on every display shape.
    static func shelf(atViewport point: CGPoint, size: CGSize) -> Int? {
        guard size.width > 0, size.height > 0 else { return nil }
        let scale = max(size.width / imageWidth, size.height / imageHeight)
        let width = imageWidth * scale, height = imageHeight * scale
        let x = (point.x + (width - size.width) / 2) / width
        let y = (point.y + (height - size.height) / 2) / height
        return shelf(at: x, y: y)
    }

    /// Paginates every file on its assigned visible tier. Page indices are
    /// keyed by visible tier, and invalid indices wrap into the valid range.
    static func placements(files: [LibraryFile], pages: [Int: Int] = [:]) -> [ShelfBookPlacement] {
        var result: [ShelfBookPlacement] = []
        for tier in tiers {
            let shelfFiles = files.filter { visibleTier(forLegacyShelf: $0.shelf) == tier.index }
            let capacity = tier.slots.count
            guard capacity > 0, !shelfFiles.isEmpty else { continue }
            let count = (shelfFiles.count + capacity - 1) / capacity
            let page = ((pages[tier.index] ?? 0) % count + count) % count
            let start = page * capacity
            for (slotIndex, file) in shelfFiles.dropFirst(start).prefix(capacity).enumerated() {
                result.append(ShelfBookPlacement(file: file, shelf: tier.index,
                                                 slot: tier.slots[slotIndex], page: page,
                                                 pageCount: count,
                                                 rotation: [-2.5, 1.6, -1.2, 2.0, -1.8][slotIndex % 5]))
            }
        }
        return result
    }

    /// Visual arrangement for the room artwork. Each saved shelf assignment is
    /// mapped to a real shelf row and every cover is bottom-aligned to it.
    static func roomPlacements(files: [LibraryFile], pages: [Int: Int] = [:]) -> [ShelfBookPlacement] {
        var result: [ShelfBookPlacement] = []
        for tier in roomTiers {
            let shelfFiles = files.filter { visibleTier(forLegacyShelf: $0.shelf) == tier.index }
            let capacity = tier.slots.count
            guard !shelfFiles.isEmpty else { continue }
            let count = (shelfFiles.count + capacity - 1) / capacity
            let page = ((pages[tier.index] ?? 0) % count + count) % count
            var nextEdge = tier.slots[0].x * imageWidth
            for (index, file) in shelfFiles.dropFirst(page * capacity).prefix(capacity).enumerated() {
                let frame = tier.slots[index]
                let width = frame.width * imageWidth
                let margins = file.shelfMargins
                let x = nextEdge - width * margins.left
                let base = boardY(tier.index, at: x + width / 2)
                let slot = ShelfBookSlot(x: x / imageWidth, y: base / imageHeight - frame.height,
                                         width: frame.width, height: frame.height)
                nextEdge = x + width * (1 - margins.right) + 3
                result.append(ShelfBookPlacement(file: file, shelf: tier.index,
                    slot: slot, page: page, pageCount: count,
                    rotation: atan(Double(boards[tier.index].right - boards[tier.index].left) / 730) * 180 / .pi))
            }
        }
        return result
    }

    static func roomPageCount(files: [LibraryFile], shelf: Int) -> Int {
        guard let tier = roomTiers.first(where: { $0.index == shelf }) else { return 0 }
        let count = files.filter { visibleTier(forLegacyShelf: $0.shelf) == shelf }.count
        return count == 0 ? 0 : (count + tier.slots.count - 1) / tier.slots.count
    }

    static func pageCount(files: [LibraryFile], shelf: Int) -> Int {
        guard let tier = tiers.first(where: { $0.index == shelf }) else { return 0 }
        let count = files.reduce(into: 0) { total, file in
            if visibleTier(forLegacyShelf: file.shelf) == shelf { total += 1 }
        }
        return count == 0 ? 0 : (count + tier.slots.count - 1) / tier.slots.count
    }

    private static func makeTier(index: Int, bottom: CGFloat,
                                 frames: [(CGFloat, CGFloat, CGFloat, CGFloat)]) -> ShelfTier {
        ShelfTier(index: index, bottomY: bottom,
                  slots: frames.map { x, y, width, height in
                      ShelfBookSlot(x: x / imageWidth, y: y / imageHeight,
                                    width: width / imageWidth, height: height / imageHeight)
                  })
    }
}
