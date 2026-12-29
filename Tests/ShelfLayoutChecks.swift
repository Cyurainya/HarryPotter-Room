import Foundation

/// Standalone checks that can be called from the repository's check harness.
enum ShelfLayoutChecks {
    static func run() {
        let room = CGSize(width: 2528, height: 1680)
        precondition(ShelfLayout.isFire(CGPoint(x: 2160, y: 956), artwork: room))
        precondition(!ShelfLayout.isFire(CGPoint(x: 454, y: 372), artwork: room))
        precondition(!ShelfLayout.isFire(CGPoint(x: 2160, y: 800), artwork: room))
        precondition(ShelfLayout.tiers.map(\.index) == [0, 1, 2, 3])
        precondition(ShelfLayout.visibleTier(forLegacyShelf: 3) == 3)
        precondition(ShelfLayout.visibleTier(forLegacyShelf: 4) == 3)
        precondition(ShelfLayout.shelf(at: 600 / ShelfLayout.imageWidth, y: 400 / ShelfLayout.imageHeight) == 0)
        precondition(ShelfLayout.shelf(at: 600 / ShelfLayout.imageWidth, y: 600 / ShelfLayout.imageHeight) == 1)
        precondition(ShelfLayout.shelf(at: 600 / ShelfLayout.imageWidth, y: 800 / ShelfLayout.imageHeight) == 2)
        precondition(ShelfLayout.shelf(at: 600 / ShelfLayout.imageWidth, y: 1000 / ShelfLayout.imageHeight) == 3)
        precondition(ShelfLayout.shelf(at: 200 / ShelfLayout.imageWidth, y: 400 / ShelfLayout.imageHeight) == nil)

        // Every part of the visible cabinet accepts files, including boards,
        // side edges, and gaps that the previous disjoint ranges rejected.
        for (y, shelf) in [(280, 0), (440, 0), (520, 1), (610, 1), (720, 2), (790, 2), (920, 3), (1180, 3)] {
            for x in [310, 600, 1130] {
                precondition(ShelfLayout.shelf(at: CGFloat(x) / ShelfLayout.imageWidth,
                                              y: CGFloat(y) / ShelfLayout.imageHeight) == shelf)
            }
        }
        precondition(ShelfLayout.shelf(at: 0.8, y: 0.4) == nil)
        for tier in ShelfLayout.roomTiers {
            for slot in tier.slots {
                let x = slot.x + slot.width / 2
                let base = (slot.y + slot.height) * ShelfLayout.imageHeight
                precondition(abs(base - ShelfLayout.boardY(tier.index, at: x * ShelfLayout.imageWidth)) < 0.01)
                precondition(ShelfLayout.shelf(at: x, y: slot.y) == tier.index)
                precondition(ShelfLayout.shelf(at: x, y: slot.y + slot.height) == tier.index)
            }
        }
        // Round-trip artwork points through aspect-fill on a 16:10 desktop,
        // 16:9 display, and the standard native preview window.
        for size in [CGSize(width: 1440, height: 900), CGSize(width: 1920, height: 1080), CGSize(width: 1440, height: 957)] {
            let scale = max(size.width / ShelfLayout.imageWidth, size.height / ShelfLayout.imageHeight)
            let w = ShelfLayout.imageWidth * scale, h = ShelfLayout.imageHeight * scale
            for (index, y) in [400, 600, 800, 1000].enumerated() {
                let point = CGPoint(x: 600 * scale - (w - size.width) / 2,
                                    y: CGFloat(y) * scale - (h - size.height) / 2)
                precondition(ShelfLayout.shelf(atViewport: point, size: size) == index)
            }
        }
        precondition(ShelfLayout.shelf(atViewport: .zero, size: .zero) == nil)

        var files: [LibraryFile] = []
        for index in 0..<15 {
            let shelf: Int
            if index < 7 { shelf = 0 }
            else if index < 12 { shelf = 2 }
            else if index == 12 { shelf = 3 }
            else { shelf = 4 }
            files.append(LibraryFile(id: UUID(), name: "Book-\(index).pdf", storedName: "\(index).pdf",
                                     size: 1, addedAt: Date(timeIntervalSince1970: TimeInterval(index)), shelf: shelf))
        }
        precondition(ShelfLayout.pageCount(files: files, shelf: 0) == 3)
        precondition(ShelfLayout.pageCount(files: files, shelf: 2) == 2)
        precondition(ShelfLayout.pageCount(files: files, shelf: 3) == 3)
        let firstPage = ShelfLayout.placements(files: files)
        precondition(firstPage.count == 3 + 3 + 1)
        precondition(names(firstPage, shelf: 3) == ["Book-12.pdf"])
        let nextPage = ShelfLayout.placements(files: files, pages: [0: 1, 3: 1])
        precondition(names(nextPage, shelf: 0) == ["Book-3.pdf", "Book-4.pdf", "Book-5.pdf"])
        precondition(names(nextPage, shelf: 3) == ["Book-13.pdf"])
        let wrappedPage = ShelfLayout.placements(files: files, pages: [0: -1])
        precondition(names(wrappedPage, shelf: 0) == ["Book-6.pdf"])

        for tier in ShelfLayout.tiers {
            let frames = tier.slots
            precondition(frames.allSatisfy { $0.x >= 0 && $0.y >= 0 && $0.x + $0.width <= 1 && $0.y + $0.height <= 1 })
            for i in frames.indices {
                for j in frames.indices where j > i {
                    precondition(!overlaps(frames[i], frames[j]), "Shelf slots overlap on tier \(tier.index)")
                }
            }
        }
    }

    private static func overlaps(_ a: ShelfBookSlot, _ b: ShelfBookSlot) -> Bool {
        a.x < b.x + b.width && b.x < a.x + a.width && a.y < b.y + b.height && b.y < a.y + a.height
    }

    private static func names(_ placements: [ShelfBookPlacement], shelf: Int) -> [String] {
        placements.filter { $0.shelf == shelf }.map { $0.file.name }
    }
}
