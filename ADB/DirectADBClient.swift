import Foundation
import Network
import Security

/// Client TCP ADB thuần Swift nói trực tiếp giao thức dây chính thức của Google (CNXN/AUTH/OPEN/OKAY/WRTE/CLSE).
/// Gửi nguyên văn "shell:<command>\0" giống hệt adb.exe trên Windows — không qua lớp bọc args của thư viện ngoài.
final class DirectADBClient {
    private static let cmdCNXN: UInt32 = 0x4E584E43 // "CNXN"
    private static let cmdAUTH: UInt32 = 0x48545541 // "AUTH"
    private static let cmdOPEN: UInt32 = 0x4E45504F // "OPEN"
    private static let cmdOKAY: UInt32 = 0x59414B4F // "OKAY"
    private static let cmdCLSE: UInt32 = 0x45534C43 // "CLSE"
    private static let cmdWRTE: UInt32 = 0x45545257 // "WRTE"

    private static let adbVersion: UInt32 = 0x01000001
    private static let maxData: UInt32 = 256 * 1024
    private static let authToken: UInt32 = 1
    private static let authSignature: UInt32 = 2
    private static let authRSAPublicKey: UInt32 = 3

    private static let sha1DigestInfoPrefix: [UInt8] = [
        0x30, 0x21, 0x30, 0x09, 0x06, 0x05, 0x2B, 0x0E,
        0x03, 0x02, 0x1A, 0x05, 0x00, 0x04, 0x14
    ]

    private struct Packet {
        let command: UInt32
        let arg0: UInt32
        let arg1: UInt32
        let payload: Data
    }

    private let host: String
    private let port: UInt16
    private let privateKey: SecKey
    private let publicKey: SecKey
    private let queue = DispatchQueue(label: "adbbox.direct.adb")
    private var connection: NWConnection?
    private var nextLocalId: UInt32 = 1
    private(set) var isConnected = false

    init(host: String, port: UInt16, privateKey: SecKey, publicKey: SecKey) {
        self.host = host
        self.port = port
        self.privateKey = privateKey
        self.publicKey = publicKey
    }

    // MARK: - Public API

    func connect(timeout: TimeInterval = 45) async throws {
        guard let nwPort = NWEndpoint.Port(rawValue: port) else {
            throw Self.makeError("Cổng ADB không hợp lệ: \(port)")
        }

        let conn = NWConnection(host: NWEndpoint.Host(host), port: nwPort, using: .tcp)
        connection = conn
        try await waitReady(conn, timeout: min(timeout, 12))

        // Gửi CNXN
        try await sendPacket(
            command: Self.cmdCNXN,
            arg0: Self.adbVersion,
            arg1: Self.maxData,
            payload: Data("host::\0".utf8)
        )

        var sentSignature = false
        var sentPublicKey = false
        let deadline = Date().addingTimeInterval(timeout)

        while Date() < deadline {
            let remaining = max(1, deadline.timeIntervalSinceNow)
            let pkt = try await readPacket(timeout: remaining)

            switch pkt.command {
            case Self.cmdCNXN:
                isConnected = true
                return

            case Self.cmdAUTH where pkt.arg0 == Self.authToken:
                if !sentSignature {
                    sentSignature = true
                    let signature = try signToken(pkt.payload)
                    try await sendPacket(
                        command: Self.cmdAUTH,
                        arg0: Self.authSignature,
                        arg1: 0,
                        payload: signature
                    )
                } else if !sentPublicKey {
                    sentPublicKey = true
                    let pubKeyPayload = try encodeAndroidRSAPublicKey(comment: "ADBBox-iPhone")
                    try await sendPacket(
                        command: Self.cmdAUTH,
                        arg0: Self.authRSAPublicKey,
                        arg1: 0,
                        payload: pubKeyPayload
                    )
                } else {
                    throw Self.makeError("cannot authenticate \(host):\(port)")
                }

            default:
                continue
            }
        }

        close()
        throw Self.makeError("timeout waiting for CNXN from \(host):\(port)")
    }

