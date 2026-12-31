# DrakeVPN for Mac

Open **DrakeVPN.app** from your user Applications folder (`~/Applications`) on this Apple silicon Mac. The app starts disconnected. The PaperVPN subscription is saved in this account’s login Keychain and stays separate from the app bundle.

## Choose what goes direct

1. Disconnect Happ or any other active VPN before starting a whole-device session.
2. Open **Split tunneling → Countries**. Search for a country and select its row. A checkmark means matching traffic goes directly through your regular connection. Select the row again to remove it. No countries are selected initially.
3. Use **Apps**, **Websites** or **IP ranges** to add individual exceptions. Each exception works independently. Changes save immediately while disconnected.
4. Return to **Connection**, choose **Whole Mac** and click **Connect**. With the Whole Mac helper installed, connections use your existing approval. Without the helper, macOS asks for administrator approval per session. Click **Disconnect** to end the session. Closing the window quits the app.

**Local proxy** listens on `127.0.0.1:20808` for HTTP and SOCKS5 clients. Configure each client explicitly. Use SOCKS5 remote DNS where supported. Other apps keep using their existing routes. Local users and processes can use the loopback proxy while it runs. App exceptions require Whole Mac mode.

### Read the connection diagram

While disconnected, the dashed route shows your selected server. DrakeVPN expands the two-letter region in a PaperVPN server label when available. After connecting, the solid mint line points to the country reported by the connection probe. Local proxy mode shows the test request’s exit and only applies to configured clients. The Direct branch summarizes your saved exceptions for that mode. Open Split tunneling to see all of them. The diagram shows configuration and the last connection check, not individual live requests.

## Approve Whole Mac once

In **Subscription → Whole Mac helper**, choose **Set up** while disconnected and approve the macOS prompt. Approval survives quitting the app, signing out and restarting the Mac. It does not connect automatically. The helper does not store your administrator password. Keep the app in a stable location.

- **Repair** reauthorizes an updated build and refreshes the bundled engine and country data. A rebuilt app has a new signature hash, so it can require another setup and a separate login Keychain confirmation.
- **Uninstall** removes the helper and returns to per-session authorization. Use it before deleting the app. Removing a subscription and uninstalling the helper are separate actions.
- When upgrading while connected, the existing process keeps its original behavior. Quit it when you’re ready to disconnect, then reopen the updated DrakeVPN.app.
- The helper is a system launch daemon at `/Library/LaunchDaemons/local.drakevpn.tunnel.plist`. Executables and data live in `/Library/PrivilegedHelperTools/local.drakevpn.tunnel`. The installer checks the build’s SHA-256 digests in a root-only staging directory. The service accepts the installing user’s UID and the exact app code signature hash. The app also checks the helper’s code signature. This is a single-user installation.
- The app sends typed VPN settings over XPC. The service builds the engine configuration and sends it over a pipe. The tunnel ends when the app disconnects or the XPC connection closes. The helper remains available for the next connection.
- To check the signed connection without changing routes, run `./DrakeVPN.app/Contents/MacOS/DrakeVPN --verify-helper`. If it fails, check **System Settings → General → Login Items & Extensions**, then **Repair** in the app.

