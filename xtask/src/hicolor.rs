//! `cargo xtask hicolor`: the Linux icons, `assets/app-icon/hicolor/<side>x<side>/apps/<APP_ID>.png`, made from the
//! app icon (`assets/app-icon/repixel-1024.png`) as the Windows icon is ([`crate::ico`]): the rounded tile cut out and
//! shrunk to each size Linux desktops' icon theme (hicolor) holds. `cargo xtask icon` writes them too.
//! `packaging/linux/package.sh` installs the folder as `/usr/share/icons/hicolor`.

use crate::icon::Picture;
use std::path::Path;

/// RePixel's id on Linux: the name of its menu entry, its icon and its software-centre description, the same as the
/// Mac app's bundle id.
pub const APP_ID: &str = "io.github.juansebsol.repixel";
/// The sizes the icon theme holds an app icon at.
const SIZES: [usize; 8] = [16, 24, 32, 48, 64, 128, 256, 512];

/// Each size's file, relative to the hicolor folder, with its PNG bytes.
pub fn linux_icons(icon: &Picture) -> Result<Vec<(String, Vec<u8>)>, String> {
    crate::ico::check_size(icon)?;
    SIZES.iter().map(|&side| Ok((format!("{side}x{side}/apps/{APP_ID}.png"), crate::ico::tile_png(icon, side)?))).collect()
}

/// Writes the Linux icons for the app icon at `icon` into the hicolor folder `out`.
pub fn write(icon: &Path, out: &Path) -> Result<(), String> {
    for (file, bytes) in linux_icons(&crate::icon::read(icon)?)? {
        let path = out.join(file);
        if let Some(folder) = path.parent() {
            std::fs::create_dir_all(folder).map_err(|e| format!("{}: {e}", folder.display()))?;
        }
        std::fs::write(&path, bytes).map_err(|e| format!("{}: {e}", path.display()))?;
    }
    Ok(())
}

#[cfg(test)]
mod tests {
    use super::*;

    /// Every file under `dir`, relative to it.
    fn files(dir: &Path, under: &Path, out: &mut Vec<String>) {
        for entry in std::fs::read_dir(dir).into_iter().flatten().flatten() {
            let path = entry.path();
            if path.is_dir() {
                files(&path, under, out);
            } else if let Ok(relative) = path.strip_prefix(under) {
                out.push(relative.to_string_lossy().replace('\\', "/"));
            }
        }
    }

    /// The icons Linux desktops show are the current app icon: the committed folder holds exactly what
    /// `cargo xtask hicolor` makes from the committed app icon, so changing one without the other fails here.
    #[test]
    fn the_linux_icons_are_made_from_the_app_icon() {
        let dir = Path::new(env!("CARGO_MANIFEST_DIR")).join("../assets/app-icon");
        let icon = crate::icon::read(&dir.join("repixel-1024.png"));
        assert!(icon.is_ok(), "{:?}", icon.as_ref().err());
        let Ok(icon) = icon else { return };
        let made = linux_icons(&icon);
        assert!(made.is_ok(), "{:?}", made.as_ref().err());
        let Ok(made) = made else { return };
        let hicolor = dir.join("hicolor");
        let mut committed = Vec::new();
        files(&hicolor, &hicolor, &mut committed);
        committed.sort();
        let mut names: Vec<String> = made.iter().map(|(file, _)| file.clone()).collect();
        names.sort();
        assert_eq!(committed, names, "assets/app-icon/hicolor holds other files: run `cargo xtask hicolor`");
        for (file, bytes) in made {
            let on_disk = std::fs::read(hicolor.join(&file)).unwrap_or_default();
            assert!(on_disk == bytes, "assets/app-icon/hicolor/{file} is out of date: run `cargo xtask hicolor`");
        }
    }
}
