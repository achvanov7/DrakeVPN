# DrakeVPN for Mac

DrakeVPN lets you choose which traffic goes through a VPN and which uses your regular internet connection. Connect your whole Mac, keep specific apps or websites outside the VPN, or use a local proxy for just one browser.

[**Download DrakeVPN for Mac**](https://github.com/achvanov7/DrakeVPN/releases/latest) · Apple silicon · macOS 27.3 or later for version 1.3

**Bring your own server or subscription.** DrakeVPN is a VPN client. You’ll need a `vless://` link or an HTTPS subscription that provides VLESS over TCP with REALITY. Vision is supported.

## Get connected

1. Under **Assets** on the release page, download the ZIP ending in `macOS-arm64.zip`. Unzip it and move **DrakeVPN.app** to Applications.
2. Open DrakeVPN and go to **Subscription**. Paste your link and click **Import**.
3. Open **Connection**. If your subscription includes several servers, choose one. **Test server** checks the server without changing your Mac’s network routes.
4. Choose a mode and click **Connect**. For **Whole Mac**, disconnect any other VPN first and approve the macOS prompt.

> The current release is ad hoc signed and hasn’t been notarized by Apple. macOS may block it on first launch.

## Which mode should I use?

| Choose | How it works |
| --- | --- |
| **Whole Mac** | Routes traffic through the VPN by default. Private network destinations and your split tunneling exceptions go direct. |
| **Local proxy** | Only apps you configure use the VPN. In each app’s HTTP or SOCKS5 proxy settings, enter `127.0.0.1` as the host and `20808` as the port. |

If you use **Whole Mac** often, open **Subscription → Whole Mac helper → Set up** while disconnected. This lets you approve the helper once instead of entering an administrator password for each session. After an update, use **Repair** if prompted.

## Keep selected traffic outside the VPN

For example, you can keep a video streaming app on your regular connection while browsing through the VPN. Disconnect, open **Split tunneling → Apps**, add the streaming app, then reconnect in **Whole Mac** mode. Changes save automatically.

![DrakeVPN’s split tunneling screen with a searchable list of countries and one selected exception](Design/final-rules.png)

- **Countries** match destination IP ranges and country-code domains. Shared hosting can make country matches imprecise.
- **Apps** bypass the VPN for the selected applications in Whole Mac mode.
- **Websites** include subdomains. Adding `example.com` also covers `shop.example.com`.
- **IP ranges** let you specify a single address or a network.

## What to expect while connected

The connection diagram shows the exit country from the last server check and a summary of your direct exceptions. It doesn’t track individual requests.

Use **Refresh subscription** to update your server list without interrupting a session. If your server changes, reconnect to switch. Standalone links have no server list to refresh.

Click **Disconnect** to end the session. Closing the window also disconnects and quits DrakeVPN.

## Privacy and limitations

- **There’s no kill switch.** If the VPN stops, traffic can resume over your regular connection. Direct connections expose your regular IP address to the destination.
- DrakeVPN saves your subscription and credentials in macOS Keychain. Choose **Subscription → Remove** to delete the saved profile. If you installed the Whole Mac helper, uninstall it separately before deleting the app.
- DrakeVPN uses Cloudflare for connection checks and DNS over HTTPS. Looking up the VPN server’s hostname may use your local DNS resolver. DNS queries can take a different route from website traffic.
- Other users and processes on your Mac can use the local proxy while it’s running.

## Build from source

On an Apple silicon Mac with the Swift toolchain and macOS SDK installed, run `./build.sh` to create `DrakeVPN.app` in the project folder. Run `./test.sh` for offline checks.

DrakeVPN uses [sing-box](https://github.com/SagerNet/sing-box) and bundled [GeoIP data](https://github.com/SagerNet/sing-geoip). See [third-party notices](Assets/Notices.txt) for credits and licenses.
