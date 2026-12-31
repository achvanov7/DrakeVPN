import Foundation

enum TunnelService {
    static let label = "local.drakevpn.tunnel"
    static let folder = "/Library/PrivilegedHelperTools/" + label
    static let plist = "/Library/LaunchDaemons/" + label + ".plist"
    static func requirement(_ hash: String) -> String {
        "cdhash H\"\(hash)\""
    }
}

@objc(DrakeTunnelProtocol) protocol TunnelProtocol {
    func ping(reply: @escaping (Int) -> Void)
    func connect(_ data: Data, reply: @escaping (Bool) -> Void)
    func disconnect(reply: @escaping () -> Void)
}

// Only typed VPN fields cross the privilege boundary. Paths, executable names,
// inbound types, DNS configuration and engine options are chosen by the service.
struct TunnelRequest: Codable {
    let node: Node
    let rules: Rules
    let port: Int
    let password: String

    init(_ config: Configuration) {
        node = config.node
        rules = config.rules
        port = config.port
        password = config.password
    }

    static func decode(_ bytes: Data) throws -> Configuration {
        guard bytes.count <= 262144 else { throw Issue("Request exceeds size limit.") }
        let req = try JSONDecoder().decode(Self.self,from:bytes)
        let n = req.node, r = req.rules
        let safeToken: (String) -> Bool = { value in
            value.utf8.count <= 64 && value.allSatisfy { $0.isASCII && ($0.isLetter || $0.isNumber || "-_".contains($0)) }
        }
        guard (30000...49000).contains(req.port), UUID(uuidString:req.password) != nil,
              (1...65535).contains(n.port), isIP(n.host) || isDomain(n.host),
              isDomain(n.sni), UUID(uuidString:n.uuid) != nil,
              ["","xtls-rprx-vision"].contains(n.flow), safeToken(n.fingerprint),
              safeToken(n.publicKey), n.publicKey.count == 43, n.shortID.count <= 16,
              n.shortID.count.isMultiple(of:2), n.shortID.allSatisfy(\.isHexDigit),
              r.count <= 2048, r.countries.count <= 256,
              r.countries.allSatisfy({ $0.utf8.count == 2 && $0.allSatisfy { $0.isASCII && $0.isLowercase } }),
              r.domains.allSatisfy(isDomain), r.ips.allSatisfy({Rules.network($0) == $0}),
              r.apps.allSatisfy({ $0.hasPrefix("/") && $0.hasSuffix(".app") && $0.utf8.count < 4096 }) else {
            throw Issue("Invalid tunnel request.")
        }
        return Configuration(node:n,rules:r,mode:.tunnel,port:req.port,password:req.password)
    }
}
