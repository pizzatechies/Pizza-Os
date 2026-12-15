#!/usr/bin/env bash
# Pizza Technologies apt repository: ship pizzatech-desktop updates to laptops.
#
#   ./apt-repo.sh setup https://apt.example.com/pizzatech   once: signing key + laptop config
#   ./apt-repo.sh add [file.deb] [suite]   publish a build (default: current build, to pilot)
#   ./apt-repo.sh promote <version>        copy a pizzatech-desktop version from pilot to stable
#   ./apt-repo.sh upload <target>          copy the repo to S3 (s3://bucket/os) or rsync host
#   ./apt-repo.sh pull <target>            fetch the published repo onto a new machine
#   ./apt-repo.sh status                   URL, signing key expiry, versions in each suite
#
# The repo is a directory of static files (APT_REPO_DIR, default dist/apt), hosted on
# S3 + CloudFront (aws/apt-repo.yaml). The private signing key lives in APT_GNUPGHOME
# (default ~/.pizzatech-apt-gnupg) and must never be committed. See README.md.
set -euo pipefail
cd "$(dirname "$0")"

PKG=package/pizzatech-desktop
# Both live under /etc so they are conffiles: removing the package (without purge)
# keeps the source and its key together, so apt never sees a source with no key.
KEYRING_PATH=/etc/apt/keyrings/pizzatech-archive-keyring.gpg
SOURCES_PATH=/etc/apt/sources.list.d/pizzatech.sources
KEYRING=$PKG$KEYRING_PATH
SOURCES=$PKG$SOURCES_PATH
REPO=${APT_REPO_DIR:-dist/apt}
export GNUPGHOME=${APT_GNUPGHOME:-$HOME/.pizzatech-apt-gnupg}

KEY_UID="Pizza Technologies OS archive signing key"
KEY_LIFETIME=5y
ORIGIN="Pizza Technologies"   # 52pizzatech-unattended auto-installs updates from this origin
LABEL="Pizza Technologies OS"
SUITES="pilot stable"         # new builds go to pilot; promote moves them to stable
COMPONENT=main
# Arch-independent packages are listed for each architecture. i386 is included
# so laptops with i386 multiarch enabled don't print a notice on every update.
ARCHES="amd64 arm64 i386"
# apt ignores MD5/SHA1, so only publish SHA256/SHA512 checksums
FTPARCHIVE=(apt-ftparchive -o APT::FTPArchive::MD5=false -o APT::FTPArchive::SHA1=false)

die() { echo "apt-repo: $*" >&2; exit 1; }
warn() { echo "apt-repo: warning: $*" >&2; }
usage() { sed -n '2,13p' "$0" | sed 's/^# \{0,1\}//'; exit 1; }

need() {
    local tool
    for tool in "$@"; do
        case $tool in
            aws) command -v aws >/dev/null || die "the AWS CLI is missing (sudo snap install aws-cli --classic)" ;;
            *) command -v "$tool" >/dev/null || die "$tool is missing (sudo apt install apt-utils gnupg rsync)" ;;
        esac
    done
}

# "fingerprint expiry-epoch" for each primary key in keyring $1 (expiry empty = never)
key_info() {
    gpg --batch --show-keys --with-colons "$1" 2>/dev/null |
        awk -F: '$1=="pub" {e=$7; p=1; next} p && $1=="fpr" {print $10, e; p=0}'
}

have_secret() {
    [ -d "$GNUPGHOME" ] && gpg --batch --list-secret-keys "$1" >/dev/null 2>&1
}

# Keys that laptops trust and whose private key is here. Every one of them signs,
# so a key rotation works while laptops still hold only the old key.
signing_fprs() {
    [ -f "$KEYRING" ] || die "not set up yet: run $0 setup <https-url> first"
    local fpr exp now found=0
    now=$(date +%s)
    while read -r fpr exp; do
        have_secret "$fpr" || continue
        if [ -n "$exp" ]; then
            [ "$exp" -gt "$now" ] ||
                die "signing key $fpr expired on $(date -d "@$exp" +%F). See README.md, 'Signing key'."
            [ $(( (exp - now) / 86400 )) -ge 180 ] ||
                warn "signing key $fpr expires on $(date -d "@$exp" +%F). Extend it now (README.md, 'Signing key')."
        fi
        echo "$fpr"
        found=1
    done < <(key_info "$KEYRING")
    [ "$found" = 1 ] ||
        die "the private key for $KEYRING is not in $GNUPGHOME. Import your backup: GNUPGHOME=$GNUPGHOME gpg --import <backup.asc>"
}

