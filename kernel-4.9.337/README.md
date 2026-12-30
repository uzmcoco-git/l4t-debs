# Switch Ubuntu 24.04 — Linux 4.9.337 candidate

This branch contains development only. Never install these artifacts on a live
Switch or publish them as a BSP release before hardware validation.

The current 4.9.140 L4T source was identified from 15,245 matching shipped
package header/source blobs at the Gman linux-dev-r36 commit
b325e381f9e29b41e80256b5a3e45773ddd6fb77. Linux stable 4.9.337 (January 7,
2023) is the final 4.9 release. The three-way snapshot merge identified 140
conflicted paths, all resolved in the candidate source. Fourteen additional
build-related supplemental changes are included. CI verifies the exact source
tree before attempting compilation. The existing stable installed BSP is
unchanged. The earlier experimental Alpine kernel binary is not used.

Source and overlay selection follows the Gman build script at
5f991e4126d2f497a5f59768ee628bcc0833e9a4; the exact installed BSP kernel
configuration is retained as the baseline, with new branch-prediction
mitigations selected. Cross compiler: GCC 7.5.0 from the pinned isolated Ubuntu
18.04 cross toolchain. Hardware boot, resume, storage, GPU, and input must be
tested separately. Compilation alone is not a working release.
