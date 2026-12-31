import SwiftUI

extension Color {
    static let mintGreen = Color(red:0.39, green:0.87, blue:0.74)
    static let rail = Color(white:0.066)
    static let canvas = Color(red:0.084, green:0.088, blue:0.094)
    static let panelFill = Color(red:0.112, green:0.117, blue:0.126)
    static let ink = Color(white:0.94)
    static let quiet = Color(red:0.69, green:0.70, blue:0.72)
    static let subdued = Color(red:0.57, green:0.58, blue:0.61)
    static let segment = Color(white:0.32)
    static let hairline = Color.white.opacity(0.085)
}

extension View {
    func panel(_ inset:CGFloat = 20) -> some View {
        padding(inset)
            .background(Color.panelFill,in:RoundedRectangle(cornerRadius:16))
            .overlay(RoundedRectangle(cornerRadius:16).strokeBorder(Color.hairline))
    }

    func note() -> some View {
        font(.system(size:13)).foregroundStyle(Color.quiet)
    }

    func heading() -> some View {
        font(.system(size:24,weight:.medium)).frame(minHeight:36, alignment:.leading)
    }

    func field(focused: Bool) -> some View {
        textFieldStyle(.plain).padding(.horizontal,12).frame(height:36)
            .background(Color.rail,in:RoundedRectangle(cornerRadius:8))
            .overlay(RoundedRectangle(cornerRadius:8).strokeBorder(focused ? Color.mintGreen : Color.hairline, lineWidth:focused ? 2 : 1))
    }
}

struct Mark: View {
    let name: String
    init(_ name: String) { self.name = name }
    var body: some View {
        Image(systemName:name).font(.system(size:16,weight:.regular))
            .frame(width:20,height:20).accessibilityHidden(true)
    }
}

struct ControlStyle: ButtonStyle {
    enum Kind { case primary, secondary, quiet, row }
    var kind: Kind = .secondary
    @Environment(\.isEnabled) private var enabled
    @Environment(\.isFocused) private var focused
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var hovered = false

    func makeBody(configuration: ButtonStyleConfiguration) -> some View {
        let active = enabled && hovered
        let bright = kind == .primary && enabled
        let flat = kind == .quiet || kind == .row
        let shade = configuration.isPressed ? 0.14 : active ? 0.095 : flat ? 0 : 0.05
        return configuration.label
            .font(.system(size:kind == .row ? 14 : 13,weight:.medium))
            .foregroundStyle(bright ? Color.rail : kind == .quiet && !active ? .quiet : .ink)
            .padding(.horizontal, kind == .row ? 0 : kind == .primary ? 16 : 12)
            .frame(minHeight:kind == .row ? 0 : kind == .primary ? 36 : 32)
            .background(bright ? Color.mintGreen.opacity(configuration.isPressed ? 0.76 : active ? 0.9 : 1) : Color.white.opacity(shade),
                        in:RoundedRectangle(cornerRadius:8))
            .overlay(RoundedRectangle(cornerRadius:8).strokeBorder(kind == .secondary ? Color.hairline : .clear))
            .overlay(RoundedRectangle(cornerRadius:8).strokeBorder(focused ? Color.mintGreen : .clear,lineWidth:2))
            .contentShape(Rectangle())
            .opacity(enabled ? 1 : kind == .row ? 0.92 : 0.6)
            .onHover { hovered = $0 }
            .animation(reduceMotion ? nil : .easeOut(duration:0.12),value:active)
            .animation(reduceMotion ? nil : .easeOut(duration:0.12),value:configuration.isPressed)
    }
}

