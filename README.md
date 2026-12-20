# Breeze OS manifest and release docs

Breeze OS is a custom Android TV OS for Raspberry Pi 5 (BCM2712, 1080p HDMI), built on
LineageOS 23.2 (Android 16 QPR2) + Raspberry Vanilla `android-16.0` Pi 5 hardware support.
The launcher/setup wizard is a Jetpack Compose for TV app; SystemUI/TvSettings are restyled
by static RROs; Wholphin, the official Jellyfin TV app and Google Play (MindTheGapps minimal,
SetupWraith removed) are preinstalled.

## Repositories

GitHub: https://github.com/superduperblade (repos: `breeze-manifest`, `device_breeze_rpi5`, `breeze-launcher`, `breeze-system-ui`, `breeze-remote-service`, `breeze-bootanimation`).
Local mirrors on the build VM: `/mnt/aosp/breeze`. Signed OTA release assets: https://github.com/superduperblade/breeze-manifest/releases

| Repo | AOSP path | Contents |
| --- | --- | --- |
| `breeze-manifest` | (manifest repo) | this README, `BUILD_LOG.md`, `default.xml`, `rpi5.xml`, `build.sh`, `RELEASING.md`, `TEST_CHECKLIST.md` |
| `device_breeze_rpi5` | `device/brcm/rpi5` | Pi 5 TV product, prebuilt launcher/GApps/app modules, permission XMLs, CEC/display/boot configs, fetch/stage/build/make_ota scripts |
| `breeze-launcher` | `packages/apps/BreezeLauncher` | Breeze home (Jellyfin Continue Watching/Latest/Apps), Settings, first-boot setup wizard, phone web remote, Wholphin/Jellyfin auto-update, sideload installer, ambient idle screen |
| `breeze-system-ui` | `packages/apps/BreezeSystemUi` | RROs: `BreezeSystemUiOverlay`, `BreezeTvSettingsOverlay`, `BreezeAtvGappsOverlay` |
| `breeze-bootanimation` | `device/breeze/bootanimation` | bootanimation.zip generator (BREEZE OS typographic wordmark) |
| `breeze-remote-service` | `packages/apps/BreezeRemoteService` | documentation for the phone web remote implemented inside the launcher |

## Rebuild on a clean VM (summary; details in BUILD_LOG.md / RELEASING.md)

1. Install Ubuntu + LineageOS build packages, create `/mnt/aosp` storage, install `repo`,
   Android SDK (`platforms;android-37.2`, `build-tools;37.0.0`), OpenJDK 21, ccache, ImageMagick.
2. `repo init` LineageOS 23.2 (`lineage-23.2`), copy `rpi5.xml` into
   `.repo/local_manifests/breeze_rpi5.xml`, and add `default.xml` from this repo as a local
   manifest overlay (`.repo/local_manifests/breeze_github.xml`; it fetches the six Breeze
   repos from https://github.com/superduperblade), then `repo sync` + `repo manifest -r`.
3. Restore release keys outside git (`/mnt/aosp/breeze-keys`, symlink `breeze-keys` in the
   AOSP root) — see `RELEASING.md`. For dev builds without keys, AOSP test keys are used.
4. Run `breeze-manifest/build.sh` (default `BREEZE_BUILD_VARIANT=user`). It stages the
   Gradle launcher APK, downloads/sha256-verifies Wholphin/Jellyfin/MindTheGapps minimal
   into gitignored dirs (`breeze/fetch_prebuilts.sh`), generates `bootanimation.zip`, lunches
   `lineage_rpi5_tv-bp4a-user`, and builds `bootimage systemimage vendorimage`, logging to
   `/mnt/aosp/lineage/build.log` and `build.status`.
5. Create the SD/USB image with `rpi5-mkimg.sh` (from the device repo), publish signed
   update bundles from `device/brcm/rpi5/breeze/make_ota.sh` per `RELEASING.md`, and test
   with `TEST_CHECKLIST.md`.

Hardware limits: Pi 5 has hardware HEVC decode only (H.264/AV1 software); Widevine L3 only
(no L1); a powered-off Pi 5 cannot be woken by Bluetooth remote or HDMI-CEC.
