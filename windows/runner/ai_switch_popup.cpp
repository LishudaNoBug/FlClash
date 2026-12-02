#include "ai_switch_popup.h"

#include <dwmapi.h>
#include <flutter/standard_method_codec.h>
#include <windowsx.h>

#include <algorithm>
#include <cmath>

namespace {

constexpr wchar_t kPopupWindowClass[] = L"FlClashAiSwitchPopupWindow";
constexpr char kPopupChannelName[] = "com.flclash/ai_switch_popup";
constexpr UINT_PTR kTickTimerId = 1;
constexpr UINT kTickIntervalMs = 50;

constexpr float kCardWidthDip = 368.0f;
constexpr float kCardHeightDip = 156.0f;
constexpr float kScreenMarginDip = 16.0f;
constexpr float kCornerRadiusDip = 12.0f;

std::wstring Utf8ToWide(const std::string& input) {
  if (input.empty()) {
    return L"";
  }
  const int required = MultiByteToWideChar(
      CP_UTF8, 0, input.data(), static_cast<int>(input.size()), nullptr, 0);
  if (required <= 0) {
    return L"";
  }
  std::wstring output(static_cast<size_t>(required), L'\0');
  MultiByteToWideChar(CP_UTF8, 0, input.data(), static_cast<int>(input.size()),
                      output.data(), required);
  return output;
}

D2D1_COLOR_F ArgbToColorF(uint32_t argb, float alpha_override = -1.0f) {
  const float a = alpha_override >= 0.0f
                      ? alpha_override
                      : static_cast<float>((argb >> 24) & 0xFF) / 255.0f;
  const float r = static_cast<float>((argb >> 16) & 0xFF) / 255.0f;
  const float g = static_cast<float>((argb >> 8) & 0xFF) / 255.0f;
  const float b = static_cast<float>(argb & 0xFF) / 255.0f;
  return D2D1::ColorF(r, g, b, a);
}

D2D1_COLOR_F BlendColor(const D2D1_COLOR_F& base, const D2D1_COLOR_F& tint,
                        float amount) {
  const float t = std::clamp(amount, 0.0f, 1.0f);
  return D2D1::ColorF(base.r + (tint.r - base.r) * t,
                      base.g + (tint.g - base.g) * t,
                      base.b + (tint.b - base.b) * t, base.a);
}

bool PointInRect(const D2D1_RECT_F& rect, float x, float y) {
  return x >= rect.left && x <= rect.right && y >= rect.top && y <= rect.bottom;
}

UINT QueryWindowDpi(HWND hwnd) {
  using GetDpiForWindowFn = UINT(WINAPI*)(HWND);
  static const auto get_dpi_for_window = []() -> GetDpiForWindowFn {
    const HMODULE user32 = GetModuleHandleW(L"user32.dll");
    if (user32 == nullptr) {
      return nullptr;
    }
    return reinterpret_cast<GetDpiForWindowFn>(
        GetProcAddress(user32, "GetDpiForWindow"));
  }();
  if (get_dpi_for_window != nullptr && hwnd != nullptr) {
    const UINT dpi = get_dpi_for_window(hwnd);
    if (dpi > 0) {
      return dpi;
    }
  }
  HDC hdc = GetDC(hwnd);
  if (hdc != nullptr) {
    const int dpi = GetDeviceCaps(hdc, LOGPIXELSX);
    ReleaseDC(hwnd, hdc);
    if (dpi > 0) {
      return static_cast<UINT>(dpi);
    }
  }
  return 96;
}

std::string ReadStringField(const flutter::EncodableMap& map, const char* key) {
  const auto it = map.find(flutter::EncodableValue(key));
  if (it != map.end()) {
    if (const auto* value = std::get_if<std::string>(&it->second)) {
      return *value;
    }
  }
  return "";
}

bool ReadBoolField(const flutter::EncodableMap& map, const char* key,
                   bool fallback) {
  const auto it = map.find(flutter::EncodableValue(key));
  if (it != map.end()) {
    if (const auto* value = std::get_if<bool>(&it->second)) {
      return *value;
    }
  }
  return fallback;
}

int64_t ReadIntField(const flutter::EncodableMap& map, const char* key,
                     int64_t fallback) {
  const auto it = map.find(flutter::EncodableValue(key));
  if (it != map.end()) {
    if (const auto* v32 = std::get_if<int32_t>(&it->second)) {
      return *v32;
    }
    if (const auto* v64 = std::get_if<int64_t>(&it->second)) {
      return *v64;
    }
  }
  return fallback;
}

}  // namespace

