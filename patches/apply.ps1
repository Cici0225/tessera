# Applies to a checkout of Tessera v0.4.4:
#   1. the app menu of the Start menu keeps the pointer from the tiles under it;
#   2. the network widget draws the signal as the fan of Wi-Fi, with every
#      arc whatever the signal is, as tall as the Bluetooth glyph beside it
#      and with its foot as high;
#   3. the pills of the bars take no fill of their own, only a pane of
#      glass: frosted at its foot, clear at its head with the light climbing
#      to the top edge, a bright line round it, the bar showing through;
#   4. a button of the dock draws nothing under its icon, and is dragged to
#      another place, where the order of the buttons is kept;
#   5. the Start button of the dock is a white disc;
#   6. as the settings say, the pills of the bars are painted with a color
#      taken from the screen instead of the pane of glass;
#   7. a clock whose format shows seconds repaints every second.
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

# 2. The signal of the network
$signalConstsFrom = @'
const ICONS_CELLULAR: [&str; 5] = ["\u{e86c}", "\u{e86d}", "\u{e86e}", "\u{e86f}", "\u{e870}"];
'@
$signalConstsTo = @'
const ICONS_CELLULAR: [&str; 5] = ["\u{e86c}", "\u{e86d}", "\u{e86e}", "\u{e86f}", "\u{e870}"];
/// The signal of the wireless network as the fan of Wi-Fi, three arcs
/// over a dot, whatever the signal is: one with fewer arcs is that much
/// smaller beside the other icons of the bar.
const ICON_SIGNAL: &str = "\u{e701}";
/// How much larger than the icons of the theme the signal is drawn: its
/// arcs take three quarters of its size, where the Bluetooth glyph takes
/// nine tenths, so a fifth larger the two are as tall.
const SIGNAL_SCALE: f32 = 1.2;
/// How far the signal is raised above where an icon is drawn, in pixels:
/// the box of the larger character lies that much lower in the pill, so
/// raised that far its foot is as high as that of the Bluetooth glyph.
const SIGNAL_LIFT: f32 = 2.;
'@
$signalFrom = @'
            .child(icon(&theme, glyph(network)).text_color(color))
'@
$signalTo = @'
            .child(
                icon(&theme, ICON_SIGNAL)
                    .text_size(theme.typography.icon_size * SIGNAL_SCALE)
                    .text_color(color)
                    .top(theme.typography.icon_size * ICON_DROP - px(SIGNAL_LIFT)),
            )
'@
Edit 'ui.rs' @(Change 'const ICON_DROP: f32 = 0.08;' 'pub const ICON_DROP: f32 = 0.08;' 'icon drop')
Edit 'modules/network.rs' @(
    (Change $signalConstsFrom $signalConstsTo 'network consts')
    (Change $signalFrom $signalTo 'network icon')
    (Change 'use crate::ui::{icon, pill};' 'use crate::ui::{icon, pill, ICON_DROP};' 'network imports')
)

# 3. The accent color of the Start menu, and the pane of glass over the pills
$onBarFrom = @'
            self.colors.on_surface.opacity(0.)
        } else {
            fill
        }
'@
$onBarTo = @'
            self.colors.on_surface.opacity(0.)
        } else if fill == self.colors.surface_container {
            // A pill of the bars takes the accent color of Windows, were it
            // painted at all.
            self.accented().unwrap_or(fill)
        } else {
            fill
        }
    }

    /// The fill a pill of the bars would be painted with, were it painted:
    /// what `on_bar` gives it, the accent color of Windows. The bars lay no
    /// fill under the glass of `ui::glass`, so nothing uses this today.
    #[allow(dead_code)]
    pub fn bar_fill(&self) -> Background {
        self.on_bar(self.colors.surface_container).into()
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
$accentCache = @'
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
    (Change 'use gpui::{Global, Hsla, Pixels, px, rgb};' 'use gpui::{Background, Global, Hsla, Pixels, px, rgb};' 'theme colors')
    (Change 'use std::sync::Mutex;' "use std::sync::Mutex;`nuse std::time::{Duration, Instant};" 'theme imports')
    (Change $onBarFrom $onBarTo 'on_bar and bar_fill')
    (Change $checkDoc $accentedTo 'accented')
    (Change $globalAnchor $accentCache 'accent cache')
)

$popupFrom = @'
/// The root view of a popup window: a themed panel around stacked widgets.
'@
$popupTo = @'
/// The popup that is the Start menu, which takes the accent color of
/// Windows as its own.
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

