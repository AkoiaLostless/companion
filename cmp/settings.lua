-- cmp/settings.lua - the Settings tab's toggles, kept across a reload. Owns the
-- whitelist of saved keys and their defaults. Returns nothing; publishes
-- tm.settingsPath, tm.saveSettings, tm.loadSettings, tm.restoreDefaults and
-- tm.saveCount. tm.installRoot (cmp/log.lua) and tm.sidebarInvalidate are reached
-- through tm at call time, so neither module is required here.
local chat = require('chat')
local config = require('cmp.config')
local tm = require('cmp.state')
local U  = require('cmp.util')
local safe = U.safe

-- ======================================================== settings file ==
-- The Settings tab's toggles, kept across a reload.
--
-- A WHITELIST, not a dump of `config`. The inline table stays the defaults and
-- stays the only place the model constants are edited - activate_burden,
-- dea_burden, heatsink_decay, the stat-check verdicts and the tolerances - so a
-- settings file left over from an older build can never resurrect a
-- value that has since been corrected. Only the display and
-- reporting keys the UI can actually reach are written, and anything else in
-- the file is ignored. The one exception is not a model constant at all: the
-- stat you wear for each maneuver is YOURS, and is saved - see STAT_KEYS.
--
-- Format is the sets store's: plain text, one `key = value` a line, parsed by
-- hand. Not JSON - the addon has no json dependency and writes its own JSONL by
-- hand - and not Ashita's `settings` library, which would mean restructuring
-- `config` and re-pointing every read of it.

