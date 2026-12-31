import Foundation
import Darwin

@main struct HelperTests {
    static func main() throws {
        let fixture = "vless://11111111-2222-3333-4444-555555555555@192.0.2.1:443?type=tcp&security=reality&flow=xtls-rprx-vision&sni=example.org&pbk=" + String(repeating:"A",count:43)
        let node = Node(fixture)!
        let rules = Rules(countries:["au"],domains:["example.org"],ips:["192.0.2.1/32"],apps:["/Applications/App.app"])
        let cfg = Configuration(node:node,rules:rules,mode:.tunnel,port:37812)
        let bytes = try JSONEncoder().encode(TunnelRequest(cfg))
        let checked = try TunnelRequest.decode(bytes)
        let folder = URL(fileURLWithPath:TunnelService.folder + "/geo")
        let first = try cfg.data(geo:folder), second = try checked.data(geo:folder)
        precondition(first == second)
        var fields = try JSONSerialization.jsonObject(with:bytes) as! JSON
        func reject(_ data: Data) {
            precondition((try? TunnelRequest.decode(data)) == nil)
        }
        reject(Data(repeating:0,count:262145))
        reject(Data("{}".utf8))
        fields["port"] = 22
        reject(try JSONSerialization.data(withJSONObject:fields))
        fields["port"] = 38972
        var invalid = rules
        invalid.countries = ["../etc"]
        fields["rules"] = try JSONSerialization.jsonObject(with:JSONEncoder().encode(invalid))
        reject(try JSONSerialization.data(withJSONObject:fields))
        print("PASS: typed helper request, limits and identical split configuration")

        let hash = try HelperSetup.clientHash()
        let tmp = URL(fileURLWithPath:"/private/tmp/drake-setup-" + UUID().uuidString)
        for install in [true,false] {
            let script = try HelperSetup.setupScript(install:install,source:tmp)
            let p = Process()
            p.executableURL = URL(fileURLWithPath:"/bin/sh")
            p.arguments = ["-n","-c",script]
            try p.run()
            p.waitUntilExit()
            precondition(p.terminationStatus == 0)
            if install {
                let xml = script.components(separatedBy:"<<'PLIST'\n")[1].components(separatedBy:"\nPLIST")[0]
                let plist = try PropertyListSerialization.propertyList(from:Data(xml.utf8),format:nil) as! JSON
                let args = plist["ProgramArguments"] as! [String]
                precondition(args == [TunnelService.folder+"/TunnelService",String(getuid()),hash])
            }
        }
        print("PASS: installer and uninstaller syntax, account and code identity binding")
        let listener = NSXPCListener.anonymous()
        let delegate = ServiceDelegate(uid:getuid())
        listener.setConnectionCodeSigningRequirement(TunnelService.requirement(hash))
        listener.delegate = delegate
        listener.resume()
        let client = NSXPCConnection(listenerEndpoint:listener.endpoint)
        client.setCodeSigningRequirement(TunnelService.requirement(hash))
        client.remoteObjectInterface = NSXPCInterface(with:TunnelProtocol.self)
        client.resume()
        let result = DispatchSemaphore(value:0)
        let target = client.remoteObjectProxyWithErrorHandler { _ in print("XPC error") } as! TunnelProtocol
        target.ping { version in if version == 1 { result.signal() } }
        guard result.wait(timeout:.now()+4) == .success else { print("No XPC handshake");exit(1) }
        target.connect(Data("invalid".utf8)) { ok in if !ok { result.signal() } }
        guard result.wait(timeout:.now()+4) == .success else { print("Invalid request test failed");exit(1) }
        client.invalidate()
        let mismatched = NSXPCConnection(listenerEndpoint:listener.endpoint)
        mismatched.setCodeSigningRequirement(TunnelService.requirement(String(repeating:"0",count:40)))
        mismatched.remoteObjectInterface = NSXPCInterface(with:TunnelProtocol.self)
        mismatched.resume()
        let rejected = DispatchSemaphore(value:0)
        let wrongPeer = mismatched.remoteObjectProxyWithErrorHandler { _ in rejected.signal() } as! TunnelProtocol
        wrongPeer.ping { _ in print("Mismatched peer accepted"); exit(1) }
        guard rejected.wait(timeout:.now()+4) == .success else { print("Missing rejection for mismatched peer");exit(1) }
        mismatched.invalidate()
        print("PASS: mismatched peer signature rejected")
        listener.invalidate()
        withExtendedLifetime(delegate) {}
        print("PASS: authenticated XPC handshake and rejection of malformed configuration")
    }
}
