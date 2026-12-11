# The tenth part of the patches of Tessera v0.4.4, run after apply.ps1 on
# the tree it left: the part of the themes of the settings lists the
# applications of the Start menu, each with a button that opens the dialog
# of Windows to choose an icon file, which is then shown for the application
# in the Start menu, the launcher, the dock and the notification area.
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

# 10. The icons of the applications of the Start menu. The part of the
#     themes of the settings lists them; a button of a row opens the dialog
#     of Windows to choose an icon file, which is copied beside the
#     configuration and written to the `icons` table. The icons look for
#     what the table has by the program an application opens, by `app:` and
#     the identifier of a packaged application, or by the path of its
#     shortcut file where several open one program. The notification area
#     takes such an icon for the program of one of its icons.
$stampDoc = '/// Finds and remembers the icon of each executable.'
$stampTo = @'
/// Counts the sets of icons made, so that what keeps images of icons that
/// were replaced knows when to take them again.
static STAMP: std::sync::atomic::AtomicU64 = std::sync::atomic::AtomicU64::new(0);

/// Finds and remembers the icon of each executable.
'@
$packagedFrom = @'
            if let Some(app) = app_id_in(executable) {
                return self
                    .pack_app(&[app])
                    .unwrap_or_else(|| Found::Image(of_app(app)));
            }
'@
$packagedTo = @'
            if let Some(app) = app_id_in(executable) {
                // An icon chosen for the packaged application in the
                // settings stands above what a pack has for it.
                let own = format!("app:{}", app.to_lowercase());
                return match self.replacement_named(&own) {
                    Some(icon) => Found::Image(Some(icon)),
                    None => self
                        .pack_app(&[app])
                        .unwrap_or_else(|| Found::Image(of_app(app))),
                };
            }