# Rebuild and sign dists/ for every suite from what is in pool/<suite>/
index_suites() {
    local fprs fpr suite arch stage
    local sign=()
    fprs=$(signing_fprs)
    for fpr in $fprs; do sign+=(--local-user "$fpr!"); done
    [ -t 0 ] && GPG_TTY=$(tty) && export GPG_TTY

    stage=$(mktemp -d)
    # shellcheck disable=SC2064  # expand $stage now
    trap "rm -rf '$stage'" EXIT
    for suite in $SUITES; do
        mkdir -p "$REPO/pool/$suite" "$stage/$suite"
        ( cd "$REPO" && "${FTPARCHIVE[@]}" packages "pool/$suite" 2>/dev/null ) > "$stage/Packages"
        for arch in $ARCHES; do
            mkdir -p "$stage/$suite/$COMPONENT/binary-$arch"
            cp "$stage/Packages" "$stage/$suite/$COMPONENT/binary-$arch/Packages"
            gzip -9nk "$stage/$suite/$COMPONENT/binary-$arch/Packages"
        done
        # DoByHash adds by-hash/ copies of every index. apt then fetches indexes by
        # checksum, so a CDN edge holding a newer InRelease than Packages (or the other
        # way round) can't produce a hash mismatch on laptops.
        "${FTPARCHIVE[@]}" -o APT::FTPArchive::DoByHash=true \
            -o APT::FTPArchive::Release::Origin="$ORIGIN" \
            -o APT::FTPArchive::Release::Label="$LABEL" \
            -o APT::FTPArchive::Release::Suite="$suite" \
            -o APT::FTPArchive::Release::Codename="$suite" \
            -o APT::FTPArchive::Release::Architectures="$ARCHES" \
            -o APT::FTPArchive::Release::Components="$COMPONENT" \
            -o APT::FTPArchive::Release::Description="$LABEL packages ($suite)" \
            release "$stage/$suite" > "$stage/Release"
        mv "$stage/Release" "$stage/$suite/Release"
        gpg "${sign[@]}" --digest-algo SHA512 --clearsign \
            -o "$stage/$suite/InRelease" "$stage/$suite/Release"
        gpg "${sign[@]}" --digest-algo SHA512 --armor --detach-sign \
            -o "$stage/$suite/Release.gpg" "$stage/$suite/Release"
        gpgv --keyring "./$KEYRING" "$stage/$suite/InRelease" 2>/dev/null ||
            die "$suite: the new signature does not verify against $KEYRING"
    done

    # Every suite signed fine: swap them in
    mkdir -p "$REPO/dists"
    for suite in $SUITES; do
        rm -rf "$REPO/dists/$suite"
        mv "$stage/$suite" "$REPO/dists/$suite"
    done
    cp "$KEYRING" "$REPO/pizzatech-archive-keyring.gpg"
}

cmd_setup() {
    local url=${1:-} fprs fpr
    [ -n "$url" ] || die "usage: $0 setup https://apt.example.com/pizzatech"
    case $url in
        https://*) ;;
        http://*) warn "plain http: packages are still signature-checked, but use https in production" ;;
        *) die "the URL must start with https://" ;;
    esac
    case $url in *[[:space:]]*|*CHANGE-ME*) die "that URL looks like a placeholder: $url" ;; esac
    url=${url%/}
    need gpg

    mkdir -p "$GNUPGHOME"
    chmod 700 "$GNUPGHOME"

    if [ -f "$KEYRING" ]; then
        # Keep the key(s) laptops already trust; re-export so a new expiry date ships too
        fprs=$(key_info "$KEYRING" | cut -d' ' -f1)
        echo "Keeping the signing key(s) laptops already trust: $fprs"
    else
        fprs=$(gpg --batch --list-secret-keys --with-colons "=$KEY_UID" 2>/dev/null |
                   awk -F: '$1=="fpr" {print $10; exit}') || true
        if [ -z "$fprs" ]; then
            echo "Creating the archive signing key in $GNUPGHOME."
            echo "Choose a strong passphrase and store it in the IT password vault."
            gpg --quick-generate-key "$KEY_UID" ed25519 sign "$KEY_LIFETIME"
            fprs=$(gpg --batch --list-secret-keys --with-colons "=$KEY_UID" |
                       awk -F: '$1=="fpr" {print $10; exit}')
            [ -n "$fprs" ] || die "key generation failed"
        fi
    fi
    for fpr in $fprs; do
        gpg --batch --list-keys "$fpr" >/dev/null 2>&1 ||
            die "key $fpr is not in $GNUPGHOME. Import your backup: GNUPGHOME=$GNUPGHOME gpg --import <backup.asc>"
    done

    mkdir -p "$(dirname "$KEYRING")" "$(dirname "$SOURCES")"
    # shellcheck disable=SC2086  # one argument per fingerprint
    gpg --batch --export --export-options export-minimal $fprs > "$KEYRING.new"
    mv "$KEYRING.new" "$KEYRING"
    cat > "$SOURCES" <<EOF
