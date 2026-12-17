#pragma once

#include "scroll_math.hpp"

#include <cmath>

#include <cairo/cairo.h>

namespace Autoscroll {

    // Proportions follow the common "all-scroll" cursor: the hotspot sits slightly
    // above and left of the centre, leaving room for a soft shadow.
    inline constexpr double ARROW_HOTSPOT = 44.0 / 96.0;

    // Draws the Windows-style directional autoscroll cursor, a dot with a single
    // triangle pointing where the content scrolls. The caller owns the surface.
    inline cairo_surface_t* drawArrowCursor(const ScrollDirection direction, const int size) {
        auto* surface = cairo_image_surface_create(CAIRO_FORMAT_ARGB32, size, size);
        auto* cairo   = cairo_create(surface);

        cairo_scale(cairo, size / 96.0, size / 96.0);
        cairo_set_line_join(cairo, CAIRO_LINE_JOIN_ROUND);

        const auto shape = [&](const double offsetY) {
            cairo_save(cairo);
            cairo_translate(cairo, ARROW_HOTSPOT * 96.0, ARROW_HOTSPOT * 96.0 + offsetY);
            cairo_rotate(cairo, directionAngle(direction));
            cairo_new_path(cairo);
            cairo_arc(cairo, 0.0, 0.0, 8.0, 0.0, 2.0 * M_PI);
            cairo_close_path(cairo);
            cairo_move_to(cairo, 0.0, -36.0);
            cairo_line_to(cairo, 18.0, -17.0);
            cairo_line_to(cairo, -18.0, -17.0);
            cairo_close_path(cairo);
            cairo_restore(cairo);
        };

        shape(3.0);
        cairo_set_source_rgba(cairo, 0.0, 0.0, 0.0, 0.25);
        cairo_set_line_width(cairo, 11.0);
        cairo_stroke(cairo);

        shape(0.0);
        cairo_set_source_rgb(cairo, 1.0, 1.0, 1.0);
        cairo_set_line_width(cairo, 9.0);
        cairo_stroke_preserve(cairo);
        cairo_set_source_rgb(cairo, 0.0, 0.0, 0.0);
        cairo_fill(cairo);

        cairo_destroy(cairo);
        cairo_surface_flush(surface);
        return surface;
    }

} // namespace Autoscroll