    func executeShell(_ command: String, timeout: TimeInterval = 20) async throws -> String {
        guard isConnected, connection != nil else {
            throw Self.makeError("not connected")
        }

        let localId = nextLocalId
        nextLocalId &+= 1
        if nextLocalId == 0 { nextLocalId = 1 }

        // Gửi nguyên văn "shell:<command>\0" — y hệt adb.exe trên Windows!
        let destination = "shell:\(command)\0"
        try await sendPacket(
            command: Self.cmdOPEN,
            arg0: localId,
            arg1: 0,
            payload: Data(destination.utf8)
        )

        var remoteId: UInt32 = 0
        var output = Data()
        let deadline = Date().addingTimeInterval(timeout)

        while Date() < deadline {
            let remaining = max(0.5, deadline.timeIntervalSinceNow)
            let pkt: Packet
            do {
                pkt = try await readPacket(timeout: remaining)
            } catch {
                if !output.isEmpty { break }
                throw error
            }

            switch pkt.command {
            case Self.cmdOKAY:
                if pkt.arg1 == localId {
                    remoteId = pkt.arg0
                }

            case Self.cmdWRTE:
                if pkt.arg1 == localId {
                    if remoteId == 0 { remoteId = pkt.arg0 }
                    output.append(pkt.payload)
                    // Bắt buộc trả OKAY sau mỗi gói WRTE để adbd gửi tiếp dữ liệu
                    try await sendPacket(
                        command: Self.cmdOKAY,
                        arg0: localId,
                        arg1: remoteId,
                        payload: Data()
                    )
                }

            case Self.cmdCLSE:
                if pkt.arg1 == localId || (remoteId != 0 && pkt.arg0 == remoteId) {
                    let closeRemote = remoteId != 0 ? remoteId : pkt.arg0
                    try? await sendPacket(
                        command: Self.cmdCLSE,
                        arg0: localId,
                        arg1: closeRemote,
                        payload: Data()
                    )
                    return String(data: output, encoding: .utf8) ?? String(decoding: output, as: UTF8.self)
                }

            default:
                continue
            }
        }

        return String(data: output, encoding: .utf8) ?? String(decoding: output, as: UTF8.self)
    }

    /// Mở luồng nhị phân trực tiếp (mặc định dùng "exec:" giống adb exec-out để KHÔNG bị PTY chèn \r\n làm hỏng video H.264)
    func streamShell(
        _ command: String,
        useExec: Bool = true,
        shouldStop: @escaping () -> Bool,
        onChunk: @escaping (Data) -> Void
    ) async throws {
        guard isConnected, connection != nil else {
            throw Self.makeError("not connected")
        }

        let localId = nextLocalId
        nextLocalId &+= 1
        if nextLocalId == 0 { nextLocalId = 1 }

        let prefix = useExec ? "exec:" : "shell:"
        let destination = "\(prefix)\(command)\0"
        try await sendPacket(
            command: Self.cmdOPEN,
            arg0: localId,
            arg1: 0,
            payload: Data(destination.utf8)
        )

        var remoteId: UInt32 = 0
        while isConnected && !shouldStop() {
            let pkt = try await readPacket(timeout: 8)
            switch pkt.command {
            case Self.cmdOKAY:
                if pkt.arg1 == localId {
                    remoteId = pkt.arg0
                }
            case Self.cmdWRTE:
                if pkt.arg1 == localId {
                    if remoteId == 0 { remoteId = pkt.arg0 }
                    if !pkt.payload.isEmpty {
                        onChunk(pkt.payload)
                    }
                    try await sendPacket(
                        command: Self.cmdOKAY,
                        arg0: localId,
                        arg1: remoteId,
                        payload: Data()
                    )
                }
            case Self.cmdCLSE:
                if pkt.arg1 == localId || (remoteId != 0 && pkt.arg0 == remoteId) {
                    let closeRemote = remoteId != 0 ? remoteId : pkt.arg0
                    try? await sendPacket(
                        command: Self.cmdCLSE,
                        arg0: localId,
                        arg1: closeRemote,
                        payload: Data()
                    )
                    return
                }
            default:
                continue
            }
        }

        if remoteId != 0 {
            try? await sendPacket(
                command: Self.cmdCLSE,
                arg0: localId,
                arg1: remoteId,
                payload: Data()
            )
        }
    }