# Every pill that paints what `on_bar` gives it gives that paint up: the pane
# of glass is all there is behind the icons, and what lies behind the bar
# shows through it.
$plain = '.bg(theme.on_bar(theme.colors.surface_container))'
$glazed = '.bg(theme.colors.on_surface.opacity(0.))'
$glazed_any = $false
foreach ($file in Get-ChildItem -LiteralPath $src -Recurse -Filter '*.rs') {
    $text = [System.IO.File]::ReadAllText($file.FullName)
    if (-not $text.Contains($plain)) { continue }
    [System.IO.File]::WriteAllText($file.FullName, $text.Replace($plain, $glazed))
    "glazed $($file.Name)"
    $glazed_any = $true
}
if (-not $glazed_any) { throw 'no pill gives up its paint' }

# What a pill looks like once it takes the pane of glass as its first child.
$pillGlazed = @'
        .rounded(theme.shape.full)
        .bg(theme.colors.on_surface.opacity(0.))
        .text_size(theme.typography.label_size)
'@
$pillGlass = @'
        .relative()
        .rounded(theme.shape.full)
        .bg(theme.colors.on_surface.opacity(0.))
        .child(glass(theme.shape.full))
        .text_size(theme.typography.label_size)
'@
$glazedFull = @'
            .bg(theme.colors.on_surface.opacity(0.))
'@
$glazedFullGlass = @'
            .bg(theme.colors.on_surface.opacity(0.))
            .relative()
            .child(glass(theme.shape.full))
'@

# The pane itself: `glass` draws it, and every pill takes it as the first of
# its children, under what it holds.
$glassDoc = @'
/// How far below the middle of its line an icon is drawn, in parts of its
'@
$glassTo = @'
/// The pane of glass over a pill of the bars: the first child of a pill that
/// is `relative`, rounded `corner` and painted by nothing else, lying under
/// what the pill holds, so that the icons and the labels stand on the glass
/// itself and what lies behind the bar shows through. Its foot is frosted, a
/// milky haze with a grain of a stripe a pixel wide that thins out as it
/// climbs; its head is clear, with no milk on it and only the light that runs
/// up to the top edge; and the line round it is brighter along the top, where
/// the light falls. It is flat shapes and one stripe pattern: nothing is
/// blurred, so it costs no more than the gradients it is made of.
pub fn glass(corner: Pixels) -> Div {
    /// The inset every shape of the pane is given: an absolutely positioned
    /// shape without one takes the place a line of the pill's content would,
    /// which lies inside the padding, so the pane would be drawn off the pill
    /// by as much as the pill pads its content.
    const EDGE: Pixels = px(0.);
    fn pane(corner: Pixels, fill: Background) -> Div {
        div()
            .absolute()
            .top(EDGE)
            .left(EDGE)
            .size_full()
            .rounded(corner)
            .bg(fill)
    }
    /// An angle of a gradient that runs from the bottom of a shape up to
    /// its top.
    const UP: f32 = 0.;
    div()
        .absolute()
        .top(EDGE)
        .left(EDGE)
        .size_full()
        .shadow(vec![BoxShadow {
            color: black().opacity(0.22),
            offset: point(px(0.), px(2.)),
            blur_radius: px(6.),
            spread_radius: px(0.),
        }])
        // The foot of the pane is frosted: a milky haze that thins out as it
        // climbs, so the color behind it shows through more and more.
        .child(pane(
            corner,
            linear_gradient(
                UP,
                linear_color_stop(white().opacity(0.16), 0.),
                linear_color_stop(white().opacity(0.01), 0.55),
            ),
        ))
        // The grain of the frost: a stripe a pixel wide every three, so faint
        // that it reads as a haze and not as stripes.
        .child(pane(corner, pattern_slash(white().opacity(0.05), 1., 3.)))
        // The upper part is clear glass: no milk on it at all, only the light
        // that climbs to the top edge.
        .child(pane(
            corner,
            linear_gradient(
                UP,
                linear_color_stop(white().opacity(0.), 0.5),
                linear_color_stop(white().opacity(0.3), 1.),
            ),
        ))
        // A sheen of light from the left, as a pane turned in the hand takes it.
        .child(pane(
            corner,
            linear_gradient(
                90.,
                linear_color_stop(white().opacity(0.06), 0.),
                linear_color_stop(white().opacity(0.), 1.),
            ),
        ))
        // The bottom of the pane lies in its own shade, which makes it thick.
        .child(pane(
            corner,
            linear_gradient(
                UP,
                linear_color_stop(black().opacity(0.14), 0.),
                linear_color_stop(black().opacity(0.), 0.5),
            ),
        ))
        // The line round the edge, brighter along the top.
        .child(
            div()
                .absolute()
                .top(EDGE)
                .left(EDGE)
                .size_full()
                .rounded(corner)
                .border_1()
                .border_color(white().opacity(0.4)),
        )
}

