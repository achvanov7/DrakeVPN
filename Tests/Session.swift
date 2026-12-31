import Foundation

@main struct Session {
    static func main() async throws {
        let key = String(decoding:FileHandle.standardInput.readDataToEndOfFile(),as:UTF8.self)
        let profile = try await Profile.fetch(key)
        let assets = Assets(root:URL(fileURLWithPath:".build/deps",isDirectory:true))
        let cfg = Configuration(node:profile.nodes[0],rules:Rules(countries:["au"]),mode:.proxy,port:36781)
        let engine = Engine(cfg,assets:assets)
        let script = try engine.stage()
        let escaped = script.replacingOccurrences(of:"\\",with:"\\\\").replacingOccurrences(of:"\"",with:"\\\"")
        let apple = """
        with timeout of 31536000 seconds
            do shell script "\(escaped)"
        end timeout
        """
        let p = Process(), input = Pipe()
        p.executableURL = URL(fileURLWithPath:"/usr/bin/osascript")
        p.arguments = ["-"]
        p.standardInput = input
        try p.run()
        input.fileHandleForWriting.write(Data(apple.utf8))
        input.fileHandleForWriting.closeFile()
        try await Task.sleep(nanoseconds:1_600_000_000)
        let code = await engine.probe()
        engine.clearStaging()
        engine.stop()
        p.waitUntilExit()
        guard p.terminationStatus == 0 && code == "CH" else { print("Session test failed."); exit(1) }
        guard await engine.probe() == nil else { print("Proxy still running."); exit(1) }
        print("PASS: launcher, checksums, routing, verified HTTPS exit, disconnect")
    }
}