    func close() {
        isConnected = false
        connection?.cancel()
        connection = nil
    }

    // MARK: - Low-level TCP Transport

    private func waitReady(_ conn: NWConnection, timeout: TimeInterval) async throws {
        try await withCheckedThrowingContinuation { (continuation: CheckedContinuation<Void, Error>) in
            let lock = NSLock()
            var finished = false
            func finish(_ result: Result<Void, Error>) {
                lock.lock()
                guard !finished else {
                    lock.unlock()
                    return
                }
                finished = true
                lock.unlock()
                continuation.resume(with: result)
            }

            conn.stateUpdateHandler = { state in
                switch state {
                case .ready:
                    finish(.success(()))
                case .failed(let error):
                    finish(.failure(error))
                case .cancelled:
                    finish(.failure(Self.makeError("Kết nối đã bị hủy.")))
                default:
                    break
                }
            }

            conn.start(queue: queue)
            queue.asyncAfter(deadline: .now() + timeout) {
                finish(.failure(Self.makeError("failed to connect to '\(self.host):\(self.port)': timeout")))
            }
        }
    }

    private func sendPacket(command: UInt32, arg0: UInt32, arg1: UInt32, payload: Data) async throws {
        guard let conn = connection else {
            throw Self.makeError("Kết nối TCP đã đóng.")
        }

        let checksum = payload.reduce(UInt32(0)) { $0 &+ UInt32($1) }
        let magic = command ^ 0xFFFFFFFF

        var packet = Data(capacity: 24 + payload.count)
        packet.appendLittleEndian(command)
        packet.appendLittleEndian(arg0)
        packet.appendLittleEndian(arg1)
        packet.appendLittleEndian(UInt32(payload.count))
        packet.appendLittleEndian(checksum)
        packet.appendLittleEndian(magic)
        packet.append(payload)

        try await withCheckedThrowingContinuation { (continuation: CheckedContinuation<Void, Error>) in
            conn.send(content: packet, completion: .contentProcessed { error in
                if let error {
                    continuation.resume(throwing: error)
                } else {
                    continuation.resume()
                }
            })
        }
    }

    private func readPacket(timeout: TimeInterval) async throws -> Packet {
        let header = try await readExact(count: 24, timeout: timeout)
        let command = header.readUInt32LE(at: 0)
        let arg0 = header.readUInt32LE(at: 4)
        let arg1 = header.readUInt32LE(at: 8)
        let length = Int(header.readUInt32LE(at: 12))
        let payload = length > 0 ? try await readExact(count: length, timeout: timeout) : Data()
        return Packet(command: command, arg0: arg0, arg1: arg1, payload: payload)
    }

    private func readExact(count: Int, timeout: TimeInterval) async throws -> Data {
        guard let conn = connection else {
            throw Self.makeError("Kết nối TCP đã đóng.")
        }
        var buffer = Data(capacity: count)
        let deadline = Date().addingTimeInterval(timeout)

        while buffer.count < count {
            let need = count - buffer.count
            let remaining = deadline.timeIntervalSinceNow
            if remaining <= 0 {
                throw Self.makeError("timeout reading from \(host):\(port)")
            }

            let chunk = try await receiveOnce(conn: conn, maxLength: need, timeout: remaining)
            if chunk.isEmpty {
                throw Self.makeError("Android Box đã đóng kết nối.")
            }
            buffer.append(chunk)
        }
        return buffer
    }