AiSwitchPopupController::AiSwitchPopupController(
    flutter::BinaryMessenger* messenger) {
  channel_ = std::make_unique<flutter::MethodChannel<flutter::EncodableValue>>(
      messenger, kPopupChannelName,
      &flutter::StandardMethodCodec::GetInstance());
  channel_->SetMethodCallHandler(
      [this](const flutter::MethodCall<flutter::EncodableValue>& call,
             std::unique_ptr<flutter::MethodResult<flutter::EncodableValue>>
                 result) { HandleMethodCall(call, std::move(result)); });
  UpdateLayoutMetrics();
}

AiSwitchPopupController::~AiSwitchPopupController() {
  if (channel_) {
    channel_->SetMethodCallHandler(nullptr);
  }
  if (hwnd_ != nullptr) {
    KillTimer(hwnd_, kTickTimerId);
    DestroyWindow(hwnd_);
    hwnd_ = nullptr;
  }
  DiscardRenderTarget();
}

void AiSwitchPopupController::HandleMethodCall(
    const flutter::MethodCall<flutter::EncodableValue>& call,
    std::unique_ptr<flutter::MethodResult<flutter::EncodableValue>> result) {
  if (call.method_name() == "show") {
    const auto* args = std::get_if<flutter::EncodableMap>(call.arguments());
    if (args == nullptr) {
      result->Success(flutter::EncodableValue(false));
      return;
    }
    PopupPayload payload;
    payload.id = ReadStringField(*args, "id");
    payload.title = Utf8ToWide(ReadStringField(*args, "title"));
    payload.current_label = Utf8ToWide(ReadStringField(*args, "currentLabel"));
    payload.suggested_label =
        Utf8ToWide(ReadStringField(*args, "suggestedLabel"));
    payload.stay_label = Utf8ToWide(ReadStringField(*args, "stayLabel"));
    payload.switch_label = Utf8ToWide(ReadStringField(*args, "switchLabel"));
    payload.is_urgent = ReadBoolField(*args, "isUrgent", false);
    payload.is_dark = ReadBoolField(*args, "isDark", false);
    payload.primary_argb = static_cast<uint32_t>(
        ReadIntField(*args, "primaryColorArgb", 0xFF1A73E8));
    payload.timeout_ms = static_cast<int>(
        std::clamp<int64_t>(ReadIntField(*args, "timeoutMs", 20000), 3000,
                            120000));
    if (payload.id.empty()) {
      result->Success(flutter::EncodableValue(false));
      return;
    }
    const bool shown = ShowPopup(payload);
    result->Success(flutter::EncodableValue(shown));
    return;
  }

  if (call.method_name() == "dismiss") {
    const auto* args = std::get_if<flutter::EncodableMap>(call.arguments());
    const std::string id =
        args != nullptr ? ReadStringField(*args, "id") : std::string();
    DismissPopup(id);
    result->Success();
    return;
  }

  result->NotImplemented();
}

