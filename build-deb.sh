#!/usr/bin/env bash
# Build the pizzatech-desktop .deb into dist/
set -euo pipefail
cd "$(dirname "$0")"

PKG=package/pizzatech-desktop
VERSION=$(awk '/^Version:/ {print $2}' "$PKG/DEBIAN/control")

# Regenerate artwork if the generator is available
if python3 -c "import cairocffi" 2>/dev/null; then
    python3 tools/make_art.py
fi

# Every file under /etc is a conffile, so local admin edits survive upgrades
( cd "$PKG" && find etc -type f | sed 's|^|/|' | sort ) > "$PKG/DEBIAN/conffiles"

chmod 0755 "$PKG"/DEBIAN/postinst "$PKG"/DEBIAN/prerm "$PKG"/DEBIAN/postrm
find "$PKG" -path "$PKG/DEBIAN" -prune -o -type f -exec chmod 0644 {} +
find "$PKG" -type d -exec chmod 0755 {} +

mkdir -p dist
dpkg-deb --root-owner-group --build "$PKG" "dist/pizzatech-desktop_${VERSION}_all.deb"
echo "Built dist/pizzatech-desktop_${VERSION}_all.deb"
