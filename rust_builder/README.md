# Klangtix native bridge

The app loads [the ktix entry point](lib/ktix.dart) on a measurement isolate. [Rust](../rust/src/api/ktix.rs) limits each run to five IPv4 echo sequences on a private network. [The platform implementation](../rust/src/echo.rs) uses Windows IP Helper or a datagram ICMP socket. A missing reply leaves the latency unavailable.

The package builds the native library through CargoKit for Windows, Linux, macOS, Android and iOS. The [HarmonyOS build](../tool/build_ohos.ps1) stages the Dart package and builds the arm64 library with the HarmonyOS SDK. Install Rust and the target standard library before building a native host.

Regenerate the bindings from the application root with `flutter_rust_bridge_codegen generate` using version 2.13.0. Validate with `cargo test --manifest-path rust/Cargo.toml --locked` and run [the device test](../integration_test/ktix_test.dart) on the target host. `KTIX_TEST_ROUTER` is an optional Dart define for an authorized private IPv4 address that accepts ICMP.