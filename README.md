# Klangtix

English · [简体中文](README.zh-CN.md) · [PolyForm Shield 1.0.0](LICENSE)

Klangtix measures HTTPS throughput, request latency and jitter between a native device and a selected public endpoint. It ships Flutter hosts for Windows, macOS, Linux, Android, iOS and HarmonyOS. The measurement worker uses native sockets and Dart isolates. There is no Web target.

![Klangtix displaying a completed Cloudflare test in the Windows runner](docs/images/desktop-dark.png)

[Compact layout in English, light theme](docs/images/compact-light.png) · Both images show the same live run rendered on Windows. The compact view uses a 390 × 650 logical-pixel viewport. The numbers describe that route at the time of the test.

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

Download and upload run sequentially. Each ends when its time or payload budget is exhausted. Discovery and latency sampling take additional time. The limits apply to application payload shared across the streams. DNS, TLS, HTTP headers, retransmissions and in-flight data can increase the amount billed by a carrier. The visible byte count includes received downloads and acknowledged uploads only.

## Endpoint selection

| Option | Behavior |
| --- | --- |
| Automatic | Request up to eight nearby candidates from Speedtest.net. Warm up Cloudflare and up to four returned endpoints in parallel, then choose the lowest successful second HTTP timing. If discovery times out, Cloudflare remains eligible. |
| Global | Search the Speedtest.net HTTPS directory by city, country or provider. The client requests up to 100 results per query. An empty query requests nearby servers. |
| Mainland CN | Search 33 bundled candidates by city, province, operator, host or ID. |
| Asia Pacific | Search 132 bundled candidates from Hong Kong, Japan, Singapore and Taiwan. Multiple space-separated terms must all match the record. |
| Cloudflare | Connect directly to `speed.cloudflare.com`. Anycast routing determines the serving location. |
| Custom | Enter an authorized public DNS name, optionally followed by a port. The endpoint must implement the compatible HTTPS protocol below. |

The two bundled lists work without a directory request when selected. Opening the Global tab starts a lookup. Its search field waits 500 ms after input and discards obsolete responses. A manually selected node stays fixed for the run. A low-latency handshake cannot guarantee usable bulk transfer. Coverage depends on the provider, current routing, network policy and server capacity. The directory counts describe candidates, with no guarantee of current availability.

### Transport contract

The [transport](lib/src/network/transport.dart) accepts ASCII DNS names with port 443 or 1024–65535. Omitted ports default to 443. Schemes, paths, credentials, IP literals and local names are rejected. The client filters resolved addresses, connects to a checked address and validates TLS with the original hostname. Measurement requests disable application proxies, redirects and automatic decompression. HTTP 200 and an uncompressed response are required.

| Operation | Speedtest-compatible server | Cloudflare |
| --- | --- | --- |
| Warm-up and HTTP timing | `GET /hello` with a reply beginning with `hello` | `GET /__down?bytes=0` with an empty body |
| Download | `GET /download?size=N` | `GET /__down?bytes=N` |
| Upload | `POST /upload` with a `size=N` reply | `POST /__up` with the `cf-meta-upload-bytes` header equal to `N` |

`N` is the requested or transmitted byte count. Each request carries a fresh `nocache` UUID. Compatible servers also receive one random UUID v4 as `guid` for the run. The client checks `Content-Length` and `application/octet-stream` before counting download chunks. Uploads use locally generated pseudorandom bytes and count only after an exact acknowledgement. Control responses are limited to 4 KiB and the directory response to 1 MiB. An incompatible response, redirect or HTTP rejection fails the phase.

### How to read the results

- **Latency** is the median of five HTTP round trips after warm-up. **Jitter** is the mean absolute difference between consecutive samples in acquisition order. Both values are in milliseconds. The timings include application and server work. They do not measure ICMP latency or packet loss.
- **Mbps** uses decimal megabits per second. For each direction, divide eight times the counted bytes by elapsed microseconds. A monotonic clock includes connection setup within the phase and time spent waiting for replies. The dial samples approximately every 200 ms. The final average uses the entire phase, so a short peak has limited influence.
- **Concurrency** is one or up to four streams. Each reserves its block from a shared budget before sending. Blocks start at 64 KiB down and 4 KiB up, growing to at most 16 MiB and 2 MiB respectively. A long request reduces the next block. The upload phase starts with a fresh connection pool to the same server.
- **Interruptions** can reduce throughput. If one stream disconnects, others can finish within the original budget. Its reservation is never reissued. The result records dropped streams. Losing every stream fails the phase. At the time limit, received download chunks still count, but an upload without a receipt contributes zero. A direction with zero counted bytes cannot complete.

