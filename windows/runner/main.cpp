#include <flutter/dart_project.h>
#include <flutter/flutter_view_controller.h>
#include <windows.h>
#include <winhttp.h>
#include <string>

namespace {
void ConfigureDirectoryProxy() {
  if (::GetEnvironmentVariableW(L"KLANGTIX_DIRECTORY_PROXY", nullptr, 0) ||
      ::GetEnvironmentVariableW(L"HTTPS_PROXY", nullptr, 0) ||
      ::GetEnvironmentVariableW(L"NO_PROXY", nullptr, 0)) {
    return;
  }
  WINHTTP_CURRENT_USER_IE_PROXY_CONFIG config{};
  if (!::WinHttpGetIEProxyConfigForCurrentUser(&config)) return;
  if (config.lpszProxy && !config.lpszAutoConfigUrl) {
    const std::wstring proxy(config.lpszProxy);
    const std::wstring bypass(config.lpszProxyBypass ? config.lpszProxyBypass : L"");
    if (proxy.find_first_of(L";=/@ ") == std::wstring::npos &&
        bypass.find(L"speedtest.net") == std::wstring::npos &&
        bypass.find(L"*.net") == std::wstring::npos && bypass != L"*") {
      ::SetEnvironmentVariableW(L"KLANGTIX_DIRECTORY_PROXY", proxy.c_str());
    }
  }
  ::GlobalFree(config.lpszProxy);
  ::GlobalFree(config.lpszProxyBypass);
  ::GlobalFree(config.lpszAutoConfigUrl);
}
}  // namespace

#include "flutter_window.h"
#include "utils.h"

int APIENTRY wWinMain(_In_ HINSTANCE instance, _In_opt_ HINSTANCE prev,
                      _In_ wchar_t *command_line, _In_ int show_command) {
  // Attach to console when present (e.g., 'flutter run') or create a
  // new console when running with a debugger.
  if (!::AttachConsole(ATTACH_PARENT_PROCESS) && ::IsDebuggerPresent()) {
    CreateAndAttachConsole();
  }

  // Initialize COM, so that it is available for use in the library and/or
  // plugins.
  ::CoInitializeEx(nullptr, COINIT_APARTMENTTHREADED);

  ConfigureDirectoryProxy();
  flutter::DartProject project(L"data");

  std::vector<std::string> command_line_arguments =
      GetCommandLineArguments();

  project.set_dart_entrypoint_arguments(std::move(command_line_arguments));

  FlutterWindow window(project);
  Win32Window::Point origin(10, 10);
  Win32Window::Size size(1280, 720);
  if (!window.Create(L"Klangtix", origin, size)) {
    return EXIT_FAILURE;
  }
  window.SetQuitOnClose(true);

  ::MSG msg;
  while (::GetMessage(&msg, nullptr, 0, 0)) {
    ::TranslateMessage(&msg);
    ::DispatchMessage(&msg);
  }

  ::CoUninitialize();
  return EXIT_SUCCESS;
}
