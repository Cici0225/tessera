// SPDX-License-Identifier: GPL-3.0-only
// Copyright (C) 2026 Tessera contributors.

//! Keyboard focus: Tab and Shift+Tab move it from control to control, a
//! ring shows the control it is on, and a page scrolls that control into
//! sight. GPUI itself presses a focused control on Enter or Space.
//!
//! As browsers do with `:focus-visible`, the ring shows only on the control
//! Tab moved the focus to, and goes once the pointer is pressed: a click
//! leaves no ring behind.

use std::collections::HashMap;
use std::hash::Hash;

use gpui::{
    App, Bounds, FocusHandle, Global, InteractiveElement, KeyDownEvent, Overflow, ParentElement,
    Pixels, ScrollHandle, Styled, WeakFocusHandle, Window, canvas, div, point, px,
};

use crate::theme::Theme;

/// How wide the ring is.
const RING_WIDTH: Pixels = px(3.);
/// The room kept between a control scrolled into sight and the edge of
/// its page.
const SIGHT_MARGIN: Pixels = px(12.);

#[derive(Default)]
struct KeyboardFocus {
    /// The control Tab moved the focus to, which shows the ring while it
    /// keeps the focus.
    ringed: Option<WeakFocusHandle>,
    /// The page to scroll so that control is seen, until it is.
    reveal: Option<ScrollHandle>,
}

impl Global for KeyboardFocus {}

/// Moves the focus to the next control on Tab, or to the one before on
/// Shift+Tab, and scrolls `page` to show it. Returns whether the key was
/// one of these.
pub fn tab(
    event: &KeyDownEvent,
    page: Option<&ScrollHandle>,
    window: &mut Window,
    cx: &mut App,
) -> bool {
    let held = &event.keystroke.modifiers;
    if event.keystroke.key != "tab" || held.control || held.alt || held.platform {
        return false;
    }
    if held.shift {
        window.focus_prev();
    } else {
        window.focus_next();
    }
    let ringed = window.focused(cx).map(|focus| focus.downgrade());
    let state = cx.default_global::<KeyboardFocus>();
    state.ringed = ringed;
    state.reveal = page.cloned();
    true
}

/// Takes the ring away: the pointer was pressed.
pub fn pointer_pressed(window: &mut Window, cx: &mut App) {
    let state = cx.default_global::<KeyboardFocus>();
    if state.ringed.take().is_some() {
        state.reveal = None;
        window.refresh();
    }
}

/// Scrolls the page waiting for it to show `bounds`, the control the focus
/// moved to, when that lies above or below what the page shows.
fn reveal(bounds: Bounds<Pixels>, window: &mut Window, cx: &mut App) {
    let Some(page) = cx.default_global::<KeyboardFocus>().reveal.take() else {
        return;
    };
    if let Some(lift) = lift(bounds, page.bounds()) {
        let offset = page.offset();
        page.set_offset(point(offset.x, offset.y + lift));
        // The page took its offset before this was drawn.
        window.request_animation_frame();
    }
}

/// How far a page that shows `seen` is to move its content down, or up
/// where negative, to show a control at `bounds`; `None` where it is
/// seen already or does not stand in the page.
fn lift(bounds: Bounds<Pixels>, seen: Bounds<Pixels>) -> Option<Pixels> {
    // A control beside the page, such as one of a rail, is not in it.
    if bounds.left() < seen.left() || bounds.right() > seen.right() {
        return None;
    }
    if bounds.top() - SIGHT_MARGIN < seen.top() {
        Some(seen.top() - bounds.top() + SIGHT_MARGIN)
    } else if bounds.bottom() + SIGHT_MARGIN > seen.bottom() {
        Some(seen.bottom() - bounds.bottom() - SIGHT_MARGIN)
    } else {
        None
    }
}

/// Whether Tab put the focus on the control `focus` stands for, which
/// has it still: what shows the ring, and what a control tells more of
/// itself for, as a tooltip does under the pointer.
pub fn ringed(focus: &FocusHandle, window: &Window, cx: &App) -> bool {
    { cx.try_global::<KeyboardFocus>() }
        .and_then(|state| state.ringed.as_ref())
        .is_some_and(|ringed| ringed == focus && focus.is_focused(window))
}

/// A control Tab stops at.
pub trait KeyboardStop: InteractiveElement + ParentElement + Styled {
    /// Makes the element the control `focus` stands for: Tab stops at it,
    /// Enter and Space press it, and it has the ring while Tab has put the
    /// focus on it.
    ///
    /// The ring is a stroke around the control, as round as it, so that
    /// what the control shows stays readable whatever its background. A
    /// control that cuts off what lies outside it has the ring along the
    /// inside of its edge instead. The ring takes the corners the control
    /// has when this is called, so it comes after `rounded`.
    fn keyboard_stop(mut self, focus: &FocusHandle, window: &Window, cx: &App) -> Self {
        if !ringed(focus, window, cx) {
            return self.track_focus(focus);
        }
        let style = self.style();
        let radius = { style.corner_radii.top_left }
            .map_or(px(0.), |radius| radius.to_pixels(window.rem_size()));
        let clips = { [style.overflow.x, style.overflow.y] }
            .iter()
            .any(|overflow| overflow.is_some_and(|overflow| overflow != Overflow::Visible));
        let (reach, radius) = if clips {
            (px(0.), radius)
        } else {
            (RING_WIDTH, radius + RING_WIDTH)
        };
        let ring = div()
            .absolute()
            .top(-reach)
            .left(-reach)
            .right(-reach)
            .bottom(-reach)
            .rounded(radius)
            .border(RING_WIDTH)
            .border_color(cx.global::<Theme>().colors.primary);
        self.track_focus(focus)
            .child(ring)
            .child(canvas(reveal, |_, _, _, _| {}).absolute().size_full())
    }
}

