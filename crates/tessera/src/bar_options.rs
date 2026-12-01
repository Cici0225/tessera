// SPDX-License-Identifier: GPL-3.0-only
// Copyright (C) 2026 Tessera contributors.

//! What can be changed of a bar, said once for the menu the right button
//! opens on it and for its card in the settings, so the two offer the
//! same: each option, its answers, the one in force, and what an answer
//! writes to the configuration file.

use gpui::SharedString;

use crate::config::edit::ConfigFile;
use crate::config::{Config, DisplaySelector, Displays, Hiding, SpanAlign, SurfaceConfig};
use crate::i18n::Language;
use crate::platform::{DisplayName, ScreenEdge};

/// The thicknesses offered by name, in logical pixels.
const THICKNESSES: [(&str, f32); 3] = [("Thin", 32.), ("Medium", 48.), ("Thick", 64.)];

/// How much thicker or thinner a step makes a bar, and the least and the
/// most it can be made by steps.
const THICKNESS_STEP: f32 = 4.;
const THICKNESS_RANGE: (f32, f32) = (16., 200.);

/// The shares of its edge a bar can be given, longest first.
const LENGTHS: [f32; 4] = [1., 0.75, 0.5, 0.3];

/// How thick a bar is that is added.
pub const NEW_THICKNESS: f32 = 40.;

/// What an answer writes to a bar.
#[derive(Clone, Debug, PartialEq)]
pub enum BarChange {
    Edge(ScreenEdge),
    Thickness(f32),
    Hide(Hiding),
    Length(f32),
    Align(SpanAlign),
    Displays(Displays),
}

impl BarChange {
    /// Writes this to the surface at `surface` of `file`.
    pub fn write(&self, surface: usize, file: &mut ConfigFile) -> bool {
        match self {
            Self::Edge(edge) => file.set_surface_edge(surface, *edge),
            Self::Thickness(pixels) => file.set_surface_thickness(surface, *pixels),
            Self::Hide(hide) => file.set_surface_hide(surface, *hide),
            Self::Length(share) => file.set_surface_length(surface, *share),
            Self::Align(align) => file.set_surface_align(surface, *align),
            Self::Displays(displays) => file.set_surface_displays(surface, displays),
        }
    }
}

/// What of a bar an option changes.
#[derive(Clone, Copy, Debug, PartialEq, Eq, Hash)]
pub enum BarSetting {
    Edge,
    Thickness,
    Hiding,
    Length,
    Alignment,
    Displays,
}

impl BarSetting {
    /// What it is called, to be said in the language of the shell.
    pub fn title(self) -> &'static str {
        match self {
            Self::Edge => "Edge",
            Self::Thickness => "Thickness",
            Self::Hiding => "Hiding",
            Self::Length => "Length",
            Self::Alignment => "Alignment",
            Self::Displays => "Displays",
        }
    }

    /// A character of the icon font for the option and its answers.
    pub fn icon(self) -> &'static str {
        match self {
            Self::Edge => "\u{e740}",
            Self::Thickness => "\u{e9a6}",
            Self::Hiding => "\u{e7b3}",
            Self::Length => "\u{e8b9}",
            Self::Alignment => "\u{e8e3}",
            Self::Displays => "\u{e7f4}",
        }
    }
}

/// One answer of an option of a bar.
pub struct BarAnswer {
    pub label: SharedString,
    pub change: BarChange,
    pub chosen: bool,
}

/// Something of a bar that can be changed, with its answers, of which the
/// one in force is chosen, offered also where it is none of the usual
/// ones; steps a bar thicker or thinner are never chosen.
pub struct BarOption {
    pub setting: BarSetting,
    pub answers: Vec<BarAnswer>,
}

/// The options of `bar`, with the displays among `known` to choose from,
/// said in `language`. Where it stands along its edge is asked only of a
/// bar shorter than the edge.
pub fn bar_options(
    bar: &SurfaceConfig,
    known: &[DisplayName],
    language: Language,
) -> Vec<BarOption> {
    let mut options = vec![
        edges(bar, language),
        thickness(bar, language),
        hiding(bar, language),
        length(bar),
    ];
    if bar.length < 1. {
        options.push(alignment(bar, language));
    }
    options.push(displays(bar, known, language));
    options
}

