import SwiftUI

@main struct RefreshTests {
    @MainActor static func main() async throws {
        let source = "https://example.org/subscription"
        let link = "vless://11111111-2222-3333-4444-555555555555@192.0.2.1:443?type=tcp&security=reality&flow=xtls-rprx-vision&sni=example.org&pbk=" + String(repeating:"A",count:43)
        let original = Node(link + "#PaperVPN_CH")!
        var changed = Node(link + "#PaperVPN_NL")!
        changed.host = "192.0.2.2"
        let before = Profile(url:source,nodes:[original])
        let after = Profile(url:source,nodes:[changed])
        let model = Model(load:{ before })
        let italy = Country(id:"it")
        let mix = Rules(countries:["it"],apps:["/Applications/Example.app"])
        precondition(original.selectionTitle == Country(id:"ch").name)
        precondition(changed.selectionTitle == Country(id:"nl").name)
        var custom = original
        custom.name = "Personal_CH"
        precondition(custom.selectionTitle == custom.name)
        precondition(mix.directSummary(mode:.tunnel) == italy.name + " + 1 more")
        precondition(mix.directSummary(mode:.proxy) == italy.name)
        precondition(Rules(apps:mix.apps).directSummary(mode:.proxy) == "Apps require Whole Mac")
        precondition(Rules(countries:["it"]).countLabel == "1 exception")
        precondition(Rules().countLabel == "Add exceptions" && mix.countLabel == "2 exceptions")
        print("PASS: region names, mode-specific direct routes and singular/plural counts")
        var saved: Profile?
        model.index = 0
        model.status = "Server verified"
        await model.refresh(fetch:{ url in
            precondition(url == source && model.fetching && !model.canRefresh)
            await model.refresh(fetch:{_ in fatalError("Duplicate refresh")},save:{_ in fatalError()})
            return after
        },save:{saved = $0})
        precondition(saved?.nodes == [changed] && model.node == changed && model.status == nil)
        precondition(model.refreshed && !model.fetching && model.pendingNode == nil)
        print("PASS: changed country, save, duplicate suppression and feedback")
        model.state = .online
        model.activeNode = changed
        model.exitCountry = "Netherlands"
        model.status = "VPN exit  ·  Netherlands"
        await model.refresh(fetch:{_ in before},save:{saved = $0})
        precondition(model.state == .online && model.activeNode == changed && model.pendingNode == original)
        precondition(model.status == "VPN exit  ·  Netherlands" && saved?.nodes == [original])
        print("PASS: connected refresh leaves current server in place and shows next server")
        if CommandLine.arguments.contains("--preview") {
            NSApplication.shared.appearance = NSAppearance(named:.darkAqua)
            let view = NSHostingView(rootView:Home().environmentObject(model).environment(\.colorScheme,.dark).tint(.mintGreen)
                .padding(28).frame(width:610,height:570).background(Color.canvas))
            view.appearance = NSAppearance(named:.darkAqua)
            view.frame = NSRect(x:0,y:0,width:610,height:570)
            view.layoutSubtreeIfNeeded()
            let rect = view.bounds
            guard let image = view.bitmapImageRepForCachingDisplay(in:rect) else { exit(1) }
            view.cacheDisplay(in:rect,to:image)
            try image.representation(using:.png,properties:[:])!.write(to:URL(fileURLWithPath:".build/refresh-preview.png"))
        }
        model.state = .idle
        model.activeNode = nil
        await model.refresh(fetch:{_ in Profile(url:source,nodes:[changed,original])},save:{saved = $0})
        precondition(model.index == 1 && model.node == original)
        await model.refresh(fetch:{_ in throw Issue("Offline")},save:{_ in fatalError()})
        precondition(model.error == "Offline" && model.node == original && !model.refreshed && !model.fetching)
        await model.refresh(fetch:{_ in after},save:{_ in throw Issue("Save failed")})
        precondition(model.error == "Save failed" && model.node == original && model.index == 1)
        model.profile = Profile(url:link,nodes:[original])
        precondition(!model.canRefresh)
        model.profile = nil
        precondition(!model.canRefresh)
        print("PASS: list reorder, fetch and save failures, static link and missing subscription")
    }
}
