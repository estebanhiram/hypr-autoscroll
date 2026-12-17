#pragma once

#include <algorithm>
#include <cmath>

namespace Autoscroll {

    inline constexpr double DEFAULT_DEAD_ZONE    = 12.0;
    inline constexpr double DEFAULT_SENSITIVITY  = 4.0;
    inline constexpr double DEFAULT_ACCELERATION = 1.075;
    inline constexpr double DEFAULT_MAX_SPEED    = 1500.0;

    struct ScrollCurve {
        double deadZone     = DEFAULT_DEAD_ZONE;
        double sensitivity  = DEFAULT_SENSITIVITY;
        double acceleration = DEFAULT_ACCELERATION;
        double maxSpeed     = DEFAULT_MAX_SPEED;
    };

    [[nodiscard]] inline double velocityForDisplacement(const double displacement, const ScrollCurve& curve) {
        const double distance = std::abs(displacement);

        if (distance <= curve.deadZone || curve.sensitivity <= 0.0 || curve.maxSpeed <= 0.0) {
            return 0.0;
        }

        const double outsideDeadZone = distance - curve.deadZone;
        const double speed =
            std::min(curve.maxSpeed, curve.sensitivity * std::pow(outsideDeadZone, std::max(0.0, curve.acceleration)));

        return std::copysign(speed, displacement);
    }

    [[nodiscard]] inline double deltaForFrame(const double displacement, const double elapsedSeconds,
                                              const ScrollCurve& curve) {
        if (elapsedSeconds <= 0.0)
            return 0.0;

        return velocityForDisplacement(displacement, curve) * elapsedSeconds;
    }

    // Clockwise from up, in steps of 45 degrees.
    enum class ScrollDirection {
        Up,
        UpRight,
        Right,
        DownRight,
        Down,
        DownLeft,
        Left,
        UpLeft,
        None,
    };

    // Clockwise rotation from up, in radians.
    [[nodiscard]] inline double directionAngle(const ScrollDirection direction) {
        return static_cast<double>(direction) * (std::acos(-1.0) / 4.0);
    }

    // The nearest of the eight directions for a scroll delta (positive is right/down).
    // The current direction is kept until the delta is clearly past its border, so a
    // hand tremor there does not make the cursor flicker.
    [[nodiscard]] inline ScrollDirection directionForDelta(const double horizontal, const double vertical,
                                                           const ScrollDirection current) {
        if (horizontal == 0.0 && vertical == 0.0)
            return ScrollDirection::None;

        constexpr double BORDER_MARGIN = 0.15; // of a 45 degree step
        const double     steps         = std::atan2(horizontal, -vertical) / (std::acos(-1.0) / 4.0);

        if (current != ScrollDirection::None &&
            std::abs(std::remainder(steps - static_cast<double>(current), 8.0)) <= 0.5 + BORDER_MARGIN)
            return current;

        return static_cast<ScrollDirection>((static_cast<int>(std::lround(steps)) + 8) % 8);
    }

} // namespace Autoscroll