/// What the answer at `at` of the option for `setting` of `bar` writes.
pub fn bar_change(
    bar: &SurfaceConfig,
    known: &[DisplayName],
    setting: BarSetting,
    at: usize,
) -> Option<BarChange> {
    // The language changes what the answers say, not what they write.
    let options = bar_options(bar, known, Language::default());
    let option = options
        .into_iter()
        .find(|option| option.setting == setting)?;
    option
        .answers
        .into_iter()
        .nth(at)
        .map(|answer| answer.change)
}

fn answer(label: impl Into<SharedString>, change: BarChange, chosen: bool) -> BarAnswer {
    BarAnswer {
        label: label.into(),
        change,
        chosen,
    }
}

fn edges(bar: &SurfaceConfig, language: Language) -> BarOption {
    let answers = ScreenEdge::ALL.map(|edge| {
        answer(
            language.say(edge_label(edge)),
            BarChange::Edge(edge),
            bar.edge == edge,
        )
    });
    BarOption {
        setting: BarSetting::Edge,
        answers: answers.into(),
    }
}

/// The thicknesses by name, in order with the one in force where it is
/// none of them, then a step thicker and a step thinner.
fn thickness(bar: &SurfaceConfig, language: Language) -> BarOption {
    let now = bar.thickness;
    let mut sizes: Vec<(Option<&'static str>, f32)> = { THICKNESSES.into_iter() }
        .map(|(name, pixels)| (Some(name), pixels))
        .collect();
    if !sizes.iter().any(|(_, pixels)| *pixels == now) {
        sizes.push((None, now));
        sizes.sort_by(|a, b| a.1.total_cmp(&b.1));
    }
    let named =
        |name: &'static str, pixels: f32| format!("{} \u{b7} {pixels} px", language.say(name));
    let mut answers: Vec<BarAnswer> = { sizes.into_iter() }
        .map(|(name, pixels)| {
            let label = name.map_or_else(|| format!("{pixels} px"), |name| named(name, pixels));
            answer(label, BarChange::Thickness(pixels), pixels == now)
        })
        .collect();
    for (name, step) in [("Thicker", THICKNESS_STEP), ("Thinner", -THICKNESS_STEP)] {
        let next = stepped(now, step);
        if next != now {
            answers.push(answer(named(name, next), BarChange::Thickness(next), false));
        }
    }
    BarOption {
        setting: BarSetting::Thickness,
        answers,
    }
}

fn hiding(bar: &SurfaceConfig, language: Language) -> BarOption {
    let answers = Hiding::ALL.map(|hide| {
        answer(
            language.say(hide.label()),
            BarChange::Hide(hide),
            bar.hide == hide,
        )
    });
    BarOption {
        setting: BarSetting::Hiding,
        answers: answers.into(),
    }
}

/// The shares of the edge, longest first, the one in force among them
/// where it is none of them.
fn length(bar: &SurfaceConfig) -> BarOption {
    let same = |share: f32| (bar.length - share).abs() < 0.005;
    let mut shares = LENGTHS.to_vec();
    if !shares.iter().copied().any(same) {
        shares.push(bar.length);
        shares.sort_by(|a, b| b.total_cmp(a));
    }
    let answers = { shares.into_iter() }
        .map(|share| {
            let label = format!("{}%", (share * 100.).round());
            answer(label, BarChange::Length(share), same(share))
        })
        .collect();
    BarOption {
        setting: BarSetting::Length,
        answers,
    }
}

fn alignment(bar: &SurfaceConfig, language: Language) -> BarOption {
    let answers = SpanAlign::ALL.map(|align| {
        answer(
            language.say(align.label()),
            BarChange::Align(align),
            bar.align == align,
        )
    });
    BarOption {
        setting: BarSetting::Alignment,
        answers: answers.into(),
    }
}

/// All displays, the primary one, the others, or one of `known`; the
/// displays in force where they are none of these.
fn displays(bar: &SurfaceConfig, known: &[DisplayName], language: Language) -> BarOption {
    let mut choices: Vec<(SharedString, Displays)> = vec![
        (language.say("All displays").into(), Displays::All),
        (language.say("Primary display").into(), Displays::Primary),
        (language.say("Other displays").into(), Displays::Others),
    ];
    let mut known = known.to_vec();
    known.sort_by_key(|display| display.position);
    for display in &known {
        let chosen = Displays::Chosen(vec![selector_for(display, &known)]);
        let label = format!("{} \u{b7} {}", display.position, display.friendly);
        choices.push((label.into(), chosen));
    }
    if !choices
        .iter()
        .any(|(_, displays)| *displays == bar.displays)
    {
        let label = language.say("Chosen displays").into();
        choices.push((label, bar.displays.clone()));
    }
    let answers = { choices.into_iter() }
        .map(|(label, displays)| {
            let chosen = displays == bar.displays;
            answer(label, BarChange::Displays(displays), chosen)
        })
        .collect();
    BarOption {
        setting: BarSetting::Displays,
        answers,
    }
}

/// What the menus and the settings call an edge.
pub fn edge_label(edge: ScreenEdge) -> &'static str {
    match edge {
        ScreenEdge::Top => "Top edge",
        ScreenEdge::Bottom => "Bottom edge",
        ScreenEdge::Left => "Left edge",
        ScreenEdge::Right => "Right edge",
    }
}

