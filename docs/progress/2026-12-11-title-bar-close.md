# 2026-12-11 — The title bar's Close button closes the window

Where RePixel draws its own title bar with caption buttons, a click on Close did nothing. That is Windows, and Linux
desktops where the app draws the frame (seen on KDE Wayland). Minimize and Maximize worked, and File › Quit was the
only way out. On a Mac the traffic lights are the system's own and were not affected. martinus reported it and found
the cause in issue #7.

## Why

Craft's `TitleBar` acts on Minimize and Maximize itself, but it never closes the window. It reports a click on Close
in `TitleBarOutput::close_requested` and leaves closing to the app, so an app with unsaved work can ask first.
`title_bar::show` dropped that output (`let _ = TitleBar::new().show(…)`).

## The change

- `title_bar::show` returns `close_requested`.
- The app's title bar slot runs `FileCommands::Quit` when it is set. That is the same path as File › Quit: the window
  is asked to close, and `close_requested` saves the settings on the way out.

## Test

`the_title_bars_close_button_asks_the_window_to_close` (ui-egui, integration):
- **Setup:** it installs the framework's runtime with Windows' caption buttons, as the app's frame decision does
  there, and shows the app.
- **Action and check:** it clicks Close and checks that the window was asked to close (`ViewportCommand::Close`).
- **Without the fix:** it fails with "Close was clicked, yet the window was not asked to close".

The window test fixture installs no frame decision, so it shows no caption buttons. The test drives Craft's public
`Frames` over a context of its own instead.

## Checked on the Mac

- `cargo fmt --check`;
- `cargo clippy -p repixel-ui-egui --all-targets -D warnings`;
- `cargo test -p repixel-ui-egui`: 45 tests.

Not run here: the real window on Windows or Linux.
