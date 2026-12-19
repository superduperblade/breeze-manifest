# Breeze OS — Build Log

Target: custom Android TV OS for Raspberry Pi 5 (BCM2712, Cortex-A76), 1080p output.
Base decision: **LineageOS 23.2 (Android 16 QPR2)** with Raspberry Vanilla `android-16.0` Pi 5 hardware projects.
Testing is deferred to Phase 13: everything below is "implemented/untested" until then.

---

## Phase 1 — Prepare the VM

Status: **done**. Host is Ubuntu 26.10 (GCP instance `instance-20261219-114352`), not Debian 13.
LineageOS wiki package list for Ubuntu 26.04+ was used (`libxml2` -> `libxml2-16`).

### Findings / decisions
- `superduperblade` initially had no sudo; `catmasterking` had passwordless sudo and key access. Added a sudoers drop-in for `superduperblade`, then removed SSH login for `catmasterking` via `AllowUsers superduperblade`.
- VM was provisioned with a single **500 GiB NVMe** (`/dev/nvme0n1`, partition `/dev/nvme0n1p1` mounted at `/`), not a separate data disk and not the 9.7 GB root described in the brief. No repartitioning or formatting was done. Created `/srv/aosp` on that same NVMe, bind-mounted it at `/mnt/aosp`, and added both the bind mount and the swap file to `/etc/fstab`.
- All source, `out/`, ccache (30 GB) and TMPDIR live under `/mnt/aosp`, never `/tmp` (which is a 45 GB RAM-backed tmpfs).
- Exact command results at end of Phase 1:
  - `df -h /mnt/aosp`: `/dev/root 484G total, 450G available` (500 GiB NVMe minus ext4 metadata and 32 GiB swap file; meets LineageOS 400 GB requirement).
  - `free -h`: Mem 88Gi total / 86Gi available; Swap 31Gi (32 GB swap file active).
  - `nproc`: 24.
  - `lsblk`: `nvme0n1 500G` with p1 `/` ext4, p13 `/boot`, p15 `/boot/efi`.

### Commands used (abridged)
```bash
# root access via catmasterking (temporary break-glass), then grant superduperblade sudo
sudo bash -c 'echo "superduperblade ALL=(ALL) NOPASSWD:ALL" > /etc/sudoers.d/90-breeze-superduperblade && chmod 440 /etc/sudoers.d/90-breeze-superduperblade && visudo -cf /etc/sudoers.d/90-breeze-superduperblade'

# /mnt/aosp bind mount + 32 GB swap
sudo mkdir -p /srv/aosp /mnt/aosp
sudo chown superduperblade:superduperblade /srv/aosp /mnt/aosp
echo "/srv/aosp /mnt/aosp none bind 0 0" | sudo tee -a /etc/fstab
sudo mount /mnt/aosp
sudo fallocate -l 32G /srv/aosp/swapfile && sudo chmod 600 /srv/aosp/swapfile
sudo mkswap /srv/aosp/swapfile
echo "/srv/aosp/swapfile none swap sw 0 0" | sudo tee -a /etc/fstab
sudo swapon /srv/aosp/swapfile

# build dependencies (LineageOS wiki, Ubuntu 26.04+ variant)
sudo apt-get install -y bc bison build-essential ccache curl erofs-utils flex g++-multilib gcc-multilib \
  git git-lfs gnupg gperf imagemagick kmod protobuf-compiler python3-protobuf lib32readline-dev lib32z1-dev \
  libdw-dev libelf-dev libgnutls28-dev lz4 libsdl1.2-dev libssl-dev libxml2-16 libxml2-utils lzop pngcrush \
  rsync schedtool squashfs-tools xsltproc xxd zip zlib1g-dev dosfstools e2fsprogs fdisk kpartx mtools \
  tmux python3-pip vim nano htop jq python-is-python3
# repo launcher and official platform-tools
curl -fsSL https://storage.googleapis.com/git-repo-downloads/repo -o ~/bin/repo && chmod a+x ~/bin/repo
sudo unzip -q /tmp/platform-tools.zip -d /opt/android-sdk
sudo ln -sf /opt/android-sdk/platform-tools/adb /usr/local/bin/adb
sudo ln -sf /opt/android-sdk/platform-tools/fastboot /usr/local/bin/fastboot

# git identity, lfs, ccache/TMPDIR
git config --global user.name "Breeze OS Builder"
git config --global user.email "breeze@breeze-os.local"
git lfs install --skip-repo
export USE_CCACHE=1 CCACHE_EXEC=/usr/bin/ccache CCACHE_DIR=/mnt/aosp/ccache TMPDIR=/mnt/aosp/tmp
ccache -M 30G && ccache -o compression=true
# (also added those exports to ~/.bashrc)
```

