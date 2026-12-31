import Foundation

typealias JSON = [String:Any]

struct Rules: Codable {
    var countries: [String] = []
    var domains: [String] = []
    var ips: [String] = []
    var apps: [String] = []
    var count: Int { countries.count + domains.count + ips.count + apps.count }

    static func network(_ value: String) -> String? {
        let parts = value.components(separatedBy:"/")
        guard parts.count <= 2, isIP(parts[0]) else { return nil }
        let bits = parts[0].contains(":") ? 128 : 32
        guard let prefix = Int(parts.count == 1 ? String(bits) : parts[1]), (0...bits).contains(prefix) else { return nil }
        return parts[0] + "/" + String(prefix)
    }
    static func domain(_ value: String) -> String? {
        var host = value.lowercased()
        if host.hasPrefix("*.") { host.removeFirst(2) }
        if host.contains("://") { host = URLComponents(string:host)?.host ?? "" }
        return isDomain(host) ? host : nil
    }
}

struct Country: Identifiable {
    let id: String
    var suffix: String { id == "gb" ? "uk" : id }
    var name: String { Locale.current.localizedString(forRegionCode:id.uppercased()) ?? id.uppercased() }
    static func available(_ folder: URL) -> [Country] {
        let files = (try? FileManager.default.contentsOfDirectory(atPath:folder.path)) ?? []
        return files.compactMap { file -> Country? in
            guard file.hasPrefix("geoip-"), file.hasSuffix(".srs"), file.count == 12 else { return nil }
            let code = String(file.dropFirst(6).prefix(2))
            return code.allSatisfy({ $0.isASCII && $0.isLowercase }) ? Country(id:code) : nil
        }.sorted { $0.name.localizedCaseInsensitiveCompare($1.name) == .orderedAscending }
    }
}

enum Mode: String, CaseIterable { case tunnel = "Whole Mac", proxy = "Local proxy" }

struct Configuration {
    let node: Node
    let rules: Rules
    let mode: Mode
    var port = 20808
    var password = UUID().uuidString

    func data(geo: URL?, diagnostic: Bool = false) throws -> Data {
        var inbounds: [JSON] = []
        var routes: [JSON] = []
        if mode == .tunnel {
            inbounds.append(["type":"tun","tag":"device","auto_route":true,"stack":"mixed",
                "address":["172.29.254.1/30","fdab:9f21:412b::1/126"],"mtu":1400,"dns_mode":"hijack"])
            // Authenticated loopback probe always tests the server, independent of bypass rules.
            inbounds.append(["type":"mixed","tag":"probe","listen":"127.0.0.1","listen_port":port,
                             "users":[["username":"drake","password":password]]])
            routes.append(["inbound":"probe","outbound":"vpn"])
        } else {
            inbounds.append(["type":"mixed","tag":"local","listen":"127.0.0.1","listen_port":port])
        }
        routes.append(["action":"sniff","timeout":"400ms"])
        routes.append(["protocol":"dns","action":"hijack-dns"])
        if !rules.apps.isEmpty && mode == .tunnel {
            let paths = rules.apps.map { "^" + NSRegularExpression.escapedPattern(for:$0).replacingOccurrences(of:"\\/",with:"/") + "/" }
            routes.append(["process_path_regex":paths,"outbound":"direct"])
        }
        var suffixes = rules.domains
        var sets: [JSON] = []
        for code in rules.countries {
            guard code.count == 2, code.allSatisfy({ $0.isASCII && $0.isLowercase }) else { throw Issue("Invalid country code.") }
            suffixes.append(Country(id:code).suffix)
            if code == "ru" { suffixes.append("xn--p1ai") }
            let name = "geoip-\(code).srs"
            sets.append(["type":"local","tag":code,"format":"binary","path":geo?.appendingPathComponent(name).path ?? name])
        }
        if !suffixes.isEmpty { routes.append(["domain_suffix":suffixes,"outbound":"direct"]) }
        if !rules.ips.isEmpty || !sets.isEmpty {
            routes.append(["action":"resolve","strategy":"prefer_ipv4"])
        }
        routes.append(["ip_is_private":true,"outbound":"direct"])
        if !rules.ips.isEmpty { routes.append(["ip_cidr":rules.ips,"outbound":"direct"]) }
        if !sets.isEmpty { routes.append(["rule_set":rules.countries,"outbound":"direct"]) }
        let dns: JSON = ["servers":[
            ["type":"https","tag":"secure","server":"1.1.1.1","detour":"vpn"],
            ["type":"local","tag":"bootstrap"]
        ],"final":"secure","reverse_mapping":true,"strategy":"prefer_ipv4"]
        let route: JSON = ["rules":routes,"rule_set":sets,"final":"vpn","auto_detect_interface":mode == .tunnel,
                           "default_domain_resolver":"secure"]
        let cfg: JSON = ["log":["disabled":!diagnostic,"level":"info","timestamp":false] as JSON,
                         "inbounds":inbounds,"outbounds":[node.outbound,["type":"direct","tag":"direct"]],
                         "dns":dns,"route":route]
        return try JSONSerialization.data(withJSONObject:cfg,options:[.sortedKeys,.withoutEscapingSlashes])
    }
}
