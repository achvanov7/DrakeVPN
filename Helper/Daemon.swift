import Foundation
import Darwin

@main enum TunnelDaemon {
    // The listener holds its delegate weakly. Keep all three alive after
    // dispatchMain retires the main thread in optimized builds.
    static var keepAlive: (DispatchSourceSignal,ServiceDelegate,NSXPCListener)?
    static func main() {
        let args = CommandLine.arguments
        guard geteuid() == 0, args.count == 3, let uid = uid_t(args[1]), uid > 0,
              args[2].utf8.count == 40, args[2].allSatisfy(\.isHexDigit) else { exit(64) }
        signal(SIGPIPE, SIG_IGN)
        signal(SIGTERM, SIG_IGN)
        let term = DispatchSource.makeSignalSource(signal:SIGTERM,queue:TunnelController.shared.queue)
        term.setEventHandler { TunnelController.shared.shutdown(); exit(0) }
        term.resume()
        let delegate = ServiceDelegate(uid:uid)
        let listener = NSXPCListener(machServiceName:TunnelService.label)
        listener.setConnectionCodeSigningRequirement(TunnelService.requirement(args[2]))
        listener.delegate = delegate
        keepAlive = (term,delegate,listener)
        listener.resume()
        dispatchMain()
    }
}