### SSH hardening
Drop-in `/etc/ssh/sshd_config.d/00-breeze-hardening.conf`: `PermitRootLogin no`, `PasswordAuthentication no`,
`KbdInteractiveAuthentication no`, `PubkeyAuthentication yes`, `PermitEmptyPasswords no`, `X11Forwarding no`,
`AllowAgentForwarding no`, `AllowTcpForwarding no`, `PermitTunnel no`, `MaxAuthTries 3`, `LoginGraceTime 30`,
`AllowUsers superduperblade`. Validated with `sshd -t`, reloaded with `systemctl reload ssh` while a persistent
SSH ControlMaster stayed open, and tested a fresh key-only login before/after enabling UFW (incoming deny, allow 22/tcp).
Root login and `catmasterking` login both fail.

### Issues
- `apt-get install liblz4-tool` failed (no candidate on Ubuntu 26.10); replaced with `lz4`.
- Initial combined apt command aborted because of that package; reran with the corrected list successfully.

---

## Phase 2 — Find the base

Status: **done** (source base identified; build verification in Phase 3).

### Chosen base
- **LineageOS branch:** `lineage-23.2` (Android 16 QPR2). Both 22.2 and 23.2 exist for Pi 5 per KonstaKANG;
  23.2 is the newer working Pi 5 TV tree and aligns with Raspberry Vanilla `android-16.0`.
- **LineageOS manifest:** `https://github.com/LineageOS/android.git`, branch `lineage-23.2`
  (`refs/tags/android-16.0.0_r4` AOSP tag for platform projects, 993 base projects).
- **KonstaKANG status:** `konstakang.com/devices/rpi5/LineageOS23-ATV` (release
  `lineage-23.2-20260520-UNOFFICIAL-KonstaKANG-rpi5-atv`, target `lineage_rpi5_tv`) exists and documents HDMI-CEC,
  H.265 hardware decode, etc. However, KonstaKANG's own LineageOS device tree/local manifest is **not publicly
  published**: the KonstaKANG GitHub org has 0 public repos, and the site's Sources section only links the kernel.
  The public hardware source is **Raspberry Vanilla** (`https://github.com/raspberry-vanilla`).
- **Pi 5 device tree:** `https://github.com/raspberry-vanilla/android_device_brcm_rpi5`, branch `android-16.0`
  (AOSP 16 device configuration; `device.mk`, `BoardConfig.mk`, `aosp_rpi5_tv.mk`, HAL sources under the device tree).
  Licence: Apache-2.0 (device config); KonstaKANG-derived parts noted in headers.
- **Pi 5 kernel:**
  - Prebuilt kernel/dtb/overlays used by the device build: `raspberry-vanilla/android_device_brcm_rpi5-kernel`,
    branch `android-16.0` (contains `Image`, `bcm2712*.dtb`, `overlays/`, `modules/`).
  - Kernel source: `raspberry-vanilla/android_kernel_manifest`, branch `android-16.0` (`manifest_brcm_rpi.xml`)
    -> `raspberry-vanilla/android_kernel_brcm_rpi`, branch `android-16.0`, initialised on AOSP kernel manifest
    `common-android16-6.12-lts`; build with `tools/bazel build --config=fast --config=stamp //common:rpi5`.
- **Other Raspberry Vanilla projects:** `proprietary_vendor_brcm`, `external/alsa-lib`, `alsa-utils`, `libcamera`,
  `libpisp`, `libyuv_chromium`, `ffmpeg`, `ffmpeg_codec2`, `libudev-zero`, `drm_hwcomposer`, `mesa3d-rpi`, `minigbm`,
  `rust/ninja-to-soong`, `v4l2_codec2` (all branch `android-16.0`).
