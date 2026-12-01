// SPDX-License-Identifier: GPL-3.0-only
// Copyright (C) 2026 Tessera contributors.

//! A tooltip: text that tells more of what the pointer rests on, shown on
//! a surface of its own, as the menus of the settings are.

use gpui::{
    AnyView, App, AppContext, Context, IntoElement, ParentElement, Pixels, Render, SharedString,
    Styled, Window, div, px,
};

use crate::theme::Theme;

/// The widest a tooltip grows before its lines wrap.
const WIDTH: Pixels = px(360.);

/// What `.tooltip` of an element takes to say `text`; a line break in it
/// starts a new line.
pub fn tooltip(text: SharedString) -> impl Fn(&mut Window, &mut App) -> AnyView + 'static {
    move |_, cx| cx.new(|_| Tooltip(text.clone())).into()
}

struct Tooltip(SharedString);

impl Render for Tooltip {
    fn render(&mut self, _: &mut Window, cx: &mut Context<Self>) -> impl IntoElement {
        let theme = cx.global::<Theme>();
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
            .child(self.0.clone())
    }
}
