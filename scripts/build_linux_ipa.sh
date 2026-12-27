#!/usr/bin/env bash
# Build unsigned IPAs (Terminus + Demo, arm64e and arm64) on Linux with
# theos/clang.  Uses the iPhoneOS SDK installed under $THEOS/sdks
# (iPhoneOS16.5.sdk here).  The sources target iOS 27 but only need stable
# public headers; the iOS 27 ABI differences that matter are handled in
# source (vm_statistics64 layout, newer mach_port flags).
#
# Usage: scripts/build_linux_ipa.sh [all|terminus|demo]
set -euo pipefail

ROOT="$(cd "$(dirname "$0")/.." && pwd)"
export THEOS="${THEOS:-/opt/theos}"
export PATH="$THEOS/bin:$PATH"
WHAT="${1:-all}"
OUT="$ROOT/dist"
WORK="$(mktemp -d /tmp/demo15-build.XXXXXX)"
trap 'rm -rf "$WORK"' EXIT

mkdir -p "$OUT"

copy_tree() {
  mkdir -p "$1"
  tar --exclude=.git -cf - -C "$ROOT" src sources resources third_party demo | tar -xf - -C "$1"
}

subst_plist() { # src dst exe name bundle version
  python3 - "$@" <<'PY'
import sys
src, dst, exe, name, bundle, version = sys.argv[1:7]
s = open(src).read()
for a, b in (("$(EXECUTABLE_NAME)", exe), ("$(PRODUCT_BUNDLE_IDENTIFIER)", bundle),
             ("$(PRODUCT_NAME)", name), ("$(MARKETING_VERSION)", version),
             ("$(CURRENT_PROJECT_VERSION)", "1"), ("$(DEVELOPMENT_LANGUAGE)", "en")):
    s = s.replace(a, b)
icon_keys = """    <key>CFBundleIconFiles</key>
    <array>
        <string>AppIcon60x60</string>
    </array>
    <key>CFBundleIcons</key>
    <dict>
        <key>CFBundlePrimaryIcon</key>
        <dict>
            <key>CFBundleIconFiles</key>
            <array>
                <string>AppIcon60x60</string>
            </array>
            <key>CFBundleIconName</key>
            <string>AppIcon</string>
        </dict>
    </dict>
"""
marker = "</dict>\n</plist>"
assert marker in s, dst
s = s.replace(marker, icon_keys + marker, 1)
open(dst, "w").write(s)
PY
}

# actool is unavailable on Linux, so the asset catalog cannot be compiled into
# Assets.car. Emit loose icon PNGs (60pt @1x/@2x/@3x + 1024 marketing) named by
# the CFBundleIconFiles base name instead; iOS accepts that legacy form.
make_icons() { # source-1024.png destination-dir
  python3 - "$1" "$2" <<'PY'
import os, sys
from PIL import Image
src, dst = sys.argv[1], sys.argv[2]
im = Image.open(src).convert("RGBA")
for name, size in (("AppIcon60x60.png", 60), ("AppIcon60x60@2x.png", 120),
                   ("AppIcon60x60@3x.png", 180), ("AppIcon1024.png", 1024)):
    im.resize((size, size), Image.LANCZOS).save(os.path.join(dst, name), optimize=True)
PY
}

# package_ipa <built .app dir> <out ipa> <app name> <arch suffix> <resource dir>
package_ipa() {
  local built_app="$1" out_ipa="$2" appname="$3" suffix="$4" resdir="$5"
  local payload="$WORK/payload-$3-$suffix"
  rm -rf "$payload"
  mkdir -p "$payload/Payload/$appname.app"
  cp "$built_app/$appname" "$payload/Payload/$appname.app/$appname"
  cp "$resdir/Info.plist" "$payload/Payload/$appname.app/Info.plist"
  local r
  for r in "$resdir/"*.hwx "$resdir/"*.png "$resdir/kernelcache."*; do
    [ -f "$r" ] && cp "$r" "$payload/Payload/$appname.app/"
  done
  "$THEOS/toolchain/linux/iphone/bin/ldid" -S "$payload/Payload/$appname.app/$appname"
  (cd "$payload" && rm -f "$out_ipa" && zip -qry "$out_ipa" Payload)
  echo "[+] $out_ipa"
}

