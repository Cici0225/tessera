// SPDX-License-Identifier: GPL-3.0-only
// Copyright (C) 2026 Tessera contributors.

//! A segmented button, as in Material 3: a few answers side by side in one
//! outline, the chosen one filled.

use gpui::{Div, ParentElement, SharedString, Styled, div, px};

use super::{one_line, state_layer};
use crate::motion::InteractionState;
use crate::theme::Theme;

/// One answer of a segmented button saying `text`, filled while `chosen`.
/// The first and the last of the row are rounded at their outer side; a
/// segment draws the line before it, and the last the line after it too,
/// so that two segments share one line between them.
pub fn segment(
    theme: &Theme,
    text: impl Into<SharedString>,
    chosen: bool,
    first: bool,
    last: bool,
    state: InteractionState,
) -> Div {
    let (ground, color) = if chosen {
        (theme.colors.secondary_container, theme.colors.primary)
    } else {
        (
            theme.colors.surface_container_highest,
            theme.colors.on_surface,
        )
    };
    let mut segment = div()
        .flex_none()
        .flex()
        .items_center()
        .justify_center()
        .px(theme.spacing.small + theme.spacing.tiny)
        .border_y(px(1.))
        .border_l(px(1.))
        .border_color(theme.colors.outline)
        .bg(state_layer(theme, ground, state))
        .text_color(color)
        .child(one_line(text));
    if first {
        segment = segment
            .rounded_tl(theme.shape.full)
            .rounded_bl(theme.shape.full);
    }
    if last {
        segment = segment
            .border_r(px(1.))
            .rounded_tr(theme.shape.full)
            .rounded_br(theme.shape.full);
    }
    segment
}
