#!/usr/bin/env bash
# Build a Pizza Technologies OS installer ISO from the official Ubuntu Server ISO.
# The installer puts stock Ubuntu Server on the disk, then pizzatech-desktop,
# which brings the KDE Plasma desktop and the company theme. Everything comes
# from the ISO, so installing needs no internet.
#
#   ./make-iso.sh --public                   public ISO: each owner sets their own passwords
#   ./make-iso.sh --demo                     demo ISO with known passwords, for trying it out
#   ./make-iso.sh [ubuntu-live-server.iso]   staff ISO from autoinstall/autoinstall.yaml
#
# With no Ubuntu ISO given, it downloads Ubuntu $UBUNTU_RELEASE Server into dist/ and
# checks it against Ubuntu's signed checksums. --demo fills in known demo passwords
# instead of the CHANGE-ME values. Never put a demo ISO on real staff laptops.
# --public needs no CHANGE-ME values: the installer asks for the owner's name and
# password, and the owner chooses the disk passphrase on the first start. It
# holds no secrets, so it is the one to publish for download.
# Downloaded Ubuntu packages are kept in dist/iso-cache/ for the next build.
#
# Output: dist/pizzatech-os-<version>[-DEMO|-STAFF]-amd64.iso (public: no suffix)
# Needs:  sudo apt install xorriso squashfs-tools apt-utils dpkg-dev binutils curl openssl gpgv cpio
set -euo pipefail
cd "$(dirname "$0")"

UBUNTU_RELEASE=26.04
UBUNTU_ISO=ubuntu-26.04.1-live-server-amd64.iso
UBUNTU_URL=https://releases.ubuntu.com/$UBUNTU_RELEASE
UBUNTU_KEYRING=/usr/share/keyrings/ubuntu-archive-keyring.gpg   # includes the CD image key
ARCHIVE=http://archive.ubuntu.com/ubuntu
DEMO_PASSWORD=pizzademo
# Encrypts the disk during a public install only. It is published here, so
# install-pizzatech.sh removes it from the disk before the install finishes.
PUBLIC_INSTALL_PASSPHRASE=pizzatech-public-install

die() { echo "make-iso: $*" >&2; exit 1; }

demo=0
public=0
src=""
for arg in "$@"; do
    case $arg in
        --demo) demo=1 ;;
        --public) public=1 ;;
        -h|--help) sed -n '2,18p' "$0" | sed 's/^# \{0,1\}//'; exit 0 ;;
        -*) die "unknown option $arg" ;;
        *) src=$arg ;;
    esac
done

for tool in xorriso unsquashfs apt-get apt-ftparchive dpkg-deb readelf curl openssl gpgv sha256sum cpio gzip; do
    command -v "$tool" >/dev/null ||
        die "$tool is missing: sudo apt install xorriso squashfs-tools apt-utils dpkg-dev binutils curl openssl gpgv cpio"
done

# --- Installer answers --------------------------------------------------------
WORK=$(mktemp -d)
trap 'rm -rf "$WORK"' EXIT
cp autoinstall/autoinstall.yaml "$WORK/autoinstall.yaml"
[ "$demo$public" = 11 ] && die "choose --demo or --public, not both"
if [ "$public" = 1 ]; then
    # No preset account: the installer's profile screen asks the owner
    sed -i -e '/^  identity:/,/^    password:/d' \
           -e 's|^  interactive-sections: \[\].*|  interactive-sections: [identity]   # the owner types their name and password|' \
           -e "s|\"CHANGE-ME-initial-disk-passphrase\"|\"$PUBLIC_INSTALL_PASSPHRASE\"|" "$WORK/autoinstall.yaml"
    grep -q 'interactive-sections: \[identity\]' "$WORK/autoinstall.yaml" ||
        die "could not make the identity section interactive"
    printf '%s' "$PUBLIC_INSTALL_PASSPHRASE" > "$WORK/public-install-passphrase"
