# Network audit — 1 December 2026

Owner request: confirm nothing leaves the app. Result: across the full automated suite, the app and its widget opened **no internet connections**, and neither binary links a networking API. This is simulator and static evidence, not a physical-device capture. It does not certify App Store privacy answers on its own.

Toolchain: Xcode 27.2 (27B52), macOS 27.2.1. Runtime capture: iPhone 18 Pro simulator, iOS 27.0, Debug build of the code committed in `787a2dc` (without its About version-text change, made during the run).

## Method

Three independent checks.

1. **Source.** Searched app, shared, and widget sources for networking APIs (URLSession, URLRequest, Network framework, sockets, DNS, web views, `contentsOf:` with remote URLs). None. The only URL literals are the four About links (author site, eBible.org source page, GRDB repository, privacy policy), which open in the system browser only when tapped.
2. **Compiled binaries.** `nm -u` on the Release simulator builds of `BibleReader` and `BibleWidgets` shows no imported URLSession, NSURLConnection, `nw_*`, socket, `getaddrinfo`, CFStream/CFHost/CFSocket, or web-view symbols. `strings` finds only the four About links and Apple's plist DTD identifier (embedded entitlements text, never fetched). `CorpusManifest.json` and `EditionNotice.txt` contain provenance URLs as text only.
3. **Runtime.** [`netwatch.sh`](netwatch.sh) ran for the whole `BibleReader` scheme test run (281 tests: 256 passed, 24 skipped, 1 failed — the verse-number hold test, since fixed in `21a9359`; the failure is unrelated to networking). It watched every `BibleReader` and `BibleWidgets` process the suite started (about 60 app launches and 2 widget extension processes) with two signals:
   - `lsof -i` every 0.2 s for any IPv4/IPv6 TCP or UDP socket;
   - the simulator's unified log for `com.apple.network`, CFNetwork, mDNSResponder and nsurlsession activity attributed to those processes, which records short connections that sampling could miss.

**Positive control.** The same script, pointed at MobileSafari while it loaded `https://example.com`, recorded established TCP sockets to port 443 in `lsof` and CFNetwork task lines in the log. Both signals work in this simulator.

## Results

- `lsof`: **0** internet sockets across all app and widget processes.
- Log: 923 lines, none a connection, DNS lookup, or URL task. They are
  - per-launch network-activity bookkeeping (`nw_activity` create/complete for `app_launch`, `networkd_settings_read_from_file_locked`), one set per launch;
  - 17 `nw_path_evaluator_start` entries with endpoint `<NULL> generic`: route-availability checks, not connections. Each occurred during a test that used the keyboard or the text selection menu (Search, selection, highlight, Book questions), and no connection followed. The app code has no path-monitoring API, so these come from system text frameworks such as dictation or Look Up availability.

## Known exceptions and gaps

- **Tips (StoreKit).** Opening the tip jar asks StoreKit for product prices, and purchasing goes through StoreKit; both are user-initiated and handled by the system's StoreKit service, not app networking. At launch the app listens for StoreKit transaction updates (Apple's recommended pattern), which also goes through the system service. Tests use local StoreKit configuration, so live App Store traffic was not exercised.
- **About links** open in the system browser when tapped (Safari's traffic, not the app's).
- **Not exercised:** on-device chapter summaries and questions (Apple Intelligence is unavailable in the simulator), Image Playground card backgrounds, and real-device Personal Voice. These are on-device frameworks; a device capture should confirm.
- **System services** acting for the app (StoreKit, speech, Image Playground, widget refresh) run in their own processes and were not attributed to the app in this capture.
- No physical-device capture (for example `rvictl`/packet capture or Instruments Network on hardware) has been done; that remains a release gate per AGENTS.md §12.

## Reproduce

```sh
UDID=<booted simulator UDID>
Docs/Validation/network-audit/netwatch.sh "$UDID" /tmp/net-app \
  '/BibleReader.app/BibleReader$|/BibleWidgets.appex/BibleWidgets' \
  BibleReader.app/BibleReader BibleWidgets.appex/BibleWidgets &
xcodebuild test -project BibleReader.xcodeproj -scheme BibleReader \
  -destination "platform=iOS Simulator,id=$UDID" -parallel-testing-enabled NO
kill %1   # then inspect /tmp/net-app/lsof.log and /tmp/net-app/netlog.log
```

Positive control: run the script with `'MobileSafari.app/MobileSafari' MobileSafari.app` and `xcrun simctl openurl "$UDID" https://example.com`.
