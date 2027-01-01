-- dynamic_hwdec.lua — pick the decode path based on actual free VRAM.
--
-- Why: Basalt (qwen4-35b) holds ~13.5 GiB of the 16 GiB card when loaded,
-- leaving no room for NVDEC frame buffers -> CUDA OOM -> playback dies.
-- This script checks real VRAM use at startup and again for every file:
--   VRAM crowded (used > threshold) -> hwdec=no    (CPU decode; 5800X3D
--                                                     does 4K at ~25x rt)
--   VRAM free                       -> hwdec=nvdec (GPU decode; also leaves
--                                                     headroom so the AV1
--                                                     renderer-OOM bug can't
--                                                     trip either)
--
-- The config default stays hwdec=no, so if VRAM can't be read (nvidia-smi
-- missing, driver hiccup) playback still works — safe fallback.
--
-- Tuning: --script-opts=dynamic_hwdec=threshold_mib=7168
--   or permanently: script-opts/dynamic_hwdec.conf containing  threshold_mib=7168

local mp = require 'mp'
local has_options, o = pcall(require, 'mp.options')

local settings = {
    threshold_mib = 7168,                  -- used VRAM above this -> CPU decode
    smi = "/run/host/usr/bin/nvidia-smi",  -- host binary, visible inside the flatpak sandbox
    min_interval = 1.0,                    -- seconds between VRAM checks (throttle)
}
if has_options then o.read_options(settings, "dynamic_hwdec") end
mp.msg.verbose(string.format("dynamic_hwdec: loaded (threshold_mib=%d)", settings.threshold_mib))

local last_check = 0
local last_used = nil

local function vram_used_mib()
    local now = mp.get_time()
    if last_used and (now - last_check) < settings.min_interval then
        return last_used  -- throttled: reuse last reading
    end
    for _, cmd in ipairs({ settings.smi, "nvidia-smi" }) do
        local ok, h = pcall(io.popen,
            cmd .. " --query-gpu=memory.used --format=csv,noheader,nounits 2>/dev/null")
        if ok then
            local out = h:read('*l')
            h:close()
            local n = out and tonumber(out:match "(%d+)")
            if n then
                last_check = now
                last_used = n
                return n
            end
        end
    end
    return nil
end

local function apply()
    local used = vram_used_mib()
    if not used then
        mp.msg.warn("dynamic_hwdec: cannot read VRAM, keeping hwdec=no")
        return
    end
    local target = (used > settings.threshold_mib) and "no" or "nvdec"
    if mp.get_property("hwdec") ~= target then
        mp.set_property("hwdec", target)
        mp.msg.info(string.format("dynamic_hwdec: VRAM %d MiB used (threshold %d) -> switched hwdec to %s",
            used, settings.threshold_mib, target))
    else
        mp.msg.verbose(string.format("dynamic_hwdec: VRAM %d MiB used -> hwdec=%s (unchanged)",
            used, target))
    end
end

apply()                                  -- decide before the first file opens
mp.register_event("start-file", apply)   -- re-check on every new file