#!/usr/bin/env bash
#
#  make-web-assets.sh
#  MacJi
#
#  Created: 2026-11-26
#  Refreshes the website's copies in WEB/assets: screenshots and icon as WebP, the PNGs that
#  browsers and link previews need, and the emoji and symbol data the live demo reads.
#
####################
#### Usage
### scripts/make-web-assets.sh    rewrite WEB/assets from assets/ and the app's emoji and symbol data
# Example: scripts/make-screenshots.sh && scripts/make-web-assets.sh && git diff --stat WEB
# Needs cwebp (brew install webp).
##################

set -euo pipefail
source "$(dirname "${BASH_SOURCE[0]}")/config.sh"
[[ "${1:-}" == "-h" || "${1:-}" == "--help" ]] && { print_usage "$0"; exit 0; }
command -v cwebp >/dev/null || fail "cwebp is not installed." "Run: brew install webp"

web="$MACJI_ROOT/WEB/assets"
shots="$MACJI_ROOT/assets/screenshots_by_agent"
icons="$MACJI_ROOT/assets/icon"

####################
#### WebP copies
### Quality 90 with sharp YUV keeps the screenshots' small text crisp at about a tenth of the size.

to_webp() {
    [[ -f "$1" ]] || fail "${1#"$MACJI_ROOT"/} is missing." "Run scripts/make-screenshots.sh first."
    cwebp -quiet -q 90 -alpha_q 100 -m 6 -sharp_yuv "$1" -o "$2" || fail "cwebp could not convert ${1#"$MACJI_ROOT"/}."
}

gif_to_webp() {
    [[ -f "$1" ]] || fail "${1#"$MACJI_ROOT"/} is missing." "Run scripts/make-screenshots.sh first."
    gif2webp -quiet -q 85 -m 4 "$1" -o "$2" || fail "gif2webp could not convert ${1#"$MACJI_ROOT"/}."
    webpmux -set loop 1 "$2" -o "$2" || fail "webpmux could not set loop count on ${2#"$MACJI_ROOT"/}."
}

mkdir -p "$web/screenshots" "$web/icon" "$web/data"
for name in picker picker-search picker-symbols picker-emoticons settings inline-panel symbol-panel emoticon-panel aliases-page; do
    for theme in light dark; do
        to_webp "$shots/$name-$theme.png" "$web/screenshots/$name-$theme.webp"
    done
done
for name in inline-panel symbol-panel emoticon-panel; do
    for theme in light dark; do
        gif_to_webp "$shots/$name-$theme.gif" "$web/screenshots/$name-$theme-anim.webp"
    done
done
to_webp "$icons/icon_128x128@2x.png" "$web/icon/icon-256.webp"

##################

####################
#### Plain copies
### Link previews read the PNG screenshot; favicons and home-screen icons stay PNG.

cp "$shots/inline-panel-light.png" "$web/screenshots/inline-panel-light.png"
cp "$icons/icon_32x32@2x.png" "$web/icon/favicon-64.png"
cp "$icons/icon_128x128@2x.png" "$web/icon/icon-256.png"
if [[ -f "$icons/rocket_3d_icon_nobg.png" ]]; then
    command -v ffmpeg >/dev/null || fail "ffmpeg is not installed." "Run: brew install ffmpeg"
    ffmpeg -y -v error -i "$icons/rocket_3d_icon_nobg.png" -vf "scale=256:256:force_original_aspect_ratio=decrease:flags=lanczos,pad=256:256:(ow-iw)/2:(oh-ih)/2:color=0x00000000" -pix_fmt rgba "$web/icon/rocket-256.png"
    ffmpeg -y -v error -i "$icons/rocket_3d_icon_nobg.png" -vf "scale=64:64:force_original_aspect_ratio=decrease:flags=lanczos,pad=64:64:(ow-iw)/2:(oh-ih)/2:color=0x00000000" -pix_fmt rgba "$web/icon/rocket-favicon-64.png"
    cwebp -quiet -q 90 -alpha_q 100 -m 6 "$web/icon/rocket-256.png" -o "$web/icon/rocket-256.webp"
fi
cp "$MACJI_ROOT/MacJi/Shared/Glyphs/Resources/emoji.json" "$web/data/emoji.json"
cp "$MACJI_ROOT/MacJi/Shared/Glyphs/Resources/symbols.json" "$web/data/symbols.json"

##################

du -h "$web"/screenshots/*.webp "$web"/icon/*.webp | sed "s|$MACJI_ROOT/||"
ok "Website assets written to WEB/assets/"
