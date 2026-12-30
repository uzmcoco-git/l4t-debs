# Reboot2Config / Yeniden Başlat (Noble candidate)

Original **switch-l4t-configs** package, revision **1.5-20+24.04**, architecture `all` (as upstream). No production index, key, release, or Pages change. Not tested on physical Switch.

## English
- Automatically selects Turkish for a Turkish message locale; otherwise English. Falls back to /etc/default/locale when launched through elevated GUI helpers.
- Lists Launch entries and More Configs entries in a single window, retaining Hekate's numeric index and source list. Stock themed icons avoid decoding arbitrary SD-card icons as root, and labels do not affect the index.
- Hekate menu, normal reboot, and UMS remain available; UMS has its own submenu and an explicit storage warning before any confirmed reboot.
- The boot partition is read using a private read-only FAT mount, validated against its block-device identity. No pre-existing mount is unmounted. Rechecks the selected boot config before dispatch, and all temporary mounts are removed before reboot.
- Cancelling, closing, unknown tokens, malformed configs, unsafe targets, and failed mounts do not issue a reboot. A 15-entry cap per list is intentional for the Mariko 4-bit RTC index. Hekate is available for other entries when the configuration is readable.
- YAD preferences are written only into a temporary private directory. No home settings or SD files are modified.
- No hardware run, sysfs write, mount, reboot or installation occurred during tests.

## Türkçe
Tek ekranda Başlat ve Diğer Yapılandırmalar gösterilir; sistem dili Türkçe ise arayüz Türkçe, değilse İngilizcedir. Hekate menüsü, normal yeniden başlatma ve USB depolama modu korunur. UMS seçimi ayrı bir menü ve açık güvenlik uyarısı gerektirir. Her yeniden başlatma için onay gerekir. SD açılış bölümü salt okunur açılır. Kullanıcı ev dizini ve mevcut Hekate dosyaları değiştirilmez.

## Verification and rebuilding
`build-candidate.sh original.deb output.deb` requires the exact upstream package SHA256 listed below. The original signed upstream index was independently checked against upstream signer fingerprint `1B920C89A4283780164AE26773A65EDFE6C919A5`; the original DEB payload and md5sums were verified. Only the two runtime payload files below are modified, with the original maintainer preinst unchanged:
- `/usr/bin/r2c`
- `/usr/share/polkit-1/actions/org.switchroot.r2c.policy` (Turkish message only).

Control changes: revision bump, installed size, `python3` dependency, description. Upstream source and package-specific notices/licences continue to apply. No release/publish authorization implied. Until hardware validation, treat this package as candidate-only.

- Source: https://github.com/theofficialgman/l4t-debs-source/tree/master/deb_package_sources/noble/switch-l4t-configs
- Hekate selection semantics: https://github.com/CTCaer/hekate/blob/master/bootloader/main.c and https://github.com/CTCaer/hekate/blob/master/bdk/utils/dirlist.c
- YAD options: https://manpages.ubuntu.com/manpages/noble/man1/yad.1.html
- Original DEB SHA256: `b46038cd0433e1700b7492a885ad84c66c68c355596058a02368145d400ebb97`.
- Signed Noble ARM64 Packages index SHA256: `22c74ca496f3747617d95ac894e259e86d4931593f4200967f96da33947943c1`.
- Candidate DEB SHA256: `c1ecfa37527ecaa815b90c5249e4f8c0118daf9c04ecffdbdd7f0ff93bf1987e`.
- 20 mocked tests: `python3 test_r2c.py`. Also tested against extracted rebuilt package. No real GUI/display hardware test.

## Retest fix
The first physical GUI test revealed this Switch has boot_m=1 but Linux enumerates only mmcblk0. The original upstream fallback has been restored: disk 1 is used if it exists; fallback to disk 0 only when the disk 1 node is absent. Never fallback for a missing partition on an existing disk. The GUI shows an error category/errno or fixed diagnostic reason without external paths. Same unreleased 1.5-20 package version; reinstall this exact candidate for testing.

## Device validation before publishing
On a cloned SD / test installation, review main and More Configs labels against Hekate; check Turkish and English, close/cancel and confirmation behavior, then choose Hekate menu as the first real reboot target. Confirm expected menu. Check no temporary mount remains after closing. Test UMS with SD card only if requested; do not expose eMMC as part of routine validation. Keep original DEB for rollback. Production index/signature updates require separate approval.


## Breeze icon retest
The same unpublished version is rebuilt with system-theme icon names for Launch, More Configs, Hekate, reboot, USB storage, SD card, eMMC and emuMMC. All seven names exist in the device’s installed Breeze-dark theme. Other UI flow, boot index logic, authorization and mount handling are unchanged. The exact staged previous retest SHA256 was 57a7734d348d0c382e69a0e9670e0e1ebeb765656fc640f1d24b321cd5b34184. The extracted icon-only DEB differs only in /usr/bin/r2c and DEBIAN/md5sums. Actual root GUI theme is determined by GTK/XSettings; no user-home theme override.