bool AiSwitchPopupController::EnsureWindowCreated() {
  if (hwnd_ != nullptr) {
    return true;
  }
  const HINSTANCE hinstance = GetModuleHandleW(nullptr);
  WNDCLASSEXW wc = {};
  wc.cbSize = sizeof(WNDCLASSEXW);
  wc.style = CS_HREDRAW | CS_VREDRAW | CS_DROPSHADOW;
  wc.lpfnWndProc = StaticWndProc;
  wc.hInstance = hinstance;
  wc.hCursor = LoadCursor(nullptr, IDC_ARROW);
  wc.lpszClassName = kPopupWindowClass;
  RegisterClassExW(&wc);

  hwnd_ = CreateWindowExW(
      WS_EX_TOPMOST | WS_EX_TOOLWINDOW | WS_EX_NOACTIVATE, kPopupWindowClass,
      L"FlClash AI Switch", WS_POPUP, 0, 0,
      static_cast<int>(kCardWidthDip), static_cast<int>(kCardHeightDip),
      nullptr, nullptr, hinstance, this);
  if (hwnd_ == nullptr) {
    return false;
  }

  // Request Windows 11 native rounded corners; fall back to a rounded region on
  // Windows 10.
  const DWORD corner_pref = 2;  // DWMWCP_ROUND
  const HRESULT hr = DwmSetWindowAttribute(
      hwnd_, static_cast<DWMWINDOWATTRIBUTE>(33), &corner_pref,
      sizeof(corner_pref));
  if (FAILED(hr)) {
    const float scale = DpiScale();
    const int width_px = static_cast<int>(std::lround(kCardWidthDip * scale));
    const int height_px = static_cast<int>(std::lround(kCardHeightDip * scale));
    const int radius_px =
        static_cast<int>(std::lround(kCornerRadiusDip * 2.0f * scale));
    HRGN region =
        CreateRoundRectRgn(0, 0, width_px + 1, height_px + 1, radius_px,
                           radius_px);
    if (region != nullptr) {
      SetWindowRgn(hwnd_, region, TRUE);
    }
  }

  return EnsureD2DResources();
}

