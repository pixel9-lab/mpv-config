# mpv-config

My mpv setup — the live Flatpak config, the autoload + dynamic-hwdec scripts, and the
shader pack.

## Source

`mpv.flatpak.conf` mirrors the live Flatpak config at
`~/.var/app/io.mpv.Mpv/config/mpv/mpv.conf` — the config io.mpv.Mpv (0.42.0) actually
reads. (A dormant classicjazz-derived native-layout variant was removed 2027-01-01:
no native mpv is installed and nothing ever read it.)

## Contents

- `mpv.flatpak.conf` — live config: gpu-next + Vulkan, VRAM-aware dynamic hwdec, PipeWire stereo output,
  conditional profiles (lowres / hd / highres / anime / youtube / film), debanding,
  ewa_lanczos scaling.
- `scripts/autoload.lua` — auto-loads next/prev file in the same directory.
- `scripts/dynamic_hwdec.lua` — checks live VRAM use (host `nvidia-smi` via `/run/host`)
  at startup and per file: crowded GPU (> 7 GiB, e.g. Basalt loaded) → CPU decode;
  free VRAM → `nvdec`. Threshold tunable via `script-opts/dynamic_hwdec.conf` (`threshold_mib=...`).
  Manual control: `h` = OSD status (decode path + VRAM), `Ctrl+H` = toggle CPU ↔ GPU for the
  current file (auto logic resumes on the next file; warns when forcing GPU under VRAM pressure).
  Also reachable via IPC: `script-message hwdec-status` / `hwdec-toggle`.
- `shaders/` — GLSL shaders + nnedi3/ravu hooks referenced by the configs.

## Install

- **Flatpak mpv (this machine's setup):** copy `mpv.flatpak.conf` →
  `~/.var/app/io.mpv.Mpv/config/mpv/mpv.conf`, plus `scripts/` and `shaders/` alongside.

## Notes

- Default `hwdec=no` in the live config is deliberate: with Basalt (qwen4-35b) holding
  ~13.5/16 GiB, NVDEC pre-allocation CUDA-OOMs; `auto-safe` still crashes (mpv 0.42 bug).
  `dynamic_hwdec.lua` upgrades to `nvdec` automatically once VRAM is free.
- `mpv.flatpak.conf` references shaders by **absolute path**
  (`/home/Architect/.var/app/io.mpv.Mpv/config/mpv/shaders/...`) — adjust if restoring
  elsewhere.
- The full [mpv-prescalers](https://github.com/bjin/mpv-prescalers) hook collection is NOT
  vendored here (~100 MB upstream); only the hooks referenced by the configs live in
  `shaders/`.
- Some settings are machine-specific: screen=0, 1440p-panel tuning, Segoe UI /
  SFProRounded subtitle fonts, macOS title-bar options (no-ops on Linux).

## Changelog

- **2027-01-01** — added `scripts/dynamic_hwdec.lua` (VRAM-aware decode switching) and
  the `hwdec=no` default under Basalt VRAM pressure. Removed the dormant
  classicjazz-derived `mpv.conf` (native-layout variant; never read on this machine).
- **2026-12-30** — fixed `[film]` profile-cond: float equality `container_fps == 23.976`
  never matched real 23.976 fps content (actual value 23.976024…), so the film profile
  only fired on exact 24.000. Replaced with a range check `> 23.9 and < 24.1`.
  Verified: a 23.976 clip now applies `[film]` + `[hd]`.