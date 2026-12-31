import SwiftUI

enum Page: String, CaseIterable {
    case home = "Connection", rules = "Split tunneling", profile = "Subscription"
    var icon: String {
        switch self {
        case .home: return "power"
        case .rules: return "arrow.triangle.branch"
        case .profile: return "key.horizontal"
        }
    }
}

@MainActor final class Model: ObservableObject {
    static let shared = Model()
    let countries = Country.available(Assets.bundled.geo)
    @Published var page: Page = .home
    @Published var profile: Profile?
    @Published var index = UserDefaults.standard.integer(forKey:"server") {
        didSet { UserDefaults.standard.set(index,forKey:"server") }
    }
    @Published var mode = Mode(rawValue:UserDefaults.standard.string(forKey:"mode") ?? "") ?? .tunnel {
        didSet { UserDefaults.standard.set(mode.rawValue,forKey:"mode") }
    }
    @Published var rules: Rules = {
        guard let bytes = UserDefaults.standard.data(forKey:"bypass"),
              let stored = try? JSONDecoder().decode(Rules.self,from:bytes) else { return Rules() }
        return stored
    }() {
        didSet { UserDefaults.standard.set(try? JSONEncoder().encode(rules),forKey:"bypass") }
    }
    enum State: String {
        case idle = "Disconnected", starting = "Connecting…", online = "Connected", stopping = "Disconnecting…", testing = "Testing server…"
    }
    @Published var state: State = .idle
    @Published var status: String?
    @Published var error: String?
    @Published var fetching = false
    @Published var refreshed = false
    @Published var activeNode: Node?
    @Published var exitCountry: String?
    @Published var helperUpdate = HelperSetup.needsUpdate
    var canRefresh: Bool {
        profile?.canRefresh == true && !fetching && !changingHelper && (state == .idle || state == .online)
    }
    var pendingNode: Node? {
        guard activeNode != nil, activeNode != node else { return nil }
        return node
    }
    @Published var hasHelper = HelperSetup.installed
    @Published var changingHelper = false

    func setupHelper(install: Bool) async {
        guard !busy else { return }
        changingHelper = true
        defer { hasHelper = HelperSetup.installed; helperUpdate = HelperSetup.needsUpdate; changingHelper = false }
        do {
            try await HelperSetup.change(install:install)
            status = install ? "Whole Mac helper verified" : nil
        } catch { self.error = error.localizedDescription }
    }
    @Published var since = Date()
    private var engine: Engine?
    var busy: Bool { state != .idle || fetching || changingHelper }
    var node: Node? { profile?.nodes.indices.contains(index) == true ? profile?.nodes[index] : nil }

    init(load: () throws -> Profile? = Vault.load) {
        do { profile = try load() } catch { self.error = error.localizedDescription }
        if node == nil { index = 0 }
        if profile == nil { page = .profile }
    }

    func refresh(fetch: (String) async throws -> Profile = Profile.fetch,
                 save: (Profile) throws -> Void = Vault.save) async {
        guard canRefresh, let profile else { return }
        fetching = true
        refreshed = false
        defer { fetching = false }
        do {
            let fresh = try await fetch(profile.url)
            guard !fresh.nodes.isEmpty else { throw Issue("No servers found. Your saved subscription is unchanged.") }
            let next = fresh.preferredIndex(previous:node)
            try save(fresh)
            self.profile = fresh
            index = next
            if state == .idle { status = nil }
            refreshed = true
        } catch { self.error = error.localizedDescription }
    }

    func update(_ key: String) async {
        guard !busy else { return }
        fetching = true
        defer { fetching = false }
        do {
            let p = try await Profile.fetch(key)
            try Vault.save(p)
            refreshed = false
            profile = p
            index = 0
            status = nil
            page = .home
        } catch { self.error = error.localizedDescription }
    }

    func remove() {
        do {
            try Vault.forget()
            profile = nil
            status = nil
        } catch { self.error = error.localizedDescription }
    }

    func stop() {
        guard let engine else { return }
        state = .stopping
        engine.stop()
        status = nil
    }

    func connect(test: Bool = false) async {
        guard !busy, let node else { return }
        if !test && mode == .tunnel && helperUpdate {
            await setupHelper(install:true)
            guard !helperUpdate, error == nil else { return }
        }
        refreshed = false
        state = test ? .testing : .starting
        status = nil
        let kind = test ? Mode.proxy : mode
        let port = !test && kind == .proxy ? 20808 : Int.random(in:30000...49000)
        let cfg = Configuration(node:node,rules:test ? Rules() : rules,mode:kind,port:port)
        let runner = Engine(cfg)
        engine = runner
        defer {
            runner.stop()
            engine = nil
            activeNode = nil
            exitCountry = nil
            state = .idle
        }
        do { try runner.start() }
        catch { self.error = "Unable to launch the VPN engine. Check the installation."; return }
        var code: String?
        let deadline = Date().addingTimeInterval(kind == .tunnel ? 120 : 25)
        while runner.running && state != .stopping && Date() < deadline && code == nil {
            try? await Task.sleep(nanoseconds:400_000_000)
            if runner.running && state != .stopping { code = await runner.probe() }
        }
        guard state != .stopping else { return }
        guard let code, runner.running else {
            error = kind == .tunnel ? (hasHelper ? "Check the server and use Repair in Subscription if the Whole Mac helper is unavailable." : "Tunnel unavailable. Check administrator approval, your network and the server test.") :
                "The proxy could not reach Cloudflare through this server. Check your subscription, connection and local port."
            return
        }
        runner.clearStaging()
        let place = Locale.current.localizedString(forRegionCode:code) ?? code
        if test { status = "Server verified  ·  \(place)"; return }
        exitCountry = place
        activeNode = node
        state = .online
        since = Date()
        status = kind == .proxy ? "SOCKS5 + HTTP  ·  127.0.0.1:20808" : "VPN exit  ·  \(place)"
        while runner.running {
            try? await Task.sleep(nanoseconds:350_000_000)
        }
        status = nil
        if state != .stopping { error = "The VPN engine stopped unexpectedly. Your traffic may now go directly." }
    }
}
