import Foundation
import Security

final class HelperClient {
    private let link: NSXPCConnection
    private let lock = NSLock()
    private var active = false
    private var connected = false
    var running: Bool { lock.withLock { active } }
    var ready: Bool { lock.withLock { connected && active } }

    init() {
        link = NSXPCConnection(machServiceName:TunnelService.label,options:.privileged)
        link.setCodeSigningRequirement(TunnelService.requirement(HelperBuild.cdhash))
        link.remoteObjectInterface = NSXPCInterface(with:TunnelProtocol.self)
        link.invalidationHandler = { [weak self] in self?.ended() }
        link.interruptionHandler = { [weak self] in self?.invalidate() }
        link.resume()
    }
    private func ended() {
        lock.withLock { active = false; connected = false }
    }
    private func invalidate() {
        ended()
        link.invalidate()
    }
    private func remote() -> TunnelProtocol? {
        link.remoteObjectProxyWithErrorHandler { [weak self] _ in self?.invalidate() } as? TunnelProtocol
    }
    func start(_ config: Configuration) throws {
        let data = try JSONEncoder().encode(TunnelRequest(config))
        _ = try TunnelRequest.decode(data)
        lock.withLock { active = true }
        guard let target = remote() else { invalidate(); throw Issue("Helper unavailable.") }
        target.connect(data) { [weak self] accepted in
            guard let self else { return }
            if accepted { self.lock.withLock { self.connected = true } }
            else { self.invalidate() }
        }
    }
    func stop() {
        guard running, let target = remote() else { invalidate(); return }
        target.disconnect { [weak self] in self?.invalidate() }
    }
    func check() -> Bool {
        let done = DispatchSemaphore(value:0)
        guard let target = remote() else { return false }
        target.ping { version in if version == 1 { done.signal() } }
        return done.wait(timeout:.now()+5) == .success
    }
    deinit { link.invalidate() }
}

enum HelperSetup {
    static var installed: Bool {
        FileManager.default.fileExists(atPath:TunnelService.plist)
    }

    // The installed daemon pins one app build. Offer a repair on the first
    // Whole Mac connection after an update, never during a running session.
    static var needsUpdate: Bool {
        guard let data = try? Data(contentsOf:URL(fileURLWithPath:TunnelService.plist)),
              let plist = try? PropertyListSerialization.propertyList(from:data,format:nil) as? JSON,
              let args = plist["ProgramArguments"] as? [String], args.count == 3,
              args[1] == String(getuid()), let hash = try? clientHash() else { return false }
        return args[2] != hash
    }

    static func clientHash() throws -> String {
        var code: SecCode?
        var identity: SecStaticCode?
        var info: CFDictionary?
        guard SecCodeCopySelf([], &code) == errSecSuccess, let code,
              SecCodeCopyStaticCode(code, [], &identity) == errSecSuccess, let identity,
              SecCodeCopySigningInformation(identity, SecCSFlags(rawValue:kSecCSSigningInformation), &info) == errSecSuccess,
              let record = info as? JSON, let digest = record[kSecCodeInfoUnique as String] as? Data,
              digest.count >= 20 else { throw Issue("Could not verify the app signature.") }
        return digest.prefix(20).map { String(format:"%02x",$0) }.joined()
    }

    static func verify() async -> Bool {
        await Task.detached {
            let client = HelperClient()
            return withExtendedLifetime(client) { client.check() }
        }.value
    }

    static func change(install: Bool) async throws {
        try await Task.detached {
            let fm = FileManager.default
            let dir = URL(fileURLWithPath:"/private/tmp/drake-setup-" + UUID().uuidString,isDirectory:true)
            try fm.createDirectory(at:dir,withIntermediateDirectories:false,attributes:[.posixPermissions:0o700])
            defer { try? fm.removeItem(at:dir) }
            if install {
                let resources = Assets.bundled.root
                for name in ["TunnelService","sing-box","geo.tar"] {
                    try fm.copyItem(at:resources.appendingPathComponent(name),to:dir.appendingPathComponent(name))
                }
            }
            let script = try setupScript(install:install,source:dir)
            let escaped = script.replacingOccurrences(of:"\\",with:"\\\\").replacingOccurrences(of:"\"",with:"\\\"")
            let action = install ? "install the Whole Mac helper for future connections" : "remove the Whole Mac helper"
            let apple = "do shell script \"" + escaped + "\" with administrator privileges with prompt \"DrakeVPN needs permission to " + action + ".\""
            let p = Process(), pipe = Pipe()
            p.executableURL = URL(fileURLWithPath:"/usr/bin/osascript")
            p.arguments = ["-"]
            p.standardInput = pipe
            p.standardOutput = FileHandle.nullDevice
            p.standardError = FileHandle.nullDevice
            try p.run()
            try pipe.fileHandleForWriting.write(contentsOf:Data(apple.utf8))
            try pipe.fileHandleForWriting.close()
            p.waitUntilExit()
            guard p.terminationStatus == 0 else { throw Issue("Helper setup was canceled or could not finish.") }
        }.value
        if install {
            guard await verify() else {
                throw Issue("Helper installed but unavailable. Check System Settings → General → Login Items & Extensions, then use Repair.")
            }
        }
    }