# Pizza Technologies OS package updates. Written by apt-repo.sh setup.
# Pilot laptops also get the pilot suite: see README.md, "Shipping updates".
Types: deb
URIs: $url
Suites: stable
Components: $COMPONENT
Signed-By: $KEYRING_PATH
EOF

    cat <<EOF

Laptop config written:
  $KEYRING
  $SOURCES
Next: commit both files, bump Version in $PKG/DEBIAN/control,
then ./build-deb.sh && ./apt-repo.sh add

BACK UP THE PRIVATE KEY NOW. Without it you can't ship updates to laptops:
  GNUPGHOME=$GNUPGHOME gpg --export-secret-keys --armor $fprs > /media/<usb>/pizzatech-apt-signing-key.secret.asc
Keep two offline copies (e.g. USB sticks in two safes). Never commit it.
EOF
}

cmd_add() {
    local deb=${1:-} suite=${2:-pilot} pkg ver arch name dest other newest
    if [ -z "$deb" ]; then
        deb=dist/pizzatech-desktop_$(awk '/^Version:/ {print $2}' "$PKG/DEBIAN/control")_all.deb
    fi
    [ -f "$deb" ] || die "$deb not found (run ./build-deb.sh)"
    case " $SUITES " in *" $suite "*) ;; *) die "unknown suite '$suite' (choose: $SUITES)" ;; esac
    need apt-ftparchive gpg gpgv dpkg-deb
    signing_fprs >/dev/null

    pkg=$(dpkg-deb -f "$deb" Package)
    ver=$(dpkg-deb -f "$deb" Version)
    arch=$(dpkg-deb -f "$deb" Architecture)
    name=${pkg}_${ver#*:}_${arch}.deb

    # A pizzatech-desktop build without the repo config would delete it from every
    # laptop that installs it, and those laptops would never get another update.
    if [ "$pkg" = pizzatech-desktop ]; then
        if ! cmp -s <(dpkg-deb --fsys-tarfile "$deb" | tar -xO ".$SOURCES_PATH" 2>/dev/null) "$SOURCES" ||
           ! cmp -s <(dpkg-deb --fsys-tarfile "$deb" | tar -xO ".$KEYRING_PATH" 2>/dev/null) "$KEYRING"; then
            die "$deb doesn't carry the current repo config and key. Rebuild it with ./build-deb.sh"
        fi
    fi

    # One version = one file, everywhere. Different bytes under the same version
    # would make laptops in different suites disagree about what that version is.
    for other in "$REPO"/pool/*/"$name"; do
        [ -f "$other" ] || continue
        cmp -s "$deb" "$other" ||
            die "$other is a different build of $pkg $ver. Bump Version in DEBIAN/control and rebuild"
    done

    mkdir -p "$REPO/pool/$suite"
    for other in "$REPO/pool/$suite/${pkg}"_*.deb; do
        [ -f "$other" ] || continue
        newest=$(dpkg-deb -f "$other" Version)
        if dpkg --compare-versions "$ver" lt "$newest"; then
            warn "$suite already has $pkg $newest, so laptops will keep that and ignore $ver"
        fi
    done

    dest=$REPO/pool/$suite/$name
    cp "$deb" "$dest"
    index_suites
    echo "Published $pkg $ver to $suite in $REPO. Next: $0 upload <target>"
}

cmd_promote() {
    local arg=${1:-} name src
    [ -n "$arg" ] || die "usage: $0 promote <version>   (e.g. $0 promote 1.1.0)"
    case $arg in
        *.deb) name=$(basename "$arg") ;;
        *) name=pizzatech-desktop_${arg}_all.deb ;;
    esac
    src=$REPO/pool/pilot/$name
    [ -f "$src" ] ||
        die "$name is not in pilot. Pilot has: $(find "$REPO/pool/pilot" -name '*.deb' -printf '%f ' 2>/dev/null)"
    need apt-ftparchive gpg gpgv
    signing_fprs >/dev/null
    mkdir -p "$REPO/pool/stable"
    cp "$src" "$REPO/pool/stable/$name"
    index_suites
    echo "Promoted $name to stable. Next: $0 upload <target>"
}

# Packages and pool first, signed Release files last, so laptops never get a Release
# that lists files the server doesn't have yet. Nothing is ever deleted: laptops with
# an older InRelease still find the by-hash files it names.
upload_s3() {
    local target=${1%/}
    local s3=(aws s3 sync --no-progress --no-guess-mime-type --content-type application/octet-stream)
    local forever='public, max-age=31536000, immutable' short='public, max-age=60'
    # A version's .deb never changes (add enforces it), so CloudFront can keep it for a year
    "${s3[@]}" --cache-control "$forever" "$REPO/pool" "$target/pool"
    "${s3[@]}" --cache-control "$short" --exclude '*Release' --exclude '*Release.gpg' \
        "$REPO/dists" "$target/dists"
    "${s3[@]}" --cache-control "$short" --exclude '*' --include '*Release' --include '*Release.gpg' \
        "$REPO/dists" "$target/dists"
    aws s3 cp --no-progress --content-type application/octet-stream --cache-control "$short" \
        "$REPO/pizzatech-archive-keyring.gpg" "$target/pizzatech-archive-keyring.gpg"
}

cmd_upload() {
    local target=${1:-}
    [ -n "$target" ] || die "usage: $0 upload s3://<bucket>/os   (UploadTarget from the CloudFormation stack)"
    [ -d "$REPO/dists" ] || die "nothing to upload: $REPO has no dists/ yet"
    case $target in
        s3://*)
            need aws
            upload_s3 "$target"
            echo "Uploaded $REPO to $target. Laptops see it within a minute."
            return ;;
    esac
    need rsync
    target=${target%/}/
    rsync -rlt --chmod=D755,F644 \
        --exclude='/dists/*/InRelease' --exclude='/dists/*/Release' --exclude='/dists/*/Release.gpg' \
        "$REPO/" "$target"
    rsync -rlt --chmod=D755,F644 "$REPO/" "$target"
    echo "Uploaded $REPO to $target"
}

