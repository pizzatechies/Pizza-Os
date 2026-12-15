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
| Updates | Ubuntu security updates and new Pizza Tech package versions install automatically every day |
| Privacy | No crash/usage telemetry; no USB autorun |

## Layout

```
build-deb.sh                     build the branding + security package -> dist/
make-iso.sh                      turn an official Ubuntu ISO into the Pizza Tech installer
apt-repo.sh                      publish package updates to laptops (signed apt repository)
aws/apt-repo.yaml                AWS hosting for the apt repository (S3 + CloudFront)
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
./build-deb.sh                   # -> dist/pizzatech-desktop_<version>_all.deb
```

Try it on an existing Ubuntu VM first:

```bash
sudo apt install ./dist/pizzatech-desktop_*_all.deb
sudo reboot
```

Make the installer ISO:

1. Download Ubuntu Desktop LTS from ubuntu.com.
2. Edit `autoinstall/autoinstall.yaml` and replace every `CHANGE-ME`.
3. Run `./make-iso.sh ubuntu-<version>-desktop-amd64.iso`.

The ISO **wipes the disk with no questions asked**. Label USB sticks clearly.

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
