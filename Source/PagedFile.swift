import Foundation
import Darwin

/// The on-disk snapshot never changes during the lifetime of a document.
/// Indices refer to original byte intervals, not to post-edit file offsets.
/// Thus inserts in early pages never invalidate later page boundaries.
final class PagedFile {
    static let threshold = 64 * 1024 * 1024
    static let standardSize = 512 * 1024
    private let source: FileHandle
    let size: Int
    let block: Int
    let count: Int
    let encoding: Encoding
    var bom: Bool { encoding == .bom }
    let cloned: Bool
    private var boundaries: [Int:Int] = [:]
    private var patches: [Int:Data] = [:]
    private(set) var current = 0
    private(set) var clonedOutput = false
    private(set) var dirty = false
    var editedBytes:Int { patches.values.reduce(0) { $0 + $1.count } }
    var catchup = false
    var bookmarksByPage: [Int:Set<Int>] = [:]

    init(url:URL,block:Int = PagedFile.standardSize,allowClone:Bool = true) throws {
        guard block >= 32, block % 4 == 0 else { throw CocoaError(.fileReadUnknown) }
        let fs = FileManager.default
        let dir = fs.temporaryDirectory.appendingPathComponent(UUID().uuidString,isDirectory:true)
        try fs.createDirectory(at:dir,withIntermediateDirectories:false,attributes:[.posixPermissions:0o700])
        defer { try? fs.removeItem(at:dir) }
        let temp = dir.appendingPathComponent("snapshot")
        let original = try FileHandle(forReadingFrom:url)
        defer { try? original.close() }
        var meta = stat()
        guard fstat(original.fileDescriptor,&meta) == 0, meta.st_mode & S_IFMT == S_IFREG else {
            throw CocoaError(.fileReadUnsupportedScheme)
        }
        let copied = allowClone && fclonefileat(original.fileDescriptor,AT_FDCWD,temp.path,UInt32(CLONE_NOOWNERCOPY)) == 0
        if !copied {
            // Other volumes / filesystems may not allow cloning. Never fall
            // back to a live mapping that could be invalidated by truncation.
            guard fs.createFile(atPath:temp.path,contents:nil,attributes:[.posixPermissions:0o600]) else {
                throw CocoaError(.fileWriteUnknown)
            }
            let target = try FileHandle(forWritingTo:temp)
            try Self.transfer(original,offset:0,count:Int(meta.st_size),to:target)
            try target.close()
        }
        let fd = try FileHandle(forReadingFrom:temp)
        // Unlink immediately. Even after a crash no path to user data remains.
        try fs.removeItem(at:temp)
        let length = try fd.seekToEnd()
        guard length == UInt64(meta.st_size), length > 0, length < UInt64(Int.max) else {
            throw CocoaError(.fileReadCorruptFile)
        }
        try fd.seek(toOffset:0)
        let head = try fd.read(upToCount:4) ?? Data()
        let format = Encoding.detect(head)
        let prefix = format.prefix.count
        if (Int(length)-prefix) % format.width != 0 { throw CocoaError(.fileReadInapplicableStringEncoding) }
        source = fd
        size = Int(length)
        self.block = block
        count = max(1,(Int(length)-prefix)/block)
        encoding = format
        cloned = copied
        boundaries[0] = prefix
        boundaries[count] = Int(length)
    }

    private static func transfer(_ input:FileHandle,offset:Int,count:Int,to output:FileHandle) throws {
        guard count >= 0 else { throw CocoaError(.fileReadCorruptFile) }
        try input.seek(toOffset:UInt64(offset))
        var left = count
        while left > 0 {
            try autoreleasepool {
                guard let data = try input.read(upToCount:min(1<<20,left)), !data.isEmpty else {
                    throw CocoaError(.fileReadCorruptFile)
                }
                try output.write(contentsOf:data)
                left -= data.count
            }
        }
    }


    // A search worker owns its sparse patches and boundary cache. pread()
    // does not disturb the offset used by a concurrent streaming Save As.
    private init(copy other:PagedFile) {
        source = other.source
        size = other.size
        block = other.block
        count = other.count
        encoding = other.encoding
        cloned = other.cloned
        boundaries = other.boundaries
        patches = other.patches
    }

    func snapshot(_ value:String) -> PagedFile {
        let copy = PagedFile(copy:self)
        if dirty { copy.patches[current] = encoding.body(value) }
        return copy
    }