'@
$ownFrom = @'
        self.cached(&shortcut.path, active, || {
            let link = shortcut.link();
'@
$ownTo = @'
        self.cached(&shortcut.path, active, || {
            // An icon chosen for this shortcut file alone in the settings.
            let chosen = shortcut.path.to_string_lossy().to_lowercase();
            if let Some(icon) = self.replacement_named(&chosen) {
                return Found::Image(Some(icon));
            }
            let link = shortcut.link();
'@
$replacementFrom = @'
    fn replacement(&self, executable: &Path) -> Icon {
        let name = executable.file_name()?.to_str()?.to_lowercase();
        let path = self.replacements.get(&name)?;
        load_image(path)
            .inspect_err(|error| report!("the icon for `{name}` is ignored: {error:#}"))
            .ok()
            .flatten()
    }
'@
$replacementTo = @'
    pub fn replacement(&self, executable: &Path) -> Icon {
        let name = executable.file_name()?.to_str()?.to_lowercase();
        self.replacement_named(&name)
    }

    /// The image the `icons` table has under `name`, and nothing else: the
    /// file name of a program, `app:` and the identifier of a packaged
    /// application, or the path of a shortcut file. `None` where the table
    /// has nothing under it, and where it cannot be read, which is told.
    pub fn replacement_named(&self, name: &str) -> Icon {
        let path = self.replacements.get(name)?;
        load_image(path)
            .inspect_err(|error| report!("the icon for `{name}` is ignored: {error:#}"))
            .ok()
            .flatten()
    }

    /// A number that is another one for every set of icons made.
    pub fn stamp() -> u64 {
        STAMP.load(std::sync::atomic::Ordering::Relaxed)
    }
'@
Edit 'icons.rs' @(
    (Change $stampDoc $stampTo 'icon stamp')
    (Change '        let base = config_dir().unwrap_or_default();' "        STAMP.fetch_add(1, std::sync::atomic::Ordering::Relaxed);`n        let base = config_dir().unwrap_or_default();" 'icons count')
    (Change $packagedFrom $packagedTo 'a chosen icon of a packaged application')
    (Change $ownFrom $ownTo 'a chosen icon of a shortcut file')
    (Change $replacementFrom $replacementTo 'a replacement by name')
)

$swapsFrom = @'
        if self.generation == Some(Tray::generation()) {
            return;
        }
'@
$swapsTo = @'
        // An icon chosen for a program in the settings is shown at once,
        // though the notification area itself did not change.
        let stamps = crate::icons::AppIcons::stamp();
        if self.generation == Some(Tray::generation()) && self.swaps == stamps {
            return;
        }
        // Whether the icons replaced in the settings are others than those
        // the pictures kept were taken with.
        let replaced = self.swaps != stamps;
        self.swaps = stamps;
'@
$trayFrom = @'
                Some(known) if known.icon.image_version == icon.image_version => known.image,
                _ => icon.pixels.as_deref().and_then(icon_of_pixels),
'@
$trayTo = @'
                Some(known) if known.icon.image_version == icon.image_version && !replaced => {
                    known.image
                }
                _ => icon
                    .executable
                    .as_deref()
                    .and_then(|program| {
                        cx.try_global::<AppIcons>().and_then(|icons| icons.replacement(program))
                    })
                    .or_else(|| icon.pixels.as_deref().and_then(icon_of_pixels)),
'@
Edit 'modules/tray/model.rs' @(
    (Change 'use crate::icons::{Icon, icon_of_pixels};' 'use crate::icons::{AppIcons, Icon, icon_of_pixels};' 'tray imports')
    (Change '    keyboard: Option<(u64, EntityId, Instant)>,' "    keyboard: Option<(u64, EntityId, Instant)>,`n    /// The set of icons whose replacements the images were taken with.`n    swaps: u64," 'tray swaps field')
    (Change '            keyboard: None,' "            keyboard: None,`n            swaps: u64::MAX," 'tray swaps start')
    (Change $swapsFrom $swapsTo 'tray takes new replacements')
    (Change $trayFrom $trayTo 'tray shows a chosen icon')
)

$themeCards = '                wide.extend(self.theme_cards(config, first, window, cx));'
$themeCardsTo = @'
                wide.extend(self.theme_cards(config, first, window, cx));
                wide.push(self.app_icons(&theme, cx));
'@
$cardsAnchor = @'
    fn cards(
        &mut self,
        config: &Config,
'@
$cardsTo = @'
    /// The card of the applications of the Start menu and their icons; its
    /// list is made, and read away from the thread that draws, when the
    /// part of the themes is first shown.
    fn app_icons(&mut self, theme: &Theme, cx: &mut Context<Self>) -> AnyElement {
        let list = { self.icon_list.clone() }
            .unwrap_or_else(|| super::app_icons::list(cx));
        self.icon_list = Some(list.clone());
        let language = Language::of(cx);
        let about = language.say("Choose the icon shown for an application in the Start menu, the dock and the notification area. The icon file is kept beside the configuration.");
        card(theme, language.say("Application icons"))
            .child(note(theme, about))
            .child(list)
            .into_any_element()
    }

    fn cards(
        &mut self,
        config: &Config,
'@
Edit 'modules/settings.rs' @(
    (Change '    startup: Option<AnyView>,' "    startup: Option<AnyView>,`n    /// The applications of the Start menu with their icons, made when the part of the themes is first shown.`n    icon_list: Option<AnyView>," 'icon list field')
    (Change '            startup: None,' "            startup: None,`n            icon_list: None," 'icon list start')
    (Change $cardsAnchor $cardsTo 'icon list card')
    (Change $themeCards $themeCardsTo 'icon list shown')
)
Edit 'modules.rs' @(Change 'mod airplane;' "mod airplane;`nmod app_icons;" 'icon list module')

$appIcons = @'
// SPDX-License-Identifier: GPL-3.0-only
// Copyright (C) 2026 Tessera contributors.

//! The applications of the Start menu in a list, each with the icon shown
//! for it and a button that opens the dialog of Windows in which an icon
//! file is chosen. The file is copied beside the configuration and what it
//! shows replaces the icon of the application in the Start menu, the
//! launcher, the dock and, where the program of an icon of the notification
//! area is known, there too. The applications are read, and their icons
//! looked for a few to a frame, when the list is first shown. Under
//! **Themes** in the settings.
#![allow(unsafe_code)]

use std::cell::Cell;
use std::collections::HashMap;
use std::os::windows::ffi::OsStringExt;
use std::path::PathBuf;
use std::rc::Rc;

use anyhow::Context as _;
use gpui::{
    AnyElement, AnyView, App, AppContext, AsyncApp, Bounds, Context, InteractiveElement,
    IntoElement, MouseButton, MouseDownEvent, MouseMoveEvent, ParentElement, Pixels, Render,
    ScrollHandle, ScrollWheelEvent, SharedString, Stateful, StatefulInteractiveElement, Styled,
    WeakEntity, Window, canvas, div, img, point, px,
};
use windows::Win32::System::Com::{
    CLSCTX_INPROC_SERVER, CoCreateInstance, CoInitializeEx, CoTaskMemFree,
    COINIT_APARTMENTTHREADED, CoUninitialize,
};
use windows::Win32::UI::Shell::Common::COMDLG_FILTERSPEC;
use windows::Win32::UI::Shell::{
    FOS_FILEMUSTEXIST, FOS_FORCEFILESYSTEM, FOS_PATHMUSTEXIST, FileOpenDialog, IFileOpenDialog,
    SIGDN_FILESYSPATH,
};
use windows::core::PCWSTR;

use crate::config::config_dir;
use crate::config::edit::ConfigFile;
use crate::i18n::Language;
use crate::icons::{AppIcons, IconBudget, is_link};
use crate::motion::Interaction;
use crate::platform::{ShellThread, Shortcut, app_id_in};
use crate::shell::Shell;
use crate::theme::Theme;
use crate::ui::focus::{KeyboardStop, Stops};
use crate::ui::{one_line, state_layer};

/// How many icons are looked for while one frame is drawn.
const ICONS_PER_FRAME: usize = 3;

/// How tall the list is at most, before it scrolls in itself.
const LIST_HEIGHT: Pixels = px(300.);

/// How high a row of the list is, and how wide the icon in it.
const ROW_HEIGHT: Pixels = px(32.);
const MARK: Pixels = px(20.);

/// How high a button of a row is.
const CHIP_HEIGHT: Pixels = px(26.);

/// The kinds of file an icon is chosen from.
const KINDS: &str = "*.ico;*.png";

/// How wide the bar at the right of the list is, and the handle on it.
const BAR_WIDTH: Pixels = px(14.);
const HANDLE_WIDTH: Pixels = px(6.);

/// How long the handle of the bar is at least.
const HANDLE_LEAST: Pixels = px(24.);

/// An application of the list.
#[derive(Clone)]
struct Row {
    shortcut: Shortcut,
    /// What the `icons` table of the configuration knows it by: the file
    /// name of the program it opens, where no other application of the
    /// Start menu opens the same; `app:` and the identifier of a packaged
    /// application; or else, where several open one program, the path of
    /// its file, which is that application's alone.
    key: String,
}

/// The file name of the program `shortcut` opens, when it is a program:
/// `None` for a packaged application, and where the shortcut cannot be read
/// or opens something else.
fn program(shortcut: &Shortcut) -> Option<String> {
    if app_id_in(&shortcut.path).is_some() {
        return None;
    }
    let target = is_link(&shortcut.path)
        .then(|| shortcut.link().target)
        .flatten()?;
    let is_program = target
        .extension()
        .is_some_and(|extension| extension.eq_ignore_ascii_case("exe"));
    is_program
        .then(|| target.file_name().map(|name| name.to_string_lossy().to_lowercase()))
        .flatten()
}

/// What the `icons` table is to know each of `shortcuts` by, in their order.
fn keys(shortcuts: &[Shortcut]) -> Vec<String> {
    let programs: Vec<Option<String>> = shortcuts.iter().map(program).collect();
    let mut opened = HashMap::new();
    for name in programs.iter().flatten() {
        *opened.entry(name.clone()).or_insert(0usize) += 1;
    }
    shortcuts
        .iter()
        .zip(programs)
        .map(|(shortcut, name)| {
            name.filter(|name| opened.get(name.as_str()) == Some(&1))
                .unwrap_or_else(|| own_key(shortcut))
        })
        .collect()
}

/// The key of an application that no program of its own tells from the
/// others: that of its package, or the path of its file.
fn own_key(shortcut: &Shortcut) -> String {
    match app_id_in(&shortcut.path) {
        Some(app) => format!("app:{}", app.to_lowercase()),
        None => shortcut.path.to_string_lossy().to_lowercase(),
    }
}

/// A short text that is another one for every other `key`, made of its
/// letters alone.
fn mark(key: &str) -> String {
    let mut hash: u64 = 0xcbf2_9ce4_8422_2325;
    for byte in key.bytes() {
        hash ^= u64::from(byte);
        hash = hash.wrapping_mul(0x100_0000_01b3);
    }
    format!("{hash:016x}")
}

/// The name of the file the icon chosen for the application known by `key`
/// is kept under, in the folder `icons` of the configuration. It is made of
/// the name of the file `key` names, with what a file name cannot hold
/// left out; where nothing is left, as the letters are not English, or
/// where `taken`, the files of the other applications, has it already,
/// a mark made of `key` is added, so that no two applications keep their
/// icon in one file, where the one chosen last would be shown for both.
fn stored_name(key: &str, chosen: &std::path::Path, taken: &[String]) -> String {
    let stem = std::path::Path::new(key)
        .file_stem()
        .and_then(|stem| stem.to_str())
        .unwrap_or(key);
    let mut plain = String::new();
    for letter in stem.chars() {
        if letter.is_ascii_alphanumeric() {
            plain.push(letter.to_ascii_lowercase());
        } else if !plain.ends_with('_') {
            plain.push('_');
        }
    }
    let plain: String = plain.trim_matches('_').chars().take(40).collect();
    let plain = if plain.is_empty() { "icon" } else { plain.as_str() };
    let end = match chosen.extension().and_then(|end| end.to_str()) {
        Some("png") => ".png",
        _ => ".ico",
    };
    let mut name = format!("{plain}{end}");
    if taken.iter().any(|taken| taken.eq_ignore_ascii_case(&name)) {
        name = format!("{plain}-{}{end}", &mark(key)[..8]);
    }
    name
}

/// COM, initialized apartment-threaded on the thread that made this, for as
/// long as this lives.
struct Apartment;

impl Apartment {
    /// `Err` where the thread has COM in another mode, which is left alone.
    fn enter() -> anyhow::Result<Self> {
        // SAFETY: initializes COM for the calling thread alone, which `drop`
        // undoes.
        unsafe { CoInitializeEx(None, COINIT_APARTMENTTHREADED) }
            .ok()
            .context("COM is in another mode on the thread of the dialog")?;
        Ok(Self)
    }
}

impl Drop for Apartment {
    fn drop(&mut self) {
        // SAFETY: as `enter` says.
        unsafe { CoUninitialize() };
    }
}

/// Has the dialog of Windows open one file of the kinds `KINDS` names, on
/// the thread this is called on, and gives its path; `None` where it was
/// closed with nothing chosen or could not be opened.
fn choose_file(kind: &str) -> Option<PathBuf> {
    let _apartment = Apartment::enter().ok()?;
    let name: Vec<u16> = kind.encode_utf16().chain([0]).collect();
    let spec: Vec<u16> = KINDS.encode_utf16().chain([0]).collect();
    // SAFETY: COM is initialized for this thread; the dialog lives while it
    // is shown; the texts outlive the calls that read them; and the text of
    // the Shell is copied before it is freed, once.
    unsafe {
        let dialog: IFileOpenDialog =
            CoCreateInstance(&FileOpenDialog, None, CLSCTX_INPROC_SERVER).ok()?;
        let kinds = [COMDLG_FILTERSPEC {
            pszName: PCWSTR(name.as_ptr()),
            pszSpec: PCWSTR(spec.as_ptr()),
        }];
        dialog.SetFileTypes(&kinds).ok()?;
        dialog.SetFileTypeIndex(1).ok()?;
        let options = dialog.GetOptions().ok()?
            | FOS_FILEMUSTEXIST
            | FOS_PATHMUSTEXIST
            | FOS_FORCEFILESYSTEM;
        dialog.SetOptions(options).ok()?;
        // Closed without a choice, which is nothing to tell.
        if dialog.Show(None).is_err() {
            return None;
        }
        let item = dialog.GetResult().ok()?;
        let text = item.GetDisplayName(SIGDN_FILESYSPATH).ok()?;
        (!text.is_null()).then(|| {
            let path = PathBuf::from(std::ffi::OsString::from_wide(text.as_wide()));
            CoTaskMemFree(Some(text.0.cast()));
            path
        })
    }
}

/// Copies `picked` beside the configuration as `name`, and writes it to
/// the `icons` table for the application known by `key`; what went wrong
/// otherwise. Needs no window: the settings may have closed meanwhile.
fn keep(picked: &std::path::Path, name: &str, key: &str) -> Result<(), String> {
    let folder = config_dir()
        .ok_or("there is no place for a configuration")?
        .join("icons");
    std::fs::create_dir_all(&folder)
        .and_then(|()| std::fs::copy(picked, folder.join(name)).map(|_| ()))
        .map_err(|error| error.to_string())?;
    ConfigFile::change(|file| {
        file.set_in("icons", key, Some(toml_edit::Value::from(format!("icons/{name}"))));
        Ok(())
    })
}

/// The applications of the Start menu with their icons.
pub struct AppIconList {
    /// `None` until they were read.
    rows: Option<Vec<Row>>,
    /// The pointer state of the buttons of each row: the one that has an
    /// icon chosen, and the one that takes it away.
    buttons: Vec<[Interaction; 2]>,
    /// The focus of each button, for Tab to stop at.
    stops: Stops<(usize, bool)>,
    /// The icons the frame being drawn may still look for.
    icons: IconBudget,
    /// While the dialog of Windows is open.
    choosing: bool,
    /// Why the icon chosen last was not shown.
    failure: Option<SharedString>,
    /// Where the list is scrolled to.
    scroll: ScrollHandle,
    /// While the handle of the bar is held.
    dragging: bool,
    /// Where the bar was painted last, in window coordinates.
    track: Rc<Cell<Bounds<Pixels>>>,
}

impl AppIconList {
    fn new(cx: &mut Context<Self>) -> Self {
        cx.spawn(async move |this: WeakEntity<Self>, cx: &mut AsyncApp| {
            // The shortcuts are read, and told apart, on the thread of the
            // Shell, where COM is at home.
            let read = ShellThread::call(|| {
                let shortcuts = Shortcut::start_menu();
                let keys = keys(&shortcuts);
                shortcuts
                    .into_iter()
                    .zip(keys)
                    .map(|(shortcut, key)| Row { shortcut, key })
                    .collect::<Vec<_>>()
            });
            let rows = read.recv().await.unwrap_or_default();
            this.update(cx, |this, cx| this.take(rows, cx)).ok();
        })
        .detach();
        Self {
            rows: None,
            buttons: Vec::new(),
            stops: Stops::default(),
            icons: IconBudget::new(ICONS_PER_FRAME),
            choosing: false,
            failure: None,
            scroll: ScrollHandle::new(),
            dragging: false,
            track: Rc::default(),
        }
    }

    /// Keeps `rows`, with the buttons and the focus of each.
    fn take(&mut self, rows: Vec<Row>, cx: &mut Context<Self>) {
        let motion = cx.global::<Theme>().motion;
        self.buttons.clear();
        self.buttons.resize_with(rows.len(), || {
            [
                Interaction::new(&motion),
                Interaction::new(&motion),
            ]
        });
        self.rows = Some(rows);
        cx.notify();
    }

    /// Has the dialog of Windows open for the application at `index`.
    fn choose(&mut self, index: usize, cx: &mut Context<Self>) {
        if self.choosing || self.rows.as_ref().is_none_or(|rows| index >= rows.len()) {
            return;
        }
        self.choosing = true;
        self.failure = None;
        cx.notify();
        let Some(row) = self.rows.as_ref().and_then(|rows| rows.get(index)).cloned() else {
            self.choosing = false;
            return;
        };
        let (sent, answers) = async_channel::bounded::<Option<Result<(), String>>>(1);
        let kind = format!("{} ({KINDS})", Language::of(cx).say("Icon"));
        let key = row.key;
        // The files the other applications keep their chosen icons under.
        let taken: Vec<String> = Shell::config(cx)
            .icons
            .iter()
            .filter(|(other, _)| **other != key)
            .filter_map(|(_, kept)| kept.file_name().map(|name| name.to_string_lossy().into_owned()))
            .collect();
        let failed = format!("{}: ", Language::of(cx).say("The icon could not be kept"));
        // The dialog has its own thread, so that the shell goes on being
        // drawn and answered while it is open. It keeps the file itself:
        // the dialog takes the attention from the shell, which closes the
        // settings, and with them this list, before anything is chosen.
        std::thread::spawn(move || {
            let kept = choose_file(&kind)
                .map(|picked| keep(&picked, &stored_name(&key, &picked, &taken), &key));
            let _ = sent.send_blocking(kept);
        });
        let this = cx.entity().downgrade();
        // A task of the application, not of this list, which may be gone.
        App::spawn(cx, async move |cx: &mut AsyncApp| {
            let kept = answers.recv().await.ok().flatten();
            if matches!(kept, Some(Ok(()))) {
                let _ = cx.update(|cx| cx.defer(Shell::config_changed));
            }
            let _ = this.update(cx, |this, cx| {
                this.choosing = false;
                this.failure = kept
                    .and_then(|kept| kept.err())
                    .map(|error| SharedString::from(format!("{failed}{error}")));
                cx.notify();
            });
        })
        .detach();
        cx.notify();
    }

    /// Takes the icon chosen for the application at `index` away.
    fn reset(&mut self, index: usize, cx: &mut Context<Self>) {
        let Some(key) = self.rows.as_ref().and_then(|rows| rows.get(index)).map(|row| row.key.clone())
        else {
            return;
        };
        let kept = Shell::config(cx).icons.get(&key).cloned();
        match ConfigFile::change(|file| Ok(file.set_in("icons", &key, None))) {
            Ok(_) => {
                self.failure = None;
                cx.defer(Shell::config_changed);
            }
            Err(error) => self.failure = Some(error.into()),
        }
        // The copy beside the configuration goes with it; a file written by
        // hand, wherever it is, stays.
        if let (Some(directory), Some(kept)) = (config_dir(), kept) {
            let kept = directory.join(kept);
            if kept.starts_with(directory.join("icons")) {
                let _ = std::fs::remove_file(kept);
            }
        }
        cx.notify();
    }

    /// How high the rows of the list are together, with `gap` between them.
    fn content_height(&self, gap: Pixels) -> Pixels {
        let count = self.rows.as_ref().map_or(0, Vec::len);
        px(count as f32 * f32::from(ROW_HEIGHT) + count.saturating_sub(1) as f32 * f32::from(gap))
    }

    /// How high the list is: as high as its rows, and at most `LIST_HEIGHT`.
    fn shown_height(&self, gap: Pixels) -> Pixels {
        self.content_height(gap).min(LIST_HEIGHT)
    }

    /// How long the handle of the bar is: the share of the list that is
    /// shown, and `HANDLE_LEAST` at least.
    fn handle_height(&self, gap: Pixels) -> Pixels {
        let height = self.shown_height(gap);
        (height * f32::from(height) / f32::from(self.content_height(gap))).max(HANDLE_LEAST)
    }

    /// Has the list scrolled to `share` of its way down.
    fn scroll_to(&mut self, share: f32, gap: Pixels, cx: &mut Context<Self>) {
        let most = self.content_height(gap) - self.shown_height(gap);
        self.scroll
            .set_offset(point(px(0.), px(-share.clamp(0., 1.) * f32::from(most.max(px(0.))))));
        cx.notify();
    }

    /// The share of the way down the list that a pointer at `y` of the
    /// window asks for on the bar.
    fn share_under(&self, y: Pixels, gap: Pixels) -> f32 {
        let track = self.track.get();
        let handle = f32::from(self.handle_height(gap));
        let travel = f32::from(track.size.height) - handle;
        if travel <= 0. {
            return 0.;
        }
        ((f32::from(y) - f32::from(track.origin.y) - handle / 2.) / travel).clamp(0., 1.)
    }

    /// Follows the pointer while the handle of the bar is held.
    fn follow(&mut self, event: &MouseMoveEvent, gap: Pixels, cx: &mut Context<Self>) {
        if !self.dragging {
            return;
        }
        if event.pressed_button == Some(MouseButton::Left) {
            let share = self.share_under(event.position.y, gap);
            self.scroll_to(share, gap, cx);
        } else {
            self.dragging = false;
        }
    }

    /// The bar at the right of the list, where the list is longer than it
    /// is high: a handle as long as the share of the list that is shown,
    /// which a click or a drag takes the list where it is put.
    fn bar(&mut self, gap: Pixels, theme: &Theme, cx: &mut Context<Self>) -> Option<AnyElement> {
        let height = self.shown_height(gap);
        let way = f32::from(self.content_height(gap) - height);
        if way <= 0.5 {
            return None;
        }
        let handle = self.handle_height(gap);
        let shown = (-f32::from(self.scroll.offset().y) / way).clamp(0., 1.);
        let track = self.track.clone();
        let side = (BAR_WIDTH - HANDLE_WIDTH) / 2.;
        let bar = div()
            .id("app-icons-bar")
            .flex_none()
            .w(BAR_WIDTH)
            .h(height)
            .relative()
            .child(
                canvas(move |bounds, _, _| track.set(bounds), |_, _, _, _| {})
                    .absolute()
                    .size_full(),
            )
            .child(
                div()
                    .absolute()
                    .top(px(shown * f32::from(height - handle)))
                    .left(side)
                    .w(HANDLE_WIDTH)
                    .h(handle)
                    .rounded(theme.shape.full)
                    .bg(theme.colors.on_surface_variant.opacity(0.45)),
            )
            .on_mouse_down(
                MouseButton::Left,
                cx.listener(move |this, event: &MouseDownEvent, _, cx| {
                    this.dragging = true;
                    let share = this.share_under(event.position.y, gap);
                    this.scroll_to(share, gap, cx);
                }),
            );
        Some(bar.into_any_element())
    }

    /// A button of the row `index`: the one that has an icon chosen, or,
    /// with `true`, the one that takes it away.
    fn chip(
        &mut self,
        index: usize,
        reset: bool,
        theme: &Theme,
        text: SharedString,
        window: &mut Window,
        cx: &mut Context<Self>,
    ) -> Stateful<gpui::Div> {
        let place = usize::from(reset);
        let Some(state) = self
            .buttons
            .get_mut(index)
            .and_then(|pair| pair.get_mut(place))
            .map(|button| button.state(window))
        else {
            return div().id("app-icon-gone");
        };
        let (ground, color) = if reset {
            (theme.colors.surface_container_highest, theme.colors.on_surface_variant)
        } else {
            (theme.colors.secondary_container, theme.colors.primary)
        };
        let id = SharedString::from(format!("app-icon-{index}-{place}"));
        let button = div()
            .flex_none()
            .h(CHIP_HEIGHT)
            .px(theme.spacing.small)
            .flex()
            .items_center()
            .rounded(theme.shape.full)
            .bg(state_layer(theme, ground, state))
            .text_color(color)
            .child(one_line(text));
        let button = button
            .id(id)
            .keyboard_stop(&self.stops.of((index, reset), cx), window, cx)
            .on_click(cx.listener(move |this, _, _, cx| {
                if reset {
                    this.reset(index, cx);
                } else {
                    this.choose(index, cx);
                }
            }));
        Interaction::track(button, cx, move |this: &mut Self| {
            this.buttons.get_mut(index).and_then(|pair| pair.get_mut(place))
        })
    }

    /// The row of the application at `index`, with its icon once the budget
    /// of a frame allows it to be looked for.
    fn row(
        &mut self,
        index: usize,
        theme: &Theme,
        language: Language,
        window: &mut Window,
        cx: &mut Context<Self>,
    ) -> AnyElement {
        let Some(row) = self.rows.as_ref().and_then(|rows| rows.get(index)).cloned() else {
            return div().into_any_element();
        };
        let icons = cx.global::<AppIcons>();
        let known = icons.has(&row.shortcut.path);
        let image = if self.icons.allows(known) {
            icons.of_shortcut(&row.shortcut)
        } else {
            None
        };
        let replaced = Shell::config(cx).icons.contains_key(&row.key);
        let mut line = div()
            .flex_none()
            .h(ROW_HEIGHT)
            .px(theme.spacing.small)
            .flex()
            .items_center()
            .gap(theme.spacing.small)
            .rounded(theme.card_radius())
            .bg(theme.colors.surface_container)
            .children(image.map(|image| img(image).size(MARK).flex_none()))
            .child(div().flex_1().min_w_0().child(one_line(row.shortcut.name)))
            .child(self.chip(
                index,
                false,
                theme,
                language.say("Choose icon").into(),
                window,
                cx,
            ));
        if replaced {
            line = line.child(self.chip(
                index,
                true,
                theme,
                language.say("Reset").into(),
                window,
                cx,
            ));
        }
        line.into_any_element()
    }
}

impl Render for AppIconList {
    fn render(&mut self, window: &mut Window, cx: &mut Context<Self>) -> impl IntoElement {
        let theme: Theme = *cx.global::<Theme>();
        let language = Language::of(cx);
        let quiet = |text: &'static str| {
            div()
                .text_color(theme.colors.on_surface_variant)
                .child(text)
        };
        let gap = theme.spacing.tiny;
        let mut frame = div()
            .id("app-icons-frame")
            .flex()
            .flex_col()
            .w_full()
            .gap(gap)
            // The pointer is followed while the handle of the bar is held,
            // wherever it is over the list.
            .on_mouse_move(cx.listener(move |this, event: &MouseMoveEvent, _, cx| {
                this.follow(event, gap, cx);
            }))
            .on_mouse_up(
                MouseButton::Left,
                cx.listener(move |this, _, _, _| this.dragging = false),
            )
            .on_mouse_up_out(
                MouseButton::Left,
                cx.listener(move |this, _, _, _| this.dragging = false),
            );
        if let Some(failure) = self.failure.clone() {
            frame = frame.child(div().text_color(theme.colors.primary).child(failure));
        }
        self.icons.renew();
        let count = self.rows.as_ref().map(Vec::len);
        if let Some(count) = count {
            let mut list = div()
                .id("app-icons")
                .flex_1()
                .min_w_0()
                .max_h(LIST_HEIGHT)
                .overflow_y_scroll()
                .track_scroll(&self.scroll)
                .flex()
                .flex_col()
                .gap(gap)
                // The bar is drawn anew with the list it belongs to.
                .on_scroll_wheel(cx.listener(move |_, _: &ScrollWheelEvent, _, cx| cx.notify()));
            for index in 0..count {
                list = list.child(self.row(index, &theme, language, window, cx));
            }
            let empty = language.say("The Start menu holds no application.");
            frame = frame.children((count == 0).then(|| quiet(empty)));
            let bar = self.bar(gap, &theme, cx);
            frame = frame.children((count > 0).then(|| {
                div()
                    .flex()
                    .w_full()
                    .child(list)
                    .children(bar)
            }));
        } else {
            frame = frame.child(quiet("Reading\u{2026}"));
        }
        // The rows that went without their icon get it in the next frames.
        if self.icons.owed() {
            window.request_animation_frame();
        }
        frame
    }
}

/// A new list of the applications of the Start menu with their icons.
pub fn list(cx: &mut App) -> AnyView {
    cx.new(AppIconList::new).into()
}
'@
$probe = [System.IO.File]::ReadAllText((Join-Path $src 'modules/startup.rs'))
$nl = if ($probe.Contains("`r`n")) { "`r`n" } else { "`n" }
$appIconsFile = Join-Path $src 'modules/app_icons.rs'
if (Test-Path -LiteralPath $appIconsFile) { throw 'modules/app_icons.rs is there already' }
[System.IO.File]::WriteAllText($appIconsFile, (($appIcons -replace "`r?`n", $nl) + $nl))
"patched modules/app_icons.rs"