/// `thickness` a step of `step` thicker, within the range a bar can be
/// made by steps.
fn stepped(thickness: f32, step: f32) -> f32 {
    let (least, most) = THICKNESS_RANGE;
    let next = (thickness + step).clamp(least, most);
    // A bar outside the range is not moved the wrong way into it.
    let backwards = (next - thickness) * step < 0.;
    if backwards { thickness } else { next }
}

/// The edges of `display` no surface of `config` is at, the primary
/// display's where it is not known: a bar added there keeps clear of the
/// others.
pub fn free_edges(config: &Config, display: Option<&DisplayName>) -> Vec<ScreenEdge> {
    let primary = display.is_none_or(|display| display.primary);
    ScreenEdge::ALL
        .into_iter()
        .filter(|edge| {
            !config
                .surfaces
                .iter()
                .any(|surface| surface.edge == *edge && surface.displays.includes(display, primary))
        })
        .collect()
}

/// The edges no surface of `config` is at on any display: a bar added
/// there for every display keeps clear of the others.
pub fn unused_edges(config: &Config) -> Vec<ScreenEdge> {
    ScreenEdge::ALL
        .into_iter()
        .filter(|edge| config.surfaces.iter().all(|surface| surface.edge != *edge))
        .collect()
}

/// What names `display` among `known` for good: the name of its monitor
/// where no other has the same, and its position otherwise.
fn selector_for(display: &DisplayName, known: &[DisplayName]) -> DisplaySelector {
    let same = known
        .iter()
        .filter(|other| other.friendly.eq_ignore_ascii_case(&display.friendly))
        .count();
    let named = same == 1 && !display.friendly.is_empty() && !display.friendly.contains(['*', '?']);
    let selector = named.then(|| DisplaySelector::parse(&display.friendly).ok());
    match selector.flatten() {
        Some(DisplaySelector::Name(name)) => DisplaySelector::Name(name),
        _ => DisplaySelector::Position(display.position),
    }
}

#[cfg(test)]
mod tests {
    use super::*;

    fn display(friendly: &str, position: usize, primary: bool) -> DisplayName {
        DisplayName {
            device: format!(r"\\.\DISPLAY{position}"),
            friendly: friendly.to_owned(),
            position,
            primary,
        }
    }

    fn bar(text: &str) -> SurfaceConfig {
        let config: Config = toml::from_str(&format!("[[surface]]\n{text}")).unwrap();
        config.surfaces.into_iter().next().unwrap()
    }

    fn chosen(option: &BarOption) -> Vec<&str> {
        { option.answers.iter() }
            .filter(|answer| answer.chosen)
            .map(|answer| answer.label.as_ref())
            .collect()
    }

