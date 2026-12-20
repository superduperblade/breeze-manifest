# Releasing Breeze OS

## Release signing keys (never commit these)

A full set of 11 release key pairs was generated on 2026-12-19 with AOSP
`development/tools/make_key` (RSA 2048, unencrypted PKCS#8, 10000 day validity) in
`/mnt/aosp/breeze-keys` on the build VM:

    releasekey platform shared media networkstack sdk_sandbox bluetooth nfc testkey cts_uicc_2021 verity

Each pair is `<name>.pk8` + `<name>.x509.pem`. Only the public `.x509.pem` files may
be shared; the `.pk8` private keys and the OTA signing key must never enter git.
On the build VM the source tree sees them via gitignored symlinks
`/mnt/aosp/lineage/vendor/lineage-priv/keys -> /mnt/aosp/breeze-keys` (and
`/mnt/aosp/lineage/breeze-keys` for fallback); `device/brcm/rpi5/breeze/build_prebuilts.sh`
creates both links automatically when `/mnt/aosp/breeze-keys/releasekey.x509.pem` exists.
`device/brcm/rpi5/lineage_rpi5_tv.mk` sets
`PRODUCT_DEFAULT_DEV_CERTIFICATE := vendor/lineage-priv/keys/releasekey`, which LineageOS
maps to `release-keys` build tags/fingerprint. All platform-signed system apps (including
the privileged `BreezeLauncher`) and the OTA bundle therefore use Breeze release keys
instead of AOSP test keys.

Outside-VM backup (verified, mode 700, keep offline/secure, do not attach to tickets):

    /home/soul/breeze-backups/breeze-keys-2026-12-19/

Restore on a clean VM:

    mkdir -p /mnt/aosp/breeze-keys && chmod 700 /mnt/aosp/breeze-keys
    # copy the backed-up *.pk8 / *.x509.pem here
    mkdir -p /mnt/aosp/lineage/vendor/lineage-priv
    ln -sfn /mnt/aosp/breeze-keys /mnt/aosp/lineage/vendor/lineage-priv/keys
    ln -sfn /mnt/aosp/breeze-keys /mnt/aosp/lineage/breeze-keys

## Reproducing the final `user` build

1. Prepare Ubuntu VM per BUILD_LOG Phase 1/2, sync LineageOS 23.2 + Raspberry Vanilla
   `android-16.0` with the `rpi5.xml` local manifest, and overlay the Breeze repos from
   `breeze-manifest/default.xml`.
2. Restore the release keys outside git as above.
3. Run the build driver `breeze-manifest/build.sh` (copied to `/mnt/aosp/lineage` or run
   directly from the repo). It runs:

       BREEZE_BUILD_VARIANT=user /mnt/aosp/breeze/breeze-manifest/build.sh

   which lunches `lineage_rpi5_tv-bp4a-user`, runs `device/brcm/rpi5/breeze/build_prebuilts.sh`
   (Gradle-builds `BreezeLauncher.apk`, checks/stages Wholphin/Jellyfin APKs and MindTheGapps
   minimal minus SetupWraith, generates `bootanimation.zip`), then builds
   `bootimage systemimage vendorimage` with `tee /mnt/aosp/lineage/build.log` and
   `build.status`. Prebuilt/generated binaries (`breeze/BreezeLauncher.apk`,
   `breeze/prebuilt/`, `breeze/gapps-prebuilt/`, `bootanimation.zip`) are gitignored and
   reproducible from the scripts + official GitHub Releases by sha256.
4. Verify outputs: `out/target/product/rpi5/{boot.img,system.img,vendor.img}`; optionally
   run `rpi5-mkimg.sh` to create the full Raspberry Vanilla image `.img`.

## Signed OTA update bundles

After the user build succeeds:

    device/brcm/rpi5/breeze/make_ota.sh

creates `/mnt/aosp/releases/breeze-ota-<fingerprint>.zip` (and `.sha256`) containing
`boot.img`, `system.img`, `vendor.img`, `ota-info.txt`, `SHA256SUMS`, an OpenSSL
`SHA256SUMS.sig` signed with `breeze-keys/releasekey.pk8`, the public
`releasekey.x509.pem`, and `rpi5-mkimg.sh`; the whole ZIP is additionally whole-file
signed with AOSP `signapk.jar -w` using releasekey.

Distribution: signed OTA bundles and checksums are published on GitHub Releases at
https://github.com/superduperblade/breeze-manifest/releases (source repos live under
https://github.com/superduperblade). Because GitHub limits a single release asset to 2 GiB
and the 3.6 GiB OTA ZIP exceeds that, release assets are split with `split -b 1800M` into
`breeze-ota-...zip.partaa` / `.partab`; download all parts, verify the `.sha256`, rejoin with
`cat breeze-ota-*.zip.part* > breeze-ota.zip`, then verify `SHA256SUMS.sig` against
`releasekey.x509.pem` and flash via `rpi5-mkimg.sh` (fresh image) or write boot/system/vendor
to the existing partitions; the Pi 5 boot partition is FAT (p1), system p5, vendor p6,
metadata p7, userdata p3 on the SD/USB image.
App updates (Wholphin, official Jellyfin TV) are fetched from their own official GitHub
Releases by the launcher's auto-update engine; a full in-OS A/B OTA installer is not
implemented on this non-A/B, recovery-less Pi 5 target.

## Release checklist

- [ ] `build.status` shows `EXIT 0` on a `user` build with release keys present.
- [ ] `boot.img`, `system.img`, `vendor.img` exist and sizes fit partition limits.
- [ ] `make_ota.sh` output verifies: extract `SHA256SUMS`, `SHA256SUMS.sig`, `releasekey.x509.pem` and run
      `openssl x509 -in releasekey.x509.pem -pubkey -noout | openssl dgst -sha256 -verify /dev/stdin -signature SHA256SUMS.sig SHA256SUMS`
      (OpenSSL 4 requires the extracted public key form), then `sha256sum -c breeze-ota-*.zip.sha256`.
- [ ] Commit/tag source repos (tags are lightweight/annotated on git; keys and gitignored
      binaries remain out of git) and upload OTA bundle + sha256 to Releases.
- [ ] Keys backed up outside VM and git; test restore instructions on paper.
- [ ] Hardware test checklist (`breeze-manifest/TEST_CHECKLIST.md`) completed on a Pi 5.

## Hardware limits to state honestly in release notes

- Pi 5 (BCM2712) has hardware **HEVC** decode only; H.264 and AV1 are software-decoded.
- Widevine is **L3 only** (no L1); streaming services requiring L1/HDCP will not play HD/4K.
- A powered-off Pi 5 cannot be woken by a Bluetooth remote or HDMI-CEC; only the physical
  power button (or Pi 5 power button) wakes it. CEC/Bluetooth control works while powered on.