For repeatable comparisons, use the same access network and avoid concurrent large transfers. One stream exposes per-connection constraints. Parallel streams can better utilize long-distance paths. Server limits, radio conditions, VPNs and route changes all affect the result. The figures describe this HTTPS path and cannot certify a subscription rate.

## Privacy and export

The app keeps the last 25 completed measurements in memory. Closing the process discards them. Clearing history removes saved entries from the session. **Copy JSON result** writes the selected record to the system clipboard. Clipboard history or cross-device synchronization may retain a copy.

| JSON fields | Meaning |
| --- | --- |
| `completedUtc`, `endpoint`, `directory`, `serverId` | UTC completion time, actual host and port, source and provider ID when available |
| `profile`, `connections`, `downloadDropped`, `uploadDropped` | Configured limits, requested stream count and interruptions per direction |
| `httpMedianMs`, `httpJitterMs` | HTTP sample statistics in milliseconds |
| `downloadMbps`, `downloadBytes`, `downloadUs` | Download average, received bytes and elapsed microseconds |
| `uploadMbps`, `uploadBytes`, `uploadUs` | Upload average, confirmed bytes and elapsed microseconds |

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

Use the device ID shown by `flutter devices` for another upstream target. HarmonyOS uses the separate build below.

| Target | Toolchain and command | Verification scope |
| --- | --- | --- |
| Windows x64 | Visual Studio C++ desktop workload, Windows SDK, `flutter build windows --release` | Release build and live native test |
| Android | Android SDK, Flutter-compatible JDK and Gradle, `flutter build apk --debug` | APK built on Windows. Device execution remains unverified. |
| macOS | macOS with Xcode, `flutter build macos --release` | Host, app icons and outbound client entitlement configured. Native build pending. |
| iOS | macOS with Xcode, `flutter build ios --release --no-codesign` | Host and icon catalog configured. Native build and signing pending. |
| Linux | Linux with Clang, CMake, Ninja, pkg-config and GTK 3 headers, `flutter build linux --release` | GTK runner and icon installation configured. Native build pending. |
| HarmonyOS | CPF-Flutter 3.47.x and DevEco, API 17 | Staged Dart adapter tested with upstream Flutter. HAP and device validation pending. |

**Windows and Linux.** Distribute the complete Windows `build\windows\x64\runner\Release` directory, including `flutter_windows.dll` and `data`. The target machine needs the matching Microsoft Visual C++ runtime. On Linux deploy the complete architecture-specific `release/bundle` directory with its `lib` and `data` subdirectories.

**Android.** The application ID is `io.klangtix.app`. The [Gradle configuration](android/app/build.gradle.kts) reads `android/key.properties` only when present. Set `storeFile`, `storePassword`, `keyAlias` and `keyPassword` privately. Relative keystore paths resolve against the Android project directory. Keep the keystore outside source control. Run `flutter build apk --release` or `flutter build appbundle --release` with release keys for distribution. Without those keys the release is unsigned. The debug APK uses the Android debug key.

**Apple platforms.** Deployment targets are iOS 15 and macOS 12. Configure the signing team and provisioning for the bundle identifier in Xcode. An unsigned compilation checks the build only. Use a signed archive for device installation or distribution. The sandboxed macOS runner enables outgoing connections in both entitlement files.

### HarmonyOS with Flutter 3.47