cmd_pull() {
    local source=${1:-}
    [ -n "$source" ] || die "usage: $0 pull s3://<bucket>/os"
    mkdir -p "$REPO"
    case $source in
        s3://*) need aws; aws s3 sync --no-progress "${source%/}" "$REPO" ;;
        *) need rsync; rsync -rlt "${source%/}/" "$REPO/" ;;
    esac
    echo "Pulled into $REPO"
}

cmd_status() {
    local fpr exp suite f
    if [ -f "$SOURCES" ]; then
        echo "Laptops fetch from: $(awk '/^URIs:/ {print $2}' "$SOURCES")"
    else
        echo "Not set up yet: $0 setup <https-url>"
    fi
    if [ -f "$KEYRING" ]; then
        while read -r fpr exp; do
            printf 'Signing key %s: expires %s, private key %s\n' "$fpr" \
                "$(if [ -n "$exp" ]; then date -d "@$exp" +%F; else echo never; fi)" \
                "$(if have_secret "$fpr"; then echo "in $GNUPGHOME"; else echo "NOT in $GNUPGHOME"; fi)"
        done < <(key_info "$KEYRING")
    fi
    for suite in $SUITES; do
        f=$REPO/dists/$suite/$COMPONENT/binary-amd64/Packages
        printf '%-7s ' "$suite:"
        if [ -s "$f" ]; then
            awk '/^Package:/ {p=$2} /^Version:/ {printf "%s %s  ", p, $2}' "$f"
            echo
        else
            echo "(empty)"
        fi
    done
}

case ${1:-} in
    setup|add|promote|upload|pull|status) cmd=$1; shift; "cmd_$cmd" "$@" ;;
    *) usage ;;
esac
