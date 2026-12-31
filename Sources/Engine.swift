import Foundation
import CryptoKit

struct Assets {
    let root: URL
    var binary: URL { root.appendingPathComponent("sing-box") }
    var geo: URL { root.appendingPathComponent("geo") }
    static var bundled: Assets { Assets(root:Bundle.main.resourceURL!) }
}

final class Engine {
    static let digest = "031dab3f8884f668a74c3117e94f5dc1af01130ee6034b1a3a358fbc39e06345"
    let config: Configuration
    let assets: Assets
    private let process = Process()
    private let fm = FileManager.default
    private var session: URL?
    private var flag: URL? { session?.appendingPathComponent("active") }
    private var helper: HelperClient?
    var running: Bool { helper?.running ?? process.isRunning }

    init(_ config: Configuration, assets: Assets = .bundled) {
        self.config = config
        self.assets = assets
    }

    private func hash(_ data: Data) -> String {
        SHA256.hash(data:data).map { String(format:"%02x",$0) }.joined()
    }

    // Only fixed file names, digests, a generated session path and the owner PID
    // enter the script. No subscription or user-entered text goes into the shell.
    private func wrapper(_ dir: URL, data: Data) throws -> String {
        try data.write(to:dir.appendingPathComponent("config.json"))
        try fm.setAttributes([.posixPermissions:0o600],ofItemAtPath:dir.appendingPathComponent("config.json").path)
        try fm.copyItem(at:assets.binary,to:dir.appendingPathComponent("engine"))
        var copies = ["copy_checked engine " + Engine.digest, "copy_checked config.json " + hash(data)]
        for code in config.rules.countries {
            let name = "geoip-\(code).srs"
            let bytes = try Data(contentsOf:assets.geo.appendingPathComponent(name))
            try bytes.write(to:dir.appendingPathComponent(name))
            copies.append("copy_checked \(name) " + hash(bytes))
        }
        try Data().write(to:dir.appendingPathComponent("active"))
        return """
        set -eu
        umask 077
        src='\(dir.path)'
        owner=\(getpid())
        work=$(/usr/bin/mktemp -d /private/tmp/drakevpn-run.XXXXXXXX)
        child=
        finish() {
          if [ -n "$child" ]; then
            kill -TERM "$child" 2>/dev/null || :
            wait "$child" 2>/dev/null || :
          fi
          /bin/rm -rf "$work"
        }
        trap finish EXIT
        trap 'exit 1' INT TERM HUP
        cd "$work"
        copy_checked() {
          /bin/cat "$src/$1" > "$1"
          sum=$(/usr/bin/openssl dgst -sha256 "$1")
          [ "${sum##* }" = "$2" ]
        }
        \(copies.joined(separator:"\n"))
        /bin/chmod 700 engine
        [ -f "$src/active" ] && kill -0 "$owner" 2>/dev/null || exit 1
        /usr/bin/env -i PATH=/usr/bin:/bin:/usr/sbin:/sbin HOME="$work" ./engine run -c config.json </dev/null >/dev/null 2>&1 &
        child=$!
        while [ -f "$src/active" ] && kill -0 "$owner" 2>/dev/null && kill -0 "$child" 2>/dev/null; do
          /bin/sleep 0.5
        done
        """
    }

    func start() throws {
        let input = Pipe()
        process.standardInput = input
        process.standardOutput = FileHandle.nullDevice
        process.standardError = FileHandle.nullDevice
        let payload: Data
        switch config.mode {
        case .proxy:
            guard hash(try Data(contentsOf:assets.binary,options:.mappedIfSafe)) == Engine.digest else {
                throw Issue("Engine verification failed. Rebuild DrakeVPN.")
            }
            process.executableURL = assets.binary
            process.arguments = ["run","-c","stdin"]
            payload = try config.data(geo:assets.geo)
        case .tunnel:
            if HelperSetup.installed {
                let client = HelperClient()
                helper = client
                try client.start(config)
                return
            }
            let script = try stage()
            let escaped = script.replacingOccurrences(of:"\\",with:"\\\\").replacingOccurrences(of:"\"",with:"\\\"")
            let apple = """
            with timeout of 31536000 seconds
                do shell script "\(escaped)" with administrator privileges with prompt "DrakeVPN needs permission to create a network tunnel for this session."
            end timeout
            """
            process.executableURL = URL(fileURLWithPath:"/usr/bin/osascript")
            process.arguments = ["-"]
            payload = Data(apple.utf8)
        }
        try process.run()
        input.fileHandleForWriting.write(payload)
        input.fileHandleForWriting.closeFile()
    }

    func stage() throws -> String {
        let dir = URL(fileURLWithPath:"/private/tmp/drakevpn-" + UUID().uuidString,isDirectory:true)
        try fm.createDirectory(at:dir,withIntermediateDirectories:false,attributes:[.posixPermissions:0o700])
        session = dir
        return try wrapper(dir,data:config.data(geo:nil))
    }

    func stop() {
        if let helper { helper.stop(); return }
        if let flag { try? fm.removeItem(at:flag) }
        if config.mode == .proxy && running { process.terminate() }
    }
    func clearStaging() {
        if let file = session?.appendingPathComponent("config.json") { try? fm.removeItem(at:file) }
    }
    deinit {
        stop()
        if let session { try? fm.removeItem(at:session) }
    }

    // The user-visible status goes online only after a verified HTTPS response.
    func probe() async -> String? {
        if let helper, !helper.ready { return nil }
        let port = config.port
        let auth = config.mode == .tunnel ? "proxy-user = \"drake:\(config.password)\"\n" : ""
        return await Task.detached {
            let p = Process(), input = Pipe(), output = Pipe()
            p.executableURL = URL(fileURLWithPath:"/usr/bin/curl")
            p.arguments = ["-q","--config","-","--noproxy","","-fsS","--max-time","9",
                           "--proxy","socks5h://127.0.0.1:\(port)","https://www.cloudflare.com/cdn-cgi/trace"]
            p.standardInput = input
            p.standardOutput = output
            p.standardError = FileHandle.nullDevice
            do { try p.run() } catch { return nil }
            input.fileHandleForWriting.write(Data(auth.utf8))
            input.fileHandleForWriting.closeFile()
            let data = output.fileHandleForReading.readDataToEndOfFile()
            p.waitUntilExit()
            guard p.terminationStatus == 0 else { return nil }
            let location = String(decoding:data,as:UTF8.self).split(separator:"\n").first { $0.hasPrefix("loc=") }
            guard let code = location?.dropFirst(4), code.count == 2 else { return nil }
            return String(code)
        }.value
    }
}