fi
if [ "$demo" = 1 ]; then
    hash=$(openssl passwd -6 "$DEMO_PASSWORD")
    sed -i -e "s|\"\\\$6\\\$CHANGE-ME[^\"]*\"|\"$hash\"|" \
           -e "s|\"CHANGE-ME-initial-disk-passphrase\"|\"$DEMO_PASSWORD\"|" \
           -e "s|hostname: pizzatech-laptop|hostname: pizzatech-demo|" "$WORK/autoinstall.yaml"
fi
if grep -v '^[[:space:]]*#' "$WORK/autoinstall.yaml" | grep -q "CHANGE-ME"; then
    die "autoinstall/autoinstall.yaml still contains CHANGE-ME values. Edit it, or use --public or --demo."
fi
grep -q PIZZATECH-DISK "$WORK/autoinstall.yaml" ||
    die "autoinstall.yaml lost its PIZZATECH-DISK placeholder; the disk safety check needs it"

if [ ! -f package/pizzatech-desktop/etc/apt/sources.list.d/pizzatech.sources ]; then
    echo "WARNING: no apt repo set up (./apt-repo.sh setup <url>). Laptops installed from" >&2
    echo "this ISO will never get pizzatech-desktop updates without re-imaging." >&2
fi

# --- Ubuntu ISO ---------------------------------------------------------------
mkdir -p dist
if [ -z "$src" ]; then
    src=dist/$UBUNTU_ISO
    curl -fsS -o dist/SHA256SUMS "$UBUNTU_URL/SHA256SUMS"
    curl -fsS -o dist/SHA256SUMS.gpg "$UBUNTU_URL/SHA256SUMS.gpg"
    gpgv --keyring "$UBUNTU_KEYRING" dist/SHA256SUMS.gpg dist/SHA256SUMS 2>/dev/null ||
        die "Ubuntu's checksum file is not signed by Ubuntu. Not using it."
    if ! ( cd dist && grep " \*$UBUNTU_ISO\$" SHA256SUMS | sha256sum -c --status - ) 2>/dev/null; then
        echo "Downloading $UBUNTU_ISO (about 3 GB)..."
        curl -fL --retry 5 -C - -o "$src" "$UBUNTU_URL/$UBUNTU_ISO"
        ( cd dist && grep " \*$UBUNTU_ISO\$" SHA256SUMS | sha256sum -c --status - ) ||
            die "$src does not match Ubuntu's checksum. Delete it and run again."
    fi
    echo "Ubuntu ISO verified: $src"
fi
[ -f "$src" ] || die "ISO not found: $src"

# --- pizzatech-desktop and the Ubuntu packages it needs -------------------------
./build-deb.sh
VERSION=$(awk '/^Version:/ {print $2}' package/pizzatech-desktop/DEBIAN/control)
DEB=dist/pizzatech-desktop_${VERSION}_all.deb
suffix=-STAFF
[ "$demo" = 1 ] && suffix=-DEMO
[ "$public" = 1 ] && suffix=""
OUT=dist/pizzatech-os-${VERSION}${suffix}-amd64.iso

# Which Ubuntu release, and which system image the installer copies by default.
# The image is layered: a.b.squashfs sits on top of a.squashfs.
codename=$(xorriso -indev "$src" -ls /dists 2>/dev/null | tr -d "'" |
               grep -vE -- '-|stable|unstable' | head -n1)
[ -n "$codename" ] || die "can't tell which Ubuntu release $src is"
xorriso -osirrox on -indev "$src" -extract /casper/install-sources.yaml "$WORK/sources.yaml" 2>/dev/null
image=$(awk '/^- / {d = ($0 ~ /^- default: true/)} d && /^  path:/ {print $2; exit}' "$WORK/sources.yaml")
[ -n "$image" ] || die "can't find the default system image in $src"
layers=()
prefix=""
IFS=. read -ra parts <<< "${image%.squashfs}"
for part in "${parts[@]}"; do
    prefix=${prefix:+$prefix.}$part
    layers+=("$prefix.squashfs")
done

# Copy files out of the system image, lowest layer first, into $WORK/image
from_image() {
    local layer lba
    for layer in "${layers[@]}"; do
        lba=$(xorriso -indev "$src" -find "/casper/$layer" -exec report_lba -- 2>/dev/null |
                  awk '/File data lba/ {print $6; exit}')
        [ -n "$lba" ] || die "can't find /casper/$layer in $src"
        unsquashfs -q -n -f -o $((lba * 2048)) -d "$WORK/image" "$src" "$@" >/dev/null 2>&1 || true
    done
}

