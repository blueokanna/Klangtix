#include <winsock2.h>
#include <ws2tcpip.h>

#include "flutter_window.h"

#include <flutter/method_channel.h>
#include <flutter/standard_method_codec.h>
#include <iphlpapi.h>
#include <wlanapi.h>

#include <climits>
#include <optional>

#include "flutter/generated_plugin_registrant.h"

namespace {
using flutter::EncodableMap;
using flutter::EncodableValue;
using LinkResult = flutter::MethodResult<EncodableValue>;

void ReadGateway(const NET_LUID& adapter, EncodableMap& link) {
  MIB_IPFORWARD_TABLE2* table = nullptr;
  if (GetIpForwardTable2(AF_INET, &table) != NO_ERROR) return;
  std::unique_ptr<MIB_IPFORWARD_TABLE2, decltype(&FreeMibTable)> routes(
      table, FreeMibTable);
  const MIB_IPFORWARD_ROW2* best = nullptr;
  for (ULONG i = 0; i < routes->NumEntries; ++i) {
    const auto& route = routes->Table[i];
    if (route.NextHop.si_family != AF_INET) continue;
    const auto first = route.NextHop.Ipv4.sin_addr.S_un.S_un_b.s_b1;
    if (route.InterfaceLuid.Value == adapter.Value &&
        route.DestinationPrefix.PrefixLength == 0 && !route.Loopback &&
        route.ValidLifetime != 0 && first > 0 && first < 224 && first != 127 &&
        (!best || route.Metric < best->Metric)) {
      best = &route;
    }
  }
  char address[INET_ADDRSTRLEN];
  if (best && InetNtopA(AF_INET, &best->NextHop.Ipv4.sin_addr, address,
                        sizeof(address))) {
    link[EncodableValue("gateway")] = EncodableValue(address);
  }
}

void ReadRates(HANDLE client, const GUID& guid, const NET_LUID& adapter,
               EncodableMap& link) {
#ifdef NTDDI_WIN11_GE
  // Unlike current_connection, this query never requests a BSSID or location.
  DWORD size = 0;
  void* data = nullptr;
  if (WlanQueryInterface(client, &guid, wlan_intf_opcode_realtime_connection_quality,
                         nullptr, &size, &data, nullptr) == ERROR_SUCCESS) {
    std::unique_ptr<void, decltype(&WlanFreeMemory)> buffer(data, WlanFreeMemory);
    if (data && size >= offsetof(WLAN_REALTIME_CONNECTION_QUALITY, linksInfo)) {
      const auto& info = *static_cast<WLAN_REALTIME_CONNECTION_QUALITY*>(data);
      if (info.ulRxRate && info.ulRxRate != ULONG_MAX)
        link[EncodableValue("rxMbps")] = EncodableValue(info.ulRxRate / 1000.0);
      if (info.ulTxRate && info.ulTxRate != ULONG_MAX)
        link[EncodableValue("txMbps")] = EncodableValue(info.ulTxRate / 1000.0);
      return;
    }
  }
#endif
  // Older Windows versions expose the adapter's current link rates in bit/s.
  MIB_IF_ROW2 row{};
  row.InterfaceLuid = adapter;
  if (GetIfEntry2(&row) != NO_ERROR || row.OperStatus != IfOperStatusUp) return;
  if (row.ReceiveLinkSpeed && row.ReceiveLinkSpeed != UINT64_MAX)
    link[EncodableValue("rxMbps")] = EncodableValue(row.ReceiveLinkSpeed / 1e6);
  if (row.TransmitLinkSpeed && row.TransmitLinkSpeed != UINT64_MAX)
    link[EncodableValue("txMbps")] = EncodableValue(row.TransmitLinkSpeed / 1e6);
}

EncodableMap ReadLink() {
  HANDLE handle = nullptr;
  DWORD version = 0;
  if (WlanOpenHandle(2, nullptr, &version, &handle) != ERROR_SUCCESS) return {};
  auto close = [](HANDLE h) { WlanCloseHandle(h, nullptr); };
  std::unique_ptr<void, decltype(close)> client(handle, close);
  WLAN_INTERFACE_INFO_LIST* list = nullptr;
  if (WlanEnumInterfaces(handle, nullptr, &list) != ERROR_SUCCESS) return {};
  std::unique_ptr<WLAN_INTERFACE_INFO_LIST, decltype(&WlanFreeMemory)> interfaces(
      list, WlanFreeMemory);
  const GUID* connected = nullptr;
  bool disconnected = interfaces->dwNumberOfItems > 0;
  for (DWORD i = 0; i < interfaces->dwNumberOfItems; ++i) {
    const auto& item = interfaces->InterfaceInfo[i];
    if (item.isState != wlan_interface_state_disconnected) disconnected = false;
    if (item.isState != wlan_interface_state_connected) continue;
    // Several associated radios make the choice of router ambiguous.
    if (connected) return {{EncodableValue("wifi"), EncodableValue(true)}};
    connected = &item.InterfaceGuid;
  }
  EncodableMap link;
  if (connected || disconnected)
    link[EncodableValue("wifi")] = EncodableValue(connected != nullptr);
  NET_LUID adapter{};
  if (connected && ConvertInterfaceGuidToLuid(connected, &adapter) == NO_ERROR) {
    ReadGateway(adapter, link);
    ReadRates(handle, *connected, adapter, link);
  }
  return link;
}

void CALLBACK ReadLinkOnWorker(PTP_CALLBACK_INSTANCE, void* context) {
  std::unique_ptr<LinkResult> result(static_cast<LinkResult*>(context));
  result->Success(EncodableValue(ReadLink()));
}
}  // namespace

