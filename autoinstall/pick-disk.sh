#!/bin/sh
# Pizza Technologies OS installer: choose the disk to erase and install on.
# Runs as an autoinstall early-command, before anything is written to any disk.
#
#   - The USB stick or DVD the installer booted from is never used.
#   - Normally only a completely blank disk is used (no partitions, no filesystem).
#     If there is no blank disk, or more than one, the install stops and nothing
#     is erased. This protects any PC that has data on its disks.
#   - The "Reinstall" boot entry adds pizzatech.reimage to the kernel command line.
#     Then a PC with exactly one disk is reinstalled even if that disk has data.
#
# The chosen disk replaces PIZZATECH-DISK in the autoinstall file, which the
# installer reads again after the early-commands have run.
set -eu

CONFIG=${1:-/autoinstall.yaml}
MIN_BYTES=25000000000   # Ubuntu with KDE Plasma needs about 25 GB
# Overridable only so the script can be tested with loop devices
TYPES=${PICK_DISK_TYPES:-disk}
CMDLINE=${PICK_DISK_CMDLINE:-/proc/cmdline}
MEDIA=${PICK_DISK_MEDIA:-/cdrom}

say() {
    echo "pizzatech: $*" >&2
    for tty in /dev/console /dev/tty1; do echo "pizzatech: $*" > "$tty" 2>/dev/null || true; done
}

stop() {
    say "$* Nothing has been erased."
    exit 1
}

is_blank() {
    # Only the disk itself (no partitions), and no partition table or filesystem signature
    [ "$(lsblk -nr -o NAME "$1" | wc -l)" -eq 1 ] && ! blkid -p "$1" >/dev/null 2>&1
}

has_mounts() {
    # Something on it is mounted (swap doesn't count), e.g. the installer's own USB stick
    lsblk -nr -o MOUNTPOINT "$1" | grep -v -e '^$' -e '^\[SWAP\]$' | grep -q .
}

describe() {
    lsblk -dn -o NAME,SIZE,MODEL "$1" | tr -s ' '
}

grep -q PIZZATECH-DISK "$CONFIG" || stop "$CONFIG has no PIZZATECH-DISK placeholder."

# The disk the installer booted from
boot_dev=$(findmnt -n -o SOURCE "$MEDIA" 2>/dev/null || true)
boot_disk=""
if [ -n "$boot_dev" ]; then
    boot_disk=$(lsblk -n -o PKNAME "$boot_dev" 2>/dev/null | head -n1)
    [ -n "$boot_disk" ] || boot_disk=$(basename "$boot_dev")
fi

candidates=""
for disk in $(lsblk -dnp -o NAME,TYPE | awk -v t=" $TYPES " 'index(t, " " $2 " ") {print $1}'); do
    case $(basename "$disk") in
        "$boot_disk"|zram*|ram*) continue ;;
    esac
    has_mounts "$disk" && continue
    [ "$(lsblk -dnb -o SIZE "$disk")" -ge "$MIN_BYTES" ] || continue
    candidates="$candidates $disk"
done

blanks=""
for disk in $candidates; do
    is_blank "$disk" && blanks="$blanks $disk"
done

# shellcheck disable=SC2086  # deliberate word splitting into a count
ncand=$(set -- $candidates; echo $#)
# shellcheck disable=SC2086
nblank=$(set -- $blanks; echo $#)

if [ "$nblank" -eq 1 ]; then
    target=${blanks# }
elif [ "$nblank" -gt 1 ]; then
    stop "found $nblank blank disks (${blanks# }) and can't tell which to use. Disconnect the extra ones and start again."
elif [ "$ncand" -eq 0 ]; then
    stop "found no disk of 25 GB or more to install on."
elif [ "$ncand" -eq 1 ] && grep -qw pizzatech.reimage "$CMDLINE"; then
    target=${candidates# }
    say "Reinstall chosen: erasing the only disk, $(describe "$target")."
elif [ "$ncand" -eq 1 ]; then
    stop "the only disk, $(describe "${candidates# }"), already has data on it. To erase it and reinstall, choose 'Reinstall Pizza Technologies OS' in the boot menu."
else
    stop "none of this PC's disks is blank. Wipe the one you want to install on (see README.md) and start again."
fi

sed -i "s|PIZZATECH-DISK|$target|" "$CONFIG"
say "installing on $(describe "$target")."
