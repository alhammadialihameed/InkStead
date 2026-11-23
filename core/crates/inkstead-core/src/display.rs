// SPDX-License-Identifier: GPL-3.0-or-later

//! How the apps show themselves (M9): the custom toolbar, eye comfort and
//! e-ink mode.
//!
//! - The toolbar layout belongs to one device (a phone and a tablet want
//!   different tools), so the apps keep its JSON in their own storage. The
//!   core reads, cleans and writes it, so the three apps agree on the format.
//! - Eye comfort follows the person, so it lives in the library's synced
//!   settings under [`EYE_COMFORT_KEY`] (SYN-10).
//! - E-ink mode belongs to the screen of one device and stays local too;
//!   [`looks_like_eink`] lets an app offer it on a known e-ink device.

use serde_json::{Map, Value, json};

/// Every tool id a toolbar can hold. Each app offers the ones it has.
pub const TOOLBAR_TOOLS: &[&str] = &[
    "ballpoint",
    "fountain",
    "pencil",
    "highlighter",
    "calligraphy",
    "softpaint",
    "brush",
    "watercolor",
    "tape",
    "eraser",
    "lasso",
    "shapes",
    "text",
    "connector",
    "space",
    "laser",
    "measure",
    "more",
];

/// Most tools a toolbar holds.
pub const MAX_TOOLBAR_TOOLS: usize = 16;

/// The synced setting with the eye comfort choices.
pub const EYE_COMFORT_KEY: &str = "eyeComfort";

/// Where the toolbar sits.
#[derive(Clone, Copy, Debug, Default, PartialEq, Eq)]
pub enum ToolbarPosition {
    Top,
    Left,
    Right,
    /// The pen tray at the bottom centre.
    #[default]
    Floating,
}

impl ToolbarPosition {
    pub fn as_str(self) -> &'static str {
        match self {
            ToolbarPosition::Top => "top",
            ToolbarPosition::Left => "left",
            ToolbarPosition::Right => "right",
            ToolbarPosition::Floating => "floating",
        }
    }

    /// The position for a name; unknown names give the floating tray.
    pub fn parse(name: &str) -> Self {
        match name {
            "top" => ToolbarPosition::Top,
            "left" => ToolbarPosition::Left,
            "right" => ToolbarPosition::Right,
            _ => ToolbarPosition::Floating,
        }
    }
}

/// The tools on a device's toolbar, in order, and where it sits.
#[derive(Clone, Debug, PartialEq, Eq)]
pub struct ToolbarLayout {
    pub tools: Vec<String>,
    pub position: ToolbarPosition,
}

/// What an app offers: the tools it has, the ones it starts with and the
/// ones that cannot be taken off (such as the slot that opens every other
/// tool, so nothing gets out of reach).
#[derive(Clone, Debug, Default, PartialEq, Eq)]
pub struct ToolbarOffer {
    pub available: Vec<String>,
    pub defaults: Vec<String>,
    pub required: Vec<String>,
}

impl ToolbarOffer {
    fn has(&self, tool: &str) -> bool {
        TOOLBAR_TOOLS.contains(&tool)
            && (self.available.is_empty() || self.available.iter().any(|t| t == tool))
    }

    /// The layout a device starts with.
    pub fn default_layout(&self) -> ToolbarLayout {
        self.clean(ToolbarLayout {
            tools: self.defaults.clone(),
            position: ToolbarPosition::Floating,
        })
    }

    /// Drops tools the app doesn't have and repeats, keeps at most
    /// [`MAX_TOOLBAR_TOOLS`], puts back the required tools at the end, and
    /// falls back to the defaults when nothing is left.
    pub fn clean(&self, layout: ToolbarLayout) -> ToolbarLayout {
        let mut tools: Vec<String> = Vec::new();
        for tool in layout.tools {
            if self.has(&tool) && !tools.contains(&tool) {
                tools.push(tool);
            }
        }
        let required: Vec<&String> =
            self.required
                .iter()
                .filter(|t| self.has(t))
                .fold(Vec::new(), |mut list, t| {
                    if !list.contains(&t) {
                        list.push(t);
                    }
                    list
                });
        if tools.iter().all(|t| required.contains(&t)) {
            tools = self
                .defaults
                .iter()
                .filter(|t| self.has(t))
                .fold(Vec::new(), |mut list, t| {
                    if !list.contains(t) {
                        list.push(t.clone());
                    }
                    list
                });
        }
        let room = MAX_TOOLBAR_TOOLS
            .saturating_sub(required.iter().filter(|t| !tools.contains(t)).count());
        if tools.len() > room {
            // Cut optional tools from the end, never the required ones.
            let mut keep = Vec::with_capacity(room);
            let mut optional =
                room.saturating_sub(tools.iter().filter(|t| required.contains(t)).count());
            for tool in tools {
                if required.contains(&&tool) {
                    keep.push(tool);
                } else if optional > 0 {
                    optional -= 1;
                    keep.push(tool);
                }
            }
            tools = keep;
        }
        for tool in required {
            if !tools.contains(tool) {
                tools.push(tool.clone());
            }
        }
        ToolbarLayout {
            tools,
            position: layout.position,
        }
    }

