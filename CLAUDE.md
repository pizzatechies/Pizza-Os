# Pizza Technologies OS - notes for Claude Code

Ubuntu-based company OS for Pizza Technologies staff laptops, plus the Android phone plan.
It's built as **stock Ubuntu Server LTS + one Debian package** (`pizzatech-desktop`), which
pulls in KDE Plasma and the locked company theme. It's installed unattended from a
remastered Ubuntu Server ISO (Kubuntu's Calamares installer can't do unattended installs).
Don't fork Ubuntu or rebuild the base system. Keeping upstream security updates flowing is
a core design goal.

## Commands

- `./build-deb.sh` builds `dist/pizzatech-desktop_<ver>_all.deb`. It always regenerates the
  KDE colour scheme, and regenerates the artwork when cairocffi, fonttools and Pillow are
  installed and `tools/get-fonts.sh` has fetched the fonts.
- `python3 tools/make_art.py` redraws every image from the real logo geometry (boot frames,
  wordmark, icons, wallpaper). Brand colours are at the top. The logo source is
  `artwork/pizzatech-logo.svg`, copied from pizzatechnologies.dpdns.org.
- `python3 tools/make_kde_colors.py` writes `PizzaTechnologies.colors` and the locked
  colour block in `etc/xdg/kdeglobals` (between the BEGIN/END markers; don't hand-edit it).
- `tools/get-fonts.sh` downloads Syne and Space Grotesk into `tools/fonts/` (gitignored:
  the font licence text isn't in the repo, so don't commit the font files).
- `./make-iso.sh [--public|--demo] [ubuntu-live-server.iso]` builds the installer ISO,
  downloading Ubuntu Server if no ISO is given. Plain `./make-iso.sh` is the staff ISO and
  refuses to run while `autoinstall/autoinstall.yaml` still has `CHANGE-ME` placeholders;
  `--demo` fills in the demo password `pizzademo`; `--public` makes the identity step
  interactive and has the owner choose the disk passphrase on first start
  (`usr/lib/pizzatech/first-boot-disk-passphrase`). Only the public ISO may be published.
- `.github/workflows/release-iso.yml` (run by hand from the Actions tab) builds the public
  ISO and publishes it as release `v<version>` in parts under 2 GB. The website's download
  page reads the latest release from the GitHub API.
  It bundles every package the desktop needs (cached in `dist/iso-cache/`) and appends the
  Plymouth theme to the installer's initrd so the installer boot shows the logo.
- `./apt-repo.sh setup|add|promote|upload|pull|status` runs the signed apt repo that ships
  package updates. `setup <url>` writes `etc/apt/keyrings/pizzatech-archive-keyring.gpg` and
  `etc/apt/sources.list.d/pizzatech.sources` into the package. `add` publishes to the
  `pilot` suite and `promote <version>` copies to `stable`. The local repo is `dist/apt`.
  `upload s3://<bucket>/os` publishes it.
- `aws/apt-repo.yaml` is the CloudFormation stack that hosts the repo: a private S3 bucket,
  CloudFront with origin access control, an ACM certificate, Route 53 records and a publish
  policy. Deploy it in us-east-1. Lint it with `cfn-lint aws/apt-repo.yaml`.

## Conventions

- `package/pizzatech-desktop/` mirrors the target filesystem. Anything under `etc/`
  becomes a conffile automatically (`build-deb.sh` writes `DEBIAN/conffiles`).
- Bump `Version:` in `DEBIAN/control` for every change that ships. Keep `Depends` and
  `Recommends` on one line each (lintian rejects multi-line fields).
- The package is `Protected: yes`. Theme settings live in `etc/xdg/*` and are locked with
  KDE Kiosk `[$i]` markers; `[KDE Control Module Restrictions]` in `etc/xdg/kdeglobals`
  hides the matching System Settings pages. Removing a `[$i]` unlocks that setting.
- Theme parts: look-and-feel `usr/share/plasma/look-and-feel/com.pizzatechnologies.desktop/`
  (panel layout, splash), SDDM theme `usr/share/sddm/themes/pizzatech/` (Qt 6, Wayland
  greeter), wallpaper `usr/share/wallpapers/PizzaTechnologies/`, icons `pizzatech` and
  `pizzatech-emblem` in hicolor.
- Boot animation: `usr/share/plymouth/themes/pizzatech/pizzatech.script`, with frames
  `logo-intro-00..47.png` (the logo builds itself, played once) and `logo-loop-00..35.png`
  (shimmer, repeated). The SDDM theme and the Plasma splash reuse these frames. The script
  must keep the password callbacks, because disks are LUKS-encrypted and the unlock prompt
  comes from this theme. It needs `plymouth-label` for the prompt text.
- Maintainer scripts must be idempotent and must not fail the install. Use `|| true`
  on steps that are only nice to have.
- The apt signing key's private half lives in `~/.pizzatech-apt-gnupg` on an IT machine.
  Never generate, copy or commit it here. For tests, use a throwaway `APT_GNUPGHOME` in a
  scratch copy of the repo, so no test key lands in `package/`.
- `pizzatech-desktop` must always ship the repo source and keyring. A build without them
  would drop the repo from laptops for good, so `apt-repo.sh add` refuses it.
  `52pizzatech-unattended` auto-installs from `Origin: Pizza Technologies`; keep the two in step.
- The installer only ever erases a blank disk (`autoinstall/pick-disk.sh`), except through
  the "Reinstall" boot entry on a single-disk PC. Keep it that way.
- Security changes: avoid anything that can lock staff out (e.g. USBGuard without a
  generated allow-list, or SSH hardening on machines that have no SSH). Test in a VM first.

## Testing

- Lint: `shellcheck build-deb.sh make-iso.sh apt-repo.sh tools/get-fonts.sh autoinstall/*.sh package/pizzatech-desktop/DEBIAN/{postinst,prerm,postrm} package/pizzatech-desktop/usr/lib/pizzatech/*`
- Package check: `lintian dist/*.deb` (missing changelog/copyright, the unknown `Protected`
  field and, once the apt repo is set up, `package-installs-apt-sources` are known and expected)
- Boot splash preview on a VM with the package installed:
  `sudo plymouthd; sudo plymouth --show-splash; sleep 8; sudo plymouth quit`
- Sign-in screen preview: `sddm-greeter-qt6 --test-mode --theme /usr/share/sddm/themes/pizzatech`
- Splash preview: `ksplashqml --test --window`
- A full install test needs a VM (QEMU/virt-manager) booted from the built ISO, using UEFI and
  a blank 40 GB disk. Without KVM (pure emulation), use `-cpu Nehalem-v2`, not `-cpu max`:
  Mesa's software renderer emits AVX code that QEMU's emulator crashes on, which kills the
  sign-in screen. Under emulation the install takes about 2 hours.

## Open work

- Apt repo go-live: deploy `aws/apt-repo.yaml` (pick the domain first), then on a trusted
  IT machine run `./apt-repo.sh setup <RepoUrl>`, back up the key and commit the two files
  it writes
- Real help-desk URL in `etc/xdg/kcm-about-distrorc` and `pizzatech-help.desktop`
- Landscape/Intune enrolment in `late-commands`
- Staff ISO first-boot service: rotate the shared LUKS passphrase and escrow a recovery key
  (the public ISO already has the owner choose theirs on first start)
- authd (Entra ID / Google) sign-in configuration
- Android: OEM branding pack and MDM policy set once models/MDM are chosen (see android/README.md)