# Read the installed-package list straight out of that image, then let apt work out
# what pizzatech-desktop needs on top of it, recommended packages included (the
# installed system installs those too). They go on the ISO so the install needs no
# internet.
echo "Collecting the Ubuntu $codename packages pizzatech-desktop needs..."
from_image var/lib/dpkg/status
[ -s "$WORK/image/var/lib/dpkg/status" ] || die "no package list in the system image"
A=$WORK/apt
CACHE=$PWD/dist/iso-cache/$codename
mkdir -p "$A/lists/partial" "$A/parts" "$CACHE/partial" "$WORK/pizzatech/deps"
for pocket in "$codename" "$codename-updates" "$codename-security"; do
    echo "deb [signed-by=$UBUNTU_KEYRING] $ARCHIVE $pocket main restricted universe multiverse"
done > "$A/sources.list"
cat > "$A/apt.conf" <<EOF
Dir::Etc::SourceList "$A/sources.list"; Dir::Etc::SourceParts "$A/parts"; Dir::Etc::Parts "$A/parts";
Dir::Etc::Preferences "/dev/null"; Dir::Etc::PreferencesParts "$A/parts";
Dir::State::Lists "$A/lists"; Dir::State::status "$WORK/image/var/lib/dpkg/status";
Dir::Cache "$A"; Dir::Cache::archives "$CACHE";
APT::Architecture "amd64"; APT::Architectures { "amd64"; }; APT::Install-Recommends "true";
Acquire::Languages "none"; Debug::NoLocking "true"; APT::Sandbox::User "root";
EOF
APT_CONFIG=$A/apt.conf apt-get update -qq
# The exact files apt would install for "$@", as apt names them in its cache
deb_files() {
    APT_CONFIG=$A/apt.conf apt-get install -s -qq "$@" |
        awk '/^Inst / && $2 != "pizzatech-desktop" {
            v = $3; if (v ~ /^\[/) v = $4; gsub(/[()]/, "", v); sub(/:/, "%3a", v)
            match($0, /\[[a-z0-9]+\]\)/); a = substr($0, RSTART + 1, RLENGTH - 3)
            print $2 "_" v "_" a ".deb" }'
}
deb_files "./$DEB" > "$WORK/debs.txt"
[ -s "$WORK/debs.txt" ] || die "apt found nothing to bundle; is the package list right?"
APT_CONFIG=$A/apt.conf apt-get install -qq -y --download-only "./$DEB" >/dev/null
while read -r f; do
    [ -f "$CACHE/$f" ] || die "apt did not download $f"
    cp -l "$CACHE/$f" "$WORK/pizzatech/deps/" 2>/dev/null || cp "$CACHE/$f" "$WORK/pizzatech/deps/"
done < "$WORK/debs.txt"
( cd "$WORK/pizzatech/deps" && apt-ftparchive packages . > Packages && apt-ftparchive release . > Release )
echo "Bundled $(wc -l < "$WORK/debs.txt") Ubuntu packages ($(du -sh "$WORK/pizzatech/deps" | cut -f1))"

# --- Installer boot animation -------------------------------------------------
# The installer's initrd has Plymouth but only its text themes. Add the logo theme,
# Plymouth's script plugin and its text plugin, with every library they need, as an
# extra archive at the end of the initrd. (Without the text plugin, Plymouth 24's
# script plugin crashes.) Libraries come from the bundled packages where the system
# image lacks them, otherwise from the system image itself, so versions match.
echo "Adding the logo boot animation to the installer..."
LIB=usr/lib/x86_64-linux-gnu
OV=$WORK/initrd-overlay
X=$WORK/extra
mkdir -p "$OV/$LIB/plymouth" "$OV/usr/share/plymouth/themes" "$OV/etc/plymouth" "$X"
deb_files --no-install-recommends plymouth-label > "$WORK/label-debs.txt"
while read -r f; do
    [ -f "$CACHE/$f" ] || die "$f is missing from $CACHE"
    dpkg-deb -x "$CACHE/$f" "$X"