    /// Reads a stored layout. Damaged or missing JSON gives the default
    /// layout; a layout from an older app version is cleaned.
    pub fn parse(&self, json: Option<&str>) -> ToolbarLayout {
        let Some(Value::Object(map)) = json.and_then(|j| serde_json::from_str(j).ok()) else {
            return self.default_layout();
        };
        let tools = match map.get("tools") {
            Some(Value::Array(list)) => list
                .iter()
                .filter_map(|v| v.as_str().map(str::to_owned))
                .collect(),
            _ => self.defaults.clone(),
        };
        let position = map
            .get("position")
            .and_then(Value::as_str)
            .map(ToolbarPosition::parse)
            .unwrap_or_default();
        self.clean(ToolbarLayout { tools, position })
    }
}

impl ToolbarLayout {
    /// The JSON the apps store, such as
    /// `{"v":1,"tools":["ballpoint","eraser","more"],"position":"left"}`.
    pub fn to_json(&self) -> String {
        json!({ "v": 1, "tools": self.tools, "position": self.position.as_str() }).to_string()
    }

    /// Moves the tool at `from` to `to` (both clamped), as a drag does.
    pub fn moved(mut self, from: usize, to: usize) -> Self {
        if from < self.tools.len() {
            let tool = self.tools.remove(from);
            let to = to.min(self.tools.len());
            self.tools.insert(to, tool);
        }
        self
    }
}

/// Eye comfort: a warm tint with less blue light over the app.
#[derive(Clone, Debug, PartialEq)]
pub struct EyeComfort {
    pub on: bool,
    /// 0 to 1.
    pub strength: f64,
    /// Only between `from_minute` and `to_minute`.
    pub scheduled: bool,
    /// Minutes after midnight, local time, 0 to 1439. The window may pass
    /// midnight (21:00 to 07:00); equal ends mean all day.
    pub from_minute: u32,
    pub to_minute: u32,
}

impl Default for EyeComfort {
    fn default() -> Self {
        EyeComfort {
            on: false,
            strength: 0.5,
            scheduled: false,
            from_minute: 21 * 60,
            to_minute: 7 * 60,
        }
    }
}

/// An overlay color, each part 0 to 1, drawn over the app with normal
/// blending.
#[derive(Clone, Copy, Debug, PartialEq)]
pub struct Tint {
    pub red: f64,
    pub green: f64,
    pub blue: f64,
    pub alpha: f64,
}

const MINUTES_PER_DAY: u32 = 24 * 60;
/// Overlay opacity at full strength: enough to cut most blue without
/// hiding the page.
const MAX_TINT_ALPHA: f64 = 0.4;

fn minute(value: Option<&Value>, fallback: u32) -> u32 {
    value
        .and_then(Value::as_u64)
        .filter(|m| *m < u64::from(MINUTES_PER_DAY))
        .map_or(fallback, |m| m as u32)
}

impl EyeComfort {
    /// Reads the synced value. Missing or damaged JSON gives the default
    /// (off); out-of-range numbers are clamped or replaced.
    pub fn parse(json: Option<&str>) -> Self {
        let defaults = EyeComfort::default();
        let Some(Value::Object(map)) = json.and_then(|j| serde_json::from_str(j).ok()) else {
            return defaults;
        };
        let strength = map
            .get("strength")
            .and_then(Value::as_f64)
            .filter(|s| s.is_finite())
            .map_or(defaults.strength, |s| s.clamp(0.0, 1.0));
        EyeComfort {
            on: map.get("on").and_then(Value::as_bool).unwrap_or(false),
            strength,
            scheduled: map
                .get("scheduled")
                .and_then(Value::as_bool)
                .unwrap_or(false),
            from_minute: minute(map.get("from"), defaults.from_minute),
            to_minute: minute(map.get("to"), defaults.to_minute),
        }
    }

