# Breeze OS Phase 13 hardware test checklist (Pi 5, 1080p HDMI)

Testing is deferred until a Pi 5 is available; no flashing/booting/emulator tests were run
from the build VM. Until then every feature is "implemented, untested".

## Final build verification on VM (2026-12-19, `lineage_rpi5_tv-bp4a-user`, release keys)
- [x] `build.status`: START 2026-12-19T17:39:00Z, EXIT 0 2026-12-19T17:42:02Z; final successful build driver `breeze-manifest/build.sh` (2m55s incremental after earlier full compile).
- [x] Fingerprint/tags: `Raspberry/lineage_rpi5_tv/rpi5:16/BP4A.251205.006/eng.superd:user/release-keys`; `ro.build.type=user`, `ro.build.tags=release-keys`.
- [x] Images: boot.img 128M (FAT32 verified with mdir: cmdline.txt, ramdisk.img, Image 51,878,400 B, 7 dtbs, overlays/), system.img 3.0G (2.0G filesystem tree), vendor.img 384M.
- [x] BreezeLauncher `/system/priv-app/BreezeLauncher/BreezeLauncher.apk` (35,752,728 B), package `org.breeze.launcher`, platform cert SHA-256 equals `/mnt/aosp/breeze-keys/platform.x509.pem`; permissions include INSTALL_PACKAGES, INJECT_EVENTS, MANAGE_APP_OPS_MODES, BLUETOOTH_SCAN/CONNECT, NEARBY_WIFI_DEVICES, SET_TIME_ZONE, WRITE_SECURE_SETTINGS, ACCESS_LOCAL_NETWORK.
- [x] Whitelist/default-permission XMLs installed in `/system/etc/permissions` and `/system/etc/default-permissions`.
- [x] Wholphin 1.1.2 (`com.github.damontecres.wholphin` vc63) and Jellyfin 0.20.2 (`org.jellyfin.androidtv` vc200299) under `/system/app/Wholphin|Jellyfin`; Play Store (`com.android.vending` 49.2.23) and GMS 25.50.34 under `/system/product/priv-app/GappsTubesky|GappsGmsCore`, PRESIGNED.
- [x] SetupWraithPrebuilt, TvProvision, TvSampleLeanbackLauncher and inert LineageGoogleSetupWraith* overlays absent from installed-files/product_packages and system tree; no `tungsten.setupwraith` refs in permissions/sysconfig; `gapps.rc`, GApps permission/default-permission XMLs present.
- [x] RROs installed: `/vendor/overlay/BreezeSystemUiOverlay.apk`, `BreezeTvSettingsOverlay.apk`, `BreezeAtvGappsOverlay.apk`.
- [x] `/system/product/media/bootanimation.zip` 4,118,775 B; desc `1280 720 30`, part0 fade-in + part1 loop.
- [x] Signed OTA bundle `breeze-ota-Raspberry_lineage_rpi5_tv_rpi5_16_BP4A.251205.006_eng.superd_user_release-keys_.zip` (3.6G) in `/mnt/aosp/releases/`; `.sha256` OK; SHA256SUMS.sig `Verified OK` with releasekey.x509.pem; ZIP has whole-file SignApk signature (`signed by SignApk`, otacert) and contains boot/system/vendor images, ota-info.txt, scripts.
- [x] Repo audit: no `.pk8`, keystore, `.apk`, `bootanimation.zip`, `out/` tracked in any Breeze git repo; keys backed up outside VM `/home/soul/breeze-backups/breeze-keys-2026-12-19` (22 files).

## Hardware / runtime checks on a Pi 5 (deferred; no hardware/emulator flashing on build VM)
- [ ] `build.status` ends `EXIT 0` for `lineage_rpi5_tv-bp4a-user` with release keys (done on VM).
- [ ] `out/target/product/rpi5/{boot.img,system.img,vendor.img}` exist; boot.img is FAT32
      (check `mdir /mnt/aosp/lineage/out/host/linux-x86/bin/mtools` or mount loop) with
      `cmdline.txt`, `ramdisk.img`, `Image`, dtbs, `overlays/`.
- [ ] `system.img` contains `/system/priv-app/BreezeLauncher/BreezeLauncher.apk`,
      `/system/etc/permissions/privapp-permissions-org.breeze.launcher.xml`,
      `/system/etc/default-permissions/default-permissions-org.breeze.launcher.xml`,
      `/product/media/bootanimation.zip`, `/system/app/Wholphin/Wholphin.apk`,
      `/system/app/Jellyfin/Jellyfin.apk`, GApps under `/product/priv-app`
      (Tubesky/Play Store, PrebuiltGmsCorePano/GMS) and **no** SetupWraithPrebuilt,
      no TvProvision, no TvSampleLeanbackLauncher.
- [ ] Overlay APKs (`BreezeSystemUiOverlay`, `BreezeTvSettingsOverlay`, ATVOverlay) under
      `/vendor/overlay` or `/product/overlay`.
- [ ] Launcher manifest has HOME priority 100, LEANBACK_LAUNCHER, permissions
      INSTALL_PACKAGES/INJECT_EVENTS/BLUETOOTH_SCAN/CONNECT/NEARBY_WIFI_DEVICES/etc.
- [ ] `aapt2 dump badging` on Wholphin/Jellyfin shows expected packages
      (`com.github.damontecres.wholphin`, `org.jellyfin.androidtv`).
