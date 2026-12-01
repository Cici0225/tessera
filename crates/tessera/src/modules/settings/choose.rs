// SPDX-License-Identifier: GPL-3.0-only
// Copyright (C) 2026 Tessera contributors.

//! How one answer of several is chosen, by the rule of the settings of
//! Windows 11 and of Material 3: a few short answers stand side by side
//! as a segmented button, more or longer ones are offered in a menu that
//! opens from a button showing the answer chosen. A place of the screen
//! is chosen on a grid of three by three.

use gpui::{
    AnyElement, Context, Corner, InteractiveElement, IntoElement, MouseButton, ParentElement,
    Pixels, SharedString, StatefulInteractiveElement, Styled, Window, anchored, deferred, div,
    point, px,
};

use super::{CHIP_HEIGHT, Control, Face, Settings};
use crate::theme::Theme;
use crate::ui::{icon, text_width};

/// The most answers that stand side by side.
const SEGMENTS: usize = 3;
/// How wide the labels of answers that stand side by side may be
/// together; longer ones go in a menu, so that the line keeps room for
/// what it sets.
const SEGMENTS_ROOM: Pixels = px(160.);

/// How far a menu keeps from the edges of the window, and from the
/// button that opens it.
const MENU_MARGIN: Pixels = px(8.);
const MENU_GAP: Pixels = px(4.);
/// The least width of a menu, and the most height, past which it scrolls.
const MENU_WIDTH: Pixels = px(180.);
const MENU_HEIGHT: Pixels = px(320.);

/// The mark of a button that opens a menu, down while it is closed and up
/// while it is open.
const ICON_OPEN: &str = "\u{e70d}";
const ICON_CLOSE: &str = "\u{e70e}";

/// The side of a place of the grid that chooses a place of the screen,
/// the least a pointer target is given, and of the dots in it.
const CELL: Pixels = px(24.);
const DOT: Pixels = px(4.);
const DOT_CHOSEN: Pixels = px(10.);

/// One answer of a choice: what it says, the control that takes it, and
/// whether it is the one chosen.
pub(super) struct Offer {
    pub text: SharedString,
    pub control: Control,
    pub chosen: bool,
}

/// Whether answers whose labels are `widths` wide stand side by side
/// rather than in a menu.
fn side_by_side(widths: &[Pixels]) -> bool {
    let together = widths.iter().fold(px(0.), |sum, &width| sum + width);
    widths.len() <= SEGMENTS && together <= SEGMENTS_ROOM
}

impl Settings {
    /// What chooses one of `offers`: a segmented button where they are few
    /// and short, else a button that shows the answer chosen and opens
    /// the menu of all of them, which `opener` opens and closes.
    pub(super) fn one_of(
        &mut self,
        opener: Control,
        offers: Vec<Offer>,
        window: &mut Window,
        cx: &mut Context<Self>,
    ) -> AnyElement {
        let theme = *cx.global::<Theme>();
        let typography = theme.typography;
        let widths: Vec<Pixels> = { offers.iter() }
            .map(|offer| {
                text_width(
                    &offer.text,
                    typography.family,
                    typography.label_size,
                    window,
                )
            })
            .collect();
        if side_by_side(&widths) {
            let count = offers.len();
            let segments = offers.into_iter().enumerate().map(|(at, offer)| {
                let face = Face::Segment {
                    text: offer.text,
                    chosen: offer.chosen,
                    first: at == 0,
                    last: at + 1 == count,
                };
                self.control(offer.control, face, window, cx)
            });
            let segments: Vec<AnyElement> = segments.collect();
            return div()
                .flex_none()
                .flex()
                .children(segments)
                .into_any_element();
        }
        let shown = { offers.iter() }
            .find(|offer| offer.chosen)
            .map_or_else(|| SharedString::new_static("?"), |offer| offer.text.clone());
        let open = self.unfolded.as_ref() == Some(&opener);
        let button = self.opener(opener, shown, open, window, cx);
        let menu = open.then(|| self.menu(offers, window, cx));
        div()
            .flex_none()
            .relative()
            .child(button)
            .children(menu)
            .into_any_element()
    }

    /// A button that shows `current` and opens a menu or a list, with a
    /// mark that turns while it is open.
    pub(super) fn opener(
        &mut self,
        control: Control,
        current: SharedString,
        open: bool,
        window: &mut Window,
        cx: &mut Context<Self>,
    ) -> AnyElement {
        let theme = *cx.global::<Theme>();
        let face = Face::Chip {
            text: current,
            selected: open,
        };
        let mark = icon(&theme, if open { ICON_CLOSE } else { ICON_OPEN })
            .pl(theme.spacing.small)
            .text_size(theme.typography.label_medium());
        self.button(control, face, window, cx)
            .child(mark)
            .into_any_element()
    }