    pub fn to_json(&self) -> String {
        let mut map = Map::new();
        map.insert("on".into(), Value::Bool(self.on));
        map.insert(
            "strength".into(),
            json!((self.strength.clamp(0.0, 1.0) * 100.0).round() / 100.0),
        );
        map.insert("scheduled".into(), Value::Bool(self.scheduled));
        map.insert("from".into(), json!(self.from_minute % MINUTES_PER_DAY));
        map.insert("to".into(), json!(self.to_minute % MINUTES_PER_DAY));
        Value::Object(map).to_string()
    }

    fn in_window(&self, minute: u32) -> bool {
        let (from, to, m) = (
            self.from_minute % MINUTES_PER_DAY,
            self.to_minute % MINUTES_PER_DAY,
            minute % MINUTES_PER_DAY,
        );
        match from.cmp(&to) {
            std::cmp::Ordering::Equal => true,
            std::cmp::Ordering::Less => (from..to).contains(&m),
            std::cmp::Ordering::Greater => m >= from || m < to,
        }
    }

    /// How strong the tint is at `minute` after midnight: 0 when off or
    /// outside the schedule.
    pub fn level_at(&self, minute: u32) -> f64 {
        if !self.on || (self.scheduled && !self.in_window(minute)) {
            0.0
        } else {
            self.strength.clamp(0.0, 1.0)
        }
    }

    /// Minutes from `minute` until the schedule next starts or ends, so an
    /// app can set one timer instead of checking all the time. `None` when
    /// nothing changes on its own.
    pub fn minutes_to_change(&self, minute: u32) -> Option<u32> {
        let (from, to) = (
            self.from_minute % MINUTES_PER_DAY,
            self.to_minute % MINUTES_PER_DAY,
        );
        if !self.on || !self.scheduled || from == to {
            return None;
        }
        let m = minute % MINUTES_PER_DAY;
        let until = |edge: u32| (edge + MINUTES_PER_DAY - m - 1) % MINUTES_PER_DAY + 1;
        Some(until(from).min(until(to)))
    }

    /// The overlay at `minute` after midnight.
    pub fn tint_at(&self, minute: u32) -> Tint {
        tint(self.level_at(minute))
    }
}

/// The warm overlay for a level from 0 to 1: an amber that keeps red,
/// takes some green and most of the blue.
pub fn tint(level: f64) -> Tint {
    let level = if level.is_finite() {
        level.clamp(0.0, 1.0)
    } else {
        0.0
    };
    Tint {
        red: 1.0,
        green: 0.58,
        blue: 0.16,
        alpha: (level * MAX_TINT_ALPHA * 1000.0).round() / 1000.0,
    }
}

/// Makers and product names of e-ink tablets and readers that run apps.
const EINK_NAMES: &[&str] = &[
    "onyx",
    "boox",
    "remarkable",
    "kobo",
    "pocketbook",
    "bigme",
    "boyue",
    "likebook",
    "meebook",
    "hanvon",
    "dasung",
    "ratta",
    "supernote",
    "tolino",
    "inkbook",
    "moaan",
    "inkpalm",
    "matepad paper",
];

/// Model codes of e-ink devices whose maker also makes LCD ones.
const EINK_MODELS: &[&str] = &[
    // Huawei MatePad Paper.
    "hmw-w09", "hmw-al00",
];

/// Whether a device with these build names (Android's `Build.MANUFACTURER`,
/// `BRAND`, `MODEL` and `DEVICE`, or HarmonyOS's `deviceInfo` fields) is a
/// known e-ink device. A guess: the app only offers e-ink mode, it never
/// turns it on by itself.
pub fn looks_like_eink(manufacturer: &str, brand: &str, model: &str, device: &str) -> bool {
    let fields = [manufacturer, brand, model, device].map(str::to_lowercase);
    fields.iter().any(|field| {
        EINK_NAMES.iter().any(|name| field.contains(name))
            || EINK_MODELS.iter().any(|code| field.starts_with(code))
    })
}

#[cfg(test)]
mod tests {
    use super::*;

    fn offer() -> ToolbarOffer {
        let s = |list: &[&str]| list.iter().map(|t| (*t).to_owned()).collect::<Vec<_>>();
        ToolbarOffer {
            available: s(&[
                "ballpoint",
                "fountain",
                "pencil",
                "highlighter",
                "eraser",
                "lasso",
                "text",
                "laser",
                "more",
            ]),
            defaults: s(&[
                "ballpoint",
                "fountain",
                "pencil",
                "highlighter",
                "eraser",
                "lasso",
                "more",
            ]),
            required: s(&["more"]),
        }
    }

    fn tools(layout: &ToolbarLayout) -> Vec<&str> {
        layout.tools.iter().map(String::as_str).collect()
    }

