// SPDX-License-Identifier: GPL-3.0-only
// Copyright (C) 2026 Tessera contributors.

//! A tooltip: text that tells more of what the pointer rests on, or of
//! the control the keyboard is on, shown on a surface of its own, as the
//! menus of the settings are.

use gpui::{
    AnyElement, AnyView, App, AppContext, Context, Div, IntoElement, ParentElement, Pixels, Render,
    SharedString, Styled, Window, anchored, deferred, div, px,
};

use crate::theme::Theme;

/// The widest a tooltip grows before its lines wrap.
const WIDTH: Pixels = px(360.);

/// How far a tooltip keeps from the edges of the window, and from what
/// it hangs under.
const MARGIN: Pixels = px(8.);
const GAP: Pixels = px(4.);

/// What `.tooltip` of an element takes to say `text`; a line break in it
/// starts a new line.
pub fn tooltip(text: SharedString) -> impl Fn(&mut Window, &mut App) -> AnyView + 'static {
    move |_, cx| cx.new(|_| Tooltip(text.clone())).into()
}

/// The same tooltip hanging under the element it is a child of, in front
/// of the rest, for a control the keyboard is on rather than the pointer.
/// That element is to be `relative`.
pub fn tooltip_under(text: SharedString, theme: &Theme) -> AnyElement {
    let placed = anchored()
        .snap_to_window_with_margin(MARGIN)
        .child(surface(text, theme));
    div()
        .absolute()
        .left_0()
        .top_full()
        .pt(GAP)
        .child(deferred(placed).with_priority(1))
        .into_any_element()
}

struct Tooltip(SharedString);

impl Render for Tooltip {
    fn render(&mut self, _: &mut Window, cx: &mut Context<Self>) -> impl IntoElement {
        surface(self.0.clone(), cx.global::<Theme>())
    }
}

/// What a tooltip saying `text` looks like.
fn surface(text: SharedString, theme: &Theme) -> Div {
    div()
        .max_w(WIDTH)
        .px(theme.spacing.small)
        .py(theme.spacing.tiny)
        .rounded(theme.shape.small)
        .border_1()
        .border_color(theme.colors.outline_variant)
        .bg(theme.colors.surface_container)
        .shadow_md()
        .text_size(theme.typography.label_small())
        .text_color(theme.colors.on_surface)
        .child(text)
}