    private func receiveOnce(conn: NWConnection, maxLength: Int, timeout: TimeInterval) async throws -> Data {
        try await withCheckedThrowingContinuation { (continuation: CheckedContinuation<Data, Error>) in
            let lock = NSLock()
            var finished = false
            func finish(_ result: Result<Data, Error>) {
                lock.lock()
                guard !finished else {
                    lock.unlock()
                    return
                }
                finished = true
                lock.unlock()
                continuation.resume(with: result)
            }

            conn.receive(minimumIncompleteLength: 1, maximumLength: maxLength) { data, _, isComplete, error in
                if let data, !data.isEmpty {
                    finish(.success(data))
                } else if let error {
                    finish(.failure(error))
                } else if isComplete {
                    finish(.success(Data()))
                } else {
                    finish(.failure(Self.makeError("Không nhận được dữ liệu từ Box.")))
                }
            }

            queue.asyncAfter(deadline: .now() + timeout) {
                finish(.failure(Self.makeError("timeout")))
            }
        }
    }

    // MARK: - ADB RSA Signing & Android RSAPublicKey Encoding

    private func signToken(_ token: Data) throws -> Data {
        guard token.count == 20 else {
            throw Self.makeError("AUTH token không hợp lệ (\(token.count) bytes).")
        }
        // PKCS#1 v1.5 padding cho SHA-1 DigestInfo (256 bytes cho RSA-2048)
        let keySize = SecKeyGetBlockSize(privateKey)
        let paddingLen = keySize - 3 - Self.sha1DigestInfoPrefix.count - token.count
        guard paddingLen >= 8 else {
            throw Self.makeError("Kích thước khóa RSA không hợp lệ.")
        }

        var block = Data(capacity: keySize)
        block.append(0x00)
        block.append(0x01)
        block.append(contentsOf: Array(repeating: 0xFF, count: paddingLen))
        block.append(0x00)
        block.append(contentsOf: Self.sha1DigestInfoPrefix)
        block.append(token)

        var error: Unmanaged<CFError>?
        guard let signed = SecKeyCreateSignature(privateKey, .rsaSignatureRaw, block as CFData, &error) as Data? else {
            throw error?.takeRetainedValue() ?? Self.makeError("Không ký được AUTH token.")
        }
        return signed
    }

    private func encodeAndroidRSAPublicKey(comment: String) throws -> Data {
        var error: Unmanaged<CFError>?
        guard let pubData = SecKeyCopyExternalRepresentation(publicKey, &error) as Data? else {
            throw error?.takeRetainedValue() ?? Self.makeError("Không xuất được public key RSA.")
        }

        let (modulusBE, exponentBE) = try Self.parsePKCS1RSAPublicKey(pubData)
        guard modulusBE.count == 256 else {
            throw Self.makeError("Chỉ hỗ trợ khóa RSA 2048-bit (hiện \(modulusBE.count * 8)-bit).")
        }

        // Convert modulus (big-endian 256 bytes) -> 64 little-endian UInt32 words
        let modulusBytes = Array(modulusBE.reversed())
        var n = [UInt32](repeating: 0, count: 64)
        for i in 0..<64 {
            let b = i * 4
            n[i] = UInt32(modulusBytes[b])
                | (UInt32(modulusBytes[b + 1]) << 8)
                | (UInt32(modulusBytes[b + 2]) << 16)
                | (UInt32(modulusBytes[b + 3]) << 24)
        }

        let exponent = exponentBE.reduce(UInt32(0)) { ($0 << 8) | UInt32($1) }
        let n0inv = Self.computeN0Inv(n[0])
        let rr = Self.computeRR(modulus: n)

        // Android RSAPublicKey struct: len(4) + n0inv(4) + n(256) + rr(256) + exponent(4) = 524 bytes
        var raw = Data(capacity: 524)
        raw.appendLittleEndian(UInt32(64))
        raw.appendLittleEndian(n0inv)
        for word in n { raw.appendLittleEndian(word) }
        for word in rr { raw.appendLittleEndian(word) }
        raw.appendLittleEndian(exponent)

        let b64 = raw.base64EncodedString()
        return Data("\(b64) \(comment)\0".utf8)
    }

    /// n0inv = -n0^(-1) mod 2^32 (Newton's method)
    private static func computeN0Inv(_ n0: UInt32) -> UInt32 {
        var inv: UInt32 = 1
        for _ in 0..<32 {
            inv = inv &* (2 &- n0 &* inv)
        }
        return 0 &- inv
    }

