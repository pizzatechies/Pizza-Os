#!/usr/bin/env bash
# Build the pizzatech-desktop .deb into dist/
set -euo pipefail
cd "$(dirname "$0")"

PKG=package/pizzatech-desktop
VERSION=$(awk '/^Version:/ {print $2}' "$PKG/DEBIAN/control")

# KDE colour scheme and its locked copy in /etc/xdg/kdeglobals (standard library only)
python3 tools/make_kde_colors.py

# Redraw the artwork from the logo if the art tools and brand fonts are here;
# otherwise the committed images are used as they are
if python3 -c "import cairocffi, fontTools, PIL" 2>/dev/null && [ -f tools/fonts/Syne-Bold.ttf ]; then
    python3 tools/make_art.py
fi

# apt repo config (written by ./apt-repo.sh setup): the source and its key ship together
KEYRING=$PKG/etc/apt/keyrings/pizzatech-archive-keyring.gpg
SOURCES=$PKG/etc/apt/sources.list.d/pizzatech.sources
if [ -f "$KEYRING" ] && [ -f "$SOURCES" ]; then
    :
elif [ -f "$KEYRING" ] || [ -f "$SOURCES" ]; then
    echo "Only one of $KEYRING and $SOURCES exists. Re-run ./apt-repo.sh setup <url>." >&2
    exit 1
else
    echo "Note: no apt repo set up (./apt-repo.sh setup <url>), so laptops won't get updates of this build." >&2
fi

# Every file under /etc is a conffile, so local admin edits survive upgrades
( cd "$PKG" && find etc -type f | sed 's|^|/|' | sort ) > "$PKG/DEBIAN/conffiles"

chmod 0755 "$PKG"/DEBIAN/postinst "$PKG"/DEBIAN/prerm "$PKG"/DEBIAN/postrm
find "$PKG" -path "$PKG/DEBIAN" -prune -o -type f -exec chmod 0644 {} +
find "$PKG" -type d -exec chmod 0755 {} +
# Helper programs must stay executable (a systemd unit cannot start a 0644 file)
for d in usr/lib/pizzatech usr/bin usr/sbin; do
    if [ -d "$PKG/$d" ]; then find "$PKG/$d" -type f -exec chmod 0755 {} +; fi
done

mkdir -p dist
dpkg-deb --root-owner-group --build "$PKG" "dist/pizzatech-desktop_${VERSION}_all.deb"
echo "Built dist/pizzatech-desktop_${VERSION}_all.deb"
