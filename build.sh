#!/bin/bash
# Reproducible Breeze OS image build driver. Run on the VM after repo sync and staging.
set -euo pipefail
AOSP_DIR="${BREEZE_AOSP_DIR:-/mnt/aosp/lineage}"
VARIANT="${BREEZE_BUILD_VARIANT:-user}"
JOBS="${BREEZE_BUILD_JOBS:-$(nproc)}"
export PATH="$HOME/bin:$PATH"
export TMPDIR="${TMPDIR:-/mnt/aosp/tmp}"
export USE_CCACHE="${USE_CCACHE:-1}"
export CCACHE_EXEC="${CCACHE_EXEC:-/usr/bin/ccache}"
export CCACHE_DIR="${CCACHE_DIR:-/mnt/aosp/ccache}"
cd "$AOSP_DIR"
source build/envsetup.sh
lunch "lineage_rpi5_tv-bp4a-${VARIANT}"
echo "START $(date -u +%FT%TZ) variant=$VARIANT" > "$AOSP_DIR/build.status"
if ! device/brcm/rpi5/breeze/build_prebuilts.sh > "$AOSP_DIR/prebuilts.log" 2>&1; then
  echo "PRESTAGE FAILED" >> "$AOSP_DIR/build.status"
  tail -n 40 "$AOSP_DIR/prebuilts.log" >&2
  exit 1
fi
set +e
make bootimage systemimage vendorimage -j"$JOBS" 2>&1 | tee "$AOSP_DIR/build.log"
rc=${PIPESTATUS[0]}
set -e
echo "EXIT $rc $(date -u +%FT%TZ)" >> "$AOSP_DIR/build.status"
exit "$rc"
