# Threat Model

Prebid Mobile iOS is a header bidding SDK, a library inside a publisher's iOS app. It asks a Prebid Server for bids and passes the result to the publisher's ad server SDK (Google Ad Manager, AdMob, AppLovin MAX). It can also render the winning ad itself: HTML and MRAID ads in a WKWebView, VAST video, and native ads. It runs in the app's process, with the permissions the user has given the app.

## Scope

- `PrebidMobile/`: the SDK. Most of the code that handles untrusted data is under `PrebidMobile/Swift/PrebidMobileRendering/`:
  - `Prebid/PBMCore/`, `ORTB/`: bid responses and the ads built from them.
  - `AdTypes/Video/`: VAST documents and wrapper chains.
  - `AdTypes/AdView/`, `AdTypes/MRAIDCommand.swift`: web view setup, MRAID commands, video playback and clicks.
  - `Utilities/DeepLinkPlus.swift`, `Utilities/DeepLinkPlusHelper.swift`, `Prebid/PBMCore/SafariVCOpener.swift`: click URLs, deep links and the in-app browser.
  - `Networking/`, `ServerSideConfiguration/`: requests, downloads, and how the scripts below are loaded.
- `AdUnits/Native/`, `TrackerManager.swift` and `Addendum/` under `PrebidMobile/Swift/`: native ads, trackers, and the helpers that look for a Prebid ad inside the ad server's own web views.
- `EventHandlers/`: the connection to the ad server SDKs.
- `js/`: `mraid.js` and the Open Measurement service script. The SDK downloads `mraid.js`. Depending on the SDK version, it downloads the Open Measurement script from here or ships with its own copy. Both scripts run with the ads, so they are production code.
- `Package.swift`, `scripts/`, `.github/`: build and release integrity.

`Example/`, `InternalTestApp/`, `tools/` and tests are not in scope. The ad server SDKs, the Open Measurement SDK, WebKit and Prebid Server are separate systems. How this repository handles their data is in scope.

## Assets

- The app's process and private files.
- User privacy: location, advertising ID, shared ID and other user IDs, and the consent signals that govern them.
- The user's control over the device: which apps, pages and store pages open.
- Isolation between ads, and between an ad and the ad server's web views.
- The app's stability.
- Build and release artifacts, including the scripts in `js/`.

## Trust Boundaries

**The app is trusted.** This covers everything it passes to the SDK: configuration, targeting, the Prebid Server address, user IDs and plugin renderers. The consent values that the app's consent platform stores are trusted too.

**The ad server SDKs and the scripts in `js/` are trusted**, including any copy that ships with the SDK.

**Everything that comes from a bidder or advertiser is untrusted.** The Prebid Server that the publisher chose is honest, but it relays bidder content, so its response is untrusted as well:

- bid responses: `adm` markup, `ext` fields (SKAdNetwork data included), native ad JSON, tracking and click URLs;
- VAST documents, including the ones fetched through wrappers, and the media files they name;
- the HTML and JavaScript of an ad, which can send `mraid:` commands to the SDK;
- responses and redirects from tracker, click and landing page URLs.

HTTPS protects the channel, not the content.

**An ad may do what ads do.** It may run its own JavaScript in its web view, load remote content, fire trackers, use MRAID, and take a user who taps it to a web page, the App Store or another app. A bid may also ask for an App Store overlay (`SKOverlay`), which the SDK shows without a tap.

## Security Properties

These are the properties the SDK is meant to hold. A way to break one is a finding.

- **An ad stays in its web view.** Its JavaScript reaches the app only through MRAID commands and the SDK's own message handler. It can't run code in the app's process or reach other objects of the app.
- **An ad can't touch the app's files.** It can't read or change them, and it can't choose where the SDK writes what it downloads.
- **Consent and app settings hold.** An MRAID ad gets some data by design: the app's bundle ID, the advertising ID, and the limit-ad-tracking and COPPA flags in `MRAID_ENV`, and the location from `mraid.getLocation()`. It gets the advertising ID and the location only when the app's settings, the system permissions and the consent signals allow it. The same goes for what the SDK sends in bid requests.
- **The user decides.** An ad can't leave the app, open a page or open a store product page without a tap.
- **Ads stay separate.** An ad can't read or control another ad or the ad server's web views.
- **Bad input fails the ad, not the app.** Malformed or hostile input doesn't crash or hang the app, and doesn't use up its memory or storage.

## Severity Guidance

- **Critical:** running code in the app's process from an ad; reading or changing the app's private files from an ad; changing the SDK's release artifacts or the scripts in `js/` without a maintainer.
- **High:** getting data about the user that consent, the system permissions or the app's settings withhold; script access from one ad to another ad or to the ad server's web views.
- **Medium:** opening apps, pages or store product pages without an action of the user; an ad that reliably crashes the app, or crashes it again at each start.
- **Low:** a crash or hang that needs unusual conditions; heavy use of memory, storage or network by one ad.

The SDK needs UIKit and WebKit, so it builds as a whole only with Xcode on macOS. A finding that comes from reading the code is welcome when it gives the full path from the untrusted input to the effect and says that it was not reproduced.

## Out of Scope

- Anything that needs a hostile app, hostile publisher configuration or a jailbroken device.
- What an ad does inside its own web view: its scripts, its network requests, and misleading content.
- False impressions, clicks or viewability that an ad reports about itself. This covers ads that cheat, not bugs in how the SDK measures. A missing, early or repeated impression, or wrong viewability, is a product bug: it isn't a security finding by itself, so please report it as a normal public issue.
- Cleartext `http` requests that the app's App Transport Security settings allow.
- Public identifiers in requests, such as account, configuration and ad unit IDs.
- Bugs in the ad server SDKs, the Open Measurement SDK, WebKit, Prebid Server and third-party dependencies, unless this repository causes them or fails to contain them.