struct RootView: View {
    @EnvironmentObject var m: Model
    var body: some View {
        HStack(spacing:0) {
            VStack(alignment:.leading,spacing:4) {
                HStack(spacing:8) {
                    Image(nsImage:NSApp.applicationIconImage).resizable().frame(width:36,height:36)
                    Text("DrakeVPN").font(.system(size:19,weight:.semibold,design:.rounded))
                }.padding(.leading,4).padding(.bottom,28)
                ForEach(Page.allCases,id:\.self) { page in
                    let selected = m.page == page
                    Button { m.page = page } label: {
                        HStack(spacing:8) {
                            Mark(page.icon)
                            Text(page.rawValue).lineLimit(1)
                            Spacer()
                        }
                        .padding(.horizontal,12).frame(height:36)
                        .foregroundStyle(selected ? Color.ink : .quiet)
                        .background(selected ? Color.white.opacity(0.08) : .clear,in:RoundedRectangle(cornerRadius:8))
                        .overlay(RoundedRectangle(cornerRadius:8).strokeBorder(selected ? Color.hairline : .clear))
                    }
                    .buttonStyle(ControlStyle(kind:.row))
                    .accessibilityAddTraits(selected ? .isSelected : [])
                }
                Spacer()
                Divider().padding(.bottom,12)
                HStack(spacing:8) {
                    Circle().fill(m.state == .online ? Color.mintGreen : .subdued).frame(width:8,height:8)
                    Text(m.state.rawValue).font(.system(size:13,weight:.medium))
                }.padding(.leading,12)
                Text(m.mode.rawValue).note().padding(.leading,28)
            }
            .padding(.horizontal,16).padding(.top,40).padding(.bottom,24)
            .frame(width:208).background(Color.rail.ignoresSafeArea())
            Divider()
            Group {
                switch m.page {
                case .home: Home()
                case .rules: RuleEditor()
                case .profile: Subscription()
                }
            }
            .frame(maxWidth:960,maxHeight:.infinity,alignment:.topLeading)
            .padding(.horizontal,32).padding(.top,32).padding(.bottom,28)
            .frame(maxWidth:.infinity,maxHeight:.infinity)
        }
        .frame(minWidth:820,minHeight:570)
        .font(.system(size:14)).foregroundStyle(Color.ink)
        .background(Color.canvas.ignoresSafeArea())
        .tint(.mintGreen)
        .alert("DrakeVPN",isPresented:Binding(get:{m.error != nil},set:{ if !$0 { m.error = nil } })) {
            Button("OK") { m.error = nil }
        } message: { Text(m.error ?? "") }
    }
}

struct RefreshSubscription: View {
    @EnvironmentObject var m: Model
    @State private var refreshing = false

    var body: some View {
        if let profile = m.profile, profile.canRefresh {
            Button {
                Task {
                    refreshing = true
                    await m.refresh()
                    refreshing = false
                }
            } label: {
                HStack(spacing:8) {
                    if refreshing {
                        ProgressView().controlSize(.small)
                        Text("Refreshing…")
                    } else {
                        Mark("arrow.clockwise")
                        Text("Refresh subscription")
                    }
                }.fixedSize()
            }
            .buttonStyle(ControlStyle())
            .disabled(!m.canRefresh)
            .help("Fetch servers from the provider. Last updated " + profile.updated.formatted())
        }
    }
}

// Only use an explicit provider country suffix as a selection hint. The active
// exit below always comes from the connection probe.
extension Node {
    var selectionTitle: String {
        guard name.hasPrefix("PaperVPN_"), name.count == 11 else { return name }
        let code = String(name.suffix(2)).uppercased()
        guard Locale.Region.isoRegions.contains(Locale.Region(code)) else { return name }
        return Locale.current.localizedString(forRegionCode:code) ?? name
    }
}

extension Rules {
    func directSummary(mode: Mode) -> String {
        let labels = countries.map { Country(id:$0).name } + domains + ips
            + (mode == .tunnel ? apps.map { URL(fileURLWithPath:$0).deletingPathExtension().lastPathComponent } : [])
        guard let first = labels.first else { return apps.isEmpty ? "No exceptions" : "Apps require Whole Mac" }
        return labels.count == 1 ? first : "\(first) + \(labels.count - 1) more"
    }

    var countLabel: String {
        switch count {
        case 0: return "Add exceptions"
        case 1: return "1 exception"
        default: return "\(count) exceptions"
        }
    }
}

struct RouteFork: View {
    let online: Bool
    let bypass: Bool

    var body: some View {
        Canvas { context, size in
            let y = size.height / 2
            let x = size.width - 6
            let neutral = Color.subdued.opacity(0.64)
            for upper in [false,true] {
                let end = y + (upper ? -44 : 44)
                let live = online && (upper || bypass)
                let color = upper && live ? Color.mintGreen : neutral
                var path = Path()
                path.move(to:CGPoint(x:0,y:y))
                path.addLine(to:CGPoint(x:x*0.18,y:y))
                path.addCurve(to:CGPoint(x:x*0.82,y:end),
                              control1:CGPoint(x:x*0.46,y:y),control2:CGPoint(x:x*0.54,y:end))
                path.addLine(to:CGPoint(x:x-5,y:end))
                context.stroke(path,with:.color(color),
                               style:StrokeStyle(lineWidth:live ? 2 : 1.5,lineCap:.round,dash:live ? [] : [4,5]))
                let pin = Path(ellipseIn:CGRect(x:x-4,y:end-4,width:8,height:8))
                if live { context.fill(pin,with:.color(color)) }
                else { context.stroke(pin,with:.color(color),lineWidth:1.5) }
            }
        }.accessibilityHidden(true)
    }
}

