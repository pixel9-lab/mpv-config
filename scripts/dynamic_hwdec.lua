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
--
-- Manual control (keybindings; also reachable via IPC script-message):
--   h       -> OSD status: current decode path (CPU/GPU) + VRAM usage
--   Ctrl+h  -> toggle CPU <-> GPU decode for the current file. A manual
--              toggle suppresses the auto logic until the next file opens.
--              Forcing GPU while VRAM is crowded shows an OOM warning.
--   IPC:    ["script-message", "hwdec-status"] / ["script-message", "hwdec-toggle"]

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
local manual = false   -- manual toggle active: auto logic yields until next file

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
    if manual then
        return   -- manual toggle wins for the current file
    end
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

-- Manual toggle + status OSD ------------------------------------------------

local function mode_text()
    local mode = mp.get_property("hwdec") or "?"
    local cur = mp.get_property("hwdec-current") or "?"
    local kind = (mode == "no") and "CPU (software decode)"
        or ("GPU decode (" .. mode .. ")")
    return string.format("DECODE: %s  [hwdec=%s, active=%s]", kind, mode, cur)
end

local function show_status()
    local used = vram_used_mib()
    local vram = used
        and string.format("VRAM %d MiB used (threshold %d)", used, settings.threshold_mib)
        or "VRAM unknown"
    mp.osd_message(mode_text() .. "  |  " .. vram, 4)
end

local function toggle_decode()
    local target = (mp.get_property("hwdec") == "no") and "nvdec" or "no"
    local ok, err = pcall(mp.set_property, "hwdec", target)
    manual = true
    if not ok then
        mp.osd_message("dynamic_hwdec: hwdec switch failed: " .. tostring(err), 4)
        mp.msg.error("dynamic_hwdec: set hwdec failed: " .. tostring(err))
        return
    end
    local warn = ""
    if target == "nvdec" then
        local used = vram_used_mib()
        if used and used > settings.threshold_mib then
            warn = "  |  WARNING: VRAM crowded, playback may OOM"
        end
    end
    mp.osd_message(mode_text() .. warn, 4)
    mp.msg.info("dynamic_hwdec: manual toggle -> hwdec=" .. target)
end

mp.add_key_binding("CTRL+h", "hwdec-toggle", toggle_decode)
mp.add_key_binding("h", "hwdec-status", show_status)
mp.register_script_message("hwdec-toggle", toggle_decode)
mp.register_script_message("hwdec-status", show_status)

apply()                                  -- decide before the first file opens
mp.register_event("start-file", function()
    manual = false                       -- new file: auto logic takes over again
    apply()
end)