    #[test]
    fn every_option_shows_the_value_in_force_even_an_unusual_one() {
        let bar = bar("edge = \"top\"\nthickness = 40\nlength = 0.62\ndisplays = [\"LG*\"]\n");
        let options = bar_options(&bar, &[display("Main", 1, true)], Language::default());
        let settings: Vec<BarSetting> = options.iter().map(|option| option.setting).collect();
        assert_eq!(
            settings,
            [
                BarSetting::Edge,
                BarSetting::Thickness,
                BarSetting::Hiding,
                BarSetting::Length,
                BarSetting::Alignment,
                BarSetting::Displays,
            ]
        );
        for option in &options {
            assert_eq!(chosen(option).len(), 1, "{:?}", option.setting);
        }
        assert_eq!(chosen(&options[1]), ["40 px"]);
        assert_eq!(chosen(&options[3]), ["62%"]);
        assert_eq!(chosen(&options[5]), ["Chosen displays"]);
        // The unusual values stand in order among the usual ones.
        assert_eq!(options[1].answers[1].label.as_ref(), "40 px");
        assert_eq!(options[3].answers[2].label.as_ref(), "62%");
    }

    #[test]
    fn a_bar_along_its_whole_edge_is_not_asked_where_it_stands() {
        let bar = bar("edge = \"bottom\"\nthickness = 48\n");
        let options = bar_options(&bar, &[], Language::default());
        assert!(
            options
                .iter()
                .all(|option| option.setting != BarSetting::Alignment)
        );
        assert_eq!(chosen(&options[1]), ["Medium \u{b7} 48 px"]);
        assert_eq!(options[1].answers.len(), 5);
    }

    #[test]
    fn an_answer_is_found_by_its_option_and_place() {
        let bar = bar("edge = \"top\"\nthickness = 40\n");
        let known = [display("Main", 1, true)];
        assert_eq!(
            bar_change(&bar, &known, BarSetting::Edge, 2),
            Some(BarChange::Edge(ScreenEdge::Left))
        );
        assert_eq!(
            bar_change(&bar, &known, BarSetting::Displays, 3),
            Some(BarChange::Displays(Displays::Chosen(vec![
                DisplaySelector::Name("Main".into())
            ])))
        );
        assert_eq!(bar_change(&bar, &known, BarSetting::Alignment, 0), None);
    }

    #[test]
    fn a_bar_is_made_thicker_and_thinner_by_steps_within_its_range() {
        assert_eq!(stepped(40., 4.), 44.);
        assert_eq!(stepped(40., -4.), 36.);
        assert_eq!(stepped(198., 4.), 200.);
        assert_eq!(stepped(16., -4.), 16.);
        // A bar thinner than steps make one stays where it is.
        assert_eq!(stepped(10., -4.), 10.);
    }

    #[test]
    fn a_display_is_named_by_its_monitor_where_that_tells_it_apart() {
        let known = [
            display("DELL U2720Q", 1, true),
            display("LG HDR", 2, false),
            display("LG HDR", 3, false),
            display("2", 4, false),
        ];
        assert_eq!(
            selector_for(&known[0], &known),
            DisplaySelector::Name("DELL U2720Q".into())
        );
        assert_eq!(
            selector_for(&known[2], &known),
            DisplaySelector::Position(3)
        );
        // A name that reads as a position is written as the position.
        assert_eq!(
            selector_for(&known[3], &known),
            DisplaySelector::Position(4)
        );
    }

    #[test]
    fn a_bar_is_added_only_at_an_edge_no_bar_of_the_display_holds() {
        let text = "[[surface]]\nedge = \"top\"\nthickness = 40\n\
                    [[surface]]\nedge = \"bottom\"\nthickness = 40\ndisplays = \"primary\"\n";
        let config: Config = toml::from_str(text).unwrap();
        let main = display("Main", 1, true);
        let side = display("Side", 2, false);
        assert_eq!(
            free_edges(&config, Some(&main)),
            [ScreenEdge::Left, ScreenEdge::Right]
        );
        assert_eq!(
            free_edges(&config, Some(&side)),
            [ScreenEdge::Bottom, ScreenEdge::Left, ScreenEdge::Right]
        );
        // The settings, which add a bar for every display, keep clear of
        // a bar on any of them.
        assert_eq!(unused_edges(&config), [ScreenEdge::Left, ScreenEdge::Right]);
    }
}
