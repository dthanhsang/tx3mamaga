import Foundation
import Network

enum ADBError: LocalizedError {
    case invalidPort, connectionFailed(String), timeout, unsupportedAuthentication
    var errorDescription: String? {
        switch self {
        case .invalidPort: return "Cổng không hợp lệ."
        case .connectionFailed(let message): return "Không kết nối được: \(message)"
        case .timeout: return "Hết thời gian chờ ADB."
        case .unsupportedAuthentication:
            return "Thiết bị yêu cầu ADB RSA authentication. Bản khung này chưa hoàn tất quy trình ký RSA."
        }
    }
}

/// Transport foundation for legacy ADB-over-TCP.
/// Important: a TCP connection to port 5555 alone does not establish an ADB session.
/// Production ADB requires CNXN/AUTH/OPEN/WRTE/OKAY/CLSE packet handling and RSA key management.
final class ADBClient {
    private var connection: NWConnection?

    func connect(ip: String, port: UInt16 = 5555,
                 completion: @escaping (Result<Void, Error>) -> Void) {
        guard let nwPort = NWEndpoint.Port(rawValue: port) else {
            completion(.failure(ADBError.invalidPort)); return
        }
        let conn = NWConnection(host: NWEndpoint.Host(ip), port: nwPort, using: .tcp)
        connection = conn
        conn.stateUpdateHandler = { state in
            switch state {
            case .ready: completion(.success(()))
            case .failed(let error): completion(.failure(ADBError.connectionFailed(error.localizedDescription)))
            case .cancelled: break
            default: break
            }
        }
        conn.start(queue: .global(qos: .userInitiated))
    }

    func disconnect() {
        connection?.cancel()
        connection = nil
    }
}
