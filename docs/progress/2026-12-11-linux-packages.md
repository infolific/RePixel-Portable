# 2026-12-11 — Linux packages

RePixel builds and passes its tests on Linux in CI, and someone has run it from source on KDE Wayland (issue #7, whose
Close-button bug is fixed). There was no Linux download, so this adds one: step 4 of the Windows and Linux plan, for
Linux.

## The packages

`packaging/linux/package.sh` builds `repixel` and `repixel-cli` for the machine's processor (x86_64 or aarch64) and
writes three packages to `dist/release/`, with the same files:

- `RePixel-<version>-linux-<arch>.tar.gz`: the programs with their menu entry and icons, to unpack anywhere;
- `.deb` and `.rpm`, made with nfpm (MIT) from `packaging/linux/nfpm.yaml`.

Each package holds:
- `/usr/bin/repixel` and `repixel-cli`;
- a menu entry, `io.github.juansebsol.repixel.desktop`, which opens PNG, JPEG, WebP and TIFF;
- the icons at 16–512 px;
- a software-centre description (AppStream) with the version and the commit's date;
- the licences, NOTICE and ATTRIBUTION.md.

**The id:** `io.github.juansebsol.repixel`, the Mac app's bundle id. The window tells the desktop it is `repixel`, the
name its settings use, and the menu entry names that as `StartupWMClass`, so the desktop matches the two.

**Which Linux:** the packages are built on Ubuntu 22.04, so they ask for glibc 2.35 or newer. The `.deb` depends on
`libc6 (>= 2.35)`, `libgcc-s1`, `libxkbcommon0` and `libvulkan1 | libegl1`; the `.rpm` asks for the same by library
name (`glibc >= 2.35`). The script checks both promises and stops if either breaks:
- the programs must link nothing beyond glibc and libgcc_s, since Wayland, X11 and the graphics driver are loaded
  while RePixel runs;
- they must need no newer glibc than 2.35.

**Icons:** `cargo xtask hicolor` makes `assets/app-icon/hicolor/` from the app icon, the way `cargo xtask ico` makes the
Windows icon: the rounded tile cut out and shrunk to each size. `cargo xtask icon` now writes these too, and a test
fails when the committed icons and the app icon disagree.

## CI

`package-windows.yml` becomes `packages.yml`, "Installers". It gains a Linux job for x86_64 on `ubuntu-22.04` and
aarch64 on `ubuntu-22.04-arm`. Each job:
1. installs the build packages and nfpm with the suite's shared actions;
2. runs `package.sh`;
3. runs `packaging/linux/test-install.sh`:
   - installs the `.deb` with apt, runs the installed `repixel-cli` (`--version`, `commands`), checks the menu entry,
     icon and description, removes the package and checks nothing is left;
   - does the same with the `.rpm` on Fedora (latest, in a container) with dnf;
   - unpacks the `.tar.gz` and runs it;
4. on a tag, checks the tag matches the version, as the Windows jobs do;
5. keeps the packages as `release-linux-<arch>`.

The release job now waits for Windows and Linux, so a version tag makes one draft with both. The release steps in
`packaging/README.md` are otherwise unchanged.

## Docs

- README: how to download and install on Linux, as a preview, with what it needs.
- `packaging/README.md`: a Linux section.
- `docs/development.md`: what a Linux build needs.
- The Windows and Linux plan: Linux packages built, and a Flatpak planned instead of an AppImage, as someone asked.
  The Flatpak needs the shared AI folder and the graphics card granted through the sandbox, and the window's id
  to match the package's.

## Checked

On the Mac:
- `cargo fmt --check`;
- clippy with `-D warnings` and the tests on `xtask` (7 passed, the new icon test included; the Windows icon is
  unchanged);
- the description template is well-formed XML;
- the shell scripts parse (`bash -n`).

Not run here:
- `package.sh` and `test-install.sh`, which need Linux. The pull request's run is their first; it also validates the
  menu entry (`desktop-file-validate`) and the description (`appstreamcli`).
- The window and the models on a Linux desktop with a graphics card.