struct RouteOverview: View {
    @EnvironmentObject var m: Model
    private var online: Bool { m.state == .online }
    private var title: String {
        if online, let exit = m.exitCountry { return exit }
        return (m.activeNode ?? m.node)?.selectionTitle ?? "No server"
    }
    var body: some View {
        GeometryReader { bounds in
            HStack(spacing:16) {
                VStack(spacing:8) {
                    Image(systemName:m.mode == .tunnel ? "laptopcomputer" : "app.dashed")
                        .font(.system(size:32,weight:.light)).foregroundStyle(Color.quiet)
                    Text(m.mode == .tunnel ? "This Mac" : "Proxy clients").note()
                }.frame(width:96)
                RouteFork(online:online,bypass:m.rules.count > (m.mode == .proxy ? m.rules.apps.count : 0))
                    .frame(width:bounds.size.width * 0.28,height:144)
                VStack(alignment:.leading,spacing:0) {
                    VStack(alignment:.leading,spacing:4) {
                        Text(online ? (m.mode == .tunnel ? "VPN exit" : "Proxy test exit") : "Selected server").note()
                        Text(title).font(.system(size:30,weight:.medium))
                            .lineLimit(1).minimumScaleFactor(0.68).help(title)
                            .foregroundStyle(online ? Color.mintGreen : .ink)
                    }.frame(height:88)
                    VStack(alignment:.leading,spacing:4) {
                        Text("Direct").note()
                        let summary = m.rules.directSummary(mode:m.mode)
                        Text(summary).font(.system(size:18,weight:.medium)).lineLimit(1).help(summary)
                    }.frame(height:88)
                }.frame(maxWidth:.infinity,alignment:.leading)
            }.frame(maxWidth:.infinity,maxHeight:.infinity)
        }.frame(minHeight:176,maxHeight:360)
    }
}

struct Home: View {
    @EnvironmentObject var m: Model
    private var online: Bool { m.state == .online }
    private var action: String {
        if online { return "Disconnect" }
        if m.state == .stopping { return "Disconnecting…" }
        if m.state != .idle { return "Cancel" }
        if m.node == nil { return "Add subscription" }
        if m.mode == .tunnel && m.helperUpdate { return "Update helper & connect" }
        return "Connect"
    }
    private var detail: String? {
        if m.changingHelper { return "Updating the Whole Mac helper…" }
        if m.state == .idle, let status = m.status { return status }
        if m.mode == .proxy { return "SOCKS5 + HTTP  ·  127.0.0.1:20808" }
        if m.node == nil { return "Add a subscription to choose a server" }
        if m.helperUpdate { return "One administrator approval needed" }
        if !m.hasHelper { return "Administrator approval required" }
        return nil
    }
    private var connectionControl: some View {
        HStack(spacing:12) {
            if m.state != .idle && !online {
                ProgressView().controlSize(.small)
            }
            VStack(alignment:.leading,spacing:4) {
                HStack(spacing:12) {
                    Text(m.state.rawValue).font(.system(size:16,weight:.medium))
                    if online {
                        Text(m.since,style:.timer).monospacedDigit().foregroundStyle(Color.quiet)
                    }
                }
                if let detail { Text(detail).note().lineLimit(2) }
            }
            Spacer(minLength:0)
            Button {
                if m.state != .idle { m.stop() }
                else if m.node == nil { m.page = .profile }
                else { Task { await m.connect() } }
            } label: {
                HStack(spacing:8) {
                    Mark(m.node == nil ? "plus" : "power")
                    Text(action)
                }.fixedSize()
            }
            .buttonStyle(ControlStyle(kind:online ? .secondary : .primary))
            .disabled(m.state == .stopping || (m.fetching && !online) || m.changingHelper)
        }
        .padding(.horizontal,24).frame(height:80)
    }
    var body: some View {
        VStack(spacing:20) {
            HStack {
                Text("Connection").heading()
                Spacer()
                Picker("Mode",selection:$m.mode) {
                    ForEach(Mode.allCases,id:\.self) { Text($0.rawValue).tag($0) }
                }.labelsHidden().pickerStyle(.segmented).frame(width:224).tint(Color.segment).disabled(m.busy)
            }
            VStack(spacing:0) {
                connectionControl
                Divider()
                RouteOverview().padding(.horizontal,24)
            }.panel(0)
            VStack(spacing:0) {
                server
                Divider().padding(.horizontal,20)
                Button { m.page = .rules } label: {
                    HStack(spacing:12) {
                        Mark("arrow.triangle.branch").foregroundStyle(Color.quiet)
                        Text("Split tunneling")
                        Spacer()
                        Text(m.rules.countLabel).note().monospacedDigit()
                        Mark("chevron.right").foregroundStyle(Color.subdued)
                    }.padding(.horizontal,20).frame(height:64)
                }.buttonStyle(ControlStyle(kind:.row))
            }.panel(0)
        }
    }
    private var server: some View {
        VStack(alignment:.leading,spacing:12) {
            HStack(spacing:12) {
                Mark("server.rack").foregroundStyle(Color.quiet)
                VStack(alignment:.leading,spacing:4) {
                    Text("VPN server").note()
                    if let nodes = m.profile?.nodes, nodes.count > 1, m.activeNode == nil {
                        Picker("Server",selection:$m.index) {
                            ForEach(nodes.indices,id:\.self) { i in Text(nodes[i].name).tag(i) }
                        }.labelsHidden().disabled(m.busy).onChange(of:m.index) { m.status = nil }
                    } else {
                        Text(m.activeNode?.name ?? m.node?.name ?? "None selected")
                            .fontWeight(.medium).lineLimit(1).truncationMode(.middle)
                    }
                }
                Spacer(minLength:0)
                RefreshSubscription()
                Button("Test server") { Task { await m.connect(test:true) } }
                    .buttonStyle(ControlStyle(kind:.quiet)).disabled(m.busy || m.node == nil)
            }
            if let next = m.pendingNode {
                HStack(spacing:8) {
                    Text("Next connection").note()
                    Text(next.selectionTitle).fontWeight(.medium).lineLimit(1).truncationMode(.middle).help(next.name)
                    Text("Reconnect to switch").note().fixedSize()
                }.padding(.leading,32)
            } else if m.refreshed, let updated = m.profile?.updated {
                Text("Refreshed at " + updated.formatted(date:.omitted,time:.standard))
                    .note().monospacedDigit().padding(.leading,32)
            }
        }.padding(20)
    }
}

