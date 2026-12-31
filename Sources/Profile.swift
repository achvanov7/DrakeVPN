import Foundation
import Security
import Darwin

struct Issue: LocalizedError {
    let errorDescription: String?
    init(_ message: String) { errorDescription = message }
}

func isIP(_ value: String) -> Bool {
    var v4 = in_addr(), v6 = in6_addr()
    return inet_pton(AF_INET, value, &v4) == 1 || inet_pton(AF_INET6, value, &v6) == 1
}

func isDomain(_ value: String) -> Bool {
    let parts = value.components(separatedBy: ".")
    return value.utf8.count <= 253 && parts.count > 1 && parts.last!.contains(where: \.isLetter) &&
        parts.allSatisfy { part in
            (1...63).contains(part.count) && part.first != "-" && part.last != "-" &&
            part.allSatisfy { $0.isASCII && ($0.isLetter || $0.isNumber || $0 == "-") }
        }
}

struct Node: Codable, Equatable {
    var name, host, uuid, flow, sni, fingerprint, publicKey, shortID: String
    var port: Int

    init?(_ link: String) {
        guard let u = URLComponents(string: link), u.scheme == "vless",
              var host = u.host, let port = u.port, (1...65535).contains(port),
              let id = u.user, UUID(uuidString: id) != nil else { return nil }
        host = host.trimmingCharacters(in: CharacterSet(charactersIn: "[]"))
        let q = Dictionary((u.queryItems ?? []).map { ($0.name, $0.value ?? "") }, uniquingKeysWith: { a,_ in a })
        let flow = q["flow"] ?? "", sid = q["sid"] ?? ""
        guard isIP(host) || isDomain(host), ["tcp","raw"].contains(q["type"] ?? "tcp"),
              q["security"] == "reality", (q["encryption"] ?? "none") == "none",
              ["","xtls-rprx-vision"].contains(flow), let sni = q["sni"], isDomain(sni),
              let key = q["pbk"], key.count == 43, sid.count <= 16, sid.count % 2 == 0,
              sid.allSatisfy(\.isHexDigit) else { return nil }
        self.host = host
        self.port = port
        self.uuid = id
        self.flow = flow
        self.sni = sni
        self.fingerprint = q["fp"] ?? "chrome"
        self.publicKey = key
        self.shortID = sid
        self.name = String((u.fragment?.isEmpty == false ? u.fragment! : "VLESS server").prefix(80))
    }

    var outbound: JSON {
        var value: JSON = ["type":"vless", "tag":"vpn", "server":host, "server_port":port,
            "uuid":uuid, "flow":flow, "tls":[
                "enabled":true, "server_name":sni,
                "utls":["enabled":true, "fingerprint":fingerprint] as JSON,
                "reality":["enabled":true, "public_key":publicKey, "short_id":shortID] as JSON
            ] as JSON]
        if !isIP(host) { value["domain_resolver"] = "bootstrap" }
        return value
    }
}

final class NoRedirect: NSObject, URLSessionTaskDelegate {
    func urlSession(_ session: URLSession, task: URLSessionTask, willPerformHTTPRedirection response: HTTPURLResponse,
                    newRequest request: URLRequest, completionHandler: @escaping (URLRequest?) -> Void) {
        completionHandler(nil)
    }
}

struct Profile: Codable {
    var url: String
    var nodes: [Node]
    var updated = Date()

    var canRefresh: Bool { URLComponents(string:url)?.scheme?.lowercased() == "https" }

    func preferredIndex(previous: Node?) -> Int {
        guard let previous else { return 0 }
        return nodes.firstIndex(of:previous) ?? nodes.firstIndex { $0.name == previous.name } ?? 0
    }

    static func parse(_ data: Data) throws -> [Node] {
        guard data.count < 2_000_000, var raw = String(data:data, encoding:.utf8) else { throw Issue("Invalid subscription data.") }
        if !raw.contains("://") {
            var base = raw.filter { !$0.isWhitespace }.replacingOccurrences(of:"-",with:"+").replacingOccurrences(of:"_",with:"/")
            while !base.count.isMultiple(of:4) { base += "=" }
            if let decoded = Data(base64Encoded:base) { raw = String(decoding:decoded,as:UTF8.self) }
        }
        let nodes = raw.split(whereSeparator: \.isNewline).compactMap { Node(String($0).trimmingCharacters(in:.whitespaces)) }
        guard !nodes.isEmpty else { throw Issue("No compatible VLESS TCP / REALITY servers found.") }
        return nodes
    }

    static func fetch(_ input: String) async throws -> Profile {
        let key = input.trimmingCharacters(in:.whitespacesAndNewlines)
        if let node = Node(key) { return Profile(url:key,nodes:[node]) }
        guard var u = URLComponents(string:key), u.scheme == "https", u.host != nil, u.user == nil else {
            throw Issue("Enter an HTTPS subscription or VLESS REALITY link.")
        }
        u.fragment = nil
        guard let url = u.url else { throw Issue("Invalid subscription link.") }
        var req = URLRequest(url:url, timeoutInterval:20)
        req.setValue("Happ/3.0.0",forHTTPHeaderField:"User-Agent")
        let config = URLSessionConfiguration.ephemeral
        config.urlCache = nil
        config.httpCookieStorage = nil
        let session = URLSession(configuration:config,delegate:NoRedirect(),delegateQueue:nil)
        defer { session.invalidateAndCancel() }
        let result: (Data,URLResponse)
        do { result = try await session.data(for:req) }
        catch { throw Issue("Couldn’t reach the subscription service. Check your connection.") }
        guard (result.1 as? HTTPURLResponse)?.statusCode == 200 else { throw Issue("Provider rejected the subscription. Check the link.") }
        return Profile(url:key, nodes:try parse(result.0))
    }
}

enum Vault {
    static let query: JSON = [kSecClass as String:kSecClassGenericPassword,
        kSecAttrService as String:"local.drakevpn.subscription", kSecAttrAccount as String:"primary"]
    static func load() throws -> Profile? {
        var q = query
        q[kSecReturnData as String] = true
        var result: CFTypeRef?
        let status = SecItemCopyMatching(q as CFDictionary, &result)
        if status == errSecItemNotFound { return nil }
        guard status == errSecSuccess, let data = result as? Data,
              let p = try? JSONDecoder().decode(Profile.self,from:data), !p.nodes.isEmpty else {
            throw Issue("Couldn’t read DrakeVPN’s Keychain entry.")
        }
        return p
    }
    static func save(_ profile: Profile) throws {
        var q = query
        q[kSecValueData as String] = try JSONEncoder().encode(profile)
        var status = SecItemAdd(q as CFDictionary, nil)
        if status == errSecDuplicateItem {
            status = SecItemUpdate(query as CFDictionary,[kSecValueData as String:q[kSecValueData as String]!] as CFDictionary)
        }
        guard status == errSecSuccess else { throw Issue("Couldn’t save the subscription to Keychain.") }
    }
    static func forget() throws {
        let status = SecItemDelete(query as CFDictionary)
        guard status == errSecSuccess || status == errSecItemNotFound else { throw Issue("Keychain removal failed.") }
    }
}
