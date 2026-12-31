import Foundation
import Darwin

final class TunnelController {
    static let shared = TunnelController()
    let queue = DispatchQueue(label:"local.drakevpn.tunnel.control")
    private var process: Process?
    private var owner: UUID?

    func start(_ data: Data, id: UUID, connection: NSXPCConnection) throws {
        guard process == nil else { throw Issue("Tunnel already in use.") }
        let config = try TunnelRequest.decode(data)
        let folder = URL(fileURLWithPath:TunnelService.folder,isDirectory:true)
        let payload = try config.data(geo:folder.appendingPathComponent("geo"))
        let engine = Process()
        engine.executableURL = folder.appendingPathComponent("sing-box")
        engine.currentDirectoryURL = folder
        engine.arguments = ["run","-c","stdin"]
        engine.environment = ["PATH":"/usr/bin:/bin:/usr/sbin:/sbin","HOME":folder.path]
        let input = Pipe()
        engine.standardInput = input
        engine.standardOutput = FileHandle.nullDevice
        engine.standardError = FileHandle.nullDevice
        engine.terminationHandler = { [weak connection] _ in
            let client = connection
            self.queue.async {
                if self.owner == id {
                    self.process = nil
                    self.owner = nil
                    client?.invalidate()
                }
            }
        }
        try engine.run()
        process = engine
        owner = id
        defer { try? input.fileHandleForWriting.close() }
        do { try input.fileHandleForWriting.write(contentsOf:payload) }
        catch { stop(id); throw error }
    }

    func stop(_ id: UUID) {
        guard owner == id, let child = process else { return }
        if child.isRunning {
            child.terminate()
            child.waitUntilExit()
        }
        owner = nil
        process = nil
    }

    func shutdown() {
        if let owner { stop(owner) }
    }
}

final class Peer: NSObject, TunnelProtocol {
    weak var connection: NSXPCConnection?
    let controller = TunnelController.shared
    let id = UUID()
    private var closed = false
    private var used = false

    func ping(reply: @escaping (Int) -> Void) { reply(1) }

    func connect(_ data: Data, reply: @escaping (Bool) -> Void) {
        controller.queue.async {
            guard !self.closed, !self.used, let client = self.connection else { reply(false); return }
            self.used = true
            do {
                try self.controller.start(data,id:self.id,connection:client)
                reply(true)
            } catch { reply(false) }
        }
    }
    func disconnect(reply: @escaping () -> Void) {
        controller.queue.async {
            self.closed = true
            self.controller.stop(self.id)
            reply()
        }
    }
}

final class ServiceDelegate: NSObject, NSXPCListenerDelegate {
    let uid: uid_t
    init(uid: uid_t) { self.uid = uid }
    func listener(_ listener: NSXPCListener, shouldAcceptNewConnection connection: NSXPCConnection) -> Bool {
        guard connection.effectiveUserIdentifier == uid else { return false }
        let peer = Peer()
        peer.connection = connection
        connection.exportedInterface = NSXPCInterface(with:TunnelProtocol.self)
        connection.exportedObject = peer
        connection.invalidationHandler = { peer.disconnect {} }
        connection.interruptionHandler = { [weak connection] in connection?.invalidate() }
        connection.resume()
        return true
    }
}