bool AiSwitchPopupController::EnsureD2DResources() {
  if (!d2d_factory_) {
    if (FAILED(D2D1CreateFactory(D2D1_FACTORY_TYPE_SINGLE_THREADED,
                                 d2d_factory_.GetAddressOf()))) {
      return false;
    }
  }
  if (!dwrite_factory_) {
    if (FAILED(DWriteCreateFactory(
            DWRITE_FACTORY_TYPE_SHARED, __uuidof(IDWriteFactory),
            reinterpret_cast<IUnknown**>(dwrite_factory_.GetAddressOf())))) {
      return false;
    }
  }
  if (!title_format_) {
    if (FAILED(dwrite_factory_->CreateTextFormat(
            L"Microsoft YaHei UI", nullptr, DWRITE_FONT_WEIGHT_SEMI_BOLD,
            DWRITE_FONT_STYLE_NORMAL, DWRITE_FONT_STRETCH_NORMAL, 13.5f,
            L"zh-CN", title_format_.GetAddressOf()))) {
      return false;
    }
    title_format_->SetWordWrapping(DWRITE_WORD_WRAPPING_NO_WRAP);
    title_format_->SetParagraphAlignment(DWRITE_PARAGRAPH_ALIGNMENT_CENTER);
    DWRITE_TRIMMING trimming = {DWRITE_TRIMMING_GRANULARITY_CHARACTER, 0, 0};
    Microsoft::WRL::ComPtr<IDWriteInlineObject> ellipsis;
    if (SUCCEEDED(dwrite_factory_->CreateEllipsisTrimmingSign(
            title_format_.Get(), ellipsis.GetAddressOf()))) {
      title_format_->SetTrimming(&trimming, ellipsis.Get());
    }
  }
  if (!body_format_) {
    if (FAILED(dwrite_factory_->CreateTextFormat(
            L"Microsoft YaHei UI", nullptr, DWRITE_FONT_WEIGHT_REGULAR,
            DWRITE_FONT_STYLE_NORMAL, DWRITE_FONT_STRETCH_NORMAL, 12.0f,
            L"zh-CN", body_format_.GetAddressOf()))) {
      return false;
    }
    body_format_->SetWordWrapping(DWRITE_WORD_WRAPPING_NO_WRAP);
    body_format_->SetParagraphAlignment(DWRITE_PARAGRAPH_ALIGNMENT_CENTER);
    DWRITE_TRIMMING trimming = {DWRITE_TRIMMING_GRANULARITY_CHARACTER, 0, 0};
    Microsoft::WRL::ComPtr<IDWriteInlineObject> ellipsis;
    if (SUCCEEDED(dwrite_factory_->CreateEllipsisTrimmingSign(
            body_format_.Get(), ellipsis.GetAddressOf()))) {
      body_format_->SetTrimming(&trimming, ellipsis.Get());
    }
  }
  if (!button_format_) {
    if (FAILED(dwrite_factory_->CreateTextFormat(
            L"Microsoft YaHei UI", nullptr, DWRITE_FONT_WEIGHT_SEMI_BOLD,
            DWRITE_FONT_STYLE_NORMAL, DWRITE_FONT_STRETCH_NORMAL, 12.5f,
            L"zh-CN", button_format_.GetAddressOf()))) {
      return false;
    }
    button_format_->SetTextAlignment(DWRITE_TEXT_ALIGNMENT_CENTER);
    button_format_->SetParagraphAlignment(DWRITE_PARAGRAPH_ALIGNMENT_CENTER);
  }
  if (!close_format_) {
    if (FAILED(dwrite_factory_->CreateTextFormat(
            L"Segoe UI", nullptr, DWRITE_FONT_WEIGHT_REGULAR,
            DWRITE_FONT_STYLE_NORMAL, DWRITE_FONT_STRETCH_NORMAL, 15.0f,
            L"en-US", close_format_.GetAddressOf()))) {
      return false;
    }
    close_format_->SetTextAlignment(DWRITE_TEXT_ALIGNMENT_CENTER);
    close_format_->SetParagraphAlignment(DWRITE_PARAGRAPH_ALIGNMENT_CENTER);
  }
  if (!render_target_ && hwnd_ != nullptr) {
    RECT client = {};
    GetClientRect(hwnd_, &client);
    const D2D1_SIZE_U size = D2D1::SizeU(
        static_cast<UINT32>(std::max<LONG>(1, client.right - client.left)),
        static_cast<UINT32>(std::max<LONG>(1, client.bottom - client.top)));
    D2D1_RENDER_TARGET_PROPERTIES rt_props = D2D1::RenderTargetProperties();
    const float dpi = static_cast<float>(QueryWindowDpi(hwnd_));
    rt_props.dpiX = dpi;
    rt_props.dpiY = dpi;
    if (FAILED(d2d_factory_->CreateHwndRenderTarget(
            rt_props, D2D1::HwndRenderTargetProperties(hwnd_, size),
            render_target_.GetAddressOf()))) {
      return false;
    }
  }
  return true;
}

void AiSwitchPopupController::DiscardRenderTarget() {
  render_target_.Reset();
}

void AiSwitchPopupController::UpdateLayoutMetrics() {
  close_rect_ = D2D1::RectF(kCardWidthDip - 36.0f, 12.0f,
                            kCardWidthDip - 12.0f, 36.0f);
  const float btn_top = 102.0f;
  const float btn_bottom = 136.0f;
  const float gap = 10.0f;
  const float btn_width = (kCardWidthDip - 32.0f - gap) * 0.5f;
  stay_rect_ = D2D1::RectF(16.0f, btn_top, 16.0f + btn_width, btn_bottom);
  switch_rect_ = D2D1::RectF(16.0f + btn_width + gap, btn_top,
                             kCardWidthDip - 16.0f, btn_bottom);
}

float AiSwitchPopupController::DpiScale() const {
  return static_cast<float>(QueryWindowDpi(hwnd_)) / 96.0f;
}