impl<E: InteractiveElement + ParentElement + Styled> KeyboardStop for E {}

/// The focus of each control of a view, under a key of its own, made as
/// the control is first drawn.
pub struct Stops<K>(HashMap<K, FocusHandle>);

impl<K> Default for Stops<K> {
    fn default() -> Self {
        Self(HashMap::new())
    }
}

impl<K: Eq + Hash> Stops<K> {
    /// The focus of the control `key`.
    pub fn of(&mut self, key: K, cx: &mut App) -> FocusHandle {
        { self.0.entry(key) }
            .or_insert_with(|| cx.focus_handle().tab_stop(true))
            .clone()
    }
}

#[cfg(test)]
mod tests {
    use gpui::{
        Context, IntoElement, KeyUpEvent, Keystroke, Render, StatefulInteractiveElement,
        Subscription, TestAppContext, VisualTestContext, div, point, px, size,
    };

    use super::*;

    /// A row of controls, each of which goes away once it is pressed, as
    /// a chip of a list that closes on a pick does.
    struct Row {
        focus: FocusHandle,
        stops: Stops<usize>,
        shown: Vec<usize>,
        pressed: Vec<usize>,
        _lost: Subscription,
    }

    impl Render for Row {
        fn render(&mut self, window: &mut Window, cx: &mut Context<Self>) -> impl IntoElement {
            let mut row =
                div()
                    .track_focus(&self.focus)
                    .on_key_down(cx.listener(|_, event, window, cx| {
                        if tab(event, None, window, cx) {
                            cx.stop_propagation();
                        }
                    }));
            for at in self.shown.clone() {
                let stop = self.stops.of(at, cx);
                let control = div()
                    .id(at)
                    .size(px(20.))
                    .keyboard_stop(&stop, window, cx)
                    .on_click(cx.listener(move |this, _, _, cx| {
                        this.pressed.push(at);
                        this.shown.retain(|shown| *shown != at);
                        cx.notify();
                    }));
                row = row.child(control);
            }
            row
        }
    }

    #[gpui::test]
    fn tab_goes_round_the_controls_and_survives_one_going_away(cx: &mut TestAppContext) {
        cx.update(|cx| cx.set_global(Theme::default()));
        let (row, cx) = cx.add_window_view(|window, cx| {
            let focus = cx.focus_handle();
            window.focus(&focus);
            let lost = cx.on_focus_lost(window, |this: &mut Row, window, _| {
                window.focus(&this.focus)
            });
            Row {
                focus,
                stops: Stops::default(),
                shown: vec![0, 1, 2],
                pressed: Vec::new(),
                _lost: lost,
            }
        });
        // Whether the control `at` has the focus and the ring.
        let on = |cx: &mut VisualTestContext, at: usize| {
            cx.update(|window, cx| {
                let stop = row.update(cx, |row, cx| row.stops.of(at, cx));
                let ringed = cx.global::<KeyboardFocus>().ringed.clone();
                stop.is_focused(window) && ringed.is_some_and(|ringed| ringed == stop)
            })
        };
        cx.simulate_keystrokes("tab");
        assert!(on(cx, 0));
        cx.simulate_keystrokes("tab tab");
        assert!(on(cx, 2));
        // Round from the last to the first, and back.
        cx.simulate_keystrokes("tab");
        assert!(on(cx, 0));
        cx.simulate_keystrokes("shift-tab");
        assert!(on(cx, 2));
        // Enter presses the control as the key comes up.
        cx.simulate_keystrokes("shift-tab");
        let keystroke = Keystroke::parse("enter").unwrap();
        cx.simulate_event(KeyUpEvent { keystroke });
        let pressed = cx.update(|_, cx| row.read(cx).pressed.clone());
        assert_eq!(pressed, vec![1]);
        // The pressed control is gone; Tab still reaches the others.
        cx.simulate_keystrokes("tab");
        assert!(on(cx, 0));
        // A press of the pointer takes the ring away.
        cx.update(pointer_pressed);
        assert!(!on(cx, 0));
    }

    fn rect(x: f32, y: f32, width: f32, height: f32) -> Bounds<Pixels> {
        Bounds::new(point(px(x), px(y)), size(px(width), px(height)))
    }

    #[test]
    fn the_page_scrolls_only_as_far_as_shows_the_control() {
        let page = rect(200., 0., 600., 400.);
        // Seen already: nothing moves.
        assert_eq!(lift(rect(220., 100., 40., 24.), page), None);
        // Below: the content goes up until the control is above the edge.
        assert_eq!(lift(rect(220., 500., 40., 24.), page), Some(px(-136.)));
        // Above: it comes down.
        assert_eq!(lift(rect(220., -50., 40., 24.), page), Some(px(62.)));
        // Beside the page, as in the rail: the page is left alone.
        assert_eq!(lift(rect(20., 500., 120., 40.), page), None);
    }
}
