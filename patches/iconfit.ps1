# Applies to a checkout of Tessera v0.4.4 already patched by apply.ps1,
# icons.ps1, immersive.ps1 and trayfix.ps1:
#  14. the icons at the end of a bar - the Recycle Bin, the signal of the
#      network, Bluetooth and the volume - are drawn a little smaller than
#      the icons of the theme, so that they stand further from the edges of
#      their pills, as the buttons of the dock stand from the edges of their
#      own.
param([string]$Root = '.')
$ErrorActionPreference = 'Stop'
$src = Join-Path $Root 'crates/tessera/src'

function Change([string]$from, [string]$to, [string]$name) {
    [pscustomobject]@{ From = $from; To = $to; Name = $name }
}

function Edit([string]$relative, [object[]]$edits) {
    $path = Join-Path $src $relative
    $text = [System.IO.File]::ReadAllText($path)
    $nl = if ($text.Contains("`r`n")) { "`r`n" } else { "`n" }
    foreach ($edit in $edits) {
        $from = $edit.From -replace "`r?`n", $nl
        $to = $edit.To -replace "`r?`n", $nl
        $count = ([regex]::Matches($text, [regex]::Escape($from))).Count
        if ($count -ne 1) { throw "${relative}: expected one '$($edit.Name)', found $count" }
        $text = $text.Replace($from, $to)
    }
    [System.IO.File]::WriteAllText($path, $text)
    "patched $relative"
}

# The icon drawn a little smaller, for the icons at the end of a bar
$iconFrom = @'
pub fn icon(theme: &Theme, glyph: impl Into<SharedString>) -> Div {
    div()
        .relative()
        .top(theme.typography.icon_size * ICON_DROP)
        .font_family(theme.typography.icon_family)
        .text_size(theme.typography.icon_size)
        .child(glyph.into())
}
'@
$iconTo = @'
pub fn icon(theme: &Theme, glyph: impl Into<SharedString>) -> Div {
    div()
        .relative()
        .top(theme.typography.icon_size * ICON_DROP)
        .font_family(theme.typography.icon_family)
        .text_size(theme.typography.icon_size)
        .child(glyph.into())
}

/// How much of the size of the icons of the theme an icon at the end of a
/// bar takes: a little less, so that it stands further from the edges of
/// its pill, as the buttons of the dock stand from the edges of their own.
pub const ICON_END_SCALE: f32 = 0.85;

/// An icon drawn a little smaller than the icons of the theme: the size the
/// icons at the end of a bar take.
pub fn icon_small(theme: &Theme, glyph: impl Into<SharedString>) -> Div {
    div()
        .relative()
        .top(theme.typography.icon_size * ICON_END_SCALE * ICON_DROP)
        .font_family(theme.typography.icon_family)
        .text_size(theme.typography.icon_size * ICON_END_SCALE)
        .child(glyph.into())
}
'@
Edit 'ui.rs' @(Change $iconFrom $iconTo 'the icon drawn smaller')

# The Recycle Bin
Edit 'modules/trash.rs' @(
    (Change 'use crate::ui::{icon, pill, state_layer};' 'use crate::ui::{icon_small, pill, state_layer};' 'trash imports')
    (Change '            .child(icon(&theme, ICON_BIN))' '            .child(icon_small(&theme, ICON_BIN))' 'the bin icon')
)

# Bluetooth
Edit 'modules/bluetooth.rs' @(
    (Change @'
use crate::ui::{
    LIST_MIN_HEIGHT, choice_button, icon, list_row, list_title, pill, state_layer, wave_bar,
};
'@ @'
use crate::ui::{
    LIST_MIN_HEIGHT, choice_button, icon, icon_small, list_row, list_title, pill, state_layer,
    wave_bar,
};
'@ 'bluetooth imports')
    (Change '                    .child(icon(&theme, ICON_BLUETOOTH)),' '                    .child(icon_small(&theme, ICON_BLUETOOTH)),' 'the Bluetooth icon')
)

# The volume
Edit 'modules/sound.rs' @(
    (Change @'
use crate::ui::{
    LIST_MIN_HEIGHT, ROW_HEIGHT, Slider, icon, list_row, list_title, one_line, pill, state_layer,
};
'@ @'
use crate::ui::{
    LIST_MIN_HEIGHT, ROW_HEIGHT, Slider, icon, icon_small, list_row, list_title, one_line, pill,
    state_layer,
};
'@ 'sound imports')
    (Change '                .child(icon(&theme, level.icon()))' '                .child(icon_small(&theme, level.icon()))' 'the volume icon')
)

# The signal of the network: as small as the icons it stands beside
Edit 'modules/network.rs' @(
    (Change 'const SIGNAL_SCALE: f32 = 1.2;' 'const SIGNAL_SCALE: f32 = 1.02;' 'the signal scale')
    (Change 'const SIGNAL_LIFT: f32 = 2.;' 'const SIGNAL_LIFT: f32 = 1.7;' 'the signal lift')
)

"all done"
