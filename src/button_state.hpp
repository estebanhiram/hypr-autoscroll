#pragma once

#include <cmath>
#include <cstdint>

namespace Autoscroll {

    struct SwallowedButtonDecision {
        bool cancelEvent = false;
        bool clearButton = false;
    };

    inline constexpr SwallowedButtonDecision decideSwallowedButtonEvent(const bool matchesSwallowedButton,
                                                                        const bool middleModeEnabled,
                                                                        const bool autoscrollActive,
                                                                        const bool released) {
        if (!matchesSwallowedButton)
            return {};

        if (released)
            return {.cancelEvent = true, .clearButton = true};

        if (!middleModeEnabled && !autoscrollActive)
            return {.cancelEvent = false, .clearButton = true};

        return {.cancelEvent = true, .clearButton = false};
    }

    // Hyprland modifier bits (HL_MODIFIER_SHIFT, _CTRL, _ALT, _META). Caps Lock and
    // Num Lock are deliberately ignored so they never block autoscroll.
    inline constexpr uint32_t SHORTCUT_MODIFIER_MASK = (1U << 0) | (1U << 2) | (1U << 3) | (1U << 6);

    // A middle click with Super, Ctrl, Alt or Shift held belongs to a shortcut
    // (for example the SUPER + SHIFT + mouse:274 toggle), so autoscroll must let
    // it through instead of starting a scroll.
    inline constexpr bool hasShortcutModifier(const uint32_t modifiers) {
        return (modifiers & SHORTCUT_MODIFIER_MASK) != 0;
    }

    // Holding and releasing the button without leaving the dead zone is an ordinary
    // click, not a scroll.
    inline bool isHoldClick(const bool scrolled, const double dx, const double dy, const double deadZone) {
        return !scrolled && std::abs(dx) <= deadZone && std::abs(dy) <= deadZone;
    }

} // namespace Autoscroll