    /// rr = (2^4096) mod n, tính bằng 4096 bước nhân đôi + trừ modulus
    private static func computeRR(modulus n: [UInt32]) -> [UInt32] {
        var r = [UInt32](repeating: 0, count: 64)
        r[0] = 1
        for _ in 0..<4096 {
            // r = r << 1
            var carry: UInt32 = 0
            for i in 0..<64 {
                let nextCarry = r[i] >> 31
                r[i] = (r[i] << 1) | carry
                carry = nextCarry
            }
            // if carry == 1 || r >= n { r -= n }
            if carry != 0 || compareWords(r, n) >= 0 {
                var borrow: UInt64 = 0
                for i in 0..<64 {
                    let a = UInt64(r[i])
                    let b = UInt64(n[i]) + borrow
                    if a >= b {
                        r[i] = UInt32(a - b)
                        borrow = 0
                    } else {
                        r[i] = UInt32((a + (1 << 32)) - b)
                        borrow = 1
                    }
                }
            }
        }
        return r
    }

    private static func compareWords(_ a: [UInt32], _ b: [UInt32]) -> Int {
        for i in stride(from: 63, through: 0, by: -1) {
            if a[i] != b[i] { return a[i] > b[i] ? 1 : -1 }
        }
        return 0
    }

    /// Parse DER PKCS#1 RSAPublicKey (SEQUENCE { modulus INTEGER, exponent INTEGER })
    private static func parsePKCS1RSAPublicKey(_ data: Data) throws -> (modulus: Data, exponent: Data) {
        let bytes = Array(data)
        var idx = 0

        func readTagAndLength(_ expectedTag: UInt8) throws -> Int {
            guard idx < bytes.count, bytes[idx] == expectedTag else {
                throw makeError("Dữ liệu public key RSA không đúng định dạng DER.")
            }
            idx += 1
            guard idx < bytes.count else { throw makeError("DER bị cắt ngắn.") }
            let lenByte = bytes[idx]
            idx += 1
            if (lenByte & 0x80) == 0 {
                return Int(lenByte)
            }
            let numBytes = Int(lenByte & 0x7F)
            guard numBytes > 0, numBytes <= 4, idx + numBytes <= bytes.count else {
                throw makeError("Độ dài DER không hợp lệ.")
            }
            var length = 0
            for _ in 0..<numBytes {
                length = (length << 8) | Int(bytes[idx])
                idx += 1
            }
            return length
        }

        _ = try readTagAndLength(0x30) // SEQUENCE
        let modLen = try readTagAndLength(0x02) // INTEGER (modulus)
        guard idx + modLen <= bytes.count else { throw makeError("Modulus bị cắt ngắn.") }
        var mod = Array(bytes[idx..<(idx + modLen)])
        idx += modLen
        while mod.count > 1 && mod.first == 0 { mod.removeFirst() }

        let expLen = try readTagAndLength(0x02) // INTEGER (exponent)
        guard idx + expLen <= bytes.count else { throw makeError("Exponent bị cắt ngắn.") }
        var exp = Array(bytes[idx..<(idx + expLen)])
        while exp.count > 1 && exp.first == 0 { exp.removeFirst() }

        return (Data(mod), Data(exp))
    }

    private static func makeError(_ message: String) -> NSError {
        NSError(domain: "DirectADB", code: -1, userInfo: [NSLocalizedDescriptionKey: message])
    }
}

private extension Data {
    mutating func appendLittleEndian(_ value: UInt32) {
        var le = value.littleEndian
        Swift.withUnsafeBytes(of: &le) { append(contentsOf: $0) }
    }

    func readUInt32LE(at offset: Int) -> UInt32 {
        UInt32(self[offset])
            | (UInt32(self[offset + 1]) << 8)
            | (UInt32(self[offset + 2]) << 16)
            | (UInt32(self[offset + 3]) << 24)
    }
}
