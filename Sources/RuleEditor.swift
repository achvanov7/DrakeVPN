import SwiftUI
import UniformTypeIdentifiers

struct RuleEditor: View {
    @EnvironmentObject var m: Model
    enum Section: String, CaseIterable {
        case country = "Countries", apps = "Apps", domains = "Websites", ips = "IP ranges"
        var hint: String {
            switch self {
            case .country: return "Bypass the VPN for matching IP addresses and country domains. Shared hosting can affect matches."
            case .apps: return "Selected apps bypass the VPN in Whole Mac mode. Separate system services can still use the VPN."
            case .domains: return "Bypass the VPN for a domain and its subdomains when the hostname is visible"
            case .ips: return "Bypass the VPN for an IPv4 or IPv6 address or a network in CIDR notation"
            }
        }
    }
    @FocusState private var editing: Bool
    @State private var section = Section.country
    @State private var entry = ""
    @State private var search = ""
    @State private var selectedOnly = false
    private var filtered: [Country] {
        m.countries.filter {
            (!selectedOnly || m.rules.countries.contains($0.id)) &&
            (search.isEmpty || $0.name.localizedCaseInsensitiveContains(search) || $0.id == search.lowercased() ||
             "." + $0.suffix == search.lowercased())
        }
    }
    private var list: Binding<[String]> {
        switch section {
        case .country: return $m.rules.countries
        case .apps: return $m.rules.apps
        case .domains: return $m.rules.domains
        case .ips: return $m.rules.ips
        }
    }
    var body: some View {
        VStack(alignment:.leading,spacing:16) {
            HStack {
                Text("Split tunneling").heading()
                Spacer()
                if m.rules.count > 0 { Text(m.rules.countLabel + " total").note().monospacedDigit() }
            }
            Picker("Type",selection:$section) {
                ForEach(Section.allCases,id:\.self) { Text($0.rawValue).tag($0) }
            }.labelsHidden().pickerStyle(.segmented).tint(Color.segment).onChange(of:section) { entry = "" }
            Text(section.hint).note().fixedSize(horizontal:false,vertical:true)

            if section == .country { countries } else { exceptions }
            HStack {
                Text("\(list.wrappedValue.count) selected").note().monospacedDigit()
                Spacer()
                Text(m.state != .idle ? "Disconnect to change rules" : "Changes save automatically").note()
            }
        }
    }
    var countries: some View {
        VStack(spacing:12) {
            HStack(spacing:12) {
                HStack(spacing:8) {
                    Mark("magnifyingglass").foregroundStyle(Color.subdued)
                    TextField("Search countries",text:$search).focused($editing)
                    if !search.isEmpty {
                        Button { search = "" } label: { Mark("xmark.circle.fill") }
                            .buttonStyle(.plain).accessibilityLabel("Clear search")
                    }
                }.field(focused:editing)
                Toggle("Selected only",isOn:$selectedOnly).toggleStyle(.checkbox).fixedSize()
            }
            ScrollView {
                LazyVStack(spacing:0) {
                    if filtered.isEmpty { Text("No matching countries").foregroundStyle(Color.quiet).padding(32) }
                    ForEach(filtered) { country in
                        let selected = m.rules.countries.contains(country.id)
                        Button {
                            if selected { m.rules.countries.removeAll { $0 == country.id } }
                            else { m.rules.countries.append(country.id) }
                        } label: {
                            HStack(spacing:12) {
                                Text(country.id.uppercased()).font(.system(size:13,design:.monospaced))
                                    .foregroundStyle(selected ? Color.mintGreen : .subdued).frame(width:24)
                                Text(country.name).fontWeight(.regular).lineLimit(1)
                                Spacer()
                                Text("." + country.suffix).font(.system(size:13,design:.monospaced)).foregroundStyle(Color.quiet)
                                Mark(selected ? "checkmark.square.fill" : "square")
                                    .foregroundStyle(selected ? Color.mintGreen : Color.subdued)
                            }.padding(.horizontal,16).frame(height:40)
                            .background(selected ? Color.mintGreen.opacity(0.055) : .clear)
                            .contentShape(Rectangle())
                        }.buttonStyle(ControlStyle(kind:.row)).disabled(m.busy)
                        .accessibilityLabel(country.name)
                        .accessibilityValue(selected ? "Bypass VPN" : "No country exception")
                        Rectangle().fill(Color.hairline).frame(height:1)
                    }
                }
            }.panel(0).clipShape(RoundedRectangle(cornerRadius:16))
        }
    }
    var exceptions: some View {
        VStack(alignment:.leading,spacing:12) {
            if section == .apps {
                Button("Choose application…") {
                    let panel = NSOpenPanel()
                    panel.directoryURL = URL(fileURLWithPath:"/Applications")
                    panel.allowedContentTypes = [.applicationBundle]
                    panel.allowsMultipleSelection = true
                    if panel.runModal() == .OK {
                        for url in panel.urls {
                            let path = url.resolvingSymlinksInPath().path
                            if !m.rules.apps.contains(path) { m.rules.apps.append(path) }
                        }
                    }
                }.buttonStyle(ControlStyle())
            } else {
                HStack(spacing:12) {
                    TextField(section == .domains ? "example.org" : "203.0.113.0/24",text:$entry)
                        .focused($editing).field(focused:editing).onSubmit(add)
                    Button("Add",action:add).buttonStyle(ControlStyle(kind:.primary)).disabled(entry.isEmpty)
                }
            }
            ScrollView {
                VStack(spacing:0) {
                    if list.wrappedValue.isEmpty {
                        Text("No exceptions added").foregroundStyle(Color.quiet).padding(32)
                    }
                    ForEach(list.wrappedValue,id:\.self) { item in
                        HStack(spacing:12) {
                            if section == .apps {
                                Image(nsImage:NSWorkspace.shared.icon(forFile:item)).resizable().frame(width:24,height:24)
                            }
                            Text(section == .apps ? URL(fileURLWithPath:item).lastPathComponent : item).help(item)
                            Spacer()
                            Button { list.wrappedValue.removeAll { $0 == item } } label: {
                                Mark("minus.circle").foregroundStyle(Color.quiet)
                            }.buttonStyle(.plain).accessibilityLabel("Remove " + item)
                        }.padding(.horizontal,16).frame(height:44)
                        Rectangle().fill(Color.hairline).frame(height:1)
                    }
                }.frame(maxWidth:.infinity)
            }.panel(0).clipShape(RoundedRectangle(cornerRadius:16))
        }.disabled(m.busy)
    }
    func add() {
        let text = entry.trimmingCharacters(in:.whitespacesAndNewlines)
        guard let cleaned = section == .domains ? Rules.domain(text) : Rules.network(text) else {
            m.error = section == .domains ? "Enter a domain like example.org." : "Enter a valid IP address or network."
            return
        }
        if !list.wrappedValue.contains(cleaned) { list.wrappedValue.append(cleaned) }
        entry = ""
    }
}
