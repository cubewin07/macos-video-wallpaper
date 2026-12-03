import Foundation

public struct ToolError: LocalizedError, CustomStringConvertible {
    public let description: String
    public var errorDescription: String? { description }
    public init(_ description: String) { self.description = description }
}

/// Pads a single-track .mov to about an hour by repeating its edit-list entry (frames are not copied).
/// Expects ffmpeg's layout: `moov` after `mdat`, version 0 headers, one edit-list entry.
public enum Pad {
    private typealias Atom = (kind: String, body: Data)

    private static func read32(_ data: Data, _ offset: Int) -> UInt32 {
        data.dropFirst(offset).prefix(4).reduce(0) { $0 << 8 | UInt32($1) }
    }

    private static func bytes(_ value: UInt32) -> Data {
        withUnsafeBytes(of: value.bigEndian) { Data($0) }
    }

    private static func atoms(_ data: Data) throws -> [Atom] {
        var result: [Atom] = []
        var offset = 0
        while offset + 8 <= data.count {
            let size = Int(read32(data, offset))
            guard size >= 8, size <= data.count - offset else { throw ToolError("unsupported atom size") }
            let start = data.startIndex + offset
            let kind = String(decoding: data[start + 4..<start + 8], as: UTF8.self)
            result.append((kind, Data(data[start + 8..<start + size])))
            offset += size
        }
        return result
    }

    private static func join(_ list: [Atom]) -> Data {
        list.reduce(into: Data()) { out, atom in
            out += bytes(UInt32(atom.body.count + 8)) + Data(atom.kind.utf8) + atom.body
        }
    }

    private static func body(_ kind: String, in list: [Atom]) throws -> Data {
        guard let atom = list.first(where: { $0.kind == kind }) else { throw ToolError("missing \(kind) atom") }
        return atom.body
    }

    private static func replacing32(_ data: Data, at offset: Int, with value: UInt32) throws -> Data {
        guard data.first == 0 else { throw ToolError("expected a version 0 header") }
        var copy = data
        copy.replaceSubrange(offset..<offset + 4, with: bytes(value))
        return copy
    }

    public static func pad(_ input: URL, to output: URL, seconds: Double = 3600) throws {
        var top = try atoms(Data(contentsOf: input, options: .mappedIfSafe))
        guard let movieIndex = top.firstIndex(where: { $0.kind == "moov" }), movieIndex == top.count - 1 else {
            throw ToolError("expected moov at the end of the file")
        }
        var movie = try atoms(top[movieIndex].body)
        let tracks = movie.indices.filter { movie[$0].kind == "trak" }
        guard tracks.count == 1 else { throw ToolError("expected exactly one track") }
        var track = try atoms(movie[tracks[0]].body)

        let editList = try body("elst", in: atoms(body("edts", in: track)))
        guard editList.count == 20, read32(editList, 0) == 0, read32(editList, 4) == 1 else {
            throw ToolError("expected a single edit-list entry")
        }
        let length = read32(editList, 8)
        let timescale = read32(try body("mvhd", in: movie), 12)
        guard length > 0, timescale > 0 else { throw ToolError("clip has no duration") }
        let repeats = max(1, UInt32((seconds * Double(timescale) / Double(length)).rounded(.up)))
        let total = length * repeats

        var newList = bytes(0) + bytes(repeats)
        for _ in 0..<repeats { newList += editList.dropFirst(8) }

        for i in track.indices {
            if track[i].kind == "edts" { track[i].body = join([("elst", newList)]) }
            if track[i].kind == "tkhd" { track[i].body = try replacing32(track[i].body, at: 20, with: total) }
        }
        movie[tracks[0]].body = join(track)
        for i in movie.indices where movie[i].kind == "mvhd" {
            movie[i].body = try replacing32(movie[i].body, at: 16, with: total)
        }
        top[movieIndex].body = join(movie)
        try join(top).write(to: output, options: .atomic)
    }
}