Use the [CPF-Flutter 3.47.7 preview host](https://gitcode.com/CPF-Flutter/flutter_flutter/tree/3.47.7+ohos-0.0.1-pre) or a compatible CPF-Flutter 3.47.x SDK. Install DevEco Studio and the HarmonyOS 5.0.5 SDK for API 17, including OHPM and Hvigor. Verify the CPF SDK can locate those tools. The [PowerShell build](tool/build_ohos.ps1) checks the SDK version and `build hap` support before packaging.

```powershell
$cpf = 'D:\flutter-ohos\bin\flutter.bat'
& $cpf doctor -v
.\tool\build_ohos.ps1 -Flutter $cpf -Mode release
```

The script stages sources in a temporary project, uses the [HarmonyOS design adapter](ohos/design.dart), resolves SDK localization dependencies and synchronizes icons. CPF-Flutter adds `TargetPlatform.ohos`. Using its SDK Material library avoids exhaustive platform switches in the upstream `material_ui` package. The adapter preserves the dial spring and supplies state-dependent button shapes and an SDK progress indicator. The working app manifest and lockfile stay unchanged.

The default output is `ohos\build\hap\release\entry-default-unsigned.hap`. For a signed package, pass `-SigningProfile` with a private, complete DevEco `build-profile.json5` containing absolute paths to signing material. The profile must match the bundle and the `default` product. The script expects `entry-default-signed.hap` and removes its staging directory after the build. Keep credentials and signing profiles outside the project.

## Verification and diagnostics

```powershell
flutter analyze --no-pub
flutter test --no-pub --concurrency=1 test
.\tool\build_ohos.ps1 -TestAdapter
```

The suite uses local fixtures and an HTTP server bound to loopback. It checks directory filtering, address policy, payload accounting, timing, interrupted connections, protocol validation, cancellation, localization and compact layouts. The adapter test resolves its staged manifest before running the same suite. It does not run Hvigor. Build different Flutter targets sequentially in a shared checkout to avoid concurrent writes to generated plugin registrants.

The following commands contact real providers. Each [probe](tool/probe.dart) requests 64 KiB down and 4 KiB up. `--nearby` also queries the directory. To test an authorized compatible endpoint, supply its DNS name and optional port as the sole argument. The [integration test](integration_test/speed_test.dart) exercises the Windows UI, worker and history with the Cloudflare Saver profile, up to 32 MiB of payload.

```powershell
dart run tool\probe.dart
dart run tool\probe.dart --nearby
flutter test --no-pub -d windows integration_test\speed_test.dart
```

| Symptom | Diagnostic action |
| --- | --- |
| Global list unavailable | Check DNS and the directory proxy, then try Cloudflare or a bundled list. The CLI probe does not run the Windows proxy importer. |
| Handshake succeeds but transfers stop | Try one stream, check the endpoint port and repeat with another provider. A small protocol check cannot establish sustained capacity. |
| HTTP rejection or protocol mismatch | Record the HTTP status when present. Check for a captive portal or a changed service contract. Keep certificate and response validation enabled. |
| Low or uneven upload trace | Acknowledgements arrive in blocks. Compare the full-phase average and dropped stream counts before interpreting individual intervals. |

## Implementation and assets

[Discovery](lib/src/network/directory.dart), [transport](lib/src/network/transport.dart), [measurement](lib/src/network/engine.dart) and [session state](lib/src/controller.dart) are separate modules. The native application runs network work in a dedicated Dart isolate. The existing Rust bridge in [rust_builder](rust_builder) remains independent of the app build.

The [Material theme](lib/src/ui/design.dart) opts supported components into Material 3 Expressive. [AuroraMotion](lib/src/ui/motion.dart) drives the needle, progress and phase color with one vsync ticker, carrying spring velocity across new targets. It stops when settled and snaps to target when reduced motion is enabled. Paint boundaries isolate the dial and charts. This scheduling lives in the Flutter app. There is no engine patch or measured claim of system-wide rendering savings.

The [monochrome mark](assets/branding/mark.svg) has light and dark variants. Android includes adaptive, legacy and themed monochrome resources. iOS provides standard, dark and tinted artwork. HarmonyOS includes base and dark resources. Actual launcher selection depends on the platform and launcher. Run the asset generators in Windows PowerShell with WPF available.

```powershell
.\tool\generate_icons.ps1
.\tool\build_ohos.ps1 -SyncIconsOnly
```

## Data provenance and licensing

- [Mainland snapshot](assets/nodes/cn.json) derives from [spiritLHLS/speedtest.cn-CN-ID at 950ce2b](https://github.com/spiritLHLS/speedtest.cn-CN-ID/tree/950ce2bab78c6b2f83c6f15a04d90733b478cf4f), `CN.csv`, filtered to active HTTPS entries.
- [Regional snapshot](assets/nodes/regional.json) derives from [spiritLHLS/speedtest.net-CN-ID at 826d262](https://github.com/spiritLHLS/speedtest.net-CN-ID/tree/826d262ffe460c7baa1f3bf8d5a532960fd47d59), `HK.csv`, `JP.csv`, `SG.csv` and `TW.csv`. Both snapshots retain the [MIT notice](assets/nodes/LICENSE). The HarmonyOS template retains its [Flutter license](ohos/LICENSE.flutter).
- The app uses the [Speedtest.net directory](https://www.speedtest.net/) and [Cloudflare Speed Test](https://speed.cloudflare.com/) as independent third-party services. Public availability and permitted usage may change. Review provider terms before deployment. Design references include [speedtaier](https://github.com/transflo/speedtaier), [speedtest-net](https://12101111.github.io/speedtest-net/) and the [V2EX discussion](https://www.v2ex.com/t/1236293).

Klangtix is licensed under [PolyForm Shield 1.0.0](LICENSE). Its noncompete and distribution terms apply. Third-party software and data retain their respective licenses. Notices are also available from **Test settings → Licenses**.