Apple references for [launch daemons](https://developer.apple.com/library/archive/documentation/MacOSX/Conceptual/BPSystemStartup/Chapters/CreatingLaunchdJobs.html) and [XPC code signing requirements](https://developer.apple.com/documentation/foundation/nsxpclistener/setconnectioncodesigningrequirement(_:)).

## How routing works

- The country list covers 238 countries and territories. Each selection matches the bundled IP ranges or the usual country-code domain. For example, choosing Switzerland bypasses Swiss IP ranges and visible `.ch` hostnames. This includes connections from apps to matching destinations, regardless of where the app was made.
- The app uses the destination’s network location. A business can host a service abroad, and a shared CDN can serve several countries. A country domain such as `.io` can also be used globally. Use individual rules where necessary.
- Website rules include subdomains. Encrypted hostnames and cached DNS can limit hostname detection. App rules match executables inside the selected app bundle, including nested helpers. Separate system processes can fall outside that path.
- Private network destinations go direct. Other unmatched destinations use the selected VPN. The engine uses Cloudflare DNS over HTTPS via the VPN for its main resolver. A server specified by hostname can also require a local bootstrap lookup. Bypassing a destination does not guarantee that its DNS lookups take the same route.
- Direct connections expose your normal network address to the destination. There is no kill switch. If the tunnel stops, traffic can resume over the normal connection.

## Verify and maintain

**Test server** uses a temporary local proxy without exceptions and checks the exit country through Cloudflare. It leaves your system routes unchanged. The connection check in Whole Mac mode also probes the VPN server through an authenticated local socket. It does not prove that a specific app’s packets took the expected route.

For an end-to-end check, connect in Whole Mac mode and open [Cloudflare’s trace page](https://www.cloudflare.com/cdn-cgi/trace) in a browser. Compare the `ip` and `loc` lines with a disconnected baseline. Disconnect, add `cloudflare.com` to Websites and reconnect. A fresh browser connection should now show the baseline. Remove the temporary rule when done.

**Connection → Refresh subscription** (beside **Test server**) fetches the latest endpoints from a saved HTTPS subscription. You can also refresh from Subscription while disconnected. If the provider changes countries during a session, the active server stays visible and the app names the endpoint for your next connection. Disconnect and reconnect when you want to switch. A failed refresh preserves your saved servers. Standalone VLESS links have no provider list to refresh.

After an app update, **Update helper & connect** requests administrator approval once because the helper recognizes the previous build. Refreshing the subscription itself requires no helper update. **Remove** deletes the saved profile from Keychain. Supported profiles are raw or Base64 lists of VLESS TCP/REALITY links, including Vision. For compatibility the downloader requests the Happ subscription format. The URL and credentials are excluded from app preferences and build output. The per-session fallback stages its configuration in restricted temporary directories while launching the engine. Normal shutdown cleans them up.

## Build and tests

Run `./build.sh` to build in the workspace or `./build.sh "$HOME/Applications/DrakeVPN.app"` to update the installed copy with the Apple silicon Swift toolchain and macOS SDK. The build verifies the downloaded archives, builds the SwiftUI app and signs it locally. Quit the app before rebuilding. macOS may request Keychain access again after a rebuild. This personal build is ad hoc signed and has not been notarized for distribution.

- `./Tests/Service.sh` checks three fresh client connections to a temporary non-admin launchd service. It unloads the test service automatically.
- `./Tests/helper.sh` checks the helper request format, installer syntax and signed local XPC communication without changing system settings. Run it from a regular Terminal after building.
- `./Tests/refresh.sh` tests country changes, active sessions and failure handling with sample subscriptions.
- `./test.sh` validates subscription parsing, rule generation and both engine configurations with every bundled country selected.
- `./test.sh --live` accepts a PaperVPN URL by hidden prompt and expects a Swiss exit. The tests use Cloudflare and a Swiss Google domain, check the selected engine outbound and exercise the launch wrapper without administrator privileges. They do not create a system tunnel.
- `./DrakeVPN.app/Contents/MacOS/DrakeVPN --verify` tests the saved Keychain profile.

The build pins [sing-box v1.14.12](https://github.com/SagerNet/sing-box/tree/v1.14.12) and a [sing-geoip snapshot](https://github.com/SagerNet/sing-geoip/tree/c948ee42f8a031c96bda72b172dc97a9906083d5). GeoIP data is local and updated by rebuilding with a newer pinned snapshot. See [notices](Assets/Notices.txt), [TUN options](https://raw.githubusercontent.com/SagerNet/sing-box/v1.14.12/docs/configuration/inbound/tun.md) and [routing rules](https://raw.githubusercontent.com/SagerNet/sing-box/v1.14.12/docs/configuration/route/rule.md).

### Whole Mac routing check

Run `python3 Tests/WholeMac.py` from the project with other VPNs off and DrakeVPN disconnected. It sends four HTTPS requests to Cloudflare with proxies disabled and keeps the public addresses in process memory. A direct baseline exposes the normal public address to these destinations.

Select only **Australia** in Split tunneling, then connect in Whole Mac mode. Once connected, enter `test` at the terminal prompt. The bundled GeoIP snapshot lists 1.1.1.1 under Australia. The first request uses this IP literally and the second uses the hostname one.one.one.one pinned to that same address. Both should retain their direct exit address. The country label here refers to the bundled IP classification, not the physical location of the nearest Cloudflare server. The two www.cloudflare.com checks use normal DNS and a fixed US-listed address, respectively. Both should acquire a different address and a Swiss exit for the tested PaperVPN profile. The test uses IPv4 over TCP. It leaves VPN controls to you.

Disconnect and enter `restore` to compare the current connection with the original baseline, or enter `quit` to finish without disconnecting. Remove the test country when finished. If the ISP blocks a destination or the VPN and direct connections share an exit, the check cannot prove that route.