- [ ] OTA bundle `verify` passes (`SHA256SUMS.sig`, `.sha256`, signapk whole-file).
- [ ] `git ls-files` across all Breeze repos contains no `.pk8`, keystore, OTA keys,
      `out/` or staged APK/GApps dirs.

## Flashing and first boot
- [ ] Confirm target device via `lsblk -f` before writing the microSD/USB (never flash
      the VM `/dev/nvme0n1`). Flash `rpi5-mkimg.sh` output or write boot/system/vendor.
- [ ] Pi 5 boots to the Breeze OS boot animation (1280x720 BREEZE OS wordmark, fade-in,
      breathing glow) at 1080p HDMI.
- [ ] First boot shows the Breeze Setup Wizard, not Google SetupWraith/TvProvision.
- [ ] Wizard is fully navigable with D-pad/OK/Back on a USB keyboard/CEC remote; focus
      is always visible; text is readable at 1080p.
- [ ] Skip setup (global) works at every step and opens the Breeze home; after skip or
      finish it is not shown again on reboot (Settings > Revisit setup wizard reopens it).
- [ ] Per-step skip works for Wi-Fi, Bluetooth, Display, Audio, Apps, Jellyfin, Profile;
      confirmation screen appears before Finish; Back returns to previous step.
- [ ] Language/region and time zone selection persists; time zone applies (privileged
      SET_TIME_ZONE); Settings changes persist.

## Network, Bluetooth and setup wizard features
- [ ] Wi-Fi scan lists SSIDs and on-screen keyboard password entry connects to WPA2/WPA3.
- [ ] Bluetooth scan discovers devices; on-screen remote pairing works; with no input
      device present, auto-discovery and HID auto-pair of a nearby BT HID remote works
      (Bluetooth defaults on; permissions pre-granted).
- [ ] Bluetooth keyboards/controllers/headphones can pair manually.
- [ ] Display screen lists supported 1920x1080 modes (1080p default) and scaling choice
      persists; audio screen lists HDMI/USB/Bluetooth outputs and choice persists.
- [ ] Jellyfin server + account setup with on-screen keyboard works; Connect succeeds;
      profile name rename works.
- [ ] Sideloading toggle On/Off exists in wizard and Settings and persists.

## Launcher / home / input / idle
- [ ] Breeze is default HOME; Back on home never exits; Menu key opens Settings.
- [ ] Home shows hero backdrop, Continue Watching and Latest Additions from Jellyfin
      (Wholphin watched state) and Apps row with Wholphin, Jellyfin, Play Store, Settings.
- [ ] Clicking media cards opens Wholphin playback deep link (`wholphin://play?...`).
- [ ] Game controller A/B/Start map to OK/Back/Menu.
- [ ] Settings: theme toggle (glass dark/airy light), auto-update toggles for Wholphin
      and Jellyfin, Check now, Profiles add/switch, Jellyfin login, phone web remote URL,
      ambient idle toggle, sideloading toggle + Install APK file + unknown-sources screen.
- [ ] Sideloading off blocks APK install with message; on allows Install APK file via
      Document picker using privileged PackageInstaller; Settings unknown-sources screen
      opens; AppOps mode applied for apps requesting REQUEST_INSTALL_PACKAGES.
- [ ] Ambient idle screen appears after 5 minutes on home, shows drifting clock/date,
      wakes on any remote/controller key without activating an app behind it.

## Phone web remote, apps, Play Store, CEC, 24p, fast boot
- [ ] Settings shows `http://<Pi-IP>:8088`; phone browser on same Wi-Fi opens remote page;
      D-pad/OK/Back/Home/Menu/PlayPause/Next/Prev/Vol/Mute inject keys into Breeze and
      Wholphin; Open Wholphin/Jellyfin buttons launch apps; Restart web remote works.
- [ ] Wholphin v1.1.2 and Jellyfin v0.20.2 launch and play from Jellyfin server.
- [ ] Auto-update engine checks official GitHub Releases and silently updates newer
      Wholphin/Jellyfin builds (requires privileged INSTALL_PACKAGES + signed same key).
- [ ] Google Play (Tubesky) launches, sign-in works with GMS/GSF; SetupWraith absent;
      Play Store can install an app; no Google setup wizard hijacks first boot.
- [ ] HDMI-CEC: TV remote D-pad/OK/Back controls Breeze; TV standby/sleep behavior per
      default CEC config; CEC HAL service runs with `/dev/cec0`.
- [ ] 24p/refresh-rate: playing 24p content via Wholphin/ExoPlayer requests matching
      display mode where HDMI EDID offers 24Hz; SurfaceFlinger frame-rate override props
      active; no judder/black screen regressions.
- [ ] Boot time measured; fast-boot props (`ro.setupwizard.mode=DISABLED`,
      `pm.dexopt.first-boot=verify`, no TvProvision/sample launcher) effective.
- [ ] Boot animation replaced by Breeze wordmark; no ATV/Lineage boot animation.
- [ ] SystemUI/TvSettings overlay palette (glass dark + sky blue) applied; TV volume
      dialog/recents/settings readable.

## Security / release / limits
- [ ] SSH on Pi image remains key-only / UFW restricted as configured; no default passwords.
- [ ] Release user build has no root adb by default; test adb debug only if needed via
      userdebug build.
- [ ] OTA bundle signature verifies with public release cert; release keys remain only
      on VM+offline backup, never in git.
- [ ] Confirm documented limits: hardware HEVC decode only (H.264/AV1 software), Widevine
      L3 only, powered-off Pi cannot be woken by BT/CEC (physical power button only).