    #[test]
    fn missing_or_damaged_layout_gives_the_default() {
        let offer = offer();
        for json in [None, Some(""), Some("not json"), Some("[1,2]")] {
            let layout = offer.parse(json);
            assert_eq!(layout, offer.default_layout());
            assert_eq!(layout.position, ToolbarPosition::Floating);
            assert_eq!(tools(&layout).last(), Some(&"more"));
        }
    }

    #[test]
    fn layout_round_trips_through_json() {
        let offer = offer();
        let layout = ToolbarLayout {
            tools: vec!["text".into(), "eraser".into(), "more".into()],
            position: ToolbarPosition::Left,
        };
        let json = layout.to_json();
        assert_eq!(
            json,
            r#"{"v":1,"tools":["text","eraser","more"],"position":"left"}"#
        );
        assert_eq!(offer.parse(Some(&json)), layout);
        for position in [
            ToolbarPosition::Top,
            ToolbarPosition::Left,
            ToolbarPosition::Right,
            ToolbarPosition::Floating,
        ] {
            assert_eq!(ToolbarPosition::parse(position.as_str()), position);
        }
    }

    #[test]
    fn cleaning_drops_unknown_and_repeated_tools_and_keeps_required_ones() {
        let offer = offer();
        let layout = offer.parse(Some(
            r#"{"tools":["laser","laser","measure","warp","ballpoint"],"position":"sideways"}"#,
        ));
        // Measure is a real tool but this app doesn't have it.
        assert_eq!(tools(&layout), ["laser", "ballpoint", "more"]);
        assert_eq!(layout.position, ToolbarPosition::Floating);
    }

    #[test]
    fn an_empty_toolbar_falls_back_to_the_defaults() {
        let offer = offer();
        for json in [
            r#"{"tools":[]}"#,
            r#"{"tools":["more"]}"#,
            r#"{"tools":["warp"]}"#,
        ] {
            assert_eq!(offer.parse(Some(json)).tools, offer.default_layout().tools);
        }
    }

    #[test]
    fn a_long_toolbar_is_cut_without_losing_required_tools() {
        let offer = ToolbarOffer {
            available: vec![],
            defaults: vec!["ballpoint".into()],
            required: vec!["more".into()],
        };
        let all: Vec<String> = TOOLBAR_TOOLS.iter().map(|t| (*t).to_owned()).collect();
        let layout = offer.clean(ToolbarLayout {
            tools: all,
            position: ToolbarPosition::Top,
        });
        assert_eq!(layout.tools.len(), MAX_TOOLBAR_TOOLS);
        assert!(layout.tools.contains(&"more".to_owned()));
        assert_eq!(layout.tools[0], "ballpoint");
    }

    #[test]
    fn moving_a_tool_reorders_the_toolbar() {
        let layout = offer().default_layout();
        let moved = layout.clone().moved(0, 3);
        assert_eq!(
            tools(&moved),
            [
                "fountain",
                "pencil",
                "highlighter",
                "ballpoint",
                "eraser",
                "lasso",
                "more"
            ]
        );
        assert_eq!(moved.clone().moved(3, 0), layout);
        // Past the end goes to the end; a missing tool changes nothing.
        assert_eq!(
            tools(&layout.clone().moved(0, 99)).last(),
            Some(&"ballpoint")
        );
        assert_eq!(layout.clone().moved(99, 0), layout);
    }

    #[test]
    fn eye_comfort_defaults_to_off() {
        let comfort = EyeComfort::parse(None);
        assert_eq!(comfort, EyeComfort::default());
        assert_eq!(comfort.level_at(12 * 60), 0.0);
        assert_eq!(comfort.tint_at(0).alpha, 0.0);
        assert_eq!(EyeComfort::parse(Some("{broken")), EyeComfort::default());
    }

