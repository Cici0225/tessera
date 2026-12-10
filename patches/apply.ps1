# Applies to a checkout of Tessera v0.4.4:
#   1. the app menu of the Start menu keeps the pointer from the tiles under it;
#   2. the network widget draws the Wi-Fi glyph with all its arcs, a fifth
#      larger, so that it is as tall as the Bluetooth glyph beside it;
#   3. the pills of the bars and the Start menu take the accent color of Windows.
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

# 1. The app menu
$menuFrom = @'
            .id("app-menu")
'@
$menuTo = @'
            .id("app-menu")
            .occlude()
'@
Edit 'modules/start/menu.rs' @(Change $menuFrom $menuTo 'app-menu root')

# 2. The Wi-Fi icon
$wifiConstsFrom = @'
const ICONS_CELLULAR: [&str; 5] = ["\u{e86c}", "\u{e86d}", "\u{e86e}", "\u{e86f}", "\u{e870}"];
'@
$wifiConstsTo = @'
const ICONS_CELLULAR: [&str; 5] = ["\u{e86c}", "\u{e86d}", "\u{e86e}", "\u{e86f}", "\u{e870}"];
/// The Wi-Fi glyph with all its arcs, whatever the signal is: one with
/// fewer arcs is that much smaller beside the other icons of the bar.
const ICON_WIFI: &str = "\u{e701}";
/// How much larger than the icons of the theme the Wi-Fi glyph is drawn:
/// its arcs take three quarters of its size, where the Bluetooth glyph
/// takes nine tenths, so a fifth larger the two are as tall.
const WIFI_SCALE: f32 = 1.2;
'@
$wifiFrom = @'
            .child(icon(&theme, glyph(network)).text_color(color))
'@
$wifiTo = @'
            .child(
                icon(&theme, ICON_WIFI)
                    .text_size(theme.typography.icon_size * WIFI_SCALE)
                    .text_color(color),
            )
'@
Edit 'modules/network.rs' @(
    (Change $wifiConstsFrom $wifiConstsTo 'network consts')
    (Change $wifiFrom $wifiTo 'network icon')
)

# 3. The accent color
$onBarFrom = @'
            self.colors.on_surface.opacity(0.)
        } else {
            fill
        }
'@
$onBarTo = @'
            self.colors.on_surface.opacity(0.)
        } else if fill == self.colors.surface_container {
            // The pills of the bars take the accent color of Windows.
            self.accented().unwrap_or(fill)
        } else {
            fill
        }
'@
$checkDoc = '    /// Whether `text` is a theme file whose settings can be used.'
$accentedTo = @'
    /// The accent color of Windows as the fill of the pills of the bars and
    /// of the Start menu, or `None` where Windows does not tell it. It is
    /// as Windows paints it, with white content on it.
    pub fn accented(&self) -> Option<Hsla> {
        let [red, green, blue] = accent()?;
        let packed = (u32::from(red) << 16) | (u32::from(green) << 8) | u32::from(blue);
        let fill: Hsla = rgb(packed).into();
        Some(fill)
    }

    /// Whether `text` is a theme file whose settings can be used.
'@
$globalAnchor = 'impl Global for Theme {}'
$luminanceTo = @'
/// The accent color of Windows as it was last read, and when, so that the
/// bars do not ask Windows for it for every pill they draw.
static ACCENT: Mutex<(Option<[u8; 3]>, Option<Instant>)> = Mutex::new((None, None));

/// How long the accent color of Windows as it was last read stands.
const ACCENT_READ_AGAIN_AFTER: Duration = Duration::from_millis(200);

/// The accent color of Windows, asked of it again once the last reading
/// is old.
fn accent() -> Option<[u8; 3]> {
    let mut last = ACCENT.lock().unwrap_or_else(|poisoned| poisoned.into_inner());
    if last.1.is_none_or(|at| at.elapsed() >= ACCENT_READ_AGAIN_AFTER) {
        *last = (accent_color(), Some(Instant::now()));
    }
    last.0
}

impl Global for Theme {}
'@
Edit 'theme.rs' @(
    (Change 'use std::sync::Mutex;' "use std::sync::Mutex;`nuse std::time::{Duration, Instant};" 'theme imports')
    (Change $onBarFrom $onBarTo 'on_bar')
    (Change $checkDoc $accentedTo 'accented')
    (Change $globalAnchor $luminanceTo 'accent cache')
    (Change 'accent.is_some_and(|accent| accent_color().unwrap_or(BUILT_IN_SEED) != accent)' 'accent.is_some_and(|read| accent().unwrap_or(BUILT_IN_SEED) != read)' 'is_stale accent')
)

$dockFrom = @'
            .bg(theme.colors.surface_container);
        let list = match self.layout {
'@
$dockTo = @'
            .bg(theme.on_bar(theme.colors.surface_container));
        let list = match self.layout {
'@
Edit 'modules/windows.rs' @(Change $dockFrom $dockTo 'dock fill')

$popupFrom = @'
/// The root view of a popup window: a themed panel around stacked widgets.
'@
$popupTo = @'
/// The popup that is the Start menu, which takes the accent color of
/// Windows as the pills of the bars do.
const START_MENU: &str = "launcher";

/// The root view of a popup window: a themed panel around stacked widgets.
'@
$popupPanelFrom = @'
        floating_panel(&theme, self.edge, visibility, |panel| {
            let panel = if self.side.is_empty() {
'@
$popupPanelTo = @'
        let accented = (self.name == START_MENU)
            .then(|| theme.accented())
            .flatten();
        floating_panel(&theme, self.edge, visibility, |panel| {
            let panel = match accented {
                Some(fill) => panel.bg(fill),
                None => panel,
            };
            let panel = if self.side.is_empty() {
'@
Edit 'popup.rs' @(
    (Change $popupFrom $popupTo 'start menu const')
    (Change $popupPanelFrom $popupPanelTo 'start menu fill')
)
