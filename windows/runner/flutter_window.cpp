#include "flutter_window.h"

#include <optional>

#include "flutter/generated_plugin_registrant.h"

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
  SetChildContent(flutter_controller_->view()->GetNativeWindow());

  // Caption follows the *app* theme: the Flutter side calls setCaptionTheme
  // on every in-app light/dark switch, handing over the theme background so
  // the title bar never stays on the stale system color.
  window_channel_ =
      std::make_unique<flutter::MethodChannel<flutter::EncodableValue>>(
          flutter_controller_->engine()->messenger(), "lightcone/window",
          &flutter::StandardMethodCodec::GetInstance());
  window_channel_->SetMethodCallHandler(
      [this](
          const flutter::MethodCall<flutter::EncodableValue>& call,
          std::unique_ptr<flutter::MethodResult<flutter::EncodableValue>>
              result) {
        if (call.method_name() != "setCaptionTheme") {
          result->NotImplemented();
          return;
        }
        const auto* map =
            std::get_if<flutter::EncodableMap>(call.arguments());
        if (map == nullptr) {
          result->Success(nullptr);
          return;
        }
        bool dark = false;
        int64_t argb = 0;
        const auto dark_it = map->find(flutter::EncodableValue("dark"));
        if (dark_it != map->end()) {
          if (const auto* dark_value = std::get_if<bool>(&dark_it->second)) {
            dark = *dark_value;
          }
        }
        const auto color_it = map->find(flutter::EncodableValue("color"));
        if (color_it != map->end()) {
          // StandardMethodCodec stores a Dart int as int32 or int64;
          // try both.
          if (const auto* value64 = std::get_if<int64_t>(&color_it->second)) {
            argb = *value64;
          } else if (const auto* value32 =
                         std::get_if<int32_t>(&color_it->second)) {
            argb = *value32;
          }
        }
        // Dart's 0xAARRGGBB -> COLORREF 0x00BBGGRR.
        SetAppTheme(
            dark,
            RGB(static_cast<BYTE>((argb >> 16) & 0xFF),
                static_cast<BYTE>((argb >> 8) & 0xFF),
                static_cast<BYTE>(argb & 0xFF)));
        result->Success(nullptr);
      });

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