    private func bytes(_ offset:Int,_ length:Int) throws -> Data {
        var data = Data(count:length)
        let fd = source.fileDescriptor
        try data.withUnsafeMutableBytes { (buffer:UnsafeMutableRawBufferPointer) in
            guard let ptr = buffer.baseAddress else { return }
            var i = 0
            while i < length {
                let n = pread(fd,ptr.advanced(by:i),length-i,off_t(offset+i))
                if n == -1 && errno == EINTR { continue }
                guard n > 0 else { throw CocoaError(.fileReadCorruptFile) }
                i += n
            }
        }
        return data
    }
    private func boundary(_ i:Int) throws -> Int {
        if let position = boundaries[i] { return position }
        guard i > 0, i < count else { throw CocoaError(.fileReadUnknown) }
        let base = encoding.prefix.count + i*block
        let step = encoding.width
        if step > 1 {
            // The block size is a multiple of four. Read one unit on each
            // side of the probe so a CRLF never straddles adjacent pages.
            let scan = min(block/2,8192) / step * step
            let data = try bytes(base-step,scan+2*step)
            let position = data.withUnsafeBytes { raw -> Int in
                func unit(_ offset:Int) -> UInt32 {
                    if step == 4 {
                        let x = raw.loadUnaligned(fromByteOffset:offset,as:UInt32.self)
                        return encoding == .le32 ? UInt32(littleEndian:x) : UInt32(bigEndian:x)
                    }
                    let x = raw.loadUnaligned(fromByteOffset:offset,as:UInt16.self)
                    return UInt32(encoding == .le ? UInt16(littleEndian:x) : UInt16(bigEndian:x))
                }
                if unit(0) == 10 || (unit(0) == 13 && unit(step) != 10) { return base }
                for p in stride(from:step,through:scan,by:step) {
                    let c = unit(p)
                    if c == 10 || c == 13 {
                        return base + p + (c == 13 && unit(p+step) == 10 ? step : 0)
                    }
                }
                return base + (step == 2 && (0xdc00...0xdfff).contains(unit(step)) ? step : 0)
            }
            boundaries[i] = position
            return position
        }
        let probe = try bytes(base-1,min(block/2,8192)+2)
        var cut = 1
        if probe[0] != 10 && !(probe[0] == 13 && probe[1] != 10) {
            // Prefer a complete logical line, but bound the look-ahead on
            // minified files. Never split a UTF-8 scalar or CRLF.
            if let n = probe[1..<(probe.count-1)].firstIndex(where:{$0 == 10 || $0 == 13}) {
                cut = n + ((probe[n] == 13 && probe[n+1] == 10) ? 2 : 1)
            } else {
                while cut < probe.count && probe[cut] & 0xc0 == 0x80 { cut += 1 }
                if cut > 4 { throw CocoaError(.fileReadInapplicableStringEncoding) }
            }
        }
        let value = base + cut - 1
        boundaries[i] = value
        return value
    }

    func interval(_ index:Int) throws -> Range<Int> {
        guard index >= 0, index < count else { throw CocoaError(.fileReadUnknown) }
        let a = try boundary(index), b = try boundary(index+1)
        guard a < b, b <= size else { throw CocoaError(.fileReadCorruptFile) }
        return a..<b
    }

    func page(_ index:Int) throws -> String {
        let range = try interval(index)
        let data = try patches[index] ?? bytes(range.lowerBound,range.count)
        return try encoding.decodeBody(data)
    }

    func modified() { if !catchup { dirty = true } }

    func commit(_ contents:String) throws {
        guard dirty else { return }
        let area = try interval(current)
        try Encoding.validateForWrite(contents,page:current+1)
        let data = encoding.body(contents)
        if data.count == area.count, try bytes(area.lowerBound,area.count) == data {
            patches.removeValue(forKey:current)
        } else { patches[current] = data }
        dirty = false
    }

    func switchTo(_ index:Int,contents:String) throws -> String {
        try commit(contents)
        let value = try page(index)
        current = index
        return value
    }

    /// Write a sibling staging file, then atomically rename. Never expose a
    /// partially streamed document even if the disk fills halfway through.
    func write(to destination:URL) throws {
        let fs = FileManager.default
        let scratch = destination.deletingLastPathComponent().appendingPathComponent(".swiftnote-"+UUID().uuidString)
        let intervals = try patches.keys.sorted().map { (try interval($0),patches[$0]!) }
        let aligned = intervals.allSatisfy { $0.0.count == $0.1.count }
        clonedOutput = aligned && fclonefileat(source.fileDescriptor,AT_FDCWD,scratch.path,
                                                   UInt32(CLONE_NOOWNERCOPY)) == 0
        if !clonedOutput {
            let fd = open(scratch.path,O_WRONLY|O_CREAT|O_EXCL|O_CLOEXEC,0o600)
            guard fd != -1 else { throw NSError(domain:NSPOSIXErrorDomain,code:Int(errno)) }
            Darwin.close(fd)
        }
        defer { try? fs.removeItem(at:scratch) }
        if chmod(scratch.path,0o600) != 0 { throw CocoaError(.fileWriteNoPermission) }
        let output = try FileHandle(forWritingTo:scratch)
        var offset = 0
        for (range,value) in intervals {
            if clonedOutput { try output.seek(toOffset:UInt64(range.lowerBound)) }
            else { try Self.transfer(source,offset:offset,count:range.lowerBound-offset,to:output) }
            try output.write(contentsOf:value)
            offset = range.upperBound
        }
        if !clonedOutput { try Self.transfer(source,offset:offset,count:size-offset,to:output) }
        try output.synchronize()
        try output.close()
        if rename(scratch.path,destination.path) != 0 { throw NSError(domain:NSPOSIXErrorDomain,code:Int(errno)) }
    }
}
