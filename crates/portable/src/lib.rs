//! Portable mode: everything RePixel keeps between runs lives in a `data` folder beside the program.
//!
//! RePixel and the Craft libraries under it choose their folders from environment variables before falling back to
//! the per-user ones (`%APPDATA%`, `%LOCALAPPDATA%`):
//!
//! | What | Variable | Portable folder |
//! |---|---|---|
//! | Settings and window placement (`settings.toml`, `windows.toml`) | `REPIXEL_CONFIG_DIR` | `data\settings` |
//! | AI connections, request log, consent records, downloaded models | `CRAFT_AI_DIR` | `data\ai` (models in `data\ai\models`) |
//!
//! [`enable`] points those variables at the `data` folder beside the executable, so nothing has to be created by
//! hand: unzip the folder and run. The release zip never contains a `data` folder, so copying a newer version over an
//! older one replaces the programs and leaves the settings and models alone.
//!
//! Portable mode is on by default on Windows. `REPIXEL_PORTABLE=0` turns it off (the per-user folders are used, as
//! upstream RePixel does) and `REPIXEL_PORTABLE=1` turns it on elsewhere. A variable that is already set is left as
//! it is, so `REPIXEL_CONFIG_DIR` or `CRAFT_AI_DIR` can still point one part somewhere else. When the program's
//! folder cannot be written to (unzipped under `Program Files`, say), portable mode is skipped for that run and the
//! reason is returned.

#![deny(unsafe_code)]
// No panic path in production code: malformed input reports an error (Craft house rules).
#![deny(clippy::unwrap_used, clippy::expect_used, clippy::panic, clippy::unimplemented, clippy::todo, clippy::unreachable)]

use std::ffi::OsString;
use std::path::{Path, PathBuf};

/// The folder beside the executable that holds everything portable mode keeps.
pub const DATA_DIR: &str = "data";
/// Where the settings go, inside [`DATA_DIR`].
pub const SETTINGS_DIR: &str = "settings";
/// Where the AI files and models go, inside [`DATA_DIR`].
pub const AI_DIR: &str = "ai";
/// Turns portable mode off (`0`, `false`, `no`, `off`) or on (anything else).
pub const SWITCH_ENV: &str = "REPIXEL_PORTABLE";
/// The settings folder variable (craft-settings, `<APP>_CONFIG_DIR` for the app id `repixel`).
pub const SETTINGS_ENV: &str = "REPIXEL_CONFIG_DIR";
/// The AI folder variable (craft-ai-native `paths::DIR_ENV`).
pub const AI_ENV: &str = "CRAFT_AI_DIR";

/// Whether this run is portable, and why not when it is not.
#[derive(Debug, Clone, PartialEq, Eq)]
pub enum Mode {
    /// The settings and AI files are kept under `data`.
    Portable {
        /// The `data` folder beside the executable.
        data: PathBuf,
    },
    /// Not on this system unless `REPIXEL_PORTABLE=1` asks for it.
    NotThisSystem,
    /// `REPIXEL_PORTABLE` turned it off.
    TurnedOff,
    /// The executable's folder is unknown.
    NoProgramFolder,
    /// The `data` folder could not be created or written to; the per-user folders are used instead.
    NotWritable {
        /// The folder that was tried.
        data: PathBuf,
        /// Why it could not be used.
        error: String,
    },
}

impl Mode {
    /// A line for the log or the terminal when portable mode was wanted but could not be used.
    pub fn warning(&self) -> Option<String> {
        match self {
            Mode::NotWritable { data, error } => Some(format!(
                "portable mode is off for this run: {} cannot be written to ({error}); settings and models are kept in the usual per-user folders",
                data.display()
            )),
            Mode::NoProgramFolder => Some("portable mode is off for this run: the program's folder is unknown".to_owned()),
            _ => None,
        }
    }
}

