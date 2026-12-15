# Pizza Technologies OS

The company operating system for Pizza Technologies staff laptops (Ubuntu based)
and phones (Android based). It has a KDE Plasma desktop in the company's black and
gold, the real Pizza Technologies logo everywhere (animated at boot), and a hardened
security baseline.

![Wallpaper](package/pizzatech-desktop/usr/share/backgrounds/pizzatech/pizzatech-dark.png)

## What's in the laptop build

Pizza Technologies OS is **stock Ubuntu Server LTS + the `pizzatech-desktop` package**.
The package brings the KDE Plasma desktop and everything else below. Building on Ubuntu
means Canonical's security patches keep flowing to every machine, which matters far
more for security than anything custom.

| Area | What it does |
|---|---|
| Boot animation | The logo builds itself (as on pizzatechnologies.dpdns.org), then shimmers; wordmark, progress bar and a branded disk-unlock prompt (Plymouth). The installer USB shows it too |
| Desktop | KDE Plasma 6 on Wayland in the Pizza Technologies theme: black and gold colours, logo wallpaper, logo start button, animated logo splash after sign-in |
| Sign-in screen | Branded SDDM login with the animated logo, clock, legal banner and power buttons |
| Theme lock | Staff can't change the theme, colours, wallpaper, icons, splash, lock screen or panel layout, and the package can't be removed by accident (see [Desktop and theme](#desktop-and-theme)) |
| Apps | Dolphin, Konsole, Kate, Okular, Gwenview, Spectacle, LibreOffice, Discover; Firefox installs itself on the first boot with internet |
| Disk | Full-disk encryption (LUKS) set at install |
| Firewall | UFW on, all incoming blocked |
| Kernel | Hardened sysctl (kptr/dmesg restrict, ptrace scope, no unprivileged BPF, network anti-spoofing) |
| Attack surface | Unused filesystems/protocols and FireWire/Thunderbolt-net DMA modules disabled |
| Access control | AppArmor enforcing; staff can't administer users |
| Passwords | 14+ chars, 3 character classes, dictionary check |
| Screen lock | Locks after 5 minutes idle and on resume; staff can't turn it off |
| Audit | auditd logs changes to accounts, sudo, firewall, kernel modules and root commands |
| Updates | Ubuntu security updates and new Pizza Tech package versions install automatically every day |
| Privacy | No crash/usage telemetry; no USB automount or autorun |

Why Ubuntu Server and not Kubuntu: Kubuntu's installer can't run unattended. The
Server ISO has Ubuntu's unattended installer, and the desktop comes from the same
Ubuntu archive either way.

KDE is in Ubuntu's `universe` section. Canonical's security support for `universe`
comes with **Ubuntu Pro** (free for a few machines, paid for a fleet), so plan on Pro
for staff laptops. See [Rolling out](#rolling-out-to-1-million-laptops).

## Layout

```
build-deb.sh                     build the desktop + security package -> dist/
make-iso.sh                      turn the official Ubuntu Server ISO into the Pizza Tech installer
apt-repo.sh                      publish package updates to laptops (signed apt repository)
aws/apt-repo.yaml                AWS hosting for the apt repository (S3 + CloudFront)
autoinstall/autoinstall.yaml     unattended install answers (encryption, admin account)
autoinstall/pick-disk.sh         picks the blank disk to install on, never one with data
autoinstall/install-pizzatech.sh installs pizzatech-desktop at the end of the install
package/pizzatech-desktop/       the package contents (mirrors / on the laptop)
  DEBIAN/                        control file and install/remove scripts
  etc/xdg/                       KDE settings and locks
  etc/sddm.conf.d/               sign-in screen settings
  usr/share/plasma/look-and-feel/com.pizzatechnologies.desktop/   the desktop theme
  usr/share/sddm/themes/pizzatech/       sign-in screen
  usr/share/plymouth/themes/pizzatech/   boot animation
  usr/share/backgrounds/pizzatech/       wallpaper
artwork/                         the logo as published on the company website (SVG)
tools/make_art.py                redraws every image from the logo (colours at the top)
tools/make_kde_colors.py         writes the KDE colour scheme (colours at the top)
tools/get-fonts.sh               downloads the brand fonts make_art.py needs
android/README.md                phone plan
```

## Build

On any Ubuntu machine:

```bash
sudo apt install dpkg-dev binutils xorriso squashfs-tools apt-utils curl openssl gpgv cpio
./build-deb.sh                   # -> dist/pizzatech-desktop_<version>_all.deb
```

The images are committed, so you only need these to change the artwork:

```bash
pip install cairocffi fonttools pillow
tools/get-fonts.sh               # Syne and Space Grotesk, the website's fonts
python3 tools/make_art.py
```

Try the package on an existing Ubuntu 26.04 machine or VM first. It switches the
machine to KDE and the SDDM sign-in screen:

```bash
sudo apt install ./dist/pizzatech-desktop_*_all.deb
sudo reboot
```

There are three installer ISOs, all from `./make-iso.sh`:

| Build | Who it's for | Passwords |
|---|---|---|
| `./make-iso.sh --public` | Anyone: the free download on the website | None inside. The installer asks for the owner's name, username and password; on the first start the owner chooses the disk passphrase |
| `./make-iso.sh` | Staff laptops, fully unattended | IT's, from `autoinstall/autoinstall.yaml`. Never publish it |
| `./make-iso.sh --demo` | Trying it out | `pizzademo` for everything. Never on real laptops |

The public ISO encrypts the disk with an install passphrase that is written in
`make-iso.sh`, so before the install finishes it swaps that for a random key that
unlocks the disk on the first start only. On that start
`pizzatech-first-boot-passphrase.service` asks the owner for their own passphrase,
adds it, checks it, then removes the random key and rebuilds the initramfs without
it. If that is interrupted it runs again next start, and the boot falls back to
asking for a passphrase, so nobody is locked out.

Releases: **Actions > Build and release the ISO > Run workflow** builds the public ISO
on GitHub, splits it into parts under GitHub's 2 GB limit and publishes release
`v<version>` with `SHA256SUMS`. The download page
(https://pizzatechnologies.dpdns.org/os/download/) shows the latest release by itself.
Bump `Version:` in `DEBIAN/control` before each release.

Make the staff ISO:

1. Edit `autoinstall/autoinstall.yaml` and replace every `CHANGE-ME`.
2. Run `./make-iso.sh`. It downloads Ubuntu Server 26.04 (about 3 GB), checks it
   against Ubuntu's signed checksums, and puts every package the desktop needs on the
   ISO, so installing needs no internet. Or pass an ISO you already have:
   `./make-iso.sh ubuntu-26.04.1-live-server-amd64.iso`.

The ISO installs only on a **completely blank disk**. It never touches the USB stick
it booted from, and if there's no blank disk, or more than one, it stops before
erasing anything. The boot menu's **Reinstall** entry also wipes a PC whose only disk
has data, for re-imaging. Label USB sticks clearly.

### Demo on a spare drive

To see the whole thing on your own PC without touching your current system, install
the demo ISO on a second, empty drive (an internal drive or a USB SSD of 32 GB or more).
The demo ISO uses known passwords, so never install it on a staff laptop.

1. Build it. The packages it downloads are kept for the next build.

   ```bash
   ./make-iso.sh --demo             # -> dist/pizzatech-os-<version>-DEMO-amd64.iso
   ```

2. Write it to a USB stick (8 GB or more; everything on the stick is erased). Find the
   stick with `lsblk -d -o NAME,SIZE,MODEL,TRAN` (TRAN says `usb`) and use its name:

   ```bash
   sudo dd if=dist/pizzatech-os-2.1.0-DEMO-amd64.iso of=/dev/sdX bs=4M status=progress conv=fsync
   ```

3. Make the spare drive blank. The installer only uses a disk with no partitions,
   and this erases it, so check the name, size and model first:

   ```bash
   lsblk -o NAME,SIZE,MODEL,SERIAL,MOUNTPOINTS
   sudo wipefs -a /dev/sdY
   ```

4. Reboot, open the firmware boot menu (usually F12, F11, F8 or Esc) and pick the USB
   stick. Choose **Install Pizza Technologies OS DEMO (blank disk only)**, or wait 30
   seconds. The logo animation plays while the installer starts, then the installer
   shows its progress as text. It takes 10 to 30 minutes and restarts by itself.
5. When it restarts, take out the USB stick. The PC normally starts the new system by
   itself, because the installer puts it first in the boot order. Unlock the disk with
   `pizzademo`, then sign in as `pizzaadmin` with `pizzademo`.
6. To go back to your normal system, choose its drive in the firmware boot menu, or
   move it back to first place in the firmware's boot order. Your normal system is
   never changed. If you start the USB stick again by mistake, the installer finds no
   blank disk and stops without erasing anything.

If your PC uses Secure Boot, it boots the ISO as it is, because the ISO keeps Ubuntu's
signed boot loader and kernel.

## Desktop and theme

Everything is a KDE theme package in the standard places, so KDE updates from Ubuntu
keep working:

- **Look and feel** `com.pizzatechnologies.desktop`: panel layout with the logo start
  button and pinned apps, wallpaper, and the animated splash screen after sign-in.
- **Colour scheme** `PizzaTechnologies`, generated from the website's palette
  (backgrounds `#07060a`/`#141019`, text `#f7efe5`, gold `#e0b25a`).
- **Sign-in screen** SDDM theme `pizzatech`, running on Wayland.
- **Boot and disk unlock** Plymouth theme `pizzatech`.
- **Icons** `pizzatech` (app tile) and `pizzatech-emblem` (the bare logo), any size.

The theme is locked with KDE's Kiosk system: the settings in `etc/xdg/*` carry `[$i]`,
which means no user setting can override them, and the matching System Settings pages
are hidden. The panel layout is locked too. To let staff change something, remove its
`[$i]` (or its line in `[KDE Control Module Restrictions]` in `etc/xdg/kdeglobals`),
bump the version and ship the package.

The package is marked `Protected: yes`, so apt refuses to remove it unless you
explicitly confirm. Staff aren't administrators, so they can't remove it at all.
To change a colour, edit the palette at the top of `tools/make_kde_colors.py` (desktop)
and `tools/make_art.py` (images), then run `./build-deb.sh`.

## Shipping updates

Laptops get new versions of `pizzatech-desktop` from the company apt repository and
install them automatically every day, just like Ubuntu security updates. The repository
is a folder of static files signed with a company key, hosted in AWS: a private S3
bucket served over HTTPS by CloudFront. New versions go to a **pilot** wave first and
reach everyone else (**stable**) only when you promote them.

**1. Create the hosting (once).** Deploy `aws/apt-repo.yaml` with CloudFormation in
`us-east-1` (CloudFront only accepts certificates from there):

```bash
aws cloudformation deploy --region us-east-1 --stack-name pizzatech-apt \
    --template-file aws/apt-repo.yaml --capabilities CAPABILITY_IAM \
    --parameter-overrides DomainName=apt.pizzatechnologies.example HostedZoneId=<route53-zone-id>
aws cloudformation describe-stacks --region us-east-1 --stack-name pizzatech-apt \
    --query 'Stacks[0].Outputs' --output table
```

This creates an S3 bucket that only CloudFront can read, a CloudFront distribution with
an HTTPS certificate, the DNS records, and an IAM policy (`PublishPolicyArn`) that can
upload but not delete. Attach that policy to the IAM role or Identity Center permission
set of whoever publishes. If your DNS isn't in Route 53, leave out `HostedZoneId`: the
deploy waits until you add the certificate's validation record (shown in the stack
events and the ACM console), then the `DnsToDo` output gives the CNAME to add. With no
`DomainName` at all, laptops use the `*.cloudfront.net` address. Pick the final name
before building the ISO, because changing it later means shipping a package update.

**2. Signing key and laptop config (once).** Do this on a trusted IT machine, not a CI
runner or a shared server:

```bash
sudo apt install apt-utils gnupg
sudo snap install aws-cli --classic
./apt-repo.sh setup https://apt.pizzatechnologies.example/os    # RepoUrl from the stack
```

This creates the signing key in `~/.pizzatech-apt-gnupg` (you choose its passphrase) and
writes the repository address and public key into the package. Commit those two files,
then **back up the private key** with the command `setup` prints. If the key is lost,
laptops can't get updates until they're re-imaged or fixed through your MDM. Do this
before building the ISO, so installed laptops know where to find updates.

**Each release:**

```bash
# bump Version in package/pizzatech-desktop/DEBIAN/control, then:
./build-deb.sh
./apt-repo.sh add                          # publish to the pilot wave
./apt-repo.sh upload s3://<bucket>/os      # UploadTarget from the stack
# a few days later, if pilot laptops are fine:
./apt-repo.sh promote 1.1.0
./apt-repo.sh upload s3://<bucket>/os
```

`./apt-repo.sh status` shows what each wave has. The script refuses to publish a build
that lacks the repository settings (laptops that installed it would stop getting
updates) or a second, different build under a version number already published.

**Pilot laptops** follow the pilot suite as well as stable. Run this on a laptop, or push
it from Landscape or your MDM:

```bash
sed 's/^Suites: stable/Suites: pilot/' /etc/apt/sources.list.d/pizzatech.sources | sudo tee /etc/apt/sources.list.d/pizzatech-pilot.sources
```

**How it's served.** `upload` sends the packages first and the signed index last.
CloudFront keeps each `.deb` for a year, since a version's file never changes, and the
indexes for 60 seconds, so laptops see a release within a minute. apt fetches indexes by
checksum (`by-hash`), so a CloudFront edge that is mid-refresh can't give a laptop a
mismatched set. `upload` never deletes anything, and the bucket keeps overwritten files
for 90 days. The repo is reachable from the internet so laptops update from anywhere.
The signature is what protects it. To limit it to office or VPN addresses, add an
AWS WAF IP allow-list to the distribution. On a new IT machine, import the key backup and
run `./apt-repo.sh pull s3://<bucket>/os` before publishing. `upload` and `pull` also
accept an rsync target (`user@host:/path`) if the repo ever moves off AWS.

**Signing key.** The key is valid for 5 years, and `add` warns 6 months before it expires.
Laptops check the expiry date in their own copy of the key, so ship the extension well
before the old date:

```bash
GNUPGHOME=~/.pizzatech-apt-gnupg gpg --quick-set-expire <fingerprint> 5y
./apt-repo.sh setup <same-url>    # puts the extended key into the package
```

Then bump the version, build and publish as usual. To replace the key, create a new one
in the same folder, export both keys into
`package/pizzatech-desktop/etc/apt/keyrings/pizzatech-archive-keyring.gpg` and ship
that. `apt-repo.sh` signs with every key it holds, so all laptops keep accepting
updates. Once every laptop has the new keyring, ship a keyring containing only the new key.

If someone edits a Pizza Tech file under `/etc` on a laptop by hand, unattended-upgrades
skips `pizzatech-desktop` on that laptop rather than overwrite the edit. Put the file back
or upgrade it by hand.

## Rolling out to 1 million laptops

A USB stick per laptop doesn't scale. Use these instead:

1. **Factory pre-load.** Give the ISO to your laptop supplier (Dell, Lenovo, HP all run
   Ubuntu pre-load programmes) so machines ship ready.
2. **Network install.** PXE/HTTP boot plus the same autoinstall file for office re-imaging.
3. **Fleet management.** Enrol every machine in **Landscape** (Canonical) or an MDM that
   supports Ubuntu (e.g. Intune for Linux). Then you can push updates, check compliance and
   lock or wipe lost laptops. Ship new versions of `pizzatech-desktop` through the apt
   repository (see [Shipping updates](#shipping-updates)), not new ISOs.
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
   `apt-repo.sh` has pilot and stable waves built in.

## Security honesty

No OS is unhackable. This baseline closes common holes. Your real security comes from
fast patching, company sign-in with MFA, encrypted disks, an EDR agent and a team
watching the logs, all run at fleet scale.

## Phones

See [android/README.md](android/README.md).
