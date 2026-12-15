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

# Public edition (make-iso.sh --public): the disk was encrypted with an install
# passphrase that is printed in this ISO for anyone to read. Replace it with a
# random key that unlocks the disk on the first start only; then the owner
# chooses their own passphrase (pizzatech-first-boot-passphrase.service).
# Any failure here fails the install: never leave the published passphrase on a disk.
if [ -f "$DIR/public-install-passphrase" ]; then
    INSTALL_KEY=$DIR/public-install-passphrase
    line=$(grep -v '^[[:space:]]*#' /etc/crypttab | awk 'NF >= 2 {print $1, $2; exit}')
    name=${line%% *}
    src=${line#* }
    case $src in
        UUID=*) uuid=${src#UUID=} ;;
        *) uuid=$(blkid -s UUID -o value "$src") ;;
    esac
    if [ -z "$name" ] || [ -z "$uuid" ]; then echo "no encrypted disk in /etc/crypttab" >&2; exit 1; fi
    dev=$(blkid -U "$uuid")
    install -d -m 700 /etc/pizzatech /etc/cryptsetup-keys.d
    KEY=/etc/pizzatech/first-boot.key
    (umask 077; head -c 64 /dev/urandom > "$KEY")
    cryptsetup luksAddKey --key-file "$INSTALL_KEY" "$dev" "$KEY"
    cryptsetup open --test-passphrase --key-file "$KEY" "$dev"
    cryptsetup luksRemoveKey "$dev" "$INSTALL_KEY"
    if cryptsetup open --test-passphrase --key-file "$INSTALL_KEY" "$dev" 2>/dev/null; then
        echo "the install passphrase still unlocks the disk" >&2; exit 1
    fi
    echo "/dev/disk/by-uuid/$uuid" > /etc/pizzatech/first-boot-luks-device
    # systemd-cryptsetup looks for <volume name>.key here when /etc/crypttab
    # names no key. The initramfs may call the volume either name.
    items=""
    for n in "$name" "luks-$uuid"; do
        install -m 400 "$KEY" "/etc/cryptsetup-keys.d/$n.key"
        items="$items /etc/cryptsetup-keys.d/$n.key"
    done
    echo "install_items+=\"$items \"" > /etc/dracut.conf.d/90-pizzatech-first-boot.conf
    update-initramfs -u -k all
fi

rm -rf "$DIR"