struct Subscription: View {
    @EnvironmentObject var m: Model
    @FocusState private var editingKey: Bool
    @State private var importing = false
    @State private var key = ""
    @State private var confirm = false

    private var helperNote: String {
        if m.helperUpdate { return "Repair once to authorize this update" }
        return m.hasHelper ? "Installed for future connections, including after a restart" :
            "Approve once to connect without entering your password each time"
    }

    var body: some View {
        VStack(alignment:.leading,spacing:20) {
            Text("Subscription").heading()
            if let profile = m.profile {
                VStack(alignment:.leading,spacing:16) {
                    HStack(spacing:12) {
                        Mark("server.rack").foregroundStyle(Color.quiet)
                        VStack(alignment:.leading,spacing:4) {
                            Text("Saved server").note()
                            Text(m.node?.name ?? "None selected").font(.system(size:20,weight:.medium))
                                .lineLimit(1).truncationMode(.middle)
                        }
                        Spacer()
                        RefreshSubscription()
                    }
                    Divider()
                    HStack {
                        Text("Updated " + profile.updated.formatted(date:.abbreviated,time:.shortened))
                            .note().monospacedDigit()
                        Spacer()
                        Button("Remove…",role:.destructive) { confirm = true }
                            .buttonStyle(ControlStyle(kind:.quiet))
                            .disabled(m.busy)
                    }
                }.panel()
            }
            VStack(alignment:.leading,spacing:12) {
                HStack(spacing:8) {
                    Text(m.profile == nil ? "Add a subscription" : "Replace subscription").fontWeight(.medium)
                    Spacer()
                    Mark("lock").foregroundStyle(Color.subdued)
                    Text("Stored in Keychain").note()
                }
                HStack(spacing:12) {
                    SecureField("HTTPS subscription or VLESS link",text:$key)
                        .focused($editingKey).field(focused:editingKey)
                    Button(importing ? "Importing…" : "Import") {
                        importing = true
                        let entry = key
                        Task {
                            await m.update(entry)
                            if m.error == nil { key = "" }
                            importing = false
                        }
                    }
                    .disabled(key.trimmingCharacters(in:.whitespacesAndNewlines).isEmpty || m.busy)
                    .buttonStyle(ControlStyle(kind:.primary))
                }
            }.panel().disabled(m.busy)
            HStack(spacing:12) {
                Mark("lock.shield").foregroundStyle(Color.quiet)
                VStack(alignment:.leading,spacing:4) {
                    Text("Whole Mac helper").fontWeight(.medium)
                    Text(helperNote).note().fixedSize(horizontal:false,vertical:true)
                }
                Spacer(minLength:0)
                if m.changingHelper { ProgressView().controlSize(.small) }
                else {
                    Button(m.hasHelper ? "Repair" : "Set up…") { Task { await m.setupHelper(install:true) } }
                        .buttonStyle(ControlStyle())
                    if m.hasHelper {
                        Button("Uninstall…") { Task { await m.setupHelper(install:false) } }
                            .buttonStyle(ControlStyle(kind:.quiet))
                    }
                }
            }.panel().disabled(m.busy)
            Text(m.state != .idle ? "Disconnect to change your subscription or helper" :
                    "Supports VLESS over TCP with REALITY, including Vision").note()
        }
        .alert("Remove this subscription from Keychain?",isPresented:$confirm) {
            Button("Cancel",role:.cancel) {}
            Button("Remove",role:.destructive) { m.remove() }
        }
    }
}
