# Remote One

A native iPhone remote for the **Samsung UE55KU6000** (KU6000 series, 2016). It talks to the TV over your own
Wi-Fi: no account, no cloud, no tracking.

> **Hardware status:** not yet tested on a physical UE55KU6000. Go through
> [docs/DEVICE_TEST_CHECKLIST.md](docs/DEVICE_TEST_CHECKLIST.md) before relying on it.

## Install on your iPhone without a Mac

GitHub builds the app on its own Mac. You sign it on a Windows PC with your own Apple account.
You need an iPhone with iOS 17 or later and a USB cable. These steps haven't been tried with this app yet.

1. On GitHub, open **Actions › Remote One (iOS)**, choose the latest successful run, and download
   **RemoteOne-unsigned-ipa** at the bottom. Unzip it once to get `RemoteOne-unsigned.ipa`.
2. Install iTunes and iCloud from Apple's website, not from the Microsoft Store, and then
   [Sideloadly](https://sideloadly.io) from its official site.
3. Connect the iPhone, trust the PC, drag the `.ipa` into Sideloadly, enter an Apple account and press Start.
4. On the iPhone, trust yourself under **Settings › General › VPN & Device Management**, and turn on
   **Settings › Privacy & Security › Developer Mode**.

With a free account the app stops after 7 days; sign it again the same way. Sideloadly isn't made by Apple and
handles your Apple account, so consider a separate account for it.

A paid Apple Developer account (99 USD a year) allows TestFlight instead: no PC tool and no weekly renewal.
That needs an extra signing step in the workflow, which isn't there yet.

## Install with a Mac

You need Xcode 16 or later. Open `RemoteOne.xcodeproj`, choose your team and your own bundle identifier under
**Signing & Capabilities**, turn on Developer Mode on the iPhone, select it in Xcode and press Run.

On the TV: turn it on, connect it to the same network, and choose **Allow** when it asks.

## How it is built

```
RemoteOne/              SwiftUI app: App, Views, Components, Resources
RemoteOneKit/           Swift package without any UI
  SamsungTVKit/         Client, Discovery, Networking, Power, Protocol, Security, Models
  RemoteOneViewModels/  Observable view models
RemoteOneTests/         Keychain and app configuration, inside the app
RemoteOneUITests/       The whole app against the mock TV
Tools/mock_tv.py        A stand-in for the TV
docs/                   Protocol notes and the hardware checklist
```

- The UI only talks to view models, and those only to `SamsungTVClient`, through which every command passes.
- **iOS 17** is the minimum because of the Observation framework and built-in haptics; it covers iPhone XS, XR and later.
- No third-party dependencies.
- Another brand would become a second package next to `SamsungTVKit`.

What the TV can and can't do is in [docs/PROTOCOL.md](docs/PROTOCOL.md).

## Test

```sh
swift test --package-path RemoteOneKit      # macOS or Linux

python3 Tools/mock_tv.py &                  # then the app in a simulator
TEST_RUNNER_MOCK_TV_HOST=$(ipconfig getifaddr en0) xcodebuild test \
  -project RemoteOne.xcodeproj -scheme RemoteOne -destination 'platform=iOS Simulator,name=iPhone 16'
```

You can also use the app in the simulator by hand: start the mock and enter your Mac's IP address.

## Before publishing on the App Store

- Finish the hardware checklist.
- Consider requesting Apple's multicast entitlement; see [docs/PROTOCOL.md](docs/PROTOCOL.md#multicast-entitlement).
- App Review needs a way to test without a TV: a video, or a demo mode, which this version doesn't have.
- Host a privacy policy; the text on the Privacy screen covers the content.
