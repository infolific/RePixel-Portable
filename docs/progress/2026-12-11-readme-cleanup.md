# 2026-12-11 — A shorter README

The README had grown into a list of everything RePixel does, with long paragraphs of requirements and caveats.
The owner asked for a README that reads like a professional open-source project: what it is, what it looks like, how
to get it, what it needs, and where the details are.

## The README now

- A header with the tagline, badges (latest release, CI, licence) and links to the sections.
- The screenshot and the Fine detail example, as before, with the photo's credit.
- **Features**, one line each.
- **Models**: one table of the six upscaling models, what each is for and its scale.
- **Download**: one table for macOS, Windows and Linux, and one sentence on the unsigned first launch.
- **System requirements**: one table per system for the upscaling models and Fine detail, then a **Tested on** table:
  General on an Apple M4, Fine detail on an M4 and on an RTX 3070, and the app on Linux (KDE on Wayland).
- **Command line**: four example commands; the rest is in docs/automation.md.
- **Build from source**, **Documentation** and **License**, with the note that RePixel is independent of Storytold.

What moved out was already in the docs, so nothing was lost:
- the unread-card choice and the 8 GB card's first-tile margin: docs/hardware-support.md;
- the download and install sizes: docs/model-support.md and docs/automation.md;
- the per-pixel speeds: docs/hardware-support.md.

## Linux

The old README said Fine detail on Linux "has not been tested there", which read as if RePixel itself had not run on
Linux. It has: the window on KDE on Wayland, and the packages in CI. Fine detail is still refused on Linux in code
(`crates/inference/src/room.rs`), so the README now says it is not available there yet.

docs/hardware-support.md said "Nothing has run on Linux". It now says what has: the window from source on one desktop,
and the packages installed and their CLI run on GitHub's machines, with no model measured.

## Checked

- Every relative link and image in the README points to a file in the repository.
- The CLI examples were checked against `repixel-cli --help`.
