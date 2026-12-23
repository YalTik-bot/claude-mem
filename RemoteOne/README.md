# Remote One

A native iPhone remote for the **Samsung UE55KU6000** (KU6000 series, 2016). It talks to the TV over your own
Wi-Fi: no account, no cloud, no tracking.

> **Hardware status:** not yet tested on a physical UE55KU6000. Go through
> [docs/DEVICE_TEST_CHECKLIST.md](docs/DEVICE_TEST_CHECKLIST.md) before relying on it.

## Install on your iPhone

You need a Mac with Xcode 16 or later, and an iPhone with iOS 17 or later. A free Apple account is enough.

1. Open `RemoteOne.xcodeproj`.
2. Select the RemoteOne target › **Signing & Capabilities**, and choose your team. Change the bundle identifier
   `app.remoteone.ios` to something of your own, such as `be.yourname.remoteone`.
3. Connect the iPhone by cable and trust the Mac. Turn on **Settings › Privacy & Security › Developer Mode**.
4. Choose your iPhone at the top of Xcode and press Run.
5. With a free account: allow yourself under **Settings › General › VPN & Device Management**. The app then works for
   7 days, after which you run it again from Xcode. A paid account extends that to a year and allows TestFlight.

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
