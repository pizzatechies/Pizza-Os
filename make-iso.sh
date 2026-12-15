#!/usr/bin/env bash
# Build a Pizza Technologies OS installer ISO from an official Ubuntu Desktop ISO.
#
#   ./make-iso.sh ubuntu-26.04-desktop-amd64.iso
#
# Output: dist/pizzatech-os-<version>-amd64.iso
# Needs: xorriso  (sudo apt install xorriso)
set -euo pipefail
cd "$(dirname "$0")"

SRC_ISO=${1:?usage: $0 path/to/ubuntu-desktop.iso}
[ -f "$SRC_ISO" ] || { echo "ISO not found: $SRC_ISO" >&2; exit 1; }
command -v xorriso >/dev/null || { echo "Install xorriso first: sudo apt install xorriso" >&2; exit 1; }

if grep -q "CHANGE-ME" autoinstall/autoinstall.yaml; then
    echo "autoinstall/autoinstall.yaml still contains CHANGE-ME values. Edit it first." >&2
    exit 1
fi

if [ ! -f package/pizzatech-desktop/etc/apt/sources.list.d/pizzatech.sources ]; then
    echo "WARNING: no apt repo set up (./apt-repo.sh setup <url>). Laptops installed from" >&2
    echo "this ISO will never get pizzatech-desktop updates without re-imaging." >&2
fi

./build-deb.sh
VERSION=$(awk '/^Version:/ {print $2}' package/pizzatech-desktop/DEBIAN/control)
OUT="dist/pizzatech-os-${VERSION}-amd64.iso"
WORK=$(mktemp -d)
trap 'rm -rf "$WORK"' EXIT

# Pull out the GRUB menu and make every boot entry start the unattended install
xorriso -osirrox on -indev "$SRC_ISO" -extract /boot/grub/grub.cfg "$WORK/grub.cfg" 2>/dev/null
chmod u+w "$WORK/grub.cfg"
sed -i 's|\(linux\s\+/casper/vmlinuz\)|\1 autoinstall|' "$WORK/grub.cfg"
sed -i 's|menuentry "Try or Install Ubuntu"|menuentry "Install Pizza Technologies OS"|' "$WORK/grub.cfg"

mkdir -p "$WORK/pizzatech"
cp dist/pizzatech-desktop_*_all.deb "$WORK/pizzatech/"

# Repack, keeping the original BIOS/UEFI boot setup
xorriso -indev "$SRC_ISO" -outdev "$OUT" \
    -map autoinstall/autoinstall.yaml /autoinstall.yaml \
    -map "$WORK/pizzatech" /pizzatech \
    -map "$WORK/grub.cfg" /boot/grub/grub.cfg \
    -boot_image any replay

echo "Built $OUT"
echo "WARNING: booting this ISO ERASES the target disk without asking."