void AiSwitchPopupController::PositionBottomRight() {
  if (hwnd_ == nullptr) {
    return;
  }
  RECT work_area = {};
  if (!SystemParametersInfoW(SPI_GETWORKAREA, 0, &work_area, 0)) {
    work_area.left = 0;
    work_area.top = 0;
    work_area.right = GetSystemMetrics(SM_CXSCREEN);
    work_area.bottom = GetSystemMetrics(SM_CYSCREEN);
  }
  const float scale = DpiScale();
  const int width_px = static_cast<int>(std::lround(kCardWidthDip * scale));
  const int height_px = static_cast<int>(std::lround(kCardHeightDip * scale));
  const int margin_px = static_cast<int>(std::lround(kScreenMarginDip * scale));
  const int x = work_area.right - width_px - margin_px;
  const int y = work_area.bottom - height_px - margin_px;

  SetWindowPos(hwnd_, HWND_TOPMOST, x, y, width_px, height_px,
               SWP_NOACTIVATE | SWP_SHOWWINDOW);
  if (render_target_) {
    render_target_->Resize(D2D1::SizeU(static_cast<UINT32>(width_px),
                                       static_cast<UINT32>(height_px)));
    const float dpi = scale * 96.0f;
    render_target_->SetDpi(dpi, dpi);
  }
}

bool AiSwitchPopupController::ShowPopup(const PopupPayload& payload) {
  if (!EnsureWindowCreated()) {
    return false;
  }
  payload_ = payload;
  elapsed_ms_ = 0;
  hovered_ = false;
  tracking_leave_ = false;
  hover_target_ = HitTarget::kNone;
  pressed_target_ = HitTarget::kNone;
  visible_ = true;

  const BOOL dark_mode = payload_.is_dark ? TRUE : FALSE;
  static_cast<void>(DwmSetWindowAttribute(
      hwnd_, static_cast<DWMWINDOWATTRIBUTE>(20), &dark_mode,
      sizeof(dark_mode)));

  PositionBottomRight();
  ShowWindow(hwnd_, SW_SHOWNOACTIVATE);
  SetTimer(hwnd_, kTickTimerId, kTickIntervalMs, nullptr);
  InvalidateRect(hwnd_, nullptr, FALSE);
  UpdateWindow(hwnd_);
  return true;
}

void AiSwitchPopupController::DismissPopup(const std::string& id) {
  if (!visible_) {
    return;
  }
  if (!id.empty() && payload_.id != id) {
    return;
  }
  HideAndReset();
}

void AiSwitchPopupController::HideAndReset() {
  visible_ = false;
  hovered_ = false;
  tracking_leave_ = false;
  hover_target_ = HitTarget::kNone;
  pressed_target_ = HitTarget::kNone;
  elapsed_ms_ = 0;
  if (hwnd_ != nullptr) {
    KillTimer(hwnd_, kTickTimerId);
    ShowWindow(hwnd_, SW_HIDE);
  }
}

void AiSwitchPopupController::EmitAction(const std::string& action) {
  const std::string id = payload_.id;
  HideAndReset();
  if (!channel_ || id.empty()) {
    return;
  }
  flutter::EncodableMap args;
  args[flutter::EncodableValue("id")] = flutter::EncodableValue(id);
  args[flutter::EncodableValue("action")] = flutter::EncodableValue(action);
  channel_->InvokeMethod(
      "onAction",
      std::make_unique<flutter::EncodableValue>(std::move(args)));
}

AiSwitchPopupController::HitTarget AiSwitchPopupController::HitTestDip(
    float x, float y) const {
  if (PointInRect(switch_rect_, x, y)) {
    return HitTarget::kSwitch;
  }
  if (PointInRect(stay_rect_, x, y)) {
    return HitTarget::kStay;
  }
  if (PointInRect(close_rect_, x, y)) {
    return HitTarget::kClose;
  }
  return HitTarget::kNone;
}

