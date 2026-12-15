#!/usr/bin/env bash
# Download the brand fonts that tools/make_art.py draws text with, into
# tools/fonts/. They are the fonts of the company website
# (pizzatechnologies.dpdns.org): Space Grotesk for the logo's "TECHNOLOGIES"
# and Syne for the "PizzaTechnologies" wordmark. Both are under the SIL Open
# Font License; they are only needed to redraw the artwork, so they are not
# committed or shipped in the package.
set -euo pipefail
cd "$(dirname "$0")"
mkdir -p fonts

css=$(curl -fsS -A 'Wget/1.21' \
    'https://fonts.googleapis.com/css2?family=Space+Grotesk:wght@600&family=Syne:wght@700;800')

fetch() { # family weight file
    local url
    url=$(printf '%s\n' "$css" | awk -v fam="'$1'" -v w="$2" '
        /font-family:/ { f = ($2 " " $3); sub(/;$/, "", f); gsub(/;/, "", f) }
        /font-family:/ { fam_line = $0 }
        /font-weight:/ { wt = $2; sub(/;/, "", wt) }
        /src: url\(/ { if (index(fam_line, fam) && wt == w) { u = $2; sub(/^url\(/, "", u); sub(/\).*/, "", u); print u } }')
    [ -n "$url" ] || { echo "No $1 $2 in the Google Fonts answer" >&2; exit 1; }
    curl -fsS -o "fonts/$3" "$url"
    head -c 4 "fonts/$3" | od -An -tx1 | grep -q '00 01 00 00' || { echo "fonts/$3 is not a TrueType font" >&2; exit 1; }
    echo "fonts/$3"
}

fetch 'Space Grotesk' 600 SpaceGrotesk-SemiBold.ttf
fetch 'Syne' 700 Syne-Bold.ttf
fetch 'Syne' 800 Syne-ExtraBold.ttf