- **Lunch target:** Upstream Raspberry Vanilla `AndroidProducts.mk` (android-16.0) exposes
  `aosp_rpi5_tv-trunk_staging-userdebug` (README text says `aosp_rpi5_tv-bp4a-userdebug`; source is authoritative and
  will be checked after sync). KonstaKANG's released Lineage target/product name is `lineage_rpi5_tv` (observed in
  an independent Pi 5 fixes repo). Since the public RV product does not inherit `vendor/lineage`, we will create a
  `lineage_rpi5_tv` product file for the Lineage 23.2 build in Phase 3 (no feature changes).
- **RAM/disk expectations:** LineageOS 21+ officially recommends 64 GB RAM and 400 GB disk. VM provides 88 GiB RAM
  and 450 GiB free disk (500 GiB NVMe), so both are met.

### Local manifest (`/mnt/aosp/lineage/.repo/local_manifests/breeze_rpi5.xml`)
Defines remote `rv` (https://github.com/) and pulls the RV Pi 5 device tree, prebuilt kernel, vendor blobs and the
external hardware projects above. Removes the conflicting AOSP/Lineage projects first:
`platform/external/libcamera`, `platform/external/libudev-zero`, `platform/external/drm_hwcomposer`,
`platform/external/minigbm`, `platform/external/rust/ninja-to-soong`, `LineageOS/android_external_v4l2_codec2`.
Does **not** replace `build/make` or `build/soong` (keeps LineageOS build system). Validated with `repo init`
and `repo manifest` (1174 projects total, 16 RV projects, no conflicting paths). A copy is stored in this repo as
`rpi5.xml`.

### Commands used
```bash
mkdir -p /mnt/aosp/lineage && cd /mnt/aosp/lineage
repo init -u https://github.com/LineageOS/android.git -b lineage-23.2 --git-lfs --no-clone-bundle
# write .repo/local_manifests/breeze_rpi5.xml, then refresh/validate
repo init -u https://github.com/LineageOS/android.git -b lineage-23.2 --git-lfs --no-clone-bundle
repo manifest -o /tmp/merged-manifest.xml
tmux new-session -d -s breeze-sync /mnt/aosp/lineage/run_sync.sh   # repo sync -c --no-clone-bundle -j8 | tee sync.log
```

---

## Cross-phase decisions (live)

- **OTA distribution (Phase 12):** signed OTA zips will be published as assets in the **Releases** section of the
  designated GitHub repository, and the in-ROM Updater will fetch the latest release via the GitHub Releases API.
  The release repo/endpoint will be a build-time config value; signing keys remain outside git.
- **Phase 4 prep (done while Phase 3 build is running):** initialized local git repos under `/mnt/aosp/breeze/`
  (`breeze-manifest`, `device_breeze_rpi5` fork with `upstream` remote + branch `breeze`, `breeze-launcher`,
  `breeze-system-ui`, `breeze-remote-service`, `breeze-bootanimation`). Backup copy created outside VM at
  `/home/soul/breeze-backups/2026-12-19/breeze-repos.tar.gz` (local workstation path).
- **Coding style notes:** no hosted git remote for push; `device_breeze_rpi5.upstream` exists only to pull fixes.
  OTA update retrieval via GitHub Releases per user decision.
- **Media client (user decision):** use **Wholphin** (https://github.com/damontecres/Wholphin, GPL-2.0,
  package `com.damontecres.wholphin` to be verified from the APK) as the default Jellyfin client instead of the
  official Jellyfin app. Latest release observed 2026-11-20: `v1.1.2`; the arm64-v8a asset is
  `Wholphin-arm64-v8a.apk` (46.7 MB). Note upstream warning: `v1.1.x` is the last series supporting Jellyfin
  10.10/10.11; `v1.2.0` will require Jellyfin 12+. Launcher media actions will open Wholphin.
- **Launcher scaffold (Phase 5 start, done while Phase 3 build runs):** `breeze-launcher` now builds a debug
  Compose for TV app with AGP 9.5.3 (built-in Kotlin), Gradle 9.9.4, Compose BOM 2026.12.00, tv-material 1.1.0;
  `compileSdk = 37` + `compileSdkMinor = 2` (because latest AndroidX requires API 37.1+), `minSdk/targetSdk = 36`.
  SDK now includes `platforms;android-37.2` and `build-tools;37.0.0`. `./gradlew assembleDebug` succeeds
  (APK 34 MB). Implemented, untested.
- **Wholphin package verified:** release `v1.1.2` asset `Wholphin-arm64-v8a.apk` (sha256
  `5c1cec6cae94614fb7e561017bfb73adc8c621390ea31492893bb6307cff7144`) has package
  `com.github.damontecres.wholphin` (versionCode 63, versionName `1.1.2-0-gc530f5c5`, min/target SDK from
  badging: target 37). It exposes `LEANBACK_LAUNCHER` and a `wholphin://` VIEW/SEARCH/PLAYBACK deep-link activity.
- **Official Jellyfin app included too (user decision):** preinstall the official Android TV Jellyfin app alongside
  Wholphin. Verified from release `jellyfin/jellyfin-androidtv` `v0.20.2`: asset
  `jellyfin-androidtv-v0.20.2-release.apk` (sha256
  `c7e2c84f916a43d8403b117d64cfd289d0fac16fa86233e9aa06acdf90ac9701`), package `org.jellyfin.androidtv`,
  versionCode 200299, versionName 0.20.2, minSdk 23, targetSdk 36, launchable activity
  `org.jellyfin.androidtv.ui.startup.StartupActivity`, native code includes arm64-v8a.
- **App auto-update option (user decision):** launcher Settings has persisted toggles for auto-updating both
  Wholphin and Jellyfin (default on). The future updater engine will poll GitHub Releases for
  `damontecres/Wholphin` (pick `Wholphin-arm64-v8a.apk`) and `jellyfin/jellyfin-androidtv` (pick
  `jellyfin-androidtv-v*-release.apk`), verify/install with the privileged system app. Launcher data layer and
  Settings UI toggles are implemented; updater engine is pending (Phase 11/12).
- **Launcher Phase 5 progress (implemented, untested):** `breeze-launcher` now has a Compose for TV home screen
  (hero backdrop, Continue Watching + Latest Additions from Jellyfin API, progress bars, dynamic Apps row),
  D-pad focus, Jellyfin login/token storage (AES-GCM key in Android Keystore), named local + Jellyfin profiles,
  Glass Dark / Airy Light themes, Settings overlay with profile/Jellyfin/theme/auto-update controls. Builds
  (`assembleDebug`) successfully. Commands: `./gradlew assembleDebug --no-daemon` (ANDROID_HOME=/mnt/aosp/android-sdk).
- **First-boot Breeze Setup Wizard (user requirement, implement in a later phase):** before entering the main
  launcher on first boot, show a TV-friendly setup wizard navigable entirely with Bluetooth remote / D-pad /
  HDMI-CEC (OK/Back, large text, clear focus, no mouse or physical keyboard). Steps: language/region/time zone;
  Wi-Fi scan + connect with on-screen keyboard; Bluetooth scan + pair (remotes, keyboards, headphones,
  controllers) — must support pairing a Bluetooth HID remote when no input device is paired yet, with automatic
  nearby-device discovery; Display (resolution, refresh rate, scaling, default 1080p); Audio output selection;
  optional Jellyfin server/account; initial user profile; Skip for optional steps; persistent config; confirmation
  screen before finish; launch Breeze launcher automatically; never show wizard again after successful completion
  but individual settings revisit-able later. Replaces Android's TvProvision/setup wizard.
- **Setup wizard can be skipped (user clarification):** the first-boot setup screen also offers a global Skip setup
  action that bypasses the wizard and opens the launcher. Skipping should mark onboarding as done (do not show the
  wizard again; settings remain editable later), while Wi-Fi / Jellyfin / profile can be configured later in
  Settings. Note this relies on at least one working input path (HDMI-CEC TV remote, USB keyboard/gamepad, or a
  Bluetooth device) to navigate the Skip button.
- **Auto-update engine (implemented, untested):** launcher now checks GitHub Releases on startup (throttled 6 h
  when toggles enabled) and via Settings -> Check now. It selects `Wholphin-arm64-v8a.apk` from
  `damontecres/Wholphin` and `jellyfin-androidtv-v*-release.apk` from `jellyfin/jellyfin-androidtv`, verifies the
  GitHub asset `sha256:` digest, checks the archive package name/versionCode, and installs through
  `PackageInstaller` with `USER_ACTION_NOT_REQUIRED`. Silent installs depend on the launcher being a privileged
  system app granted `android.permission.INSTALL_PACKAGES` (privapp-permissions whitelist in Phase 6). Without it
  the session reports failure and retries later. Declared `INSTALL_PACKAGES` and `REQUEST_INSTALL_PACKAGES` in the
  launcher manifest.
- **Wholphin deep links verified:** v1.1.2 `IntentService` accepts action
  `com.github.damontecres.wholphin.PLAYBACK` with data `wholphin://play?itemId=<uuid>&position=<ms>` (query
  parameters) and manifest declares scheme `wholphin`. Launcher media cards now send this intent (verified source,
  compiled; untested on device) with fallback to normal Wholphin launch.
- **Google Play preinstalled (user requirement):** use **MindTheGapps 16.0.0 arm64 ATV** add-on. Verified
  GitHub project `MindTheGapps/16.0.0-arm64-ATV`, release `MindTheGapps-16.0.0-arm64-ATV-20261128_211955`
  (2026-11-28). Downloaded and verified `MindTheGapps-16.0.0-arm64-ATV-minimal-20261128_212128.zip`
  (230,028,738 bytes; sha256 `fb5f1420127f7bfa21db6840414c24d93b9f52a97a2893cbe23a7fe9ea8e5ec1`, matches GitHub asset digest).
  Zip listing/badging confirmed it contains `Tubesky.apk` = **Google Play Store** package `com.android.vending`
  (versionName 49.2.23-31, launchable `com.google.android.finsky.tvmainactivity.TvMainActivity`, label
  "Play Store"), `PrebuiltGmsCorePano.apk` = GMS `com.google.android.gms` (25.50.34), GoogleServicesFramework,
  and also `SetupWraithPrebuilt.apk` (Google TV setup wraith — must be disabled/removed or bypassed so the Breeze
  setup wizard runs), Katniss, AtvRemoteService, etc. Full variant also exists (240,557,677 bytes,
  sha256 `a71da728...`) with extra Google apps; minimal is sufficient for Play Store + GMS. Plan: integrate as
  preinstalled product packages in Phase 11 (or flashable add-on); ensure Play Store is not broken by removed
  TvProvision/SetupWraith; Google Play apps update themselves via Play Store.
- **Sideloading / unknown sources (user requirement):** non-Google-Play APKs should be installable, or easily
  enabled from Settings. Plan for Phase 11 / launcher Settings: a TV-friendly "Unknown app installs" section
  that opens the system unknown-sources screen (`Settings.ACTION_MANAGE_UNKNOWN_APP_SOURCES`) and/or toggles
  `REQUEST_INSTALL_PACKAGES` via app-op for installed installer apps (launcher will be privileged, whitelist
  `MANAGE_APP_OPS_MODES` if using AppOps directly). Also ensure the package installer flow is reachable from the
  launcher and storage/Downloads access works for sideloaded APKs.
- **Sideloading toggle in setup wizard and Settings (user clarification):** enabling non-Google-Play APK installs
  ("unknown sources"/sideloading) must be configurable during first-boot setup (e.g. a toggle on the Security /
  Apps step, included in confirmation) and changeable later in launcher Settings. The setup choice persists and
  should be applied to the privileged installer flow (and/or AppOps per installer app), so users can enable or
  disable sideloading from either UI.
- **Baseline build fix (Phase 3, build-system compatibility):** first full build reached 97% (151,587/155,018
  ninja targets) then failed building `boot.img`: `Disallowed PATH tool "mkfs.fat" used` (Soong path_interposer
  blocks host PATH tools not built in-tree). Patched `device/brcm/rpi5/mkbootimg.mk` to use in-tree mtools
  (`$(HOST_OUT_EXECUTABLES)/mtools` as `mformat` via `bash -c 'exec -a mformat ...'`, plus `mcopy`/`mmd`
  symlinks) instead of host `mkfs.fat`; also replaced parse-time `$(shell mcopy ...)` with proper recipe loops
  and added explicit `$(HOST_MTOOLS)` prerequisite. `make bootimage` then succeeded: 128 MiB FAT32 `boot.img`
  with `cmdline.txt` (118 bytes), `ramdisk.img` (1.5 MiB), `Image` (51.9 MB), 7 dtbs and `overlays/`; verified with
  `mdir`. Full `run_build.sh` restarted in tmux `breeze-build` to finish `systemimage`/`vendorimage`.
- **Sideloading setting UI added to launcher (implemented, untested):** Settings now has a persisted
  "Non-Play APK installs: On/Off" toggle (`sideloading_enabled`, default on) plus an "Open unknown-sources
  settings" button that launches `Settings.ACTION_MANAGE_UNKNOWN_APP_SOURCES`. Enforcement via the future
  privileged installer/AppOps and the first-boot setup wizard toggle is still pending (Phase 6/11).
- **Phase 5 (first-boot setup wizard, implemented in launcher, compile-verified only / untested):**
  `breeze-launcher` commit adds `ui/setup/SetupWizardScreen.kt`, `TvOnScreenKeyboard.kt`,
  `SetupNetworkSteps.kt` and setup fields in `ProfileStore`/`LauncherViewModel`.
  - Shown on first boot while `setup_completed=false`; global **Skip setup** marks `setup_completed=true`,
    `setup_skipped=true` and opens home; per-step **Skip this step** on every optional step; **Finish setup**
    only on review/confirm screen. Reopen via Settings -> "Revisit setup wizard"; Back returns to previous step
    or home. `setup_completed` persisted in `breeze_profiles` SharedPreferences; never shown automatically again.
  - Steps: Language/region + time zone (LocaleManager app locale + AlarmManager.setTimeZone attempted/privileged
    later); Wi-Fi scan/connect (`WifiManager` scan + on-screen keyboard password, `addNetwork` with
    `WifiNetworkSuggestion` fallback); Bluetooth discovery and pairing (`startDiscovery`, `createBond`,
    auto-pair HID candidate when no non-virtual input device is present); Display (enumerates
    `Display.supportedModes`, 1080p default + overscan scaling 100/95/90% saved); Audio (enumerates
    `AudioManager.GET_DEVICES_OUTPUTS`, preference saved); Apps (non-Play APK installs toggle + Wholphin/Jellyfin
    auto-update toggles); Jellyfin optional login via on-screen keyboard; viewer profile rename; review/confirm.
  - Manifest adds Wi-Fi/Bluetooth/location/time-zone/network permissions for the wizard; privileged default
    permissions and actual display/audio/Wi-Fi apply are still to be wired in Phase 6/11.
  - `./gradlew assembleDebug` BUILD SUCCESSFUL (warnings only: deprecated Wi-Fi APIs, runCatching unused values).
- **Phase 6 (privileged launcher + default HOME, implemented / untested):** `device_breeze_rpi5` commit adds
  `Android.bp` modules `BreezeLauncher` (`android_app_import`, `privileged: true`, `certificate: "platform"`,
  prebuilt staged by `breeze/build_prebuilts.sh` from `./gradlew assembleDebug`, binary gitignored),
  `breeze_privapp_permissions` and `breeze_default_permissions` (`prebuilt_etc` under system/etc/permissions
  and system/etc/default-permissions). `lineage_rpi5_tv.mk` now ships `BreezeLauncher`, drops `TvProvision` and
  `TvSampleLeanbackLauncher`; launcher manifest HOME filter has priority 100 (TvSettings FallbackHome is
  -1000) so RoleManager/PackageManager chooses Breeze as the unique default HOME. Privapp whitelist:
  `INSTALL_PACKAGES`, `WRITE_SECURE_SETTINGS`, `SET_TIME_ZONE`, `BLUETOOTH_PRIVILEGED` (pure signature
  permissions `NETWORK_SETTINGS`, `MANAGE_APP_OPS_MODES`, `INJECT_EVENTS` come from platform signing).
  Default permissions pre-grant `BLUETOOTH_SCAN`, `BLUETOOTH_CONNECT`, `NEARBY_WIFI_DEVICES`,
  `ACCESS_FINE_LOCATION`, `ACCESS_LOCAL_NETWORK`. Launcher `completeSetup`/`skipSetup` set
  `device_provisioned`, `user_setup_complete`, `tv_user_setup_complete`; `setSideloadingEnabled` applies
  AppOps `android:request_install_packages` via platform API reflection to all apps requesting
  `REQUEST_INSTALL_PACKAGES`, and `BluetoothSetupStep` tries direct `BluetoothAdapter.enable()` before the
  enable intent. Build not rerun per user instruction (final build only).
- **Phase 8 (phone web remote, implemented / untested):** launcher commit adds
  `remote/BreezeWebRemoteServer.kt`: `ServerSocket` HTTP server on `0.0.0.0:8088` (no external deps) serving
  phone remote HTML/JS and endpoints `/key?code=`, `/app?name=wholphin|jellyfin`, `/status`. Injects key events
  via reflection to `InputManager.injectInputEvent` (platform-signed `INJECT_EVENTS`); Settings > Phone web
  remote shows URL and Restart. `breeze-remote-service` README documents implementation. Device default
  permissions add `ACCESS_LOCAL_NETWORK`; whitelist trimmed to privileged permissions.
- **Phase 7 (CEC / 24p / fast boot / idle, implemented / untested):** device commit sets CEC
  send-standby defaults on in `AndroidTvRpiOverlay` (CEC HAL + cec0 vendor props already
  present), product properties `ro.surface_flinger.enable_frame_rate_override=true`,
  `ro.surface_flinger.use_content_detection_for_refresh_rate=true`,
  `ro.surface_flinger.refresh_rate_switching=true` for 24p cadence where HDMI EDID supports it,
  `ro.setupwizard.mode=DISABLED`, `pm.dexopt.first-boot=verify` for fast boot. Launcher commit
  adds `AmbientIdleScreen`/`IdleTracker` (5 minute drifting clock/date idle screen, any key wakes
  without activating the UI behind it, persisted Settings toggle, default on) and MainActivity
  key interception.
- **Phase 9 (boot animation, implemented / untested):** `breeze-bootanimation` commit adds
  ImageMagick/DejaVu generator `generate_bootanimation.py`, README, gitignore; generated
  `bootanimation.zip` is 1280x720 30fps stored ZIP: part0 fade-in BREEZE OS wordmark, part1
  looping breathing blue glow + progress dot; typographic default logo (no external logo was
  supplied; can be swapped by editing the generator). `BoardConfig.mk` sets
  `TARGET_BOOTANIMATION := device/breeze/bootanimation/bootanimation.zip` (Lineage hook replaces
  ATV/Lineage bootanimation, product/media); `build_prebuilts.sh` regenerates it when missing.
- **Phase 10 (SystemUI/Settings restyle, implemented / untested):** `breeze-system-ui` commit
  adds RRO modules `BreezeSystemUiOverlay` (target `com.android.systemui`) and
  `BreezeTvSettingsOverlay` (target `com.android.tv.settings`) with glass-dark + sky-blue palette
  resources that exist in the stock targets. Product ships both overlays; SettingsProvider TV
  default device name is `Breeze OS`. TV overlay cleaned of nonexistent resource names.
- **Phase 11 (preinstall Wholphin/Jellyfin/Google Play + sideload installer, implemented / untested):**
  device commit adds `fetch_prebuilts.sh` (curl + sha256 verification for Wholphin v1.1.2
  arm64-v8a APK, Jellyfin TV v0.20.2 APK, MindTheGapps 16.0.0 arm64 ATV minimal zip),
  `stage_gapps.py` (remaps to product/system_ext/system staging, drops SetupWraithPrebuilt,
  strips its default-permissions/privapp/sysconfig refs, drops META-INF/addon.d/toybox/build.prop),
  gitignored `breeze/prebuilt/` and `breeze/gapps-prebuilt/`. `Android.bp` imports Wholphin and
  Jellyfin (`certificate: "PRESIGNED"`, non-privileged); product mk adds both and copies staged
  GApps via `find-copy-subdir-files` into system/product, system/system_ext and system. Launcher
  commit adds Settings > Install APK file (OpenDocument picker + PackageInstaller silent session
  with status broadcast latch, gated by sideloading toggle, refuses launcher overwrite).
- **Phase 12 (release keys/user build/signed OTA/RELEASING.md, setup complete; final user build
  not yet run):** generated 11 RSA-2048 release key pairs with AOSP `development/tools/make_key`
  into `/mnt/aosp/breeze-keys` (outside git; `.pk8` mode 600), symlinked as `breeze-keys` in the
  AOSP root; `PRODUCT_DEFAULT_DEV_CERTIFICATE := breeze-keys/releasekey` when present; keys backed
  up outside VM at `/home/soul/breeze-backups/breeze-keys-2026-12-19/`. Added
  `device/brcm/rpi5/breeze/make_ota.sh` (signed update bundle: images + SHA256SUMS + openssl
  `SHA256SUMS.sig` + whole-file `signapk.jar -w` releasekey signature), `breeze-manifest/build.sh`
  (final `user` build driver with prebuild staging and build.log/status), `RELEASING.md` and
  `TEST_CHECKLIST.md` (Phase 13). OS OTA distribution is via project GitHub Releases (no repo URL
  invented); in-OS full OTA installer is not implemented on this non-A/B recovery-less target.
- **FINAL BUILD RESULT (Phase 12/13, 2026-12-19):** `breeze-manifest/build.sh` (`lineage_rpi5_tv-bp4a-user`)
  completed successfully: `build.status` `START 2026-12-19T17:39:00Z` / `EXIT 0 2026-12-19T17:42:02Z`
  (final incremental run 2m55s; first full user compile reached 89% then fixed prebuilt-App issues and
  finished in 25m05s before release-key path/overlay cleanup). Final fingerprint
  `Raspberry/lineage_rpi5_tv/rpi5:16/BP4A.251205.006/eng.superd:user/release-keys`, `ro.build.type=user`,
  `ro.build.tags=release-keys`; images `boot.img` 128M, `system.img` 3.0G (2.0G tree), `vendor.img` 384M.
  Release signing verified: `BreezeLauncher` and `framework-res` certificate SHA-256 match
  `/mnt/aosp/breeze-keys/platform.x509.pem`; keys restored via gitignored symlinks
  `vendor/lineage-priv/keys` and `breeze-keys` (created by `build_prebuilts.sh`). Final build fixed these
  issues (commits in `device_breeze_rpi5`): RRO modules need manifests at module roots (split
  `packages/apps/BreezeSystemUi` into per-overlay dirs with Android.bp/manifest/colors), prebuilt APKs cannot
  use PRODUCT_COPY_FILES (moved 13 GApps APKs to `android_app_import`, copy only XML/rc, recreated
  MindTheGapps ATVOverlay as source `BreezeAtvGappsOverlay` RRO), Soong uses `presigned: true` +
  `preprocessed: true` (not certificate PRESIGNED), optional uses-library visibility/dexopt blocked
  (set `PRODUCT_BROKEN_VERIFY_USES_LIBRARIES := true`), GApps dexpreopt hard verifier failure (disabled
  `dex_preopt` for presigned third-party APKs), `release-keys` tag requires Lineage `vendor/lineage-priv/`
  prefix, and inert `LineageGoogleSetupWraith*` overlays were stripped by patching
  `device/lineage/atv/lineage_atv.mk` in `build_prebuilts.sh`.
  Static checks recorded in `TEST_CHECKLIST.md`: Wholphin 1.1.2 / Jellyfin 0.20.2 PRESIGNED system apps;
  Play Store `com.android.vending` and GMS 25.50.34 in product priv-app; SetupWraithPrebuilt / TvProvision /
  TvSampleLeanbackLauncher / inert SetupWraith overlays absent; GApps rc/permission/default-permission XMLs
  present; 3 Breeze RROs in `/vendor/overlay`; bootanimation 4.1MB 1280x720; launcher permissions/whitelist
  installed. Signed OTA bundle produced with `make_ota.sh`:
  `/mnt/aosp/releases/breeze-ota-Raspberry_lineage_rpi5_tv_rpi5_16_BP4A.251205.006_eng.superd_user_release-keys_.zip`
  (3.6G, `.sha256` OK, `SHA256SUMS.sig` Verified OK via OpenSSL 4 pubkey extraction, ZIP whole-file
  `signed by SignApk` + otacert). Hardware/booting/UI tests remain deferred until a Pi 5 is available.
  Incident noted: `breeze-system-ui` local repo was accidentally removed/recreated during the final-build
  overlay fix; its history was reinitialized with the Phase 10 + Phase 11 commits (no content lost).
