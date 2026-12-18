# Klangtix

English · [简体中文](README.zh-CN.md) · [PolyForm Shield 1.0.0](LICENSE)

Klangtix measures public HTTPS performance, TCP connection times, local network throughput and Wi-Fi link quality. It includes Flutter hosts for Windows, macOS, Linux, Android, iOS and HarmonyOS. Throughput tests run in dedicated Dart isolates. A native Rust module measures gateway round trips. The project has no standalone Flutter Web target.

![A completed public HTTPS test in the native Windows runner](docs/images/desktop-dark.png)

[Android home screen](docs/images/compact-light.png) · [Appearance](docs/images/appearance.png) · [LAN client](docs/images/lan-client.png) · [ktix in Simplified Chinese](docs/images/ktix-zh.png) · [ktix in German](docs/images/ktix-de.png)

The Android screenshots show the app on an API 37 emulator. Both ktix views show the same five replies from `10.0.2.2`, the emulator host, with a median round trip of 4.37 ms. Android reported 2 Mbps receive and 1 Mbps transmit for the virtual interface. These figures describe the emulator’s link metadata and cannot establish the throughput of a physical Wi-Fi connection.

| Measurement | Open | Peer requirements |
| --- | --- | --- |
| Negotiated Wi-Fi rates and gateway round trips | Local network → ktix | No test server required. The gateway must answer ICMP for a latency reading. |
| Delivered throughput between devices | Local network → OpenSpeedTest or iperf3 | A compatible service on a trusted LAN. A second copy of Klangtix can host the service. |
| Public download, upload, HTTP latency and jitter | Internet → Choose node | A public endpoint that passes HTTPS protocol validation. |
| TCP connection time, jitter and successful attempts | Choose node → Mainland CN → Taier · TCP latency | The selected address and port must accept TCP connections. |

## Run a measurement

1. Check the payload limit on the home screen. **Standard with four streams is the default and can transfer 256 MiB of test data.** Select **Saver** for a metered connection.
2. Leave **Automatic** selected for a nearby endpoint, or open **Choose node** and select a specific network. For a route comparison, keep the endpoint, profile and stream count fixed across runs.
3. Start the test. The dial follows the current interval while the download and upload cards show averages since each phase began. The completed dial shows average download throughput. A dash indicates that no value is available.
4. Use **Session history** to review or copy a complete result. **Stop test** terminates the worker. A paused or detached application also stops the active run. An incomplete run never enters history.

| Profile | Time per direction | Payload per direction | Combined payload ceiling |
| --- | ---: | ---: | ---: |
| Saver | 4 s | 16 MiB | 32 MiB |
| Standard | 7 s | 128 MiB | 256 MiB |
| Extended | 12 s | 512 MiB | 1 GiB |

Download and upload run sequentially. Each ends when its time or payload budget is exhausted. Discovery and latency sampling take additional time. The limits apply to application payload shared across the streams. DNS, TLS, HTTP headers, retransmissions and in-flight data can increase the amount billed by a carrier. The client counts received download bytes and uploads that pass the selected protocol’s checks.

## Endpoint selection

| Option | Behavior |
| --- | --- |
| Automatic | Request up to eight nearby candidates from Speedtest.net. Warm up Cloudflare and up to four returned endpoints in parallel, then choose the lowest successful second HTTP timing. If discovery times out, Cloudflare remains eligible. |
| Global | Search the Speedtest.net HTTPS directory by city, country or provider. The client requests up to 100 results per query. An empty query requests nearby servers. |
| China auto-select | Check mainland candidates from the local snapshot, including the most recent successful mainland host still in session history. Validate both directions before ranking. |
| Mainland CN → HTTPS · Speed test | Search 34 two-way test candidates in 18 cities across 13 provincial-level regions by city, region, carrier, host or ID. |
| Mainland CN → Taier · TCP latency | Filter 587 historical endpoints across 31 provincial-level regions and 254 region–city pairs by region, carrier, city or IP address. |
| Asia Pacific | Search 132 bundled candidates from Hong Kong, Japan, Singapore and Taiwan. Multiple space-separated terms must all match the record. |
| Cloudflare | Connect directly to `speed.cloudflare.com`. Anycast routing determines the serving location. |
| Custom | Enter an authorized public DNS name, optionally followed by a port. The endpoint must implement the compatible HTTPS protocol below. |