/// How far below the middle of its line an icon is drawn, in parts of its
'@
Edit 'ui.rs' @(
    (Change '    Window, canvas, div, font, point, px,' "    Background, BoxShadow, Window, black, canvas, div, font, linear_color_stop,`n    linear_gradient, pattern_slash, point, px, white," 'ui imports')
    (Change $pillGlazed $pillGlass 'pill takes the pane')
    (Change $glassDoc $glassTo 'glass')
)
Edit 'modules/tray.rs' @(
    (Change $glazedFull $glazedFullGlass 'tray takes the pane')
    (Change 'use crate::ui::{Pick, icon, moved, state_layer};' 'use crate::ui::{Pick, glass, icon, moved, state_layer};' 'tray imports')
)
Edit 'modules/workspaces.rs' @(
    (Change $glazedFull $glazedFullGlass 'workspaces take the pane')
    (Change 'use crate::ui::{icon, state_layer, text_width};' 'use crate::ui::{glass, icon, state_layer, text_width};' 'workspaces imports')
)
Edit 'modules/windows.rs' @(
    (Change 'use crate::ui::{Pick, icon, logo, one_line, state_layer};' 'use crate::ui::{Pick, glass, icon, logo, one_line, state_layer};' 'dock imports')
)

# 4. The dock
$dockTypesAnchor = @'
/// The application the windows of the file manager of Tessera belong to.
pub const FILES_APP: &str = "Tessera.Files";
'@
$dockTypes = @'
/// The file, in the directory of the configuration, that keeps the order
/// the buttons of the dock were dragged into: a name on every line.
const ORDER_FILE: &str = "dock-order.txt";

/// What is dragged from the dock: the button `key`, drawn beside the
/// pointer by its picture.
#[derive(Clone)]
struct DockDrag {
    key: usize,
    icon: Icon,
}

/// The picture of the button that is dragged, beside the pointer.
struct DraggedButton {
    icon: Icon,
    side: Pixels,
}

impl Render for DraggedButton {
    fn render(&mut self, _: &mut Window, _: &mut Context<Self>) -> impl IntoElement {
        match self.icon.clone() {
            Some(image) => img(image).size(self.side).into_any_element(),
            None => div().size(self.side).into_any_element(),
        }
    }
}

/// The order the buttons of the dock were dragged into last, or `None`
/// where they never were.
fn read_order() -> Option<Vec<String>> {
    let text = std::fs::read_to_string(crate::config::config_dir()?.join(ORDER_FILE)).ok()?;
    let names: Vec<String> = text
        .lines()
        .map(str::to_owned)
        .filter(|line| !line.is_empty())
        .collect();
    (!names.is_empty()).then_some(names)
}

/// Keeps the order `names` the buttons of the dock were dragged into.
fn keep_order(names: &[String]) {
    let Some(path) = crate::config::config_dir().map(|directory| directory.join(ORDER_FILE)) else {
        return;
    };
    if let Err(error) = std::fs::write(&path, names.join("\n")) {
        report!("the order of the dock could not be kept: {error}");
    }
}

/// The application the windows of the file manager of Tessera belong to.
pub const FILES_APP: &str = "Tessera.Files";
'@
$fieldFrom = @'
    revealing: bool,
}
'@
$fieldTo = @'
    revealing: bool,
    /// The order the buttons were dragged into, by the names they are
    /// sorted by, once they were; then they keep it over `options.sort`.
    arranged: Option<Vec<String>>,
}
'@
$born = @'
            revealing: false,
        };
'@
$bornTo = @'
            revealing: false,
            arranged: read_order(),
        };
'@
$sortFrom = @'
        let order = options::order(&keys, self.options.sort);
'@
$sortTo = @'
        let order = match &self.arranged {
            // As the buttons were dragged; those the order does not name
            // keep their places after them.
            Some(names) => {
                let mut dragged: Vec<usize> = (0..keys.len()).collect();
                dragged.sort_by_key(|&index| {
                    names
                        .iter()
                        .position(|name| name.eq_ignore_ascii_case(&keys[index].name))
                        .unwrap_or(usize::MAX)
                });
                dragged
            }
            None => options::order(&keys, self.options.sort),
        };
'@
$groundFrom = @'
        let background = mix(
            theme.colors.surface_container,
            theme.colors.secondary_container,
            active,
        );
'@
$groundTo = @'
        // Nothing lies under the picture of a button, whichever of its
        // windows is in front: the icons stand on the pill as they are,
        // and the mark under the button says which window is in front.
        // Only a button that asks for attention is tinted, as it pulses.
        let background = theme.colors.on_surface.opacity(0.);
'@
$startFrom = @'
            .bg(state_layer(&theme, theme.colors.surface_container, state))
'@
$startTo = @'
            // The Start button is a white disc, with its mark in the color
            // of the theme on it.
            .bg(state_layer(&theme, gpui::white(), state))
