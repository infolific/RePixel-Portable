# Portable Windows edition

- New crate `repixel-portable` (L0). Called first in `repixel` and `repixel-cli`'s `main`: on Windows it points
  `REPIXEL_CONFIG_DIR` at `data\settings` and `CRAFT_AI_DIR` at `data\ai` beside the executable, so the settings,
  window placement, AI connections, request log, consent records and downloaded models (`data\ai\models`) all live
  in the app's folder. On by default with no marker file; `REPIXEL_PORTABLE=0` turns it off, variables already set
  win, and an unwritable program folder falls back to the per-user folders for that run with a warning.
- `packaging/windows/package.ps1` now makes only `RePixel-<version>-windows-<arch>-portable.zip`, holding one folder
  `RePixel\` (the same name every version, so a newer zip unzips onto an older copy) with the programs, notices and
  `README-portable.txt`. It refuses to package a `data` folder. The MSI (`repixel.wxs`, `test-install.ps1`) is gone:
  an installed copy of a portable-by-default program would write into its install folder.
- `packaging/windows/test-portable.ps1` checks a zip: one folder, runs from there, writes only inside it, and keeps
  the person's files when unzipped over again. `packages.yml` builds and checks the Windows zips only.
- Not covered: API keys for cloud connections, if any are added, still go to the Windows credential store (the AI
  layer's keychain); RePixel's own models need none. Model routes record absolute paths, so a moved folder may need
  its models downloaded again.
