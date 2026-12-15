# Pizza Technologies OS

The company operating system for Pizza Technologies staff laptops (Ubuntu based)
and phones (Android based), with full branding, a spinning-pizza boot animation
and a hardened security baseline.

![Wallpaper](package/pizzatech-desktop/usr/share/backgrounds/pizzatech/pizzatech-dark.png)

## What's in the laptop build

Pizza Technologies OS is **stock Ubuntu Desktop LTS + the `pizzatech-desktop` package**.
Building on Ubuntu means Canonical's security patches keep flowing to every machine,
which matters far more for security than anything custom.

| Area | What it does |
|---|---|
| Boot animation | Spinning pizza, wordmark, progress bar, branded disk-unlock prompt (Plymouth) |
| Branding | Wallpapers (light/dark), lock screen, login-screen logo and legal banner, dock apps, IT Help launcher |
| Disk | Full-disk encryption (LUKS) set at install |
| Firewall | UFW on, all incoming blocked |
| Kernel | Hardened sysctl (kptr/dmesg restrict, ptrace scope, no unprivileged BPF, network anti-spoofing) |
| Attack surface | Unused filesystems/protocols and FireWire/Thunderbolt-net DMA modules disabled |
| Access control | AppArmor enforcing; staff can't administer users |
| Passwords | 14+ chars, 3 character classes, dictionary check |
| Screen lock | Locks after 5 minutes idle; staff can't turn it off |
| Audit | auditd logs changes to accounts, sudo, firewall, kernel modules and root commands |
| Updates | Security updates install automatically every day |
| Privacy | No crash/usage telemetry; no USB autorun |

## Layout

```
build-deb.sh                     build the branding + security package -> dist/
make-iso.sh                      turn an official Ubuntu ISO into the Pizza Tech installer
autoinstall/autoinstall.yaml     unattended install answers (encryption, packages, admin)
package/pizzatech-desktop/       the package contents (mirrors / on the laptop)
  DEBIAN/                        control file and install/remove scripts
  etc/                           security policy and desktop settings
  usr/share/plymouth/themes/pizzatech/   boot animation
  usr/share/backgrounds/pizzatech/       wallpapers
tools/make_art.py                regenerates all artwork from code (change colours here)
android/README.md                phone plan
```

## Build

On any Ubuntu machine:

```bash
sudo apt install dpkg-dev xorriso python3-pip
pip install cairocffi            # only needed to regenerate artwork
./build-deb.sh                   # -> dist/pizzatech-desktop_1.0.0_all.deb
```

Try it on an existing Ubuntu VM first:

```bash
sudo apt install ./dist/pizzatech-desktop_1.0.0_all.deb
sudo reboot
```

Make the installer ISO:

1. Download Ubuntu Desktop LTS from ubuntu.com.
2. Edit `autoinstall/autoinstall.yaml` and replace every `CHANGE-ME`.
3. Run `./make-iso.sh ubuntu-<version>-desktop-amd64.iso`.

The ISO **wipes the disk with no questions asked**. Label USB sticks clearly.

## Rolling out to 1 million laptops

A USB stick per laptop doesn't scale. Use these instead:

1. **Factory pre-load.** Give the ISO to your laptop supplier (Dell, Lenovo, HP all run
   Ubuntu pre-load programmes) so machines ship ready.
2. **Network install.** PXE/HTTP boot plus the same autoinstall file for office re-imaging.
3. **Fleet management.** Enrol every machine in **Landscape** (Canonical) or an MDM that
   supports Ubuntu (e.g. Intune for Linux). Then you can push updates, check compliance and
   lock or wipe lost laptops. Ship new versions of `pizzatech-desktop` through a private
   apt repository, not new ISOs.
4. **Staff sign-in.** Use company accounts, not local ones: **authd** with Entra ID or
   Google, or SSSD with Active Directory.
5. **Disk keys.** Rotate the install passphrase on first boot and store a per-device
   recovery key centrally (Landscape or your MDM), or use TPM-backed encryption.
6. **CIS hardening.** Subscribe to **Ubuntu Pro** and apply the CIS Level 1 Workstation
   profile with the Ubuntu Security Guide (`usg fix cis_level1_workstation`). It's audited
   and maintained for you, and Pro also adds 10+ years of security patches.
7. **Detect and respond.** Add an EDR agent (e.g. CrowdStrike, Microsoft Defender for
   Endpoint, Wazuh) and send auditd logs to your SIEM.
8. **Roll out in waves.** Pilot about 100 machines, then 1%, then 10%, then everyone.

## Security honesty

No OS is unhackable. This baseline closes common holes. Your real security comes from
fast patching, company sign-in with MFA, encrypted disks, an EDR agent and a team
watching the logs, all run at fleet scale.

## Phones

See [android/README.md](android/README.md).
