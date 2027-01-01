# mpv-config

My mpv setup — the live Flatpak config, a dormant native-layout variant, the autoload
script, and the shader pack.

## Which config is which

| File | Source on my machine | Status |
|---|---|---|
| `mpv.flatpak.conf` | `~/.var/app/io.mpv.Mpv/config/mpv/mpv.conf` | **LIVE** — the Flatpak mpv (io.mpv.Mpv 0.42.0) reads this one |
| `mpv.conf` | `~/.config/mpv/mpv.conf` | Dormant — native-layout config; no native mpv binary installed here |

## Contents

- `mpv.flatpak.conf` — live config: gpu-next + Vulkan, VRAM-aware dynamic hwdec, PipeWire stereo output,
  conditional profiles (lowres / hd / highres / anime / youtube / film), debanding,
  ewa_lanczos scaling.
- `mpv.conf` — derived from [classicjazz/mpv-config](https://github.com/classicjazz/mpv-config):
  gpu-next + OpenGL, interpolation, ArtCNN/FSRCNNX/Krig/nnedi3/Ravu upscale chain.
- `scripts/autoload.lua` — auto-loads next/prev file in the same directory.
- `scripts/dynamic_hwdec.lua` — checks live VRAM use (host `nvidia-smi` via `/run/host`)
  at startup and per file: crowded GPU (> 7 GiB, e.g. Basalt loaded) → CPU decode;
  free VRAM → `nvdec`. Threshold tunable via `script-opts/dynamic_hwdec.conf` (`threshold_mib=...`).
- `shaders/` — GLSL shaders + nnedi3/ravu hooks referenced by the configs.

## Install

- **Flatpak mpv (this machine's setup):** copy `mpv.flatpak.conf` →
  `~/.var/app/io.mpv.Mpv/config/mpv/mpv.conf`, plus `scripts/` and `shaders/` alongside.
- **Native mpv:** copy `mpv.conf`, `scripts/`, `shaders/` → `~/.config/mpv/`.

## Notes

- Default `hwdec=no` in the live config is deliberate: with Basalt (qwen4-35b) holding
  ~13.5/16 GiB, NVDEC pre-allocation CUDA-OOMs; `auto-safe` still crashes (mpv 0.42 bug).
  `dynamic_hwdec.lua` upgrades to `nvdec` automatically once VRAM is free.
- `mpv.flatpak.conf` references shaders by **absolute path**
  (`/home/Architect/.var/app/io.mpv.Mpv/config/mpv/shaders/...`) — adjust if restoring
  elsewhere.
- `mpv.conf` points `glsl-shader` at `~/shaders/...`, which doesn't exist on this machine
  (shaders live under the config dir); fix the prefix if you ever activate it.
- The full [mpv-prescalers](https://github.com/bjin/mpv-prescalers) hook collection is NOT
  vendored here (~100 MB upstream); only the hooks referenced by the configs live in
  `shaders/`.
- Some settings are machine-specific: screen=0, 1440p-panel tuning, Segoe UI /
  SFProRounded subtitle fonts, macOS title-bar options (no-ops on Linux).

## Changelog

- **2026-12-30** — fixed `[film]` profile-cond: float equality `container_fps == 23.976`
  never matched real 23.976 fps content (actual value 23.976024…), so the film profile
  only fired on exact 24.000. Replaced with a range check `> 23.9 and < 24.1`.
  Verified: a 23.976 clip now applies `[film]` + `[hd]`.