# 0.1.2 — 2026-12-17 (fork release)

This fork release fixes blocky, unreadable video on NVIDIA hosts and adds an installer for Arch-based distributions. The full source diff against 0.1.1 is in [docs/0.1.2-source-changes.diff](docs/0.1.2-source-changes.diff), and the complete source is inside the archive as before.

- **NVENC predicts from one reference picture.** NVENC used up to four reference frames by default. The stream was valid, but the Parsec client rendered moving areas as broken squares, while static areas and the cursor stayed intact. H.264 and HEVC now use one reference frame (`maxNumRefFrames`/`maxNumRefFramesInDPB = 1`, `numRefL0 = 1`).
- **The NVENC video buffer scales with the bitrate.** It was capped at 768 kbit, which forced poor quality on every keyframe at any bitrate. It is now about three frames at the configured bitrate, up to 16 Mbit. A 30 Mbit/s HEVC keyframe went from QP 36 / 34.1 dB to QP 27 / 44.0 dB.
- **The rate controller reaches the configured bitrate.** It now starts from the floor and doubles each step rather than snapping back. It settles for a second after a change, and it cuts from the rate actually coded rather than the ceiling. Before this, sessions often stayed near 1 Mbit/s with a clean network.
- **Logs show the applied encoder rate** (`rate=`) beside the ceiling (`allowed=`).
- **Diagnosis switch:** setting `LOWLAT_STREAM_DUMP=/path` on the service writes the coded pictures as sent to that file, plus a `.idx` file with each picture's size and keyframe flag. It stops at 512 MiB and is off by default.
- New test tools: `crates/encode/examples/quality-probe.rs` encodes a real clip and reports the cost of each picture. `crates/host/examples/refine-probe.rs` exercises the rate settling logic.
- **`install-arch.sh`** installs on Arch, CachyOS, EndeavourOS, Manjaro and other `ID_LIKE=arch` systems. It installs the pacman dependencies and adds an `x-terminal-emulator` shim for the control panel's sudo prompts, then runs the archive's normal install flow.

## Validation and limits

- **Tested on:** CachyOS, KDE Plasma 6 on Wayland, NVIDIA RTX 4070 Ti SUPER (NVENC), with an AMD RX 9060 XT also present. A real Parsec client connected, and the user confirmed that dragged windows stayed sharp after the fixes.
- **Stream checks:** a captured stream decoded bit-identically with the FFmpeg software decoder, NVDEC and VA-API.
- **Unit tests:** encoder 32 passed. Core and host tests passed, apart from `stream::tests::only_a_read_that_looked_clears_the_wait`, which fails on 0.1.1 too.
- **Known simulator failure:** `trajectories_when_the_frame_rate_recovers` in `lowlat-sim` fails (a 5 fps run sees two rate cuts on a lossless path).
- **Not validated in this release:** the VAAPI and Vulkan encoder paths, and Ubuntu installs.
- **Compatibility:** the binaries were built on CachyOS but need glibc 2.39 at most, the same as the 0.1.1 Ubuntu 24.04 build.

# 0.1.1 — 2026-10-13

This corrective release fixes empty/green video surfaces on older Intel GPUs and keeps the selected encoder when changing the host name.

- Query VAAPI surface-memory capabilities before importing converted frames. Use the legacy PRIME descriptor on drivers such as i965 that do not support PRIME_2; reject unsupported layouts rather than silently encoding an empty surface.
- Correct the DRM memory-type constants from libva's DRM headers.
- Add VAAPI to the encoder selector and configuration validation, preserve explicit encoder arguments, and default new configurations to automatic selection.
- Add regression tests for renaming a VAAPI host and automatic encoder selection.
- Allow the hardware capture test to select its conversion backend through LOWLAT_CONVERT. Log the first video header after encoder initialization for diagnosis.

## Validation and limits

Validated on Ubuntu 24.04 with Intel HD Graphics 4400 / i965: 30 encoder unit tests, 8 control-panel tests, and independent decoding of 400 real capture frames through each of Vulkan and OpenGL. A real Parsec client on Ubuntu 26.04 connected and the user confirmed working video after the fixes. Service restart was verified; a full machine reboot and a fresh-machine installation have not been validated for this release.

The Linux client needed FFmpeg 7 compatibility libraries. Its installed Parsec build required avcodec_close, which FFmpeg 8 removes. This is a client runtime issue; see CLIENT-COMPATIBILITY.md. The host archive does not install compatibility libraries on client computers.

The archive contains the Ubuntu 24.04 x86_64 host binaries and matching source, with existing license notices. EDID overrides, virtual-screen setup, credentials and user settings are excluded.
