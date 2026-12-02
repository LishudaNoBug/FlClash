#ifndef RUNNER_AI_SWITCH_POPUP_H_
#define RUNNER_AI_SWITCH_POPUP_H_

#include <d2d1.h>
#include <dwrite.h>
#include <flutter/binary_messenger.h>
#include <flutter/encodable_value.h>
#include <flutter/method_channel.h>
#include <windows.h>
#include <wrl/client.h>

#include <cstdint>
#include <memory>
#include <string>

class AiSwitchPopupController {
 public:
  explicit AiSwitchPopupController(flutter::BinaryMessenger* messenger);
  ~AiSwitchPopupController();

  AiSwitchPopupController(const AiSwitchPopupController&) = delete;
  AiSwitchPopupController& operator=(const AiSwitchPopupController&) = delete;

 private:
  enum class HitTarget { kNone, kClose, kStay, kSwitch };

  struct PopupPayload {
    std::string id;
    std::wstring title;
    std::wstring current_label;
    std::wstring suggested_label;
    std::wstring stay_label;
    std::wstring switch_label;
    bool is_urgent = false;
    bool is_dark = false;
    uint32_t primary_argb = 0xFF1A73E8;
    int timeout_ms = 20000;
  };

  void HandleMethodCall(
      const flutter::MethodCall<flutter::EncodableValue>& call,
      std::unique_ptr<flutter::MethodResult<flutter::EncodableValue>> result);

  bool ShowPopup(const PopupPayload& payload);
  void DismissPopup(const std::string& id);
  void HideAndReset();
  void EmitAction(const std::string& action);

  bool EnsureWindowCreated();
  bool EnsureD2DResources();
  void DiscardRenderTarget();
  void UpdateLayoutMetrics();
  void PositionBottomRight();
  void Render();

  HitTarget HitTestDip(float x, float y) const;
  float DpiScale() const;

  static LRESULT CALLBACK StaticWndProc(HWND hwnd, UINT message, WPARAM wparam,
                                        LPARAM lparam);
  LRESULT WndProc(HWND hwnd, UINT message, WPARAM wparam, LPARAM lparam);

  std::unique_ptr<flutter::MethodChannel<flutter::EncodableValue>> channel_;
  HWND hwnd_ = nullptr;
  bool visible_ = false;
  bool hovered_ = false;
  bool tracking_leave_ = false;
  HitTarget hover_target_ = HitTarget::kNone;
  HitTarget pressed_target_ = HitTarget::kNone;

  PopupPayload payload_;
  int elapsed_ms_ = 0;

  D2D1_RECT_F close_rect_ = {};
  D2D1_RECT_F stay_rect_ = {};
  D2D1_RECT_F switch_rect_ = {};

  Microsoft::WRL::ComPtr<ID2D1Factory> d2d_factory_;
  Microsoft::WRL::ComPtr<IDWriteFactory> dwrite_factory_;
  Microsoft::WRL::ComPtr<ID2D1HwndRenderTarget> render_target_;
  Microsoft::WRL::ComPtr<IDWriteTextFormat> title_format_;
  Microsoft::WRL::ComPtr<IDWriteTextFormat> body_format_;
  Microsoft::WRL::ComPtr<IDWriteTextFormat> button_format_;
  Microsoft::WRL::ComPtr<IDWriteTextFormat> close_format_;
};

#endif  // RUNNER_AI_SWITCH_POPUP_H_
