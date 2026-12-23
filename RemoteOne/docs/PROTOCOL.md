# Samsung protocol notes for the UE55KU6000

What Remote One assumes, where that comes from, and what only the real TV can confirm.
**Nothing below was measured on a UE55KU6000.** The app's Diagnostics screen measures most of it.

## Connection

| Step | Request | Notes |
| --- | --- | --- |
| Identity | `GET http://TV:8001/api/v2/` | Model, id, Wi-Fi MAC. Booleans are strings. |
| Is it encrypted? | `GET https://TV:8002/api/v2/` | An answer means port 8002 works. |
| Remote channel | `wss://TV:8002/api/v2/channels/samsung.remote.control?name=…&token=…` | Preferred. |
| Fallback | `ws://TV:8001/…` | Only after the user agrees, never with a token. |

Firmware decides whether a 2016 set offers 8002 and tokens, so the app asks the TV instead of assuming it.
The app shows "Connected" only after the TV's `ms.channel.connect` event.

Once a TV is paired over 8002 the app never falls back to 8001 by itself.

## Certificate

The TV signs its own certificate. The app accepts it for that one local host only, stores its SHA-256
fingerprint with the token, and from then on refuses any other certificate until the user pairs again.
The first connection is trust-on-first-use: somebody already intercepting your network at that moment would
not be noticed. App Transport Security stays on; only `NSAllowsLocalNetworking` is set.

## Commands

All keys are `ms.remote.control` messages with `Click`, `Press` or `Release`. The list is in
`RemoteOneKit/Sources/SamsungTVKit/Protocol/RemoteKey.swift`. The TV never acknowledges a key, so an ignored key
looks the same as an accepted one.

| Feature | Mechanism | Uncertainty on this model |
| --- | --- | --- |
| Hold | `Press` … `Release`, forced release after 10 s | Whether the TV repeats by itself |
| Text | `SendInputString`, whole field each time | Apps with their own keyboard ignore it |
| Text field detection | `ms.remote.imeStart` / `imeEnd` events | Whether this firmware sends them |
| Installed apps | `ed.installedApp.get` | Reported to work on 2016–2019 sets |
| Launch | `ed.apps.launch`, checked with `GET /api/v2/applications/ID` | Per app |
| Pointer | `ProcessMouseDevice`, only after `ms.remote.touchEnable` | Web browser only |

## Limitations

- **Inputs.** openHAB's maintainers report that no local control on these sets can select an input; it takes Samsung's
  SmartThings cloud. Remote One therefore does not show an invented HDMI list. It opens the TV's own source list with
  `KEY_SOURCE`. `KEY_HDMI` and `KEY_TV` are offered as shortcuts that may be ignored.
- **Turning on.** Wake-on-LAN needs network standby on the TV. iOS blocks broadcasts without Apple's multicast
  entitlement, so the wake packet goes to the TV's last address, which fails once the router forgets that address.
  The TV only shares its Wi-Fi MAC address, so waking by cable may not work.
- **Turning off.** `KEY_POWER` is a toggle. The app reports "off" only when the TV reports standby or stops responding.
- **SSDP** also needs the multicast entitlement. Without it the app relies on Bonjour (`_samsungmsf._tcp`), and otherwise
  asks each address in its own /24 network once.

### Multicast entitlement

Request it at <https://developer.apple.com/contact/request/networking-multicast> (paid developer account), add
`com.apple.developer.networking.multicast` to the app, and SSDP and broadcast wake start working without code changes.

## Sources

- [samsungtvws](https://pypi.org/project/samsungtvws/) 3.0.7: message formats, token handling, events
- [openHAB Samsung TV binding](https://www.openhab.org/addons/bindings/samsungtv/): differences per model year, app identifiers, input limitation
- [Home Assistant Samsung TV integration](https://www.home-assistant.io/integrations/samsungtv/): key names on 2016+ sets
- [Apple: multicast entitlement](https://developer.apple.com/forums/thread/663271)

`_samsungmsf._tcp`, `ed.apps.icon`, `ms.remote.imeUpdate` and two older app identifiers (Netflix `11101200001`,
Prime Video `3201512006785`) come from general knowledge of the Smart View SDK, not from a source checked here. If one is
wrong, the app falls back: to the network search, to a letter as icon, or to not showing that app.