/// What [`decide`] chose: the mode, and the variables to set for it.
#[derive(Debug, Clone, PartialEq, Eq)]
pub struct Decision {
    /// Whether the run is portable.
    pub mode: Mode,
    /// The variables to set, each only where it is not set already.
    pub vars: Vec<(&'static str, PathBuf)>,
}

/// The rules, with everything they look at passed in: `exe` is the running executable, `env` reads a variable,
/// `windows` is whether this is Windows, and `writable` creates the folder and checks a file can be written in it.
pub fn decide(exe: Option<&Path>, env: &dyn Fn(&str) -> Option<OsString>, windows: bool, writable: &dyn Fn(&Path) -> Result<(), String>) -> Decision {
    let off = |mode| Decision { mode, vars: Vec::new() };
    match env(SWITCH_ENV).map(|v| v.to_string_lossy().trim().to_ascii_lowercase()) {
        Some(v) if matches!(v.as_str(), "0" | "false" | "no" | "off") => return off(Mode::TurnedOff),
        Some(v) if !v.is_empty() => {}
        _ if windows => {}
        _ => return off(Mode::NotThisSystem),
    }
    let Some(program) = exe.and_then(Path::parent) else { return off(Mode::NoProgramFolder) };
    let data = program.join(DATA_DIR);
    if let Err(error) = writable(&data) {
        return off(Mode::NotWritable { data, error });
    }
    let mut vars = Vec::new();
    // An empty REPIXEL_CONFIG_DIR means "keep settings in memory": it counts as set.
    if env(SETTINGS_ENV).is_none() {
        vars.push((SETTINGS_ENV, data.join(SETTINGS_DIR)));
    }
    // The AI layer ignores an empty CRAFT_AI_DIR, so an empty one is replaced.
    if env(AI_ENV).is_none_or(|v| v.is_empty()) {
        vars.push((AI_ENV, data.join(AI_DIR)));
    }
    Decision { mode: Mode::Portable { data }, vars }
}

/// Creates `dir` if needed and checks a file can be written in it.
pub fn ensure_writable(dir: &Path) -> Result<(), String> {
    std::fs::create_dir_all(dir).map_err(|e| e.to_string())?;
    let probe = dir.join(".repixel-write-test");
    std::fs::write(&probe, b"").map_err(|e| e.to_string())?;
    let _ = std::fs::remove_file(&probe);
    Ok(())
}

/// Turns portable mode on for this process when the rules say so (see the crate docs) and returns what was chosen.
///
/// Call it first thing in `main`, before any other thread starts and before anything reads the settings or the AI
/// store: it sets the process's environment.
pub fn enable() -> Mode {
    let exe = std::env::current_exe().ok();
    let decision = decide(exe.as_deref(), &|name| std::env::var_os(name), cfg!(windows), &ensure_writable);
    set_vars(&decision.vars);
    decision.mode
}

#[allow(unsafe_code)]
fn set_vars(vars: &[(&'static str, PathBuf)]) {
    for (name, value) in vars {
        // SAFETY: `enable` is documented to run first in `main`, while the process has a single thread, so nothing
        // can be reading or writing the environment at the same time.
        unsafe { std::env::set_var(name, value) };
    }
}

#[cfg(test)]
mod tests {
    use super::*;
    use std::collections::HashMap;

    fn env_of(pairs: &[(&str, &str)]) -> impl Fn(&str) -> Option<OsString> + use<> {
        let map: HashMap<String, OsString> = pairs.iter().map(|(k, v)| ((*k).to_owned(), OsString::from(v))).collect();
        move |name| map.get(name).cloned()
    }

    fn ok(_: &Path) -> Result<(), String> {
        Ok(())
    }

    const EXE: &str = "/apps/RePixel/repixel.exe";

    #[test]
    fn on_windows_both_folders_go_inside_the_program_folder_with_nothing_set_by_hand() {
        let d = decide(Some(Path::new(EXE)), &env_of(&[]), true, &ok);
        let program = Path::new(EXE).parent().map(Path::to_path_buf).unwrap_or_default();
        assert!(matches!(&d.mode, Mode::Portable { data } if data.starts_with(&program)));
        let names: Vec<&str> = d.vars.iter().map(|(n, _)| *n).collect();
        assert!(names.contains(&SETTINGS_ENV) && names.contains(&AI_ENV));
        assert!(d.vars.iter().all(|(_, p)| p.starts_with(&program)));
        // Settings and models must not share a folder: each library owns its own.
        assert_ne!(d.vars[0].1, d.vars[1].1);
    }

    #[test]
    fn a_variable_set_by_the_person_wins() {
        let d = decide(Some(Path::new(EXE)), &env_of(&[(SETTINGS_ENV, "D:/elsewhere"), (AI_ENV, "")]), true, &ok);
        let names: Vec<&str> = d.vars.iter().map(|(n, _)| *n).collect();
        assert!(!names.contains(&SETTINGS_ENV), "an explicit settings folder is kept");
        assert!(names.contains(&AI_ENV), "an empty AI folder means the default, so it is replaced");
    }

    #[test]
    fn the_switch_turns_it_off_on_windows_and_on_elsewhere() {
        assert_eq!(decide(Some(Path::new(EXE)), &env_of(&[(SWITCH_ENV, "0")]), true, &ok).mode, Mode::TurnedOff);
        assert_eq!(decide(Some(Path::new(EXE)), &env_of(&[]), false, &ok).mode, Mode::NotThisSystem);
        assert!(matches!(decide(Some(Path::new(EXE)), &env_of(&[(SWITCH_ENV, "1")]), false, &ok).mode, Mode::Portable { .. }));
    }

    #[test]
    fn an_unwritable_program_folder_falls_back_and_sets_nothing() {
        let d = decide(Some(Path::new(EXE)), &env_of(&[]), true, &|_| Err("read-only".to_owned()));
        assert!(matches!(d.mode, Mode::NotWritable { .. }));
        assert!(d.vars.is_empty());
        assert!(d.mode.warning().is_some());
    }

    #[test]
    fn the_write_check_creates_the_folder_and_leaves_no_file() -> Result<(), String> {
        let tmp = tempfile::tempdir().map_err(|e| e.to_string())?;
        let data = tmp.path().join("RePixel").join(DATA_DIR);
        ensure_writable(&data)?;
        assert!(data.is_dir());
        assert_eq!(std::fs::read_dir(&data).map_err(|e| e.to_string())?.count(), 0);
        Ok(())
    }
}
