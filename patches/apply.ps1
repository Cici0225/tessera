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
#   5. the Start button of the dock is a white disc.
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
