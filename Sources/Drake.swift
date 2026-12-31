import SwiftUI

@main struct Launch {
    @MainActor static func main() async {
        if CommandLine.arguments.contains("--install-helper") {
            do {
                try await HelperSetup.change(install:true)
                print("Whole Mac helper installed and verified.")
            } catch { print(error.localizedDescription); exit(1) }
            return
        }
        if CommandLine.arguments.contains("--verify-helper") {
            guard await HelperSetup.verify() else { print("Helper handshake failed."); exit(1) }
            print("Verified signed helper connection.")
            return
        }
        if CommandLine.arguments.contains("--import-stdin") {
            do {
                guard try Vault.load() == nil else { throw Issue("An existing profile was preserved.") }
                let key = String(decoding:FileHandle.standardInput.readDataToEndOfFile(),as:UTF8.self)
                let p = try await Profile.fetch(key)
                try Vault.save(p)
                guard try Vault.load()?.url == p.url else { throw Issue("Keychain verification failed.") }
                print("Subscription verified and saved in Keychain.")
            } catch {
                print(error.localizedDescription)
                exit(1)
            }
            return
        }
        if CommandLine.arguments.contains("--verify") {
            let model = Model.shared
            guard model.node != nil else { print("No saved profile."); exit(1) }
            await model.connect(test:true)
            guard let result = model.status else { print(model.error ?? "Test failed."); exit(1) }
            print(result)
            return
        }
        DrakeApp.main()
    }
}

final class AppDelegate: NSObject, NSApplicationDelegate {
    func applicationShouldTerminateAfterLastWindowClosed(_ sender: NSApplication) -> Bool { true }
    func applicationWillTerminate(_ notification: Notification) { Model.shared.stop() }
    func applicationDidFinishLaunching(_ notification: Notification) { NSApp.activate(ignoringOtherApps:true) }
}

struct DrakeApp: App {
    @NSApplicationDelegateAdaptor(AppDelegate.self) var delegate
    @StateObject var model = Model.shared
    var body: some Scene {
        Window("DrakeVPN", id:"main") {
            RootView().environmentObject(model).preferredColorScheme(.dark)
        }
        .windowStyle(.hiddenTitleBar)
        .windowResizability(.contentMinSize)
        .defaultSize(width:880,height:610)
        .commands { CommandGroup(replacing:.newItem) {} }
    }
}
