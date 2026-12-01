// SPDX-License-Identifier: GPL-3.0-only
// Copyright (C) 2026 Tessera contributors.

//! Whether `tessera://` links are handed to this Tessera: a switch of the
//! General part. It is kept in the user's registry, not in the file, so
//! it is learned and changed away from the thread that draws.

use gpui::{AsyncApp, Context, IntoElement, ParentElement, WeakEntity, Window};

use super::{Card, Control, Settings, card, line};
use crate::i18n::Language;
use crate::platform::UriScheme;
use crate::theme::Theme;

/// Whether links are handed to this Tessera, once that is known, and
/// whether it is being changed.
#[derive(Default)]
pub(super) struct Links {
    registered: Option<bool>,
    changing: bool,
}

impl Settings {
    /// Learns whether links are handed to this Tessera.
    pub(super) fn ask_about_links(&mut self, cx: &mut Context<Self>) {
        cx.spawn(async move |this: WeakEntity<Self>, cx: &mut AsyncApp| {
            let registered = cx
                .background_executor()
                .spawn(async { UriScheme::registered() })
                .await;
            this.update(cx, |this, cx| {
                this.links.registered = Some(registered);
                cx.notify();
            })
            .ok();
        })
        .detach();
    }

    /// Hands links to this Tessera, or takes them back. A press while that
    /// is under way does nothing.
    pub(super) fn toggle_links(&mut self, cx: &mut Context<Self>) {
        let Some(registered) = self.links.registered.filter(|_| !self.links.changing) else {
            return;
        };
        self.links.changing = true;
        cx.spawn(async move |this: WeakEntity<Self>, cx: &mut AsyncApp| {
            let done = cx
                .background_executor()
                .spawn(async move {
                    match registered {
                        true => UriScheme::unregister(),
                        false => UriScheme::register(),
                    }
                })
                .await;
            this.update(cx, |this, cx| {
                this.links.changing = false;
                match done {
                    Ok(()) => {
                        this.links.registered = Some(!registered);
                        this.failure = None;
                    }
                    Err(error) => this.failure = Some(format!("{error:#}").into()),
                }
                cx.notify();
            })
            .ok();
        })
        .detach();
    }

    /// The card of the switch, once it is known where it stands.
    pub(super) fn links_card(
        &mut self,
        window: &mut Window,
        cx: &mut Context<Self>,
    ) -> Option<Card> {
        let on = self.links.registered?;
        let theme = *cx.global::<Theme>();
        let language = Language::of(cx);
        let switch = self.switch_of(Control::Links, on, window, cx);
        let open = line(&theme, language.say("Open in Tessera"), switch);
        let card = card(&theme, language.say("tessera:// links")).child(open);
        Some((2, card.into_any_element()))
    }
}