    /// Opens the menu or list that `opener` opens, or closes it if it is
    /// open.
    pub(super) fn unfold(&mut self, opener: &Control, cx: &mut Context<Self>) {
        let open = self.unfolded.as_ref() == Some(opener);
        self.unfolded = (!open).then(|| opener.clone());
        cx.notify();
    }

    /// The menu of `offers`, hanging under the right edge of the button
    /// that opened it, in front of the rest of the settings. A press
    /// anywhere else closes it, and does nothing more.
    fn menu(
        &mut self,
        offers: Vec<Offer>,
        window: &mut Window,
        cx: &mut Context<Self>,
    ) -> AnyElement {
        let theme = *cx.global::<Theme>();
        let rows: Vec<AnyElement> = { offers.into_iter() }
            .map(|offer| {
                let face = Face::Item {
                    text: offer.text,
                    chosen: offer.chosen,
                };
                self.control(offer.control, face, window, cx)
            })
            .collect();
        let close = cx.listener(|this, _, _, cx| {
            this.unfolded = None;
            cx.notify();
        });
        let viewport = window.viewport_size();
        let backdrop = anchored().position(point(px(0.), px(0.))).child(
            div()
                .id("menu-backdrop")
                .w(viewport.width)
                .h(viewport.height)
                .occlude()
                .on_mouse_down(MouseButton::Left, close),
        );
        let surface = div()
            .id("menu")
            .min_w(MENU_WIDTH)
            .max_h(MENU_HEIGHT)
            .overflow_y_scroll()
            .p(theme.spacing.tiny)
            .flex()
            .flex_col()
            .gap(theme.spacing.tiny / 2.)
            .rounded(theme.shape.medium)
            .border_1()
            .border_color(theme.colors.outline_variant)
            .bg(theme.colors.surface_container)
            .shadow_lg()
            .occlude()
            .children(rows);
        let placed = anchored()
            .anchor(Corner::TopRight)
            .snap_to_window_with_margin(MENU_MARGIN)
            .child(surface);
        // The menu hangs from a point under the right edge of the button.
        div()
            .absolute()
            .right_0()
            .top(CHIP_HEIGHT + MENU_GAP)
            .child(deferred(backdrop).with_priority(1))
            .child(deferred(placed).with_priority(2))
            .into_any_element()
    }

    /// A grid of three by three places of the screen to choose one of,
    /// `offers` read row by row, beside the name of the chosen one.
    pub(super) fn place_grid(
        &mut self,
        offers: Vec<Offer>,
        window: &mut Window,
        cx: &mut Context<Self>,
    ) -> AnyElement {
        let theme = *cx.global::<Theme>();
        let chosen = { offers.iter() }
            .find(|offer| offer.chosen)
            .map(|offer| offer.text.clone());
        let mut cells = Vec::new();
        for offer in offers {
            let face = Face::Cell {
                chosen: offer.chosen,
            };
            cells.push(self.control(offer.control, face, window, cx));
        }
        let mut cells = cells.into_iter();
        let rows = (0..3).map(|_| div().flex().children(cells.by_ref().take(3)));
        let screen = div()
            .flex_none()
            .p(px(2.))
            .flex()
            .flex_col()
            .rounded(theme.shape.small)
            .border_1()
            .border_color(theme.colors.outline)
            .children(rows);
        // The name stands beside the first row, as the label of the line does.
        div()
            .flex_none()
            .flex()
            .items_start()
            .gap(theme.spacing.small)
            .children(chosen.map(|name| {
                div()
                    .min_h(CHIP_HEIGHT)
                    .flex()
                    .items_center()
                    .text_color(theme.colors.on_surface_variant)
                    .child(name)
            }))
            .child(screen)
            .into_any_element()
    }
}

/// The look of a place of that grid: a dot, larger and filled while it is
/// the place chosen.
pub(super) fn cell(theme: &Theme, chosen: bool) -> gpui::Div {
    let (side, color) = if chosen {
        (DOT_CHOSEN, theme.colors.primary)
    } else {
        (DOT, theme.colors.outline)
    };
    div()
        .size(CELL)
        .flex()
        .items_center()
        .justify_center()
        .rounded(theme.shape.small)
        .child(div().size(side).rounded(theme.shape.full).bg(color))
}

#[cfg(test)]
mod tests {
    use super::*;

    #[test]
    fn a_few_short_answers_stand_side_by_side() {
        assert!(side_by_side(&[px(40.), px(40.)]));
        assert!(side_by_side(&[px(50.), px(50.), px(50.)]));
    }

    #[test]
    fn many_or_long_answers_go_in_a_menu() {
        assert!(!side_by_side(&[px(20.); 4]));
        assert!(!side_by_side(&[px(90.), px(90.)]));
    }
}