FlutterWindow::FlutterWindow(const flutter::DartProject& project)
    : project_(project) {}

FlutterWindow::~FlutterWindow() {}

bool FlutterWindow::OnCreate() {
  if (!Win32Window::OnCreate()) {
    return false;
  }

  RECT frame = GetClientArea();

  // The size here must match the window dimensions to avoid unnecessary surface
  // creation / destruction in the startup path.
  flutter_controller_ = std::make_unique<flutter::FlutterViewController>(
      frame.right - frame.left, frame.bottom - frame.top, project_);
  // Ensure that basic setup of the controller was successful.
  if (!flutter_controller_->engine() || !flutter_controller_->view()) {
    return false;
  }
  RegisterPlugins(flutter_controller_->engine());
  flutter::MethodChannel<EncodableValue> channel(
      flutter_controller_->engine()->messenger(), "io.klangtix.app/ktix",
      &flutter::StandardMethodCodec::GetInstance());
  channel.SetMethodCallHandler(
      [](const auto& call, std::unique_ptr<LinkResult> result) {
        if (call.method_name() != "readLink") {
          result->NotImplemented();
          return;
        }
        // The engine's reply owns a thread-safe messenger reference.
        auto* pending = result.release();
        if (!TrySubmitThreadpoolCallback(ReadLinkOnWorker, pending, nullptr)) {
          result.reset(pending);
          result->Success(EncodableValue(EncodableMap{}));
        }
      });
  SetChildContent(flutter_controller_->view()->GetNativeWindow());

  flutter_controller_->engine()->SetNextFrameCallback([&]() {
    this->Show();
  });

  // Flutter can complete the first frame before the "show window" callback is
  // registered. The following call ensures a frame is pending to ensure the
  // window is shown. It is a no-op if the first frame hasn't completed yet.
  flutter_controller_->ForceRedraw();

  return true;
}

void FlutterWindow::OnDestroy() {
  if (flutter_controller_) {
    flutter_controller_ = nullptr;
  }

  Win32Window::OnDestroy();
}

LRESULT
FlutterWindow::MessageHandler(HWND hwnd, UINT const message,
                              WPARAM const wparam,
                              LPARAM const lparam) noexcept {
  // Give Flutter, including plugins, an opportunity to handle window messages.
  if (flutter_controller_) {
    std::optional<LRESULT> result =
        flutter_controller_->HandleTopLevelWindowProc(hwnd, message, wparam,
                                                      lparam);
    if (result) {
      return *result;
    }
  }

  switch (message) {
    case WM_FONTCHANGE:
      flutter_controller_->engine()->ReloadSystemFonts();
      break;
  }

  return Win32Window::MessageHandler(hwnd, message, wparam, lparam);
}