void AiSwitchPopupController::Render() {
  if (!visible_ || !EnsureD2DResources() || !render_target_) {
    return;
  }
  render_target_->BeginDraw();

  const bool dark = payload_.is_dark;
  const D2D1_COLOR_F bg_color =
      dark ? ArgbToColorF(0xFF1F222A) : ArgbToColorF(0xFFFFFFFF);
  const D2D1_COLOR_F border_color =
      dark ? ArgbToColorF(0xFF343946) : ArgbToColorF(0xFFE2E6EE);
  const D2D1_COLOR_F title_color =
      dark ? ArgbToColorF(0xFFF3F5FA) : ArgbToColorF(0xFF151821);
  const D2D1_COLOR_F sub_color =
      dark ? ArgbToColorF(0xFFA7B0C0) : ArgbToColorF(0xFF5D6575);
  const D2D1_COLOR_F primary_color = ArgbToColorF(payload_.primary_argb, 1.0f);
  const D2D1_COLOR_F urgent_color =
      dark ? ArgbToColorF(0xFFFF6B6B) : ArgbToColorF(0xFFD93025);
  const D2D1_COLOR_F status_color =
      payload_.is_urgent ? urgent_color : primary_color;

  render_target_->Clear(bg_color);

  Microsoft::WRL::ComPtr<ID2D1SolidColorBrush> brush;
  if (SUCCEEDED(
          render_target_->CreateSolidColorBrush(border_color, &brush))) {
    // Subtle outer border.
    render_target_->DrawRoundedRectangle(
        D2D1::RoundedRect(
            D2D1::RectF(0.5f, 0.5f, kCardWidthDip - 0.5f,
                        kCardHeightDip - 0.5f),
            kCornerRadiusDip, kCornerRadiusDip),
        brush.Get(), 1.0f);

    // Status indicator dot.
    brush->SetColor(status_color);
    render_target_->FillEllipse(
        D2D1::Ellipse(D2D1::Point2F(20.0f, 24.0f), 4.5f, 4.5f), brush.Get());

    // Title text.
    brush->SetColor(title_color);
    render_target_->DrawTextW(
        payload_.title.c_str(), static_cast<UINT32>(payload_.title.size()),
        title_format_.Get(),
        D2D1::RectF(32.0f, 12.0f, kCardWidthDip - 42.0f, 36.0f), brush.Get());

    // Close button hover highlight and glyph.
    if (hover_target_ == HitTarget::kClose) {
      brush->SetColor(dark ? ArgbToColorF(0xFF2D313D)
                           : ArgbToColorF(0xFFF0F2F7));
      render_target_->FillRoundedRectangle(
          D2D1::RoundedRect(close_rect_, 8.0f, 8.0f), brush.Get());
    }
    brush->SetColor(sub_color);
    const wchar_t close_glyph[] = L"\u00D7";
    render_target_->DrawTextW(close_glyph, 1, close_format_.Get(), close_rect_,
                              brush.Get());

    // Body lines: current node + suggested node.
    brush->SetColor(sub_color);
    render_target_->DrawTextW(
        payload_.current_label.c_str(),
        static_cast<UINT32>(payload_.current_label.size()), body_format_.Get(),
        D2D1::RectF(16.0f, 44.0f, kCardWidthDip - 16.0f, 66.0f), brush.Get());

    brush->SetColor(title_color);
    render_target_->DrawTextW(
        payload_.suggested_label.c_str(),
        static_cast<UINT32>(payload_.suggested_label.size()),
        body_format_.Get(),
        D2D1::RectF(16.0f, 68.0f, kCardWidthDip - 16.0f, 90.0f), brush.Get());

    // Stay button (secondary tonal rounded pill).
    D2D1_COLOR_F stay_bg =
        dark ? ArgbToColorF(0xFF2B2F3A) : ArgbToColorF(0xFFF1F3F8);
    if (pressed_target_ == HitTarget::kStay) {
      stay_bg = BlendColor(stay_bg, title_color, 0.14f);
    } else if (hover_target_ == HitTarget::kStay) {
      stay_bg = BlendColor(stay_bg, title_color, 0.08f);
    }
    brush->SetColor(stay_bg);
    render_target_->FillRoundedRectangle(
        D2D1::RoundedRect(stay_rect_, 10.0f, 10.0f), brush.Get());
    brush->SetColor(title_color);
    render_target_->DrawTextW(
        payload_.stay_label.c_str(),
        static_cast<UINT32>(payload_.stay_label.size()), button_format_.Get(),
        stay_rect_, brush.Get());

    // Switch button (filled primary rounded pill).
    D2D1_COLOR_F switch_bg = primary_color;
    if (pressed_target_ == HitTarget::kSwitch) {
      switch_bg = BlendColor(switch_bg, D2D1::ColorF(0.0f, 0.0f, 0.0f, 1.0f),
                             0.15f);
    } else if (hover_target_ == HitTarget::kSwitch) {
      switch_bg = BlendColor(switch_bg, D2D1::ColorF(1.0f, 1.0f, 1.0f, 1.0f),
                             0.12f);
    }
    brush->SetColor(switch_bg);
    render_target_->FillRoundedRectangle(
        D2D1::RoundedRect(switch_rect_, 10.0f, 10.0f), brush.Get());
    brush->SetColor(D2D1::ColorF(1.0f, 1.0f, 1.0f, 1.0f));
    render_target_->DrawTextW(
        payload_.switch_label.c_str(),
        static_cast<UINT32>(payload_.switch_label.size()), button_format_.Get(),
        switch_rect_, brush.Get());

    // Countdown progress bar at bottom edge (pauses while hovered).
    const float remaining_ratio =
        payload_.timeout_ms > 0
            ? std::clamp(1.0f - static_cast<float>(elapsed_ms_) /
                                    static_cast<float>(payload_.timeout_ms),
                         0.0f, 1.0f)
            : 0.0f;
    const float track_left = 16.0f;
    const float track_right = kCardWidthDip - 16.0f;
    const float track_y = kCardHeightDip - 7.0f;
    brush->SetColor(dark ? ArgbToColorF(0xFF2B2F3A) : ArgbToColorF(0xFFEBEEF5));
    render_target_->FillRoundedRectangle(
        D2D1::RoundedRect(
            D2D1::RectF(track_left, track_y, track_right, track_y + 3.0f), 1.5f,
            1.5f),
        brush.Get());
    if (remaining_ratio > 0.0f) {
      brush->SetColor(status_color);
      const float fill_right =
          track_left + (track_right - track_left) * remaining_ratio;
      render_target_->FillRoundedRectangle(
          D2D1::RoundedRect(
              D2D1::RectF(track_left, track_y, fill_right, track_y + 3.0f),
              1.5f, 1.5f),
          brush.Get());
    }
  }

  const HRESULT hr = render_target_->EndDraw();
  if (hr == D2DERR_RECREATE_TARGET) {
    DiscardRenderTarget();
  }
}

