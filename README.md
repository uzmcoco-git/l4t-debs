# L4T DEB overlay

Independent supplemental APT repository for Nintendo Switch, Ubuntu 24.04 (Noble), maintained by uzmcoco-git.

| Package | Changes |
| --- | --- |
| switch-bsp | ZRAM logical capacity equal to RAM, bilingual Switch Settings and Power/Fan indicators |
| switch-kde | Minus-button display rotation with touchscreen coordinate adjustment (Plasma 5 / X11) |
| switch-joystick-mouse | User-controlled joystick calibration saving and immediate restoration at desktop login |

Only these three modified packages are hosted here. Use the [original Switchroot L4T repository](https://github.com/theofficialgman/l4t-debs) alongside this repository for other L4T packages and dependencies. The packages retain their original names with incremented Debian revisions (switch-bsp 5.1.2-37+24.04, switch-kde 1.0-17+24.04 and switch-joystick-mouse 1.2-2) so APT can detect the upgrades. Review and test on a cloned SD card before reinstalling boot-related packages.

After calibrating in desktop Settings, use **Save Switch Joystick Calibration** or run `switch-joystick-calibration save`. Saved profiles are restored at login; no personal values are shipped.

Repository: `https://uzmcoco-git.github.io/l4t-debs/`, suite `l4t`, component `noble`. Public signing key: [uzmcoco-l4t.asc](uzmcoco-l4t.asc). Fingerprint: `BE957982AF78F0662792F62ADD94382F97D36DE2`.

Upstream package sources: [theofficialgman/l4t-debs-source](https://github.com/theofficialgman/l4t-debs-source/tree/49c9722fd06ea5be6226aee17724be44a59c1227). Upstream notices and package-specific licences continue to apply.

## Türkçe

Nintendo Switch için Ubuntu 24.04 üzerinde kullanılan tamamlayıcı DEB deposudur. Yalnızca değiştirilmiş `switch-bsp`, `switch-kde` ve `switch-joystick-mouse` paketlerini içerir. Diğer L4T paketleri orijinal Switchroot deposundan alınır. Paket adları korunur, APT güncellemeyi algılasın diye Debian paket revizyonları artırılmıştır. Önyükleme ile ilgili paketleri yeniden kurmadan önce SD kart klonunda test önerilir.

Masaüstü ayarlarında kalibrasyon yaptıktan sonra **Switch Joystick Kalibrasyonunu Kaydet** uygulamasını açın. Sonraki girişlerde kalibrasyon gecikmeden geri yüklenir.