# build_one <terminus|demo>
build_one() {
  local which="$1"
  local d="$WORK/$which"
  local appname outbase plist srcmake resdir
  copy_tree "$d"
  resdir="$WORK/res-$which"
  mkdir -p "$resdir"

  if [ "$which" = terminus ]; then
    appname=Terminus; outbase=Terminus
    subst_plist "$d/src/info.plist" "$resdir/Info.plist" Terminus Terminus com.0xjohnny.Terminus 1.0
    cp "$d/resources/"*.hwx "$resdir/"
    cp "$d/resources/kernelcache."* "$resdir/"
    make_icons "$d/src/assets.xcassets/appicon.appiconset/terminus-1024.png" "$resdir"
    cat > "$d/Makefile" <<'EOF'
TARGET := iphone:clang:16.5:16.0
ARCHS := arm64e
include $(THEOS)/makefiles/common.mk
APPLICATION_NAME = Terminus
Terminus_FILES = src/main.m \
  sources/krw/krw.m sources/krw/hwx_layout.m sources/krw/krw_api.m \
  sources/krw/libkrw_conformance.m sources/krw/transport.m sources/krw/target_profile.m \
  sources/kaslr/kaslr_slide.c sources/kaslr/leak.c \
  third_party/libgrabkernel2/src/appledb.m third_party/libgrabkernel2/src/grabkernel.m \
  third_party/libgrabkernel2/src/utils.m third_party/partial/src/partial.m
Terminus_FRAMEWORKS = UIKit IOKit Foundation
Terminus_LIBRARIES = compression z
Terminus_CFLAGS = -fobjc-arc -O2 -Wno-error -Wno-everything -Ithird_party/libgrabkernel2/include -Ithird_party/partial/include -Isources/krw -Isources/kaslr
include $(THEOS_MAKE_PATH)/application.mk
EOF
  else
    appname=Demo; outbase=Demo
    subst_plist "$d/demo/app/info.plist" "$resdir/Info.plist" Demo Demo com.forcequit.demo 1.0
    cp "$d/resources/"*.hwx "$resdir/"
    cp "$d/resources/kernelcache."* "$resdir/"
    cp "$d/demo/app/revealer_squircle.png" "$resdir/"
    make_icons "$d/demo/app/Assets.xcassets/AppIcon.appiconset/appicon-1024.png" "$resdir"
    cat > "$d/Makefile" <<'EOF'
TARGET := iphone:clang:16.5:16.0
ARCHS := arm64e
include $(THEOS)/makefiles/common.mk
APPLICATION_NAME = Demo
Demo_FILES = demo/app/demo_main.m demo/app/demo_run.m demo/app/demo_target.m \
  demo/app/bulk_session_lease.m demo/app/rc_compat.m demo/app/remotecall.m \
  demo/app/remotecall/preflight.m demo/app/remotecall/duo_milestone.m \
  demo/app/remotecall/duo_worker_io.m \
  sources/krw/krw.m sources/krw/hwx_layout.m sources/krw/krw_api.m \
  sources/krw/libkrw_conformance.m sources/krw/transport.m sources/krw/target_profile.m \
  sources/kaslr/kaslr_slide.c sources/kaslr/leak.c \
  third_party/libgrabkernel2/src/appledb.m third_party/libgrabkernel2/src/grabkernel.m \
  third_party/libgrabkernel2/src/utils.m third_party/partial/src/partial.m
Demo_FRAMEWORKS = UIKit IOKit Foundation CoreGraphics
Demo_LIBRARIES = compression z
Demo_CFLAGS = -fobjc-arc -O2 -Wno-error -Wno-everything -Idemo/app -Idemo/app/remotecall -Isources/krw -Isources/kaslr -Ithird_party/libgrabkernel2/include -Ithird_party/partial/include
include $(THEOS_MAKE_PATH)/application.mk
EOF
  fi

  local arch
  for arch in arm64e arm64; do
    (cd "$d" && make clean >/dev/null 2>&1 || true)
    (cd "$d" && make ARCHS=$arch >/dev/null 2>&1)
    local built="$d/.theos/obj/debug/$arch/$appname.app"
    test -x "$built/$appname"
    if [ "$arch" = arm64e ]; then
      package_ipa "$built" "$OUT/$outbase-unsigned.ipa" "$appname" "arm64e" "$resdir"
    else
      package_ipa "$built" "$OUT/$outbase-arm64-unsigned.ipa" "$appname" "arm64" "$resdir"
    fi
  done
}

case "$WHAT" in
  all) build_one terminus; build_one demo ;;
  terminus|demo) build_one "$WHAT" ;;
  *) echo "usage: $0 [all|terminus|demo]" >&2; exit 2 ;;
esac

(cd "$OUT" && shasum -a 256 *.ipa > SHA256SUMS && cat SHA256SUMS)