done < "$WORK/label-debs.txt"
from_image "$LIB/plymouth/script.so" "$LIB/plymouth/label-pango.so"
for f in script.so label-pango.so; do
    if [ -e "$X/$LIB/plymouth/$f" ]; then cp "$X/$LIB/plymouth/$f" "$OV/$LIB/plymouth/"
    elif [ -e "$WORK/image/$LIB/plymouth/$f" ]; then cp "$WORK/image/$LIB/plymouth/$f" "$OV/$LIB/plymouth/"
    else die "Plymouth's $f is not available; can't add the boot animation"
    fi
done
# Copy in every library the plugins need, and the libraries those need, except the
# C library itself, which the initrd has
todo=$(find "$OV/$LIB/plymouth" -name '*.so')
while [ -n "$todo" ]; do
    missing=()
    for so in $(for f in $todo; do readelf -d "$f"; done |
                    sed -n 's/.*(NEEDED).*\[\(.*\)\]/\1/p' | sort -u); do
        case $so in ld-linux*|libc.so.*|libm.so.*|libpthread.so.*|libdl.so.*|librt.so.*) continue ;; esac
        [ -e "$OV/$LIB/$so" ] || missing+=("$so")
    done
    [ ${#missing[@]} -gt 0 ] || break
    paths=()
    for so in "${missing[@]}"; do paths+=("$LIB/$so*"); done   # the link and the file it names
    from_image "${paths[@]}"
    todo=""
    for so in "${missing[@]}"; do
        for d in "$X/$LIB" "$X/lib/x86_64-linux-gnu" "$WORK/image/$LIB"; do
            if [ -e "$d/$so" ]; then cp -L "$d/$so" "$OV/$LIB/$so"; todo="$todo $OV/$LIB/$so"; break; fi
        done
        [ -e "$OV/$LIB/$so" ] || die "can't find $so for the installer boot animation"
    done
done
# A font and a minimal font configuration for the text plugin
mkdir -p "$OV/usr/share/fonts" "$OV/etc/fonts"
find "$X/usr/share/fonts" -name 'DejaVuSans.ttf' -exec cp {} "$OV/usr/share/fonts/" ';' 2>/dev/null || true
[ -s "$OV/usr/share/fonts/DejaVuSans.ttf" ] ||
    die "no font for the installer boot animation (expected DejaVu Sans from fonts-dejavu-core)"
cat > "$OV/etc/fonts/fonts.conf" <<'EOF'
<?xml version="1.0"?>
<!DOCTYPE fontconfig SYSTEM "urn:fontconfig:fonts.dtd">
<fontconfig>
  <dir>/usr/share/fonts</dir>
  <cachedir>/var/cache/fontconfig</cachedir>
</fontconfig>
EOF
cp -a package/pizzatech-desktop/usr/share/plymouth/themes/pizzatech "$OV/usr/share/plymouth/themes/"
ln -s pizzatech/pizzatech.plymouth "$OV/usr/share/plymouth/themes/default.plymouth"
printf '[Daemon]\nTheme=pizzatech\nShowDelay=0\n' > "$OV/etc/plymouth/plymouthd.conf"
xorriso -osirrox on -indev "$src" -extract /casper/initrd "$WORK/initrd" 2>/dev/null
chmod u+w "$WORK/initrd"
# Each archive in an initrd must start on a 4-byte boundary
pad=$(( (4 - $(stat -c %s "$WORK/initrd") % 4) % 4 ))
head -c "$pad" /dev/zero >> "$WORK/initrd"
( cd "$OV" && find . | sort | cpio -o -H newc -R 0:0 --quiet | gzip -9 ) >> "$WORK/initrd"

cp "$DEB" autoinstall/pick-disk.sh autoinstall/install-pizzatech.sh "$WORK/pizzatech/"
if [ "$public" = 1 ]; then cp "$WORK/public-install-passphrase" "$WORK/pizzatech/"; fi

# --- Boot menu ----------------------------------------------------------------
# Every entry starts the unattended install. A second entry may also reinstall a PC
# whose only disk already has data (see pick-disk.sh).
xorriso -osirrox on -indev "$src" -extract /boot/grub/grub.cfg "$WORK/grub.cfg" \
    -extract /md5sum.txt "$WORK/md5sum.txt" 2>/dev/null
chmod u+w "$WORK/grub.cfg" "$WORK/md5sum.txt"
# The installer shows the logo animation while it boots ("quiet splash")
sed -i -e '/linux\s\+\/casper\/vmlinuz/{/splash/!s|\(linux\s\+/casper/vmlinuz\)|\1 quiet splash|}' \
       -e 's|\(linux\s\+/casper/vmlinuz\)|\1 autoinstall|' \
       -e 's|menuentry "Ubuntu (safe graphics)"|menuentry "Install Pizza Technologies OS (safe graphics, blank disk only)"|' \
       "$WORK/grub.cfg"
menu_tag=""
[ "$demo" = 1 ] && menu_tag=" DEMO"
awk -v demo="$menu_tag" '
    /^menuentry "Try or Install Ubuntu[^"]*"/ && !done {
        title = "Install Pizza Technologies OS" demo " (blank disk only)"
        sub(/"Try or Install Ubuntu[^"]*"/, "\"" title "\"")
        entry = $0 "\n"; grab = 1; print; next
    }
    grab {
        entry = entry $0 "\n"; print
        if ($0 ~ /^}/) {
            grab = 0; done = 1
            sub(/"Install Pizza Technologies OS[^"]*"/,
                "\"Reinstall Pizza Technologies OS" demo " (ERASES this PC'"'"'s only disk)\"", entry)
            sub(/ autoinstall/, " autoinstall pizzatech.reimage", entry)
            printf "%s", entry
        }
        next
    }
    { print }' "$WORK/grub.cfg" > "$WORK/grub.cfg.new"