    #[test]
    fn eye_comfort_round_trips_and_clamps() {
        let comfort = EyeComfort {
            on: true,
            strength: 0.75,
            scheduled: true,
            from_minute: 22 * 60 + 30,
            to_minute: 6 * 60,
        };
        assert_eq!(EyeComfort::parse(Some(&comfort.to_json())), comfort);
        let odd = EyeComfort::parse(Some(r#"{"on":true,"strength":7,"from":5000,"to":-3}"#));
        assert_eq!(odd.strength, 1.0);
        assert_eq!(odd.from_minute, 21 * 60);
        assert_eq!(odd.to_minute, 7 * 60);
        assert!(!odd.scheduled);
    }

    #[test]
    fn the_schedule_can_pass_midnight() {
        let comfort = EyeComfort {
            on: true,
            strength: 0.5,
            scheduled: true,
            from_minute: 21 * 60,
            to_minute: 7 * 60,
        };
        assert_eq!(comfort.level_at(20 * 60 + 59), 0.0);
        assert_eq!(comfort.level_at(21 * 60), 0.5);
        assert_eq!(comfort.level_at(3 * 60), 0.5);
        assert_eq!(comfort.level_at(7 * 60), 0.0);
        let day = EyeComfort {
            from_minute: 9 * 60,
            to_minute: 17 * 60,
            ..comfort.clone()
        };
        assert_eq!(day.level_at(8 * 60), 0.0);
        assert_eq!(day.level_at(12 * 60), 0.5);
        assert_eq!(day.level_at(17 * 60), 0.0);
        let always = EyeComfort {
            from_minute: 60,
            to_minute: 60,
            ..comfort.clone()
        };
        assert_eq!(always.level_at(0), 0.5);
        let unscheduled = EyeComfort {
            scheduled: false,
            ..comfort
        };
        assert_eq!(unscheduled.level_at(12 * 60), 0.5);
    }

    #[test]
    fn minutes_to_change_point_at_the_next_edge() {
        let comfort = EyeComfort {
            on: true,
            strength: 0.5,
            scheduled: true,
            from_minute: 21 * 60,
            to_minute: 7 * 60,
        };
        assert_eq!(comfort.minutes_to_change(20 * 60), Some(60));
        assert_eq!(comfort.minutes_to_change(21 * 60), Some(10 * 60));
        assert_eq!(comfort.minutes_to_change(23 * 60), Some(8 * 60));
        assert_eq!(comfort.minutes_to_change(6 * 60 + 59), Some(1));
        assert_eq!(
            EyeComfort {
                scheduled: false,
                ..comfort.clone()
            }
            .minutes_to_change(0),
            None
        );
        assert_eq!(
            EyeComfort {
                on: false,
                ..comfort
            }
            .minutes_to_change(0),
            None
        );
    }

    #[test]
    fn the_tint_grows_with_the_level_and_cuts_blue_most() {
        assert_eq!(tint(0.0).alpha, 0.0);
        assert_eq!(tint(1.0).alpha, MAX_TINT_ALPHA);
        assert_eq!(tint(5.0).alpha, MAX_TINT_ALPHA);
        assert_eq!(tint(f64::NAN).alpha, 0.0);
        assert!(tint(0.5).alpha > tint(0.25).alpha);
        let t = tint(1.0);
        assert!(t.red > t.green && t.green > t.blue);
    }

    #[test]
    fn eye_comfort_is_kept_in_the_library_settings() {
        let dir = tempfile::tempdir().unwrap();
        let comfort = EyeComfort {
            on: true,
            strength: 0.3,
            scheduled: true,
            from_minute: 20 * 60,
            to_minute: 6 * 60 + 30,
        };
        {
            let lib = crate::Library::open(dir.path()).unwrap();
            assert_eq!(lib.eye_comfort().unwrap(), EyeComfort::default());
            lib.set_eye_comfort(&comfort).unwrap();
            assert_eq!(lib.eye_comfort().unwrap(), comfort);
        }
        let lib = crate::Library::open(dir.path()).unwrap();
        assert_eq!(lib.eye_comfort().unwrap(), comfort);
        assert_eq!(
            lib.setting(EYE_COMFORT_KEY).unwrap().as_deref(),
            Some(comfort.to_json().as_str())
        );
    }

    #[test]
    fn known_eink_devices_are_recognised() {
        assert!(looks_like_eink("ONYX", "MAX3", "MAX3", "MAX3"));
        assert!(looks_like_eink(
            "Onyx International",
            "BOOX",
            "NoteAir3C",
            "NoteAir3C"
        ));
        assert!(looks_like_eink(
            "reMarkable",
            "reMarkable",
            "Paper Pro",
            "ferrari"
        ));
        assert!(looks_like_eink(
            "Rakuten Kobo Inc.",
            "Kobo",
            "Elipsa",
            "kobo"
        ));
        assert!(looks_like_eink("Ratta", "Supernote", "A5X2", "manta"));
        assert!(looks_like_eink(
            "BIGME",
            "Bigme",
            "inkNote Color",
            "inknote"
        ));
        assert!(looks_like_eink("HUAWEI", "HUAWEI", "HMW-W09", "HWHMW"));
        assert!(!looks_like_eink("HUAWEI", "HUAWEI", "MRO-W00", "HWMRO"));
        assert!(!looks_like_eink(
            "Google",
            "google",
            "sdk_gphone64_arm64",
            "emu64a"
        ));
        assert!(!looks_like_eink("samsung", "samsung", "SM-X910", "gts9u"));
        assert!(!looks_like_eink("", "", "", ""));
    }
}
