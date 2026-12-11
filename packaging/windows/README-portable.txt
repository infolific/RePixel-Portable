RePixel, portable edition for Windows 10 and 11
===============================================

Run repixel.exe. Nothing needs to be installed and nothing needs to be set up first.

Where your files are
--------------------
Everything RePixel keeps between runs is stored in the "data" folder next to repixel.exe. RePixel creates it
the first time it runs:

  data\settings   your preferences, export choices and window placement
  data\ai         the AI connections, the request log and the terms you accepted
  data\ai\models  the models you download (Fine detail alone is about 8 GB)

Nothing is written to your user profile's AppData folders.

Upgrading
---------
Unzip the new version and copy its RePixel folder over your existing one, replacing the files it asks about. The
download never contains a "data" folder or a settings file, so your settings and downloaded models are kept.

Moving or backing up
--------------------
Copy the whole RePixel folder, including "data". If a model reports it cannot be found after the folder was moved,
download it again from the model list.

Good to know
------------
- Put the folder somewhere you can write to, such as Documents or D:\Apps. If the folder cannot be written to
  (for example under C:\Program Files), RePixel keeps its files in the usual AppData folders for that run instead.
- Set REPIXEL_PORTABLE=0 to use the AppData folders on purpose. REPIXEL_CONFIG_DIR and CRAFT_AI_DIR, when set,
  still choose those folders themselves.
- Graphics drivers come from Windows and are not part of this folder.
- repixel-cli.exe, the command-line companion, uses the same data folder.