-- kind, and the bounds an int is clamped to. A line naming any key not listed
-- here is ignored.
local PERSIST = {
    logging           = { 'bool' },
    anomaly_file      = { 'bool' },
    anomaly_chat      = { 'bool' },
    debug_predictions = { 'bool' },
    log_all_casts     = { 'bool' },
    show_reasoning    = { 'bool' },
    show_window       = { 'bool' },
    show_target       = { 'bool' },
    show_ws           = { 'bool' },
    show_gives        = { 'bool' },
    show_oils         = { 'bool' },
    hide_zero_ol_rows = { 'bool' },
    show_ol_secs      = { 'bool' },
    -- your own job abilities in the recast column (cmp/cooldowns.lua)
    cd_hide_ready     = { 'bool' },
    cd_dials          = { 'bool' },
    cd_list           = { 'bool' },
    pet_window        = { 'bool' },
    smn_scale         = { 'int', 50, 200 },
    smn_bar_width     = { 'int', 240, 800 },
    smn_bar_height    = { 'int', 8, 24 },
    smn_show_mp       = { 'bool' },
    smn_show_eta      = { 'bool' },
    smn_ward_text_pct = { 'int', 20, 200 },
    smn_effect_pct    = { 'int', 20, 200 },
    smn_target_tick_pct = { 'int', 50, 200 },
    smn_feedback_pct  = { 'int', 50, 200 },
    smn_dials         = { 'bool' },
    smn_recast_pct    = { 'int', 50, 200 },
    smn_radius_pct    = { 'int', 75, 150 },
    charm_check       = { 'bool' },
    cd_activate       = { 'bool' },
    cd_dea            = { 'bool' },
    cd_repair         = { 'bool' },
    cd_maintenance    = { 'bool' },
    cd_maneuver       = { 'bool' },
    cd_role_reversal  = { 'bool' },
    cd_ventriloquy    = { 'bool' },
    cd_deploy         = { 'bool' },
    cd_retrieve       = { 'bool' },
    cd_deactivate     = { 'bool' },
    cd_overdrive      = { 'bool' },
    sidebar           = { 'bool' },
    compact           = { 'bool' },
    compact_rows      = { 'int', 1, 2 },
    ui_scale          = { 'int', 75, 200 },
    warn_at           = { 'int', 1, 100 },
}
-- The stat you have on when each element's maneuver goes off, as a number
-- (cmp/config.lua's stat_check). Saved as `stat_Wind = 83`, because it is your
-- own gear rather than one of the model's constants, and retyping it after
-- every reload is not a thing anyone would do. NUMBERS ONLY: a 'win' / 'lose'
-- verdict stays an inline edit, so an old file still cannot resurrect one. A
-- value cleared in game writes no line at all, so what comes back is the inline
-- value - normally nil, meaning work it out. Dark is not here: it compares MP,
-- which is read live and needs no help.
local STAT_KEYS = { 'Fire', 'Ice', 'Wind', 'Earth', 'Thunder', 'Water', 'Light' }
local IS_STAT   = {}
for _, el in ipairs(STAT_KEYS) do IS_STAT[el] = true end

-- Snapshot of the inline values, taken as this module loads and therefore
-- before any file is read. This is what Restore defaults puts back.
local DEFAULTS = {}
for k in pairs(PERSIST) do DEFAULTS[k] = config[k] end
local STAT_DEFAULTS = {}
for _, el in ipairs(STAT_KEYS) do STAT_DEFAULTS[el] = config.stat_check[el] end

local ORDER = {}
for k in pairs(PERSIST) do ORDER[#ORDER + 1] = k end
table.sort(ORDER)   -- a stable file, so a diff of one means something

local smnProfiles = {}
local smnKeys = {}
for _, key in ipairs(ORDER) do
    if key:match('^smn_') then smnKeys[#smnKeys + 1] = key end
end

tm.smnProfile = function(slot, save)
    if save then
        local profile = {}
        for _, key in ipairs(smnKeys) do profile[key] = config[key] end
        smnProfiles[slot] = profile
    elseif smnProfiles[slot] then
        for key, value in pairs(smnProfiles[slot]) do config[key] = value end
    else
        return false
    end
    return true
end

local function decode(spec, value)
    if spec[1] == 'bool' then
        if value == 'true' or value == 'false' then return value == 'true' end
        return
    end
    local n = tonumber(value)
    if n and n == n and n > -math.huge and n < math.huge then
        return math.max(spec[2], math.min(spec[3], math.floor(n)))
    end
end

-- The cooldowns' style follows your main job: the switches as you last set
-- them on that job come back when you change to it. A job never set gets
-- the defaults (the countdown list), not the last job's style.
local STYLE_KEYS = { 'cd_list', 'cd_dials' }
-- What a job never set gets. On tm so the test harness can keep its older
-- suites on the icon cells.
tm.styleDefaults = {}
for _, k in ipairs(STYLE_KEYS) do tm.styleDefaults[k] = DEFAULTS[k] end
local styleJob
tm.jobStyle = function(main)
    if main == nil or main == 0 or main == styleJob then return end
    styleJob = main
    local st = config.job_style[main] or {}
    for _, k in ipairs(STYLE_KEYS) do
        if st[k] ~= nil then config[k] = st[k] else config[k] = tm.styleDefaults[k] end
    end
end
-- After a style switch changes: remember it for the job you are on.
tm.saveJobStyle = function()
    if styleJob == nil then return end
    local st = {}
    for _, k in ipairs(STYLE_KEYS) do st[k] = config[k] end
    config.job_style[styleJob] = st
end

tm.settingsPath = function()
    return ('%s/config/addons/companion/settings.txt'):format(tm.installRoot())
end

tm.saveCount = 0
-- A write that fails is said out loud, once, here rather than at each caller,
-- so no way of changing a setting can fail in silence and then quietly revert
-- after a reload.
tm.saveSettings = function()
    tm.saveCount = tm.saveCount + 1
    local ok = safe(function()
        safe(function() ashita.fs.create_directory(
            (tm.settingsPath():gsub('/settings%.txt$', '/'))) end)
        local lines = { '# companion settings, saved whenever one is changed in game.\n',
                        '# Delete this file to go back to the defaults in cmp/config.lua.\n' }
        for _, k in ipairs(ORDER) do
            lines[#lines + 1] = ('%s = %s\n'):format(k, tostring(config[k]))
        end
        for slot = 1, 3 do
            local profile = smnProfiles[slot]
            if profile then
                for _, key in ipairs(smnKeys) do
                    if profile[key] ~= nil then
                        lines[#lines + 1] = ('profile_%d_%s = %s\n'):format(slot, key, tostring(profile[key]))
                    end
                end
            end
        end
        local jobs = {}
        for job in pairs(config.job_style) do jobs[#jobs + 1] = job end
        table.sort(jobs)
        for _, job in ipairs(jobs) do
            for _, k in ipairs(STYLE_KEYS) do
                local v = config.job_style[job][k]
                if v ~= nil then
                    lines[#lines + 1] = ('%s_job%d = %s\n'):format(k, job, tostring(v))
                end
            end
        end
        for _, el in ipairs(STAT_KEYS) do
            local v = config.stat_check[el]
            if type(v) == 'number' then
                lines[#lines + 1] = ('stat_%s = %d\n'):format(el, v)
            end
        end
        -- Through writeFile's temp file, with the write and the close both
        -- checked: a write that fails after the open reports failure and
        -- leaves the existing file whole rather than truncated.
        return (U.writeFile(tm.settingsPath(), table.concat(lines)))
    end, false)
    if not ok then
        print(chat.header('companion'):append(chat.error(
            'settings could not be saved to ' .. tm.settingsPath()
            .. ' - the change applies to this session only')))
    end
    return ok
end

-- Anything missing, unknown or the wrong type keeps the inline default, so
-- a partial or hand-edited file is harmless and a key added in a later
-- version arrives with its default rather than nil.
tm.loadSettings = function()
    return safe(function()
        local f = io.open(tm.settingsPath(), 'r')
        if f == nil then return false end
        smnProfiles = {}
        config.job_style = {}
        for line in f:lines() do
            local k, v = line:match('^%s*([%w_]+)%s*=%s*(.-)%s*$')
            local spec = k and PERSIST[k] or nil
            local el   = k and k:match('^stat_(%a+)$') or nil
            if el ~= nil and IS_STAT[el] then
                -- A stat, not a verdict: anything that is not a plausible stat
                -- leaves that element working it out, which is the safe half.
                local n = tonumber(v)
                if n ~= nil and n == n and n >= 1 and n <= 999 then
                    config.stat_check[el] = math.floor(n)
                end
            elseif spec ~= nil then
                local value = decode(spec, v)
                if value ~= nil then config[k] = value end
            elseif k and k:match('^cd_%a+_job%d+$') then
                local key, job = k:match('^(cd_%a+)_job(%d+)$')
                job = tonumber(job)
                if (key == 'cd_list' or key == 'cd_dials') and job >= 1 and job <= 22
                   and (v == 'true' or v == 'false') then
                    config.job_style[job] = config.job_style[job] or {}
                    config.job_style[job][key] = (v == 'true')
                end
            elseif k then
                local slot, key = k:match('^profile_([123])_(smn_%w[%w_]*)$')
                local profileSpec = key and PERSIST[key]
                if profileSpec then
                    local value = decode(profileSpec, v)
                    if value ~= nil then
                        slot = tonumber(slot)
                        smnProfiles[slot] = smnProfiles[slot] or {}
                        smnProfiles[slot][key] = value
                    end
                end
            end
        end
        f:close()
        -- Those stats decide each element's cost, and nothing else would
        -- recompute them until the next 0x044 arrived.
        tm.refreshStatChecks()
        return true
    end, false)
end

-- First load after Clockwork: your settings and saved sets come across from
-- config/addons/clockwork/, once. Only while companion has no settings file of
-- its own, and a set already in companion/sets/ is never overwritten. Clockwork's
-- folder is left as it was.
local function exists(path)
    local f = io.open(path, 'r')
    if f == nil then return false end
    f:close()
    return true
end
-- Read in text mode, as writeFile writes: a binary read kept Windows' \r\n,
-- and the text-mode write then turned each line end into \r\r\n.
local function copyFile(from, to)
    local f = io.open(from, 'r')
    if f == nil then return false end
    local text = f:read('*a')
    f:close()
    return U.writeFile(to, text)
end
tm.migrateFromClockwork = function()
    return safe(function()
        if exists(tm.settingsPath()) then return false end
        local old = ('%s/config/addons/clockwork/'):format(tm.installRoot())
        if not exists(old .. 'settings.txt') then return false end
        local new = tm.settingsPath():gsub('settings%.txt$', '')
        ashita.fs.create_directory(new)
        ashita.fs.create_directory(new .. 'sets/')
        copyFile(old .. 'settings.txt', tm.settingsPath())
        local n = 0
        for _, f in ipairs(ashita.fs.get_directory(old .. 'sets/', '.*.txt', false) or {}) do
            local name = f:match('([^/\\]+%.txt)$')
            if name ~= nil and not exists(new .. 'sets/' .. name)
               and copyFile(old .. 'sets/' .. name, new .. 'sets/' .. name) then
                n = n + 1
            end
        end
        print(chat.header('companion'):append(chat.message(
            ('brought your Clockwork settings and %d saved sets across'):format(n))))
        return true
    end, false)
end

tm.restoreDefaults = function()
    for k, v in pairs(DEFAULTS) do config[k] = v end
    for _, el in ipairs(STAT_KEYS) do config.stat_check[el] = STAT_DEFAULTS[el] end
    config.job_style = {}
    tm.refreshStatChecks()
    tm.sidebarInvalidate()
    tm.saveSettings()
end

return {}
