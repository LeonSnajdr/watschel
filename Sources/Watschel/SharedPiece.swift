import CoreTransferable
import UniformTypeIdentifiers
import WatschelCore

extension UTType {
    /// Declared in Info.plist.
    static let duckClothes = UTType(exportedAs: "io.github.leonsnajdr.watschel.clothes")
}

/// A painted piece as a file, to give it to somebody else.
struct SharedPiece: Transferable {
    let piece: Piece

    init(_ piece: Piece) { self.piece = piece }

    init(contentsOf url: URL) throws {
        let size = try url.resourceValues(forKeys: [.fileSizeKey]).fileSize ?? 0
        guard size < 100_000 else { throw CocoaError(.fileReadTooLarge) }
        piece = try JSONDecoder().decode(Piece.self, from: Data(contentsOf: url))
    }

    static var transferRepresentation: some TransferRepresentation {
        FileRepresentation(exportedContentType: .duckClothes) { shared in
            let folder = URL.temporaryDirectory.appending(path: UUID().uuidString)
            try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
            let url = folder.appending(path: "Entenkleidung.watschel")
            try JSONEncoder().encode(shared.piece).write(to: url)
            return SentTransferredFile(url)
        }
    }
}
