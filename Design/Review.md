# DrakeVPN 1.3 design review

The connection diagram answers two questions at a glance. Which country did the VPN probe reach? Which destinations are configured to go direct?

These are native SwiftUI previews at 880 × 610 points. The examples use sample subscriptions, session times and exceptions. The redesigned country list uses a selection visible in the first few rows. No customer credentials or live traffic are pictured.

| Version 1.2 | Version 1.3 |
| --- | --- |
| ![Connected with the original power control](before-connected.png) | ![Connected through Switzerland with Australia set to bypass and the Netherlands selected for next time](final-connected.png) |
| ![Original disconnected view](before-offline.png) | ![Disconnected with a dashed route](final-offline.png) |
| ![Original country picker](before-rules.png) | ![Country picker with a checked row](final-rules.png) |
| ![Original subscription and helper actions](before-profile.png) | ![Saved server, import and helper controls](final-profile.png) |

## Direction

- **Product** — A Mac VPN for people who change endpoints and choose which traffic goes direct.
- **Character** — Calm, precise, practical.
- **World** — A Mac network utility with graphite surfaces and the original duck’s mint accent.
- **Moments** — The measured exit country and a quieter notice when the next connection will use another endpoint.
- **Signature** — A fork that separates the VPN route from configured direct exceptions.

## Changes

| Pass | What changed |
| --- | --- |
| Spacing | Navigation rows went from 41 to 36 points with a 4-point gap. The main inset is 32 points and the grouped settings use 20-point padding. |
| Color | Graphite surfaces replace navy. Mint marks the primary connection action, the measured exit, and selected exceptions. |
| Icons | Native symbols share a 20-point column. Country codes replace emoji flags, and square checks communicate multiple selection. |
| Copy | Explicit Connect and Disconnect actions replace the power prompt. The new text distinguishes saved, selected, active and upcoming servers. Exception counts use singular and plural forms. |
| Type | System text uses regular and medium weights with a larger country name and tabular time. The server label uses sentence case. |
| Layout | Connection state and its action share a row. The diagram sits above the server and split tunneling controls. Refresh stays beside Test server. |
| Details | Keyboard focus, selected rows and disabled controls have distinct treatments. Removal and uninstall controls have less visual emphasis. |
| Visuals | The route fork uses a SwiftUI Canvas. Dashed lines show intended routing when disconnected. The active branch uses the connection probe. The diagram summarizes configuration and does not monitor individual packets. No generated image was used. |
| Motion | Hover and press feedback use a 120 ms ease-out with Reduce Motion support. The timer and progress controls represent actual activity. |

## Checks

I inspected the three screens, the pending endpoint change, the helper update and local proxy mode, including the 820 × 570 minimum window. Tests covered server display names, exception summaries, refresh and error handling, both engine configurations and 238 GeoIP datasets. I verified both installed signatures. The existing live VPN stayed running, so this check did not start a new network tunnel.

Review method adapted from [Unslop by Damir Sokolovsky](https://heydamir.design/unslop), licensed under [CC BY 4.0](https://creativecommons.org/licenses/by/4.0/).
