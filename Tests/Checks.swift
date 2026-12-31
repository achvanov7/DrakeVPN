import Foundation

@main struct Checks {
    static func main() async throws {
        let folder = URL(fileURLWithPath:".build/deps/geo",isDirectory:true)
        let regions = Country.available(folder)
        precondition(regions.count > 220)
        precondition(Country(id:"gb").suffix == "uk")
        precondition(Rules.network("127.0.0.1") == "127.0.0.1/32")
        precondition(Rules.network("2001:db8::1/64") != nil)
        precondition(Rules.network("10.0.0.0/33") == nil && Rules.network("bad") == nil)
        precondition(Rules.domain("https://Example.com/some") == "example.com")
        precondition(Rules.domain("*.example.org") == "example.org" && Rules.domain("*") == nil)
        let fixture = "vless://11111111-2222-3333-4444-555555555555@192.0.2.1:443?type=tcp&security=reality&flow=xtls-rprx-vision&sni=example.org&pbk=" + String(repeating:"A",count:43) + "#Sample"
        let parsed = try Profile.parse(Data(Data(fixture.utf8).base64EncodedString().utf8))
        precondition(parsed.first?.name == "Sample")
        precondition(Node("vless://example.org") == nil)
        var node = parsed[0]
        if CommandLine.arguments.contains("--live") {
            let key = String(decoding:FileHandle.standardInput.readDataToEndOfFile(),as:UTF8.self)
            do { node = try await Profile.fetch(key).nodes[0] }
            catch { print(error.localizedDescription); exit(1) }
        }
        let all = Rules(countries:regions.map(\.id),domains:["example.org"],ips:["192.0.2.0/24","2001:db8::/32"],apps:["/Applications/Browser (One).app"])
        for mode in Mode.allCases {
            let data = try Configuration(node:node,rules:all,mode:mode).data(geo:folder)
            let cfg = try JSONSerialization.jsonObject(with:data) as! JSON
            let route = cfg["route"] as! JSON
            precondition((route["rule_set"] as! [JSON]).count == regions.count)
            precondition(route["final"] as? String == "vpn")
            let rules = route["rules"] as! [JSON]
            precondition(rules.contains { $0["process_path_regex"] != nil } == (mode == .tunnel))
            let p = Process(), pipe = Pipe()
            p.executableURL = URL(fileURLWithPath:".build/deps/sing-box")
            p.arguments = ["check","-c","stdin"]
            p.standardInput = pipe
            try p.run()
            pipe.fileHandleForWriting.write(data)
            pipe.fileHandleForWriting.closeFile()
            p.waitUntilExit()
            guard p.terminationStatus == 0 else { exit(1) }
        }
        print("PASS: parsing, validation, both engine configs, \(regions.count) GeoIP sets")
        if CommandLine.arguments.contains("--live") {
            let cases: [(Rules,String,Bool)] = [
                (Rules(),"1.1.1.1",false),
                (Rules(countries:["au"]),"1.1.1.1",true),
                (Rules(countries:["ch"]),"1.1.1.1",false),
                (Rules(ips:["1.1.1.1/32"]),"1.1.1.1",true),
                (Rules(domains:["cloudflare.com"]),"www.cloudflare.com",true),
                (Rules(countries:["au"]),"www.cloudflare.com",false),
                (Rules(countries:["ch"]),"www.google.ch",true)
            ]
            var success = true
            for (index,item) in cases.enumerated() {
                let (rules,dest,direct) = item
                let config = Configuration(node:node,rules:rules,mode:.proxy,port:36412)
                let data = try config.data(geo:folder,diagnostic:true)
                let p = Process(), pipe = Pipe(), out = Pipe()
                p.executableURL = URL(fileURLWithPath:".build/deps/sing-box")
                p.arguments = ["run","-c","stdin","--disable-color"]
                p.standardInput = pipe
                p.standardOutput = out
                p.standardError = out
                try p.run()
                pipe.fileHandleForWriting.write(data)
                pipe.fileHandleForWriting.closeFile()
                try await Task.sleep(nanoseconds:500_000_000)
                let path = dest.hasSuffix(".ch") ? "/generate_204" : "/cdn-cgi/trace"
                let curl = Process(), response = Pipe()
                curl.executableURL = URL(fileURLWithPath:"/usr/bin/curl")
                curl.arguments = ["-q","-sfS","--max-time","15","-x","socks5h://127.0.0.1:36412","https://\(dest)\(path)"]
                curl.standardOutput = response
                try curl.run()
                curl.waitUntilExit()
                if p.isRunning { p.terminate() }
                p.waitUntilExit()
                let log = String(decoding:out.fileHandleForReading.readDataToEndOfFile(),as:UTF8.self)
                let content = String(decoding:response.fileHandleForReading.readDataToEndOfFile(),as:UTF8.self)
                let loc = content.components(separatedBy:"\n").first { $0.hasPrefix("loc=") } ?? "-"
                let isDirect = log.contains("outbound/direct[direct]")
                let ok = curl.terminationStatus == 0 && direct == isDirect && (direct || (log.contains("outbound/vless[vpn]") && loc == "loc=CH"))
                print(ok ? "PASS" : "FAIL",index,isDirect ? "direct" : "vpn", isDirect ? "" : loc)
                if !ok {
                    success = false
                    for line in log.components(separatedBy:"\n") where line.contains("ERROR") || line.contains("FATAL") {
                        print(line.replacingOccurrences(of:node.host,with:"[host]").replacingOccurrences(of:node.sni,with:"[sni]").replacingOccurrences(of:node.uuid,with:"[id]").replacingOccurrences(of:node.publicKey,with:"[key]").prefix(350))
                    }
                }
            }
            if !success { exit(1) }
        }
    }
}