mv "$WORK/grub.cfg.new" "$WORK/grub.cfg"
grep -q 'pizzatech.reimage' "$WORK/grub.cfg" || die "couldn't add the Reinstall boot entry"
grep -q 'vmlinuz.*splash.*autoinstall\|vmlinuz.*autoinstall.*splash' "$WORK/grub.cfg" ||
    die "couldn't add autoinstall and the splash to the boot menu"

# Keep the ISO's own integrity check happy: update grub.cfg's checksum, add ours
sed -i -e '\|  \./boot/grub/grub\.cfg$|d' -e '\|  \./casper/initrd$|d' "$WORK/md5sum.txt"
{
    echo "$(md5sum < "$WORK/grub.cfg" | cut -d' ' -f1)  ./boot/grub/grub.cfg"
    echo "$(md5sum < "$WORK/initrd" | cut -d' ' -f1)  ./casper/initrd"
    echo "$(md5sum < "$WORK/autoinstall.yaml" | cut -d' ' -f1)  ./autoinstall.yaml"
    ( cd "$WORK" && find pizzatech -type f | sort | xargs md5sum | sed 's|  pizzatech/|  ./pizzatech/|' )
} >> "$WORK/md5sum.txt"

# --- Repack, keeping the original BIOS/UEFI and Secure Boot setup -------------
rm -f "$OUT"
xorriso -indev "$src" -outdev "$OUT" \
    -map "$WORK/autoinstall.yaml" /autoinstall.yaml \
    -map "$WORK/pizzatech" /pizzatech \
    -map "$WORK/grub.cfg" /boot/grub/grub.cfg \
    -map "$WORK/initrd" /casper/initrd \
    -map "$WORK/md5sum.txt" /md5sum.txt \
    -boot_image any replay 2>&1 | grep -iE 'error|fail|sorry' || true
[ -s "$OUT" ] || die "xorriso did not write $OUT"

echo
echo "Built $OUT"
if [ "$demo" = 1 ]; then
    echo "DEMO passwords (also the disk unlock passphrase): user pizzaadmin, password $DEMO_PASSWORD"
fi
if [ "$public" = 1 ]; then
    echo "Public ISO: the installer asks for the owner's name and password; the owner"
    echo "chooses the disk passphrase on the first start."
fi
echo "Booting it installs onto a BLANK disk only and stops if it can't tell which; see README.md."
