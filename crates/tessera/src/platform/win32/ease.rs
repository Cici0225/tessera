// SPDX-License-Identifier: GPL-3.0-only
// Copyright (C) 2026 Tessera contributors.

//! What the user chose under Accessibility in the Windows settings that the
//! shell follows: animation effects.

use windows::UI::ViewManagement::UISettings;

/// Whether Windows plays animations ("Animation effects" under Visual
/// effects); `None` if it does not tell.
pub fn animations_enabled() -> Option<bool> {
    UISettings::new().ok()?.AnimationsEnabled().ok()
}