'@
$dragFrom = @'
            false => button,
        };
        let shown_icon = match icon {
'@
$dragTo = @'
            false => button,
        };
        // A button is dragged to another place among the buttons.
        let dragged = icon.clone();
        let ghost_side = theme.dock.icon_size;
        let button = button.on_drag(
            DockDrag { key, icon: icon.clone() },
            move |_, _, _, cx| {
                cx.new(|_| DraggedButton {
                    icon: dragged.clone(),
                    side: ghost_side,
                })
            },
        );
        let shown_icon = match icon {
'@
$rearrangeAnchor = '    /// Tells Windows where the windows of each button minimize to: the'
$rearrange = @'
    /// Puts the button `key` where the pointer is among the buttons, as
    /// dragging it asks: before the first button whose middle lies beyond
    /// the pointer. `across` is where the pointer is along a row, `down`
    /// along a column. The order the buttons come into then is kept.
    fn rearrange(&mut self, key: usize, across: Pixels, down: Pixels) {
        let Some(from) = self
            .items
            .iter()
            .position(|item| item.key == key && !item.leaving)
        else {
            return;
        };
        let middle = |item: &DockItem| {
            item.bounds.get().map(|bounds| match self.layout {
                Layout::Row => bounds.origin.x + bounds.size.width / 2.,
                Layout::Column { .. } => bounds.origin.y + bounds.size.height / 2.,
            })
        };
        let pointer = match self.layout {
            Layout::Row => across,
            Layout::Column { .. } => down,
        };
        let before = |item: &DockItem| middle(item).is_some_and(|at| at < pointer);
        let last = self.items.iter().filter(|item| !item.leaving).count() - 1;
        let to = self
            .items
            .iter()
            .filter(|item| !item.leaving)
            .filter(|item| before(*item))
            .count()
            - usize::from(before(&self.items[from]));
        let to = to.min(last);
        if to != from {
            let item = self.items.remove(from);
            self.items.insert(to, item);
        }
        self.arranged = Some(
            self.items
                .iter()
                .filter(|item| !item.leaving)
                .map(|item| item.sort_key().name)
                .collect(),
        );
    }

    /// Keeps the order the buttons of the dock were dragged into.
    fn keep_arrangement(&self) {
        if let Some(names) = &self.arranged {
            keep_order(names);
        }
    }

    /// Tells Windows where the windows of each button minimize to: the
'@
$dockRootFrom = @'
            .bg(theme.colors.surface_container);
        let list = match self.layout {
'@
$dockRootTo = @'
            .bg(theme.colors.on_surface.opacity(0.))
            .relative()
            .child(glass(theme.shape.large))
            .on_drag_move(cx.listener(
                |this, event: &gpui::DragMoveEvent<DockDrag>, window, cx| {
                    let key = event.drag(cx).key;
                    let position = window.mouse_position();
                    this.rearrange(key, position.x, position.y);
                    cx.notify();
                },
            ))
            .on_drop(cx.listener(|this, drag: &DockDrag, window, cx| {
                let position = window.mouse_position();
                this.rearrange(drag.key, position.x, position.y);
                this.keep_arrangement();
                cx.notify();
            }));
        let list = match self.layout {
'@
Edit 'modules/windows.rs' @(
    (Change $startFrom $startTo 'start disc')
    (Change $dockTypesAnchor $dockTypes 'dock types')
    (Change $fieldFrom $fieldTo 'dock field')
    (Change $born $bornTo 'dock constructor')
    (Change $sortFrom $sortTo 'dock sort')
    (Change $groundFrom $groundTo 'dock ground')
    (Change $dragFrom $dragTo 'dock drag')
    (Change $rearrangeAnchor $rearrange 'dock rearrange')
    (Change $dockRootFrom $dockRootTo 'dock root')
)

# 5. The pills of the bars are painted with the pane of glass, or with a
#    color taken from the screen, as the settings say (Bars > Look of the bars).
function EditTimes([string]$relative, [string]$from, [string]$to, [int]$times, [string]$name) {
    $path = Join-Path $src $relative
    $text = [System.IO.File]::ReadAllText($path)
    $count = ([regex]::Matches($text, [regex]::Escape($from))).Count
    if ($count -ne $times) { throw "${relative}: expected $times '$name', found $count" }
    [System.IO.File]::WriteAllText($path, $text.Replace($from, $to))
    "patched $relative ($name)"
}

# The configuration: what is painted behind the icons of the bars.
$trayFrom = @'
    pub tray: crate::tray_settings::TrayConfig,
}
'@
$trayTo = @'
    pub tray: crate::tray_settings::TrayConfig,
    /// How the pills of the bars are painted behind what they hold: with a
    /// pane of glass, or with the solid color `bar_color`.
    #[serde(default)]
    pub bar_look: crate::ui::BarLook,
    /// The color the pills of the bars are painted with, as `#rrggbb`,
    /// while `bar_look` is `color`.
    pub bar_color: Option<String>,
}
'@
$implConfig = @'
impl Config {
    /// Where the registries are that offer extensions to install.
'@
$implConfigTo = @'
impl Config {
    /// The color the pills of the bars are painted with, where they take
    /// no pane of glass: `None` while they take one, or no color is set.
    pub fn bar_paint(&self) -> Option<gpui::Hsla> {
        (self.bar_look == crate::ui::BarLook::Color)
            .then(|| self.bar_color.as_deref().and_then(crate::ui::color_of))
            .flatten()
    }

    /// Where the registries are that offer extensions to install.
'@
Edit 'config.rs' @(
    (Change $trayFrom $trayTo 'bar look keys')
    (Change $implConfig $implConfigTo 'bar paint')
)

# The shell tells the bars what they are painted with each time it takes
# over the configuration.
$themeSet = @'
        cx.set_global(Theme::from_config(&config));
'@
$themeSetTo = @'
        cx.set_global(Theme::from_config(&config));
        crate::ui::set_bar_paint(config.bar_paint());
'@
EditTimes 'shell.rs' $themeSet $themeSetTo 2 'bar paint kept'

# The pane, the color of a text, and taking a color from the screen.
$glassDocAnchor = @'
/// How far below the middle of its line an icon is drawn, in parts of its
'@
$painters = @'
use std::sync::atomic::{AtomicBool, Ordering};

/// How the pills of the bars are painted behind what they hold.
#[derive(Clone, Copy, Debug, Default, PartialEq, Eq, serde::Deserialize)]
#[serde(rename_all = "lowercase")]
pub enum BarLook {
    /// A pane of glass, frosted at its foot and clear at its head.
    #[default]
    Glass,
    /// The solid color `bar_color` of the configuration.
    Color,
}

/// The color the pills of the bars are painted with where they take no
/// pane of glass, as the configuration last taken over says.
static BAR_PAINT: std::sync::Mutex<Option<gpui::Hsla>> = std::sync::Mutex::new(None);

/// Keeps `paint` as what the pills of the bars are painted with; `None`
/// is the pane of glass.
pub fn set_bar_paint(paint: Option<gpui::Hsla>) {
    *BAR_PAINT
        .lock()
        .unwrap_or_else(|poisoned| poisoned.into_inner()) = paint;
}

/// The color the pills of the bars are painted with, where it is not the
/// pane of glass.
fn solid() -> Option<gpui::Hsla> {
    *BAR_PAINT
        .lock()
        .unwrap_or_else(|poisoned| poisoned.into_inner())
}

/// The color a text of the configuration names, `#rrggbb` or `#rrggbbaa`,
/// drawn opaque; `None` where it names none.
pub fn color_of(text: &str) -> Option<gpui::Hsla> {
    let digits = text.strip_prefix('#')?;
    let byte = |at: usize| {
        digits
            .get(at..at + 2)
            .and_then(|pair| u8::from_str_radix(pair, 16).ok())
    };
    if !matches!(digits.len(), 6 | 8) {
        return None;
    }
    let packed = (u32::from(byte(0)?) << 16) | (u32::from(byte(2)?) << 8) | u32::from(byte(4)?);
    Some(gpui::rgb(packed).into())
}

/// What taking a color from the screen comes to, as it happens.
#[derive(Clone, Debug, PartialEq)]
pub enum Taken {
    /// The color under the pointer, as `#rrggbb`.
    Under(String),
    /// The color under the pointer, where it was clicked.
    Color(String),
    /// Nothing: Esc was pressed.
    Nothing,
}

/// Whether a color is being taken from the screen, so that one is taken
/// at a time.
static TAKING: AtomicBool = AtomicBool::new(false);

/// Tells `sent` the color under the pointer as the pointer moves over the
/// screen, until the pointer is clicked, which takes that color, or Esc
/// is pressed. The click that asked for this is still held when it
/// begins, so it is not the one that takes a color. Nothing is told while
/// another taking is going on.
pub fn take_from_screen(sent: async_channel::Sender<Taken>) {
    if TAKING.swap(true, Ordering::SeqCst) {
        return;
    }
    watch(sent);
    TAKING.store(false, Ordering::SeqCst);
}

#[allow(unsafe_code)]
fn watch(sent: async_channel::Sender<Taken>) {
    use windows::Win32::UI::Input::KeyboardAndMouse::{
        GetAsyncKeyState, VK_ESCAPE, VK_LBUTTON,
    };
    use windows::Win32::UI::WindowsAndMessaging::GetCursorPos;
    let held = |key: u16| unsafe { GetAsyncKeyState(i32::from(key)) < 0 };
    let under = || {
        let mut point = windows::Win32::Foundation::POINT::default();
        let placed = unsafe { GetCursorPos(&mut point) };
        if !placed.is_ok() {
            return None;
        }
        pixel(point.x, point.y)
    };
    // The click that asked for this is still held: it takes no color.
    while held(VK_LBUTTON.0) {
        std::thread::sleep(std::time::Duration::from_millis(20));
    }
    let mut last: Option<String> = None;
    loop {
        if held(VK_ESCAPE.0) {
            let _ = sent.send_blocking(Taken::Nothing);
            return;
        }
        if held(VK_LBUTTON.0) {
            let taken = under().map_or(Taken::Nothing, Taken::Color);
            let _ = sent.send_blocking(taken);
            return;
        }
        if let Some(color) = under().filter(|color| Some(color) != last.as_ref()) {
            let _ = sent.try_send(Taken::Under(color.clone()));
            last = Some(color);
        }
        std::thread::sleep(std::time::Duration::from_millis(25));
    }
}

/// The color of the pixel of the screen at `x` and `y`, as `#rrggbb`;
/// `None` where Windows does not give it.
#[allow(unsafe_code)]
fn pixel(x: i32, y: i32) -> Option<String> {
    // SAFETY: the device context of the screen is released before this
    // returns, and nothing else is kept of it.
    unsafe {
        let screen = windows::Win32::Graphics::Gdi::GetDC(None);
        let read = windows::Win32::Graphics::Gdi::GetPixel(screen, x, y);
        let _ = windows::Win32::Graphics::Gdi::ReleaseDC(None, screen);
        // Windows gives an invalid color where the pixel cannot be read.
        (read.0 != 0xffff_ffff).then(|| {
            format!(
                "#{:02x}{:02x}{:02x}",
                read.0 & 0xff,
                (read.0 >> 8) & 0xff,
                (read.0 >> 16) & 0xff
            )
        })
    }
}

/// How far below the middle of its line an icon is drawn, in parts of its
'@
$glassHeadTo = @'
pub fn glass(corner: Pixels) -> Div {
    // Painted with a color instead of glass: the pane is that color,
    // whole, lying in the shade the glass lies in.
    if let Some(fill) = solid() {
        return div()
            .absolute()
            .top(px(0.))
            .left(px(0.))
            .size_full()
            .rounded(corner)
            .shadow(vec![BoxShadow {
                color: black().opacity(0.22),
                offset: point(px(0.), px(2.)),
                blur_radius: px(6.),
                spread_radius: px(0.),
            }])
            .bg(fill);
    }
'@
Edit 'ui.rs' @(
    (Change 'pub fn glass(corner: Pixels) -> Div {' $glassHeadTo 'glass takes a color')
    (Change $glassDocAnchor $painters 'bar painters')
)

# The settings: the card that chooses between the glass and a color.
$variantFrom = @'
    AskRemoveBar(Option<usize>),
    RemoveBar(usize),
'@
$variantTo = @'
    AskRemoveBar(Option<usize>),
    RemoveBar(usize),
    /// Whether the pills of the bars take a color instead of the glass.
    BarLook(bool),
    /// Takes the color under the pointer where it is clicked.
    PickColor,
    /// Stops taking a color.
    StopColor,
'@
$fieldAnchor = @'
    /// The bar whose removal is being asked about.
    removing_bar: Option<usize>,
'@
$fieldTo = @'
    /// The bar whose removal is being asked about.
    removing_bar: Option<usize>,
    /// The color under the pointer while one is being taken from the
    /// screen, as `#rrggbb`; `None` while none is.
    picking: Option<String>,
'@
$cardsAnchor = @'
        let mut cards = vec![self.arranging(window, cx)];
'@
$cardsTo = @'
        let mut cards = vec![self.arranging(window, cx), self.bar_look(config, window, cx)];
'@
$grab = @'
            Control::Grab(_) => {}
'@
$grabTo = @'
            Control::BarLook(solid) => self.change(cx, |file| {
                file.set_key("bar_look", Answer::Text("color").value().filter(|_| solid));
                true
            }),
            Control::PickColor => self.pick_color(cx),
            Control::StopColor => {
                self.picking = None;
                cx.notify();
            }
            Control::Grab(_) => {}
'@
Edit 'modules/settings.rs' @(
    (Change $variantFrom $variantTo 'look controls')
    (Change $fieldAnchor $fieldTo 'picking field')
    (Change '            removing_bar: None,' "            removing_bar: None,`n            picking: None," 'picking start')
    (Change $grab $grabTo 'look acts')
)

$barsImports = @'
use super::{Across, Control, Face, Holder, Menu, Settings, card, ground, held, line, note, wrap};
'@
$barsImportsTo = @'
use super::{
    CHIP_HEIGHT, Across, Control, Face, Holder, Menu, Settings, card, ground, held, line, note,
    wrap,
};
use crate::shell::Shell;
use crate::ui::{BarLook, Taken, color_of};
'@
$surfaceDoc = @'
    /// A bar as it is laid out: its three slots side by side, the list of
'@
$lookCard = @'
    /// The card that says how the pills of the bars are painted: with a
    /// pane of glass, or with a color; the color is shown, and taken from
    /// the screen.
    fn bar_look(
        &mut self,
        config: &Config,
        window: &mut Window,
        cx: &mut Context<Self>,
    ) -> AnyElement {
        let theme = *cx.global::<Theme>();
        let language = Language::of(cx);
        let solid = config.bar_look == BarLook::Color;
        let chip = |text: &'static str, selected: bool| Face::Chip {
            text: language.say(text).into(),
            selected,
        };
        let glass = self.control(Control::BarLook(false), chip("Glass", !solid), window, cx);
        let color = self.control(Control::BarLook(true), chip("Solid color", solid), window, cx);
        let mut section = card(&theme, language.say("Look of the bars"))
            .child(wrap(&theme).child(glass).child(color));
        if !solid {
            return section.into_any_element();
        }
        // The color in force, or the one under the pointer while one is
        // being taken.
        let shown = self.picking.clone().or_else(|| config.bar_color.clone());
        let swatch = |paint: Option<gpui::Hsla>| {
            let swatch = div()
                .flex_none()
                .size(CHIP_HEIGHT)
                .rounded(theme.shape.small)
                .border_1()
                .border_color(theme.colors.outline);
            match paint {
                Some(paint) => swatch.bg(paint),
                None => swatch.bg(theme.colors.on_surface.opacity(0.12)),
            }
        };
        let taking = self.picking.is_some();
        let mut row = div()
            .flex()
            .flex_wrap()
            .items_center()
            .gap(theme.spacing.small)
            .child(swatch(shown.as_deref().and_then(color_of)));
        if taking {
            let stop = self.control(Control::StopColor, chip("Stop", false), window, cx);
            row = row.child(stop);
        } else {
            let name = shown.unwrap_or_else(|| language.say("No color yet").to_owned());
            let pick = self.control(
                Control::PickColor,
                chip("Take color from screen", false),
                window,
                cx,
            );
            row = row.child(gpui::SharedString::from(name)).child(pick);
        }
        let remark = if taking {
            "Move the pointer over the screen and click to take the color there; Esc stops."
        } else {
            "The bars are painted with this color instead of the glass."
        };
        section
            .child(wrap(&theme).child(row))
            .child(note(&theme, language.say(remark)))
            .into_any_element()
    }

    /// Takes a color from the screen: the color under the pointer is shown
    /// while the pointer moves, and taken where it is clicked.
    pub(super) fn pick_color(&mut self, cx: &mut Context<Self>) {
        if self.picking.is_some() {
            return;
        }
        self.picking = Some(String::new());
        cx.notify();
        cx.spawn(async move |this: gpui::WeakEntity<Self>, cx: &mut gpui::AsyncApp| {
            let (sent, arrived) = async_channel::bounded::<Taken>(4);
            std::thread::spawn(move || crate::ui::take_from_screen(sent));
            while let Ok(received) = arrived.recv().await {
                let mut taken = Some(received);
                let over = match this.update(cx, |this, cx| this.taken(taken.take(), cx)) {
                    Ok(over) => over,
                    Err(_) => {
                        // The settings were closed while waiting: a color
                        // that was taken is kept all the same.
                        if let Some(Taken::Color(color)) = taken {
                            let _ = cx.update(|cx: &mut gpui::App| {
                                let kept = crate::config::edit::ConfigFile::change(|file| {
                                    file.set_key("bar_color", Some(color.into()));
                                    Ok(())
                                });
                                if kept.is_ok() {
                                    Shell::config_changed(cx);
                                }
                            });
                        }
                        true
                    }
                };
                if over {
                    break;
                }
            }
        })
        .detach();
    }

    /// Keeps what taking a color came to; whether taking is over.
    fn taken(&mut self, taken: Option<Taken>, cx: &mut Context<Self>) -> bool {
        match taken {
            Some(Taken::Under(color)) if self.picking.is_some() => {
                self.picking = Some(color);
                cx.notify();
                false
            }
            Some(Taken::Color(color)) => {
                // A taking that was stopped takes nothing.
                if self.picking.take().is_some() {
                    self.change(cx, |file| {
                        file.set_key("bar_color", Some(color.into()));
                        true
                    });
                }
                true
            }
            _ => {
                self.picking = None;
                cx.notify();
                true
            }
        }
    }

    /// A bar as it is laid out: its three slots side by side, the list of
'@
Edit 'modules/settings/bars.rs' @(
    (Change $barsImports $barsImportsTo 'bars imports')
    (Change $cardsAnchor $cardsTo 'look card')
    (Change $surfaceDoc $lookCard 'look card body')
)

# 6. A clock whose format shows seconds repaints every second, rather than
#    only when the minute changes.
$clockDocFrom = @'
//! A wall clock that repaints once per minute. Widget: `clock`.
'@
$clockDocTo = @'
//! A wall clock that repaints once per minute, or once per second where its
//! format shows seconds. Widget: `clock`.
'@
$clockStructFrom = @'
/// Displays the local date and time to minute precision, in the `strftime`
/// pattern the `format` option gives.
'@
$clockStructTo = @'
/// Displays the local date and time, as precise as the `strftime` pattern
/// the `format` option gives makes it.
'@
$clockNewFrom = @'
impl Clock {
    fn new(format: String, names: Vec<String>, cx: &mut Context<Self>) -> Self {
        cx.spawn(async move |this: WeakEntity<Self>, cx: &mut AsyncApp| {
'@
$clockNewTo = @'
/// The minute of the day it is, `0` at midnight: the lines of the zones of a
/// clock are written again when it changes, and not before, since Windows may
/// read the registry for each of them.
fn minute_of_day() -> u32 {
    Local::now().time().num_seconds_from_midnight() / 60
}

impl Clock {
    fn new(format: String, names: Vec<String>, cx: &mut Context<Self>) -> Self {
        // Whether the clock has to repaint every second, rather than every
        // minute, is settled once: its format does not change while it is
        // shown.
        let seconds = Self::shows_seconds(&format);
        cx.spawn(async move |this: WeakEntity<Self>, cx: &mut AsyncApp| {
'@
$clockLoopFrom = @'
            loop {
                if !zones.is_empty() {
                    let Ok(language) = this.read_with(cx, |_, cx| Language::of(cx)) else {
                        break;
                    };
                    let lines = Self::write_lines(zones.clone(), language, cx).await;
                    if this.update(cx, |this, _| this.lines = lines).is_err() {
                        break;
                    }
                }
                if this.update(cx, |_, cx| cx.notify()).is_err() {
                    break;
                }
                cx.background_executor()
                    .timer(Self::until_next_minute())
                    .await;
            }
'@
$clockLoopTo = @'
            let mut written: Option<u32> = None;
            loop {
                // The lines of the zones are written once a minute, however
                // often the clock itself is repainted.
                let minute = minute_of_day();
                if !zones.is_empty() && written != Some(minute) {
                    let Ok(language) = this.read_with(cx, |_, cx| Language::of(cx)) else {
                        break;
                    };
                    let lines = Self::write_lines(zones.clone(), language, cx).await;
                    if this.update(cx, |this, _| this.lines = lines).is_err() {
                        break;
                    }
                    written = Some(minute);
                }
                if this.update(cx, |_, cx| cx.notify()).is_err() {
                    break;
                }
                cx.background_executor()
                    .timer(Self::until_next_tick(seconds))
                    .await;
            }
'@
$clockMinuteFrom = @'
    /// Time left until the displayed minute changes.
    fn until_next_minute() -> Duration {
        let now = Local::now();
        let elapsed = u64::from(now.second()) * 1_000 + u64::from(now.timestamp_subsec_millis());
        Duration::from_millis(60_000u64.saturating_sub(elapsed).max(50))
    }
'@
$clockMinuteTo = @'
    /// Time left until the displayed minute changes.
    fn until_next_minute() -> Duration {
        let now = Local::now();
        let elapsed = u64::from(now.second()) * 1_000 + u64::from(now.timestamp_subsec_millis());
        Duration::from_millis(60_000u64.saturating_sub(elapsed).max(50))
    }

    /// Time left until what the clock shows changes: the next second where
    /// its format shows seconds, the next minute where it does not.
    fn until_next_tick(seconds: bool) -> Duration {
        if !seconds {
            return Self::until_next_minute();
        }
        let now = Local::now();
        let elapsed = u64::from(now.timestamp_subsec_millis());
        Duration::from_millis(1_000u64.saturating_sub(elapsed).max(20))
    }

    /// Whether `format` shows seconds, so that the clock repaints that often.
    fn shows_seconds(format: &str) -> bool {
        StrftimeItems::new(format).any(|item| {
            matches!(
                item,
                Item::Numeric(chrono::format::Numeric::Second, _)
                    | Item::Numeric(chrono::format::Numeric::Timestamp, _)
            )
        })
    }
'@
$clockTestFrom = @'
        assert!(is_valid_format(TIP_DATE) && is_valid_format(ZONE_TIME));
'@
$clockTestTo = @'
        assert!(is_valid_format(TIP_DATE) && is_valid_format(ZONE_TIME));
        assert!(Clock::shows_seconds("%H:%M:%S") && Clock::shows_seconds("%s"));
        assert!(!Clock::shows_seconds(DEFAULT_FORMAT));
'@
Edit 'modules/clock.rs' @(
    (Change $clockDocFrom $clockDocTo 'clock doc')
    (Change $clockStructFrom $clockStructTo 'clock struct doc')
    (Change $clockNewFrom $clockNewTo 'clock tick')
    (Change $clockLoopFrom $clockLoopTo 'clock loop')
    (Change $clockMinuteFrom $clockMinuteTo 'clock tick length')
    (Change $clockTestFrom $clockTestTo 'clock test')
)