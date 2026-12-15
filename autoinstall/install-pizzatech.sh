#!/bin/sh
# Runs inside the newly installed system (autoinstall late-command).
# Installs pizzatech-desktop, which brings the KDE Plasma desktop, the company
# theme and the security baseline. The Ubuntu packages it needs come from the
# copy that make-iso.sh put on the install media, so this works without
# internet. apt sees only that copy here: it is exactly the set make-iso.sh
# worked out, so the result is the same with or without internet, and nothing
# needs downloading. Newer versions arrive later with the normal updates.
set -eu
export DEBIAN_FRONTEND=noninteractive
DIR=/opt/pizzatech
LIST=$DIR/media.list
LISTS=$DIR/lists
mkdir -p "$LISTS/partial"
echo "deb [trusted=yes] file:$DIR/deps ./" > "$LIST"
media_apt() {
    apt-get -o Dir::Etc::SourceList="$LIST" -o Dir::Etc::SourceParts=/dev/null \
        -o Dir::State::Lists="$LISTS" "$@"
}
media_apt update
media_apt install -y "$DIR"/pizzatech-desktop_*_all.deb

# Laptops use NetworkManager (Wi-Fi, VPN, the network icon in the panel), as
# Ubuntu Desktop does. The server installer set up systemd-networkd instead.
for f in /etc/netplan/*.yaml; do
    if [ -e "$f" ]; then mv "$f" "$f.installer-disabled"; fi
done
printf 'network:\n  version: 2\n  renderer: NetworkManager\n' > /etc/netplan/01-network-manager-all.yaml
chmod 600 /etc/netplan/01-network-manager-all.yaml
systemctl disable systemd-networkd.service systemd-networkd.socket \
    systemd-networkd-wait-online.service >/dev/null 2>&1 || true

rm -rf "$DIR"