LRESULT CALLBACK AiSwitchPopupController::StaticWndProc(HWND hwnd, UINT message,
                                                        WPARAM wparam,
                                                        LPARAM lparam) {
  AiSwitchPopupController* self = nullptr;
  if (message == WM_NCCREATE) {
    const auto* create_struct = reinterpret_cast<CREATESTRUCTW*>(lparam);
    self = static_cast<AiSwitchPopupController*>(create_struct->lpCreateParams);
    SetWindowLongPtrW(hwnd, GWLP_USERDATA, reinterpret_cast<LONG_PTR>(self));
  } else {
    self = reinterpret_cast<AiSwitchPopupController*>(
        GetWindowLongPtrW(hwnd, GWLP_USERDATA));
  }
  if (self != nullptr) {
    return self->WndProc(hwnd, message, wparam, lparam);
  }
  return DefWindowProcW(hwnd, message, wparam, lparam);
}

LRESULT AiSwitchPopupController::WndProc(HWND hwnd, UINT message, WPARAM wparam,
                                         LPARAM lparam) {
  switch (message) {
    case WM_MOUSEACTIVATE:
      return MA_NOACTIVATE;

    case WM_ERASEBKGND:
      return 1;

    case WM_PAINT: {
      PAINTSTRUCT ps = {};
      BeginPaint(hwnd, &ps);
      Render();
      EndPaint(hwnd, &ps);
      return 0;
    }

    case WM_MOUSEMOVE: {
      if (!tracking_leave_) {
        TRACKMOUSEEVENT tme = {};
        tme.cbSize = sizeof(TRACKMOUSEEVENT);
        tme.dwFlags = TME_LEAVE;
        tme.hwndTrack = hwnd;
        TrackMouseEvent(&tme);
        tracking_leave_ = true;
      }
      hovered_ = true;
      const float scale = DpiScale();
      const float x = static_cast<float>(GET_X_LPARAM(lparam)) / scale;
      const float y = static_cast<float>(GET_Y_LPARAM(lparam)) / scale;
      const HitTarget next_hover = HitTestDip(x, y);
      if (next_hover != hover_target_) {
        hover_target_ = next_hover;
        InvalidateRect(hwnd, nullptr, FALSE);
      }
      return 0;
    }

    case WM_MOUSELEAVE:
      hovered_ = false;
      tracking_leave_ = false;
      if (hover_target_ != HitTarget::kNone ||
          pressed_target_ != HitTarget::kNone) {
        hover_target_ = HitTarget::kNone;
        pressed_target_ = HitTarget::kNone;
        InvalidateRect(hwnd, nullptr, FALSE);
      }
      return 0;

    case WM_SETCURSOR:
      if (LOWORD(lparam) == HTCLIENT) {
        SetCursor(LoadCursor(
            nullptr, hover_target_ != HitTarget::kNone ? IDC_HAND : IDC_ARROW));
        return TRUE;
      }
      break;

    case WM_LBUTTONDOWN: {
      const float scale = DpiScale();
      const float x = static_cast<float>(GET_X_LPARAM(lparam)) / scale;
      const float y = static_cast<float>(GET_Y_LPARAM(lparam)) / scale;
      pressed_target_ = HitTestDip(x, y);
      if (pressed_target_ != HitTarget::kNone) {
        SetCapture(hwnd);
        InvalidateRect(hwnd, nullptr, FALSE);
      }
      return 0;
    }

    case WM_LBUTTONUP: {
      const HitTarget started = pressed_target_;
      pressed_target_ = HitTarget::kNone;
      if (GetCapture() == hwnd) {
        ReleaseCapture();
      }
      const float scale = DpiScale();
      const float x = static_cast<float>(GET_X_LPARAM(lparam)) / scale;
      const float y = static_cast<float>(GET_Y_LPARAM(lparam)) / scale;
      const HitTarget released = HitTestDip(x, y);
      InvalidateRect(hwnd, nullptr, FALSE);
      if (started != HitTarget::kNone && started == released) {
        if (released == HitTarget::kSwitch) {
          EmitAction("switch");
        } else {
          EmitAction("stay");
        }
      }
      return 0;
    }

    case WM_TIMER:
      if (wparam == kTickTimerId && visible_) {
        if (!hovered_) {
          elapsed_ms_ += static_cast<int>(kTickIntervalMs);
          if (elapsed_ms_ >= payload_.timeout_ms) {
            EmitAction("timeout");
            return 0;
          }
          InvalidateRect(hwnd, nullptr, FALSE);
        }
        return 0;
      }
      break;

    case WM_DPICHANGED:
      PositionBottomRight();
      InvalidateRect(hwnd, nullptr, FALSE);
      return 0;
  }
  return DefWindowProcW(hwnd, message, wparam, lparam);
}
