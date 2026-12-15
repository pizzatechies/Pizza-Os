#!/bin/sh
# Runs inside the newly installed system (autoinstall late-command).
# Installs pizzatech-desktop, which brings the KDE Plasma desktop, the company
# theme and the security baseline. The Ubuntu packages it needs come from the
# copy that make-iso.sh put on the install media, so this works without
# internet. When there is internet, apt may use newer versions from the Ubuntu
# archive instead.
set -eu
DIR=/opt/pizzatech
LIST=/etc/apt/sources.list.d/pizzatech-install-media.list

echo "deb [trusted=yes] file:$DIR/deps ./" > "$LIST"
# Read only the media's index, keeping whatever lists the installer already fetched
apt-get update -o Dir::Etc::SourceList="$LIST" -o Dir::Etc::SourceParts=/dev/null \
    -o APT::Get::List-Cleanup=0
DEBIAN_FRONTEND=noninteractive apt-get install -y "$DIR"/pizzatech-desktop_*_all.deb

# Laptops use NetworkManager (Wi-Fi, VPN, the network icon in the panel), as
# Ubuntu Desktop does. The server installer set up systemd-networkd instead.
for f in /etc/netplan/*.yaml; do
    if [ -e "$f" ]; then mv "$f" "$f.installer-disabled"; fi
done
printf 'network:\n  version: 2\n  renderer: NetworkManager\n' > /etc/netplan/01-network-manager-all.yaml
chmod 600 /etc/netplan/01-network-manager-all.yaml
systemctl disable systemd-networkd.service systemd-networkd.socket \
    systemd-networkd-wait-online.service >/dev/null 2>&1 || true

rm -f "$LIST" /var/lib/apt/lists/*_opt_pizzatech_deps_*
rm -rf "$DIR"
