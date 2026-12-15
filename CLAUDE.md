# Pizza Technologies OS - notes for Claude Code

Ubuntu-based company OS for Pizza Technologies staff laptops, plus the Android phone plan.
It's built as **stock Ubuntu Desktop LTS + one Debian package** (`pizzatech-desktop`),
installed unattended from a remastered ISO. Don't fork Ubuntu or rebuild the base
system. Keeping upstream security updates flowing is a core design goal.

## Commands

- `./build-deb.sh` builds `dist/pizzatech-desktop_<ver>_all.deb` and regenerates the
  artwork if `cairocffi` is installed.
- `python3 tools/make_art.py` regenerates all images (boot frames, wordmark, logo,
  wallpapers). Brand colours are at the top of the file.
- `./make-iso.sh <ubuntu-desktop.iso>` builds the installer ISO. It refuses to run
  while `autoinstall/autoinstall.yaml` still has `CHANGE-ME` placeholders.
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
- Bump `Version:` in `DEBIAN/control` for every change that ships.
- Desktop policy lives in dconf: `etc/dconf/db/pizzatech.d/` (keys) and `locks/`
  (keys staff can't change). Login screen: `etc/dconf/db/gdm.d/`.
- Boot animation: `usr/share/plymouth/themes/pizzatech/pizzatech.script`, with 48
  frames named `pizza-00.png`..`pizza-47.png`. It must keep the password callbacks,
  because disks are LUKS-encrypted and the unlock prompt comes from this theme.
- Maintainer scripts must be idempotent and must not fail the install. Use `|| true`
  on steps that are only nice to have.
- The apt signing key's private half lives in `~/.pizzatech-apt-gnupg` on an IT machine.
  Never generate, copy or commit it here. For tests, use a throwaway `APT_GNUPGHOME` in a
  scratch copy of the repo, so no test key lands in `package/`.
- `pizzatech-desktop` must always ship the repo source and keyring. A build without them
  would drop the repo from laptops for good, so `apt-repo.sh add` refuses it.
  `52pizzatech-unattended` auto-installs from `Origin: Pizza Technologies`; keep the two in step.
- Security changes: avoid anything that can lock staff out (e.g. USBGuard without a
  generated allow-list, or SSH hardening on machines that have no SSH). Test in a VM first.

## Testing

- Lint: `shellcheck build-deb.sh make-iso.sh apt-repo.sh package/pizzatech-desktop/DEBIAN/{postinst,prerm,postrm}`
- Package check: `lintian dist/*.deb` (missing changelog/copyright and, once the apt repo is
  set up, `package-installs-apt-sources` are known and expected)
- Boot splash preview on a desktop VM:
  `sudo plymouthd; sudo plymouth --show-splash; sleep 8; sudo plymouth quit`
- A full install test needs a VM (QEMU/virt-manager) booted from the built ISO, using UEFI and
  a blank 40 GB disk.

## Open work

- Apt repo go-live: deploy `aws/apt-repo.yaml` (pick the domain first), then on a trusted
  IT machine run `./apt-repo.sh setup <RepoUrl>`, back up the key and commit the two files
  it writes
- Landscape/Intune enrolment in `late-commands`
- First-boot service: rotate LUKS passphrase and escrow recovery key
- authd (Entra ID / Google) sign-in configuration
- Android: OEM branding pack and MDM policy set once models/MDM are chosen (see android/README.md)
