# L4T DEB overlay

Independent supplemental APT repository for Nintendo Switch, Ubuntu 24.04 (Noble), maintained by uzmcoco-git.

| Package | Changes |
| --- | --- |
| switch-bsp | ZRAM logical capacity equal to RAM, bilingual Switch Settings and Power/Fan indicators |
| switch-kde | Minus-button display rotation with touchscreen coordinate adjustment (Plasma 5 / X11) |

Only these two modified packages are hosted here. Use the [original Switchroot L4T repository](https://github.com/theofficialgman/l4t-debs) alongside this repository for other L4T packages and dependencies. The packages retain their original names with incremented Debian revisions (switch-bsp 5.1.2-37+24.04 and switch-kde 1.0-17+24.04) so APT can detect the upgrades. Review and test on a cloned SD card before reinstalling boot-related packages.

Repository: `https://uzmcoco-git.github.io/l4t-debs/`, suite `l4t`, component `noble`. Public signing key: [uzmcoco-l4t.asc](uzmcoco-l4t.asc). Fingerprint: `BE957982AF78F0662792F62ADD94382F97D36DE2`.

Upstream package sources: [theofficialgman/l4t-debs-source](https://github.com/theofficialgman/l4t-debs-source/tree/49c9722fd06ea5be6226aee17724be44a59c1227). Upstream notices and package-specific licences continue to apply.

## Türkçe

Nintendo Switch için Ubuntu 24.04 üzerinde kullanılan tamamlayıcı DEB deposudur. Yalnızca değiştirilmiş `switch-bsp` ve `switch-kde` paketlerini içerir. Diğer L4T paketleri orijinal Switchroot deposundan alınır. Paket adları korunur, APT güncellemeyi algılasın diye Debian paket revizyonları artırılmıştır. Önyükleme ile ilgili paketleri yeniden kurmadan önce SD kart klonunda test önerilir.
