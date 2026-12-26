#!/usr/bin/env bash
# Build unsigned arm64e IPAs (Terminus + Demo) on Linux with theos/clang.
#
# Uses the Android/theos-style iPhoneOS SDK installed under $THEOS/sdks
# (iPhoneOS16.5.sdk here). The sources are written against the iOS 27 SDK but
# only public/stable headers are required; the iOS 27 ABI differences that
# matter (vm_statistics64 size, newer mach_port flags) are handled in-source.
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
  local dst="$1"
  mkdir -p "$dst"
  tar --exclude=.git -cf - -C "$ROOT" src sources resources third_party demo | tar -xf - -C "$dst"
}

subst_plist() { # in out exec name bundle version
  python3 - "$@" <<'PY'
import sys
src, dst, exe, name, bundle, version = sys.argv[1:7]
s = open(src).read()
for a, b in (("$(EXECUTABLE_NAME)", exe), ("$(PRODUCT_BUNDLE_IDENTIFIER)", bundle),
             ("$(PRODUCT_NAME)", name), ("$(MARKETING_VERSION)", version),
             ("$(CURRENT_PROJECT_VERSION)", "1"), ("$(DEVELOPMENT_LANGUAGE)", "en")):
    s = s.replace(a, b)
open(dst, "w").write(s)
PY
}

package_ipa() { # app_dir(binary inside .theos/obj/.../X.app) out_ipa
  local built_app="$1" out_ipa="$2" appname="$3" payload="$WORK/payload-$3"
  rm -rf "$payload/Payload"
  mkdir -p "$payload/Payload/$appname.app"
  cp "$built_app/$appname" "$payload/Payload/$appname.app/$appname"
  cp "$payload/Info.plist" "$payload/Payload/$appname.app/Info.plist"
  # resources
  local r
  for r in "$payload/resources/"*.hwx; do
    [ -f "$r" ] && cp "$r" "$payload/Payload/$appname.app/"
  done
  for r in "$payload/resources/"*.png; do
    [ -f "$r" ] && cp "$r" "$payload/Payload/$appname.app/"
  done
  "$THEOS/toolchain/linux/iphone/bin/ldid" -S "$payload/Payload/$appname.app/$appname"
  (cd "$payload" && rm -f "$out_ipa" && zip -qry "$out_ipa" Payload)
  echo "[+] $out_ipa"
}

build_terminus() {
  local d="$WORK/terminus"
  copy_tree "$d"
  mkdir -p "$WORK/payload-Terminus/resources"
  subst_plist "$d/src/info.plist" "$WORK/payload-Terminus/Info.plist" Terminus Terminus com.0xjohnny.Terminus 1.0
  cp "$d/resources/"*.hwx "$WORK/payload-Terminus/resources/"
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
  (cd "$d" && make >/dev/null)
  package_ipa "$d/.theos/obj/debug/arm64e/Terminus.app" "$OUT/Terminus-unsigned.ipa" Terminus
}

build_demo() {
  local d="$WORK/demo"
  copy_tree "$d"
  mkdir -p "$WORK/payload-Demo/resources"
  subst_plist "$d/demo/app/info.plist" "$WORK/payload-Demo/Info.plist" Demo Demo com.forcequit.demo 1.0
  cp "$d/resources/"*.hwx "$WORK/payload-Demo/resources/"
  cp "$d/demo/app/revealer_squircle.png" "$WORK/payload-Demo/resources/"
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
  (cd "$d" && make >/dev/null)
  package_ipa "$d/.theos/obj/debug/arm64e/Demo.app" "$OUT/Demo-unsigned.ipa" Demo
}

case "$WHAT" in
  all) build_terminus; build_demo ;;
  terminus) build_terminus ;;
  demo) build_demo ;;
  *) echo "usage: $0 [all|terminus|demo]" >&2; exit 2 ;;
esac

(cd "$OUT" && shasum -a 256 *.ipa > SHA256SUMS && cat SHA256SUMS)