Bundled lists support offline search. Mainland queries accept adjacent Chinese place and carrier names such as `江苏省南京市中国电信` or multiple space-separated terms. Opening the Global tab starts a lookup. Its search field waits 500 ms after input and discards obsolete responses. A manually selected node stays fixed for the run. A low-latency handshake cannot guarantee usable bulk transfer. Coverage depends on the provider, current routing, network policy and server capacity. Directory counts describe candidates and carry no guarantee of current availability.

### Taier coverage and TCP timing

The [Taier directory](assets/nodes/taier.json) loads on demand. Browsing and filtering it generate no probe traffic. Select an endpoint and choose **Check link** to start up to five sequential TCP connection attempts. The [client](lib/src/network/taier.dart) allows 1.5 seconds per attempt and waits 180 ms between attempts. It closes each socket immediately without sending application data. Stopping the check or dismissing the panel cancels any pending connection.

The panel reports successful connections out of attempts and the median time of successful handshakes. Jitter requires at least two successful samples. Timeouts and refusals contribute no timing samples. The check measures connection setup only. It cannot establish packet loss or throughput and never adds an entry to speed test history.

The [directory builder](tool/build_taier.ps1) pins input revisions and checks SHA-256 digests. The 596 addresses in the [bfde30a snapshot](https://github.com/transflo/speedtaier/blob/bfde30a732420d883b289781bed3fb149706b9a1/serverlist_decrypted.json) shared no IPs with [3212959](https://github.com/transflo/speedtaier/blob/321295933f6ee67f381f37cd612d3e1c085f301d/serverlist_decrypted.json). Only 45 fell within the [reference prefixes](https://github.com/17mon/china_ip_list/blob/ad969874df17c5e15e437c682cd928309db5059c/china_ip_list.txt). The builder uses `bfde30a` only to confirm location, carrier, name and port. It retains addresses within the reference prefixes when the IP and all labels agree between [a8d887b](https://github.com/transflo/speedtaier/blob/a8d887be68b0cfc1512e55a8e19bf0703802ab88/serverlist_decrypted.json) and `3212959`. Prefix membership cannot establish physical location or current service identity. Sample file requests in Nanjing and Shanghai returned HTTP 403, so the Taier list remains separate from HTTPS throughput tests.

Run `powershell.exe -NoProfile -File .\tool\build_taier.ps1` from the repository root to regenerate the directory. The script verifies cached inputs in `build\taier-sources` on every run. Regenerate the font subsets below after changing place names.

### Mainland selection and fallback

**China auto-select** works from the [bundled snapshot](assets/nodes/cn.json). It can run without the global directory. The [selector](lib/src/network/probe.dart) checks up to eight distinct hosts in pairs, with a six-second limit per host and a ten-second discovery deadline. The prior successful host, Kunshan and a Suihua candidate provide starting points. Additional candidates favor different regions, carriers and cities. Each host must pass the same live checks, even if it succeeded earlier.

The client warms up the connection, times a second HTTP request, reads 4 KiB of binary data and requires an exact 4 KiB upload receipt. These checks add up to 64 KiB of **counted** payload outside the profile. Actual wire traffic can be higher, particularly when a server sends a fixed-size response. Two successful candidates end discovery. A verified previous host takes precedence, then HTTP timing determines order.

If a measurement fails while both directions still have a payload allowance, the worker can try the second verified host once. It clears the trace, repeats latency sampling and charges all reservations against the original direction budgets. Only the successful route enters history. A fixed endpoint never changes automatically. If all candidates fail, try the **Mainland CN** list, filter by provider or city, and check certificate validity and outbound port policy on the current network.

### Transport contract

The [transport](lib/src/network/transport.dart) accepts ASCII DNS names with port 443 or 1024–65535. Omitted ports default to 443. Schemes, paths, credentials, IP literals and local names are rejected. The client filters resolved addresses, connects to a checked address and validates TLS with the original hostname. Measurement requests disable application proxies, redirects and automatic decompression. HTTP 200 and an uncompressed response are required.

| Operation | Speedtest-compatible server | Cloudflare |
| --- | --- | --- |
| Warm-up and HTTP timing | `GET /hello` with a reply beginning with `hello` | `GET /__down?bytes=0` with an empty body |
| Download | `GET /download?size=N` | `GET /__down?bytes=N` |
| Upload | `POST /upload` with a `size=N` reply | `POST /__up` with the `cf-meta-upload-bytes` header equal to `N` |

`N` is the requested or transmitted byte count. Each request carries a fresh `nocache` UUID. Compatible servers also receive one random UUID v4 as `guid` for the run. The client checks `Content-Length` and `application/octet-stream` before counting download chunks. Uploads use locally generated pseudorandom bytes and count only after an exact acknowledgement. Control responses are limited to 4 KiB and the directory response to 1 MiB. An incompatible response, redirect or HTTP rejection fails the phase.

Some bundled `*.speedtest.cn` endpoints identify themselves as v3 and respond to every sized request with a 10 MiB binary body. For this combination of host, handshake, MIME type and length, the client reads only the reserved prefix and destroys that socket immediately. The next request uses a new connection. This avoids draining the response for reuse. A mainland `upload size:N` receipt must match the transmitted length exactly. An HTML page, a truncated body or a mismatched receipt fails validation.

### LibreSpeed at Nanjing University of Aeronautics and Astronautics

The [NUAA service](https://speed.nuaa.edu.cn/) is available by manual selection. Timing requests use `GET /backend/empty.php`. Downloads use `GET /backend/garbage.php?ckSize=N` in 1 or 2 MiB blocks. The client counts decoded binary payload, excluding HTTP chunk framing, and checks the requested size at end of stream. Uploads count only after the full request body has been sent and `POST /backend/empty.php` returns HTTP 200 with an empty body. The server supplies no received byte count. Only the bundled NUAA entry uses this protocol. Custom entries retain strict receipt checks even for the same hostname. China auto-select draws from the other 33 candidates and requires exact upload receipts.

### How to read the results

- **Latency** is the median of five HTTP round trips after warm-up. **Jitter** is the mean absolute difference between consecutive samples in acquisition order. Both values are in milliseconds. The timings include application and server work. They do not measure ICMP latency or packet loss.
- **Mbps** uses decimal megabits per second. For each direction, divide eight times the counted bytes by elapsed microseconds. A monotonic clock includes connection setup within the phase and time spent waiting for replies. The dial samples approximately every 200 ms. The final average uses the entire phase, so a short peak has limited influence.
- **Concurrency** is one or up to four streams. Each reserves its block from a shared budget before sending. Ordinary blocks start at 64 KiB down and 4 KiB up, growing to at most 2 MiB in either direction. Fixed-body mainland v3 downloads reserve up to 10 MiB at a time. The upload phase starts with a fresh connection pool to the same server.
- **Interruptions** can reduce throughput. If one stream disconnects, others can finish within the original budget. Its reservation is never reissued. The result records dropped streams. Losing every stream fails the phase. At the time limit, received download chunks still count. Uploads awaiting protocol validation contribute zero. A direction with zero counted bytes cannot complete.

For repeatable comparisons, use the same access network and avoid concurrent large transfers. One stream exposes per-connection constraints. Parallel streams can better utilize long-distance paths. Server limits, radio conditions, VPNs and route changes all affect the result. The figures describe this HTTPS path and cannot certify a subscription rate.

## ktix link diagnostics

Open **Local network → ktix → Check link**. Leave the address blank to read the current Wi-Fi gateway or enter a private IPv4 address for a router you control. A manual address changes the echo destination only. Rates still describe the current radio interface. ktix requires no router installation and opens no listening port.

- **Receive and transmit link rates** are negotiated physical rates in Mbps reported by the OS and driver. They may be asymmetric and change with signal quality, interference or power management. Encryption, contention and retransmissions consume airtime. A negotiated rate cannot predict delivered application throughput.
- **Router latency** is the median of matching IPv4 ICMP Echo replies. The [Rust backend](rust/src/echo.rs) sends up to five requests, waits up to 450 ms per request and pauses about 120 ms between requests. The reply count is displayed alongside the median. A missing route, blocked echo or unavailable nonprivileged ICMP socket leaves the affected field blank. Five probes cannot establish a reliable packet loss rate.
- **Delivered throughput** requires a peer that sends and receives data. If the router already hosts a compatible service, use its address directly. A wired computer on the same router is also suitable. The result then covers the path through the access point to that computer.

| Host | Wi-Fi fields the OS may expose |
| --- | --- |
| Android 10 or later, Windows, HarmonyOS API 17 | Receive rate, transmit rate and gateway |
| macOS, Linux with NetworkManager | Transmit rate and gateway, subject to service and driver support |
| iOS, Android 7–9 | Wi-Fi route information and a gateway when available. Separate directional rates are unavailable. |

## LAN clients and servers

1. Connect both devices to a trusted LAN. On the serving device open **Local network**, choose a protocol, select **Server** and refresh the interface list. The default `127.0.0.1` is local to that device. For another device to connect, explicitly select a private IPv4 interface and start the listener.
2. On the client select the same protocol and enter the listener's address and port. Ports must be in the range 1024–65535. Select 3, 5 or 10 seconds per direction. The app measures download first, then upload. Directions use the client's perspective. LAN runs are timed and may transfer more data than the public profiles allow.
3. Stop the listener when finished. Switching tabs keeps the task active. Pausing or detaching the app stops it and releases the port. Only one public measurement, local session or ktix task can run at a time. For failed connections, check guest-network isolation, local network permissions and the firewall rule for the chosen private interface.

The form remembers separate ports for OpenSpeedTest and iperf3 during the current session. Address and port fields accept fullwidth, Arabic-Indic and extended Arabic-Indic digits. Addresses also accept fullwidth periods. The app validates the entire port entry and flags extra digits or punctuation without silently changing the port.

**Network boundary.** The UI accepts IPv4 loopback or RFC 1918 private addresses. ktix also excludes loopback. LAN transfers are unencrypted and unauthenticated. Use only devices you control. Do not forward these ports to the Internet. A private source address alone cannot authenticate a peer.

### OpenSpeedTest

The default port is `3000`. The HTTP client uses `GET /downloading` and `POST /upload`. The included server streams 30 MiB per download, limits each upload to 35 MiB and accepts up to 32 active requests. It supports `HEAD` and `OPTIONS` and checks the remote address, `Host` and browser origin. The server displays recent completed requests. The client measures an entire phase, so the two views have different sampling windows.

Open `http://192.168.1.20:3000/` in a LAN browser, replacing the example address with the selected interface. The built-in page follows the browser’s language, runs for three seconds per direction and supports cancellation. Tests cover both built-in peers and the bundled browser page. A separate loopback test exercised the client against Nginx with the upstream OpenSpeedTest configuration and 30 MiB download file. The upstream browser client has not been tested against the built-in server.

### iperf3

The default port is `5201`. Timed, single-stream TCP transfers work in normal and reverse mode. Both app roles were tested with iperf3 3.22.1 on Windows. UDP, parallel streams, simultaneous bidirectional mode and authentication are outside the implemented subset.

To use the app as a client, start a server on the private interface of a LAN machine you control.

```shell
iperf3 -s -B 192.168.1.20 -p 5201
```

When Klangtix is listening at that address, run these commands on the peer to measure client upload followed by download.

```shell
iperf3 -c 192.168.1.20 -p 5201 -t 5 -P 1
iperf3 -c 192.168.1.20 -p 5201 -t 5 -P 1 -R
```

## Privacy and export

The app keeps up to 25 completed public HTTPS results in memory. LAN and ktix readings stay in their own panels and do not create public test records. Closing the process discards history and preferences. Clearing history also removes the hint for mainland selection. **Copy JSON result** writes a selected public result to the system clipboard. Clipboard history or cross-device synchronization may retain a copy.

| JSON fields | Meaning |
| --- | --- |
| `completedUtc`, `endpoint`, `directory`, `serverId` | UTC completion time, actual host and port, source and provider ID when available |
| `profile`, `connections`, `downloadDropped`, `uploadDropped` | Configured limits, requested stream count and interruptions per direction |
| `httpMedianMs`, `httpJitterMs` | HTTP sample statistics in milliseconds |
| `downloadMbps`, `downloadBytes`, `downloadUs` | Download average, received bytes and elapsed microseconds |
| `uploadMbps`, `uploadBytes`, `uploadUs` | Upload average, bytes meeting the protocol checks and elapsed microseconds |
| `uploadVerification` | `byteCount` records an exact server receipt. `httpCompletion` records a complete request with the expected empty HTTP response. |

The directory receives search text and can observe the request's egress IP. Probed and selected endpoints see the source IP and request metadata. Klangtix does not request GPS, read user files for uploads, generate persistent device identifiers or submit results to an analytics service. Third-party services apply their own terms and retention policies.

**Directory proxy.** `KLANGTIX_DIRECTORY_PROXY` accepts a simple `host:port` HTTP proxy for directory HTTPS tunnels. Otherwise Dart's environment proxy handling applies. On Windows the runner can also import a simple manual system proxy for this process when no explicit proxy or bypass environment setting is present. It does not evaluate PAC scripts. Transfers use direct sockets, subject to OS routing and any active VPN. A reachable directory can therefore list endpoints whose ports are blocked on the direct path.

## Build from source

The [manifest](pubspec.yaml) requires Dart 3.13 or later within Dart 3 and Flutter 3.47 or later. The upstream build was exercised with Flutter 3.50.2 and Dart 3.14.2. Start in the project root with the [Flutter toolchain](https://docs.flutter.dev/get-started/install) for the target host.

```powershell
flutter doctor -v
flutter pub get
flutter devices
flutter run -d windows
```

Install Rust stable with `rustup` and the target standard libraries **before** invoking the native build. [CargoKit](rust_builder/cargokit) runs Cargo through Gradle, CMake or CocoaPods. The Flutter dependency [rust_lib_klangtix](rust_builder) loads the library in a worker isolate on demand. Committed bindings use Flutter Rust Bridge 2.13.0. Regenerate them only when changing the Rust interface, with `flutter_rust_bridge_codegen generate` from the project root and the matching generator version.

For Android, install the NDK selected by Flutter and the Rust targets for the ABIs being built. The following commands cover ARMv7, ARM64, x86 and x86-64, including emulator builds.

```powershell
rustup target add armv7-linux-androideabi aarch64-linux-android i686-linux-android x86_64-linux-android
cargo test --locked --manifest-path rust\Cargo.toml
cargo clippy --locked --manifest-path rust\Cargo.toml --all-targets -- -D warnings
```

Use the device ID shown by `flutter devices` for other upstream targets. For iOS install `aarch64-apple-ios` for devices and the matching simulator target. HarmonyOS uses the separate build below.

| Target | Toolchain and command | Verification scope |
| --- | --- | --- |
| Windows x64 | Visual Studio C++ desktop workload, Windows SDK, `flutter build windows --release` | Release build and live native test |
| Android | Android SDK, NDK, JDK 17 and Gradle, `flutter build apk --debug` | API 37 emulator tested with both LAN protocols, a host-side HTTP peer, glass navigation and Rust ICMP. Physical Wi-Fi validation pending. |
| macOS | macOS, Xcode and CocoaPods, `flutter build macos --release` | Host, app icons and network entitlements configured. Native build pending. |
| iOS | macOS, Xcode and CocoaPods, `flutter build ios --release --no-codesign` | Host and icon catalog configured. Native build and signing pending. |
| Linux | Linux with Clang, CMake, Ninja, pkg-config and GTK 3 headers, `flutter build linux --release` | Native link reader compiled. Full Flutter bundle and runtime validation pending. |
| HarmonyOS | CPF-Flutter 3.47.x and DevEco, API 17 | Staged Dart adapter tested with upstream Flutter. HAP and device validation pending. |

### Windows distribution

Build the x64 application first. The [packaging script](tool/package_windows.ps1) uses NSIS 3.13 and the redistributable x64 Visual C++ runtime. It looks for `build\nsis\nsis-3.13\makensis.exe` and the installed Visual Studio CRT. Supply `-MakeNSIS` and `-RuntimeDirectory` to select other locations. Check Microsoft redistribution terms for the build environment.

```powershell
flutter build windows --release
powershell.exe -NoProfile -ExecutionPolicy RemoteSigned -File .\tool\package_windows.ps1 -Verify
```

The `build\distribution` directory contains two self-contained distribution files. Each includes the Flutter runtime, Rust DLL, assets and required runtime libraries.

- **Klangtix-Portable.exe** extracts a private runtime directory for each launch and removes it after normal exit. It creates no installed application entry. A forced termination can leave temporary files.
- **Klangtix-Setup.exe** installs for the current account under `%LOCALAPPDATA%\Programs\Klangtix`, registers an uninstaller and creates shortcuts. Setup and removal support `/S`. Remove a previous build before installing a changed file layout.

Both launchers use the [NSIS language tables](tool/windows/languages.nsh) for all 12 app languages. Windows selects the display language independently of the in-app setting. The Portuguese table uses Brazilian Portuguese and the Spanish table uses international Spanish. Unmatched languages fall back to English.

`-Verify` opens two portable instances, then runs a separate isolated install, repair and removal test. It checks file hashes, shortcut targets, registry entries, directory junction handling and preservation of unrelated files. The script does not apply an Authenticode signature.

**Linux.** Deploy the complete architecture-specific `release/bundle` directory with its `lib` and `data` subdirectories, including the native Rust library.

**Android.** The application ID is `io.klangtix.app`. The [Gradle configuration](android/app/build.gradle.kts) reads `android/key.properties` only when present. Set `storeFile`, `storePassword`, `keyAlias` and `keyPassword` privately. Relative keystore paths resolve against the Android project directory. Keep the keystore outside source control. Run `flutter build apk --release` or `flutter build appbundle --release` with release keys for distribution. Without those keys the release is unsigned. The debug APK uses the Android debug key.

When switching from an integration test or debug build to release, run `flutter build apk --release` with the default plugin regeneration step. With Flutter 3.50.2, `--no-pub` can leave a debug-only `integration_test` reference in the Android registrant. Build variants sequentially and let Flutter regenerate the file.

**Apple platforms.** Deployment targets are iOS 15 and macOS 12. Configure the signing team and provisioning for the bundle identifier in Xcode. Use a signed archive for device installation or distribution. The sandboxed macOS runner enables both outbound and inbound connections in its debug and release entitlements. Both hosts include a [localized local network permission prompt](assets/InfoPlist.xcstrings). Grant access for LAN measurements when prompted.

### HarmonyOS with Flutter 3.47

Use the [CPF-Flutter 3.47.7 preview host](https://gitcode.com/CPF-Flutter/flutter_flutter/tree/3.47.7+ohos-0.0.1-pre) or a compatible CPF-Flutter 3.47.x SDK. Install DevEco Studio and the HarmonyOS 5.0.5 SDK for API 17, including OHPM and Hvigor. Verify the CPF SDK can locate those tools. The [PowerShell build](tool/build_ohos.ps1) checks the SDK version and `build hap` support before packaging.

```powershell
$cpf = 'D:\flutter-ohos\bin\flutter.bat'
& $cpf doctor -v
rustup target add aarch64-unknown-linux-ohos
$env:OHOS_SDK_HOME = 'D:\DevEco\sdk\default\openharmony\native'
powershell.exe -NoProfile -ExecutionPolicy RemoteSigned -File .\tool\build_ohos.ps1 -Flutter $cpf -Mode release
```

Adjust the SDK paths to the installation. `OHOS_SDK_HOME` must contain `llvm\bin\clang.exe` and `sysroot`. The script builds the Rust library with the locked dependency versions for `aarch64-unknown-linux-ohos` and stages it in `ohos\entry\libs\arm64-v8a`. This build targets arm64.

The script stages sources in a temporary project, uses the [HarmonyOS design adapter](ohos/design.dart), resolves SDK localization dependencies and synchronizes icons. CPF-Flutter adds `TargetPlatform.ohos`. Using its SDK Material library avoids exhaustive platform switches in the upstream `material_ui` package. The adapter preserves the dial spring and supplies state-dependent button shapes and an SDK progress indicator. The working app manifest and lockfile stay unchanged.

The default output is `ohos\build\hap\release\entry-default-unsigned.hap`. For a signed package, pass `-SigningProfile` with a private, complete DevEco `build-profile.json5` containing absolute paths to signing material. The profile must match the bundle and the `default` product. The script expects `entry-default-signed.hap` and removes its staging directory after the build. Keep credentials and signing profiles outside the project.

## Verification and diagnostics

```powershell
flutter analyze --no-pub
flutter test --no-pub --concurrency=1 test
.\tool\build_ohos.ps1 -TestAdapter
```

The suite uses local fixtures and a loopback HTTP server. It checks directory filtering, address policy, payload accounting, interrupted connections, v3 cancellation, receipt validation, worker shutdown, all 12 locales and compact layouts at 1.7× text scale. The adapter test resolves its staged manifest and runs the same Dart suite. HAP compilation, the ArkTS host and native arm64 loading require the DevEco toolchain and separate device verification.

Two optional settings enable six interoperability tests in both suites.

- Set `IPERF3` to the absolute path of the CLI or add its directory to `PATH`. Four tests exercise the app as client and server in normal and reverse TCP mode.
- Start an independent HTTP OpenSpeedTest service on `127.0.0.1` and set `OPENSPEEDTEST_PORT` to its port. Two tests exercise download and upload for one second each. The service must expose `/downloading` and `/upload`.

Run native integration tests sequentially. The [LAN test](integration_test/lan_test.dart) switches between both glass styles and drives the client and server controls for each protocol. It checks that a loopback peer can complete a transfer while the server view is hidden, then stops the listener from the UI. The ktix test checks the native bridge and the available interface. To require an actual reply, pass `--dart-define=KTIX_TEST_ROUTER=192.168.1.1` with an authorized private address that responds to ICMP.

```powershell
cargo test --locked --manifest-path rust\Cargo.toml -- --include-ignored
flutter test -d windows integration_test\lan_test.dart integration_test\ktix_test.dart
```

These commands contact real providers. The [probe](tool/probe.dart) normally requests 64 KiB down and 4 KiB up. `--nearby` also queries the directory. `--mainland` selects a bundled host and its protocol. NUAA requires a 1 MiB download. `--taier` accepts only a listed address and port and times TCP handshakes. For an authorized compatible endpoint, supply its DNS name and optional port as the sole argument. The [Cloudflare test](integration_test/speed_test.dart) and [mainland tests](integration_test/mainland_test.dart) run three Saver measurements through the Windows UI, covering Cloudflare, China auto-select and manual NUAA selection. Allow up to 32 MiB of measured payload per run plus discovery and protocol overhead.

```powershell
dart run tool\probe.dart
dart run tool\probe.dart --nearby
dart run tool\probe.dart --mainland speed.nuaa.edu.cn
dart run tool\probe.dart --taier 218.2.122.246:65499
flutter test -d windows integration_test\speed_test.dart integration_test\mainland_test.dart
```

| Symptom | Diagnostic action |
| --- | --- |
| Global list unavailable | Check DNS and the directory proxy, then try Cloudflare or a bundled list. The CLI probe does not run the Windows proxy importer. |
| Handshake succeeds but transfers stop | Try one stream, check the endpoint port and repeat with another provider. A small protocol check cannot establish sustained capacity. |
| HTTP rejection or protocol mismatch | Record the HTTP status when present. Check for a captive portal or a changed service contract. Keep certificate and response validation enabled. |
| Low or uneven upload trace | Acknowledgements arrive in blocks. Compare the full-phase average and dropped stream counts before interpreting individual intervals. |

## Implementation and assets

[Discovery](lib/src/network/directory.dart), [transport](lib/src/network/transport.dart), [measurement](lib/src/network/engine.dart) and [session state](lib/src/controller.dart) are separate modules. The [LAN session](lib/src/lan/session.dart) owns the worker lifecycle and listener shutdown. The [link reader](lib/src/lan/ktix.dart) collects OS data over a platform channel. The [Rust bridge](rust_builder/lib/ktix.dart) then runs the bounded ICMP sequence on a worker isolate. Windows uses IP Helper. Unix hosts use datagram ICMP sockets subject to OS permissions. An unavailable echo backend leaves valid OS link rates intact.

### Appearance and motion

**Appearance** offers system, light and dark modes with Jade, Indigo, Amber and Rose palettes. The [Material theme](lib/src/ui/design.dart) enables Material 3 Expressive for supported controls. Chips, segmented controls and the active emblem change shape with state. Dial accents and chart colors derive from the selected palette. [AuroraMotion](lib/src/ui/motion.dart) drives the needle, progress and phase color on a shared vsync ticker. A new target preserves spring velocity. Settled springs stop requesting frames. Reduced motion snaps the dial and navigation to their targets. Paint boundaries separate the dial and charts. Scheduling runs inside the Flutter app. System renderer load was not measured.

On compact screens, open [Appearance](lib/src/ui/appearance.dart) → **Navigation style** to change the [bottom capsule](lib/src/ui/glass.dart). **AeroGlass** blurs the clipped backdrop. **LiquidGlass** adds refraction through a [fragment shader](assets/shaders/liquid.frag) on supported renderers. If shader filters are unavailable, the capsule retains blur and edge highlights. High contrast uses an opaque surface. At 860 logical pixels and above, navigation moves to the header and disables backdrop filtering.

Tap a destination or drag the [selection indicator](lib/src/ui/dock_selector.dart) horizontally. The highlight and its foreground share one animated clip, so icon and text colors change precisely at the moving edge. Releasing the gesture selects a destination. A system cancellation returns to the current page. Arabic reverses the drag direction. When space is limited, the capsule shortens labels or shows icons with full tooltips and screen reader labels.

### Languages and fonts

The [locale resolver](lib/src/ui/translations.dart) supports English, Simplified and Traditional Chinese, Japanese, Korean, French, German, Spanish, Portuguese, Russian, Arabic and Italian. An explicit Chinese script takes precedence over the region. Arabic layouts use right-to-left navigation. Numeric formatting follows the active locale. The server's browser page uses the request language preferences.

Noto Sans and Noto Sans Arabic ship alongside four CJK subsets. The theme loads fallback fonts for the active script. [Node labels](lib/src/ui/formatting.dart) also use the script and region of the node, so the English interface can display a Japanese city or an Arabic operator with bundled fonts. Characters outside the subsets rely on system fonts. The four original CJK fonts remain in [the source directory](assets/fonts) for regeneration. Their combined packaged size fell from 41,637,060 to 2,776,724 bytes. The six fonts retain their SIL Open Font License notices.

After changing translations or bundled names, install `fonttools==4.69.1` in the Python environment used for asset generation. Run the [subset script](tool/subset_fonts.ps1) before rebuilding the app. The script reads Dart sources and bundled node data and writes only to the `ui` subdirectory.

```powershell
powershell.exe -NoProfile -ExecutionPolicy RemoteSigned -File .\tool\subset_fonts.ps1
```

### Memory measurements

These historical measurements predate the mainland directory expansion. They do not cover opening or filtering the Taier list.

[Upload generation](lib/src/payload.dart) reuses one immutable 64 KiB block per sending isolate and streams the last partial block as a view. The [app shell](lib/src/ui/shell.dart) builds pages on first use, suspends tickers on inactive pages and releases the Internet and history views after transitions. It retains the LAN form. The theme cache holds a light and a dark entry for the current locale, palette and contrast setting.

Each row compares the median of three launches on the same host in the same build mode. Windows samples use the app’s process counters seven seconds after process creation. On the Android API 37 emulator (1080 × 2400, 420 dpi), the first `dumpsys meminfo` sample follows `am start -W` and a seven-second wait. The second follows a switch to Local network, History and Internet with waits of two, two and four seconds. Percentages use the original KiB measurements.

| Environment and metric | Before | After | Reduction |
| --- | ---: | ---: | ---: |
| Windows x64 Release, private bytes | 322.3 MiB | 171.2 MiB | 46.9% |
| Windows x64 Release, working set | 133.8 MiB | 117.3 MiB | 12.3% |
| Android API 37 emulator, Debug, cold-start PSS | 387.4 MiB | 290.0 MiB | 25.1% |
| Android API 37 emulator, Debug, PSS after switching tabs | 382.5 MiB | 316.1 MiB | 17.4% |

The three Windows private memory samples were 168.2, 171.2 and 305.3 MiB. The working set ranged from 116.9 to 139.8 MiB. The spread limits the precision of the comparison. Startup and navigation samples cannot predict peak memory during transfers or performance on physical phones. Windows private bytes and Android proportional set size use different accounting rules.

The [monochrome mark](assets/branding/mark.svg) has light and dark variants. Android includes adaptive, legacy and themed monochrome resources. iOS provides standard, dark and tinted artwork. HarmonyOS includes base and dark resources. Actual launcher selection depends on the platform and launcher. Run the asset generators in Windows PowerShell with WPF available.

```powershell
.\tool\generate_icons.ps1
.\tool\build_ohos.ps1 -SyncIconsOnly
```

## Data provenance and licensing

- The [mainland HTTPS directory](assets/nodes/cn.json) combines the independently checked NUAA endpoint with data from [spiritLHLS/speedtest.cn-CN-ID at 950ce2b](https://github.com/spiritLHLS/speedtest.cn-CN-ID/tree/950ce2bab78c6b2f83c6f15a04d90733b478cf4f). Of 57 `CN.csv` rows, 33 had both `active=1` and `https=1`, 22 lacked HTTPS and two had `active=2`.
- The [regional snapshot](assets/nodes/regional.json) derives from [spiritLHLS/speedtest.net-CN-ID at 826d262](https://github.com/spiritLHLS/speedtest.net-CN-ID/tree/826d262ffe460c7baa1f3bf8d5a532960fd47d59), `HK.csv`, `JP.csv`, `SG.csv` and `TW.csv`. The [MIT notice](assets/nodes/LICENSE) covers those two spiritLHLS sources. The Taier section above documents the independent address checks. The referenced `speedtaier` revision supplied no license file. The HarmonyOS template retains its [Flutter license](ohos/LICENSE.flutter).
- The app uses the [Speedtest.net directory](https://www.speedtest.net/) and [Cloudflare Speed Test](https://speed.cloudflare.com/) as independent third-party services. Public availability and permitted usage may change. Review provider terms before deployment. Design references include [speedtaier](https://github.com/transflo/speedtaier), [speedtest-net](https://12101111.github.io/speedtest-net/) and the [V2EX discussion](https://www.v2ex.com/t/1236293).

Klangtix is licensed under [PolyForm Shield 1.0.0](LICENSE). Its noncompete and distribution terms apply. Third-party software and data retain their respective licenses. Notices are also available from **Test settings → Licenses**.
