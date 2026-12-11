#!/bin/sh
# Run by the .deb and the .rpm after RePixel is installed or removed: tells the desktop that its menu entry and icons
# changed. Each tool may be missing, and is then skipped.
if command -v update-desktop-database >/dev/null 2>&1; then
  update-desktop-database -q /usr/share/applications || true
fi
if command -v gtk-update-icon-cache >/dev/null 2>&1; then
  gtk-update-icon-cache -q -t -f /usr/share/icons/hicolor || true
fi
exit 0