    static func setupScript(install: Bool, source: URL) throws -> String {
        let client = try clientHash()
        let label = TunnelService.label
        let common = """
        set -eu
        umask 077
        export PATH=/usr/bin:/bin:/usr/sbin:/sbin
        label=\(label)
        dest=\(TunnelService.folder)
        plist=\(TunnelService.plist)
        stop_service() {
          if /bin/launchctl print "system/$label" >/dev/null 2>&1; then
            /bin/launchctl bootout "system/$label"
          fi
        }
        """
        if !install {
            return common + """

            stop_service
            /bin/rm -f "$plist"
            /bin/rm -rf "$dest"
            """
        }

        // The app's signed build embeds each SHA-256 digest. Stage and verify
        // under a root-only directory before extracting or executing anything.
        guard source.deletingLastPathComponent().path == "/private/tmp",
              source.lastPathComponent.hasPrefix("drake-setup-"),
              UUID(uuidString:String(source.lastPathComponent.dropFirst("drake-setup-".count))) != nil else {
            throw Issue("Invalid setup directory.")
        }
        return common + """

        src='\(source.path)'
        stage=$(/usr/bin/mktemp -d /Library/PrivilegedHelperTools/.drakevpn.XXXXXXXX)
        trap '/bin/rm -rf "$stage"' EXIT
        cd "$stage"
        /bin/mkdir payload
        copy_checked() {
          /bin/cat "$src/$1" > "$2"
          sum=$(/usr/bin/openssl dgst -sha256 "$2")
          [ "${sum##* }" = "$3" ]
        }
        copy_checked TunnelService payload/TunnelService \(HelperBuild.sha)
        copy_checked sing-box payload/sing-box \(Engine.digest)
        copy_checked geo.tar geo.tar \(HelperBuild.geo)
        /usr/bin/tar --no-same-owner -xf geo.tar -C payload
        /usr/sbin/chown -R root:wheel payload
        /bin/chmod -R go-rwx payload
        /bin/chmod 700 payload/sing-box
        /bin/chmod 755 payload payload/TunnelService
        /bin/cat > daemon.plist <<'PLIST'
        <?xml version="1.0" encoding="UTF-8"?>
        <plist version="1.0"><dict>
        <key>Label</key><string>\(label)</string>
        <key>ProgramArguments</key><array>
        <string>\(TunnelService.folder)/TunnelService</string>
        <string>\(getuid())</string><string>\(client)</string>
        </array>
        <key>MachServices</key><dict><key>\(label)</key><true/></dict>
        <key>AssociatedBundleIdentifiers</key><array><string>local.drakevpn.desktop</string></array>
        </dict></plist>
        PLIST
        /usr/bin/plutil -lint daemon.plist >/dev/null
        /bin/chmod 644 daemon.plist
        /usr/sbin/chown root:wheel daemon.plist
        stop_service
        if [ -e "$dest" ]; then /bin/mv "$dest" old; fi
        if [ -e "$plist" ]; then /bin/mv "$plist" old.plist; fi
        if /bin/mv payload "$dest" && /bin/mv daemon.plist "$plist" && /bin/launchctl bootstrap system "$plist"; then
          exit 0
        fi
        /bin/rm -rf "$dest"
        /bin/rm -f "$plist"
        if [ -d old ]; then /bin/mv old "$dest"; fi
        if [ -f old.plist ]; then /bin/mv old.plist "$plist"; /bin/launchctl bootstrap system "$plist"; fi
        exit 1
        """
    }
}
