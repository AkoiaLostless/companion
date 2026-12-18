-- The last three distinct Blood Pacts: Ward, independent of pet lifecycle.
local tm = require('cmp.state')
local U = require('cmp.util')
local B = require('cmp.burden')
local D = require('cmp.data')
local landed = require('cmp.pet').MSG_STATUS_ON

-- Packet action IDs from the client ability resources. After the avatar element, the optional status
-- IDs cover Wards whose success message does not identify the buff.
local WARDS = {
    [512] = { 'Healing Ruby', 'Light' }, [514] = { 'Shining Ruby', 'Light', 154 },
    [515] = { 'Glittering Ruby', 'Light', 80, 81, 82, 83, 84, 85, 86, 119, 120, 121, 122, 123, 124, 125 },
    [517] = { 'Healing Ruby II', 'Light' }, [520] = { 'Soothing Ruby', 'Light' },
    [530] = { 'Lunar Cry', 'Dark' }, [531] = { 'Lunar Roar', 'Dark' },
    [532] = { 'Ecliptic Growl', 'Dark', 80, 81, 82, 83, 84, 85, 86, 119, 120, 121, 122, 123, 124, 125 },
    [533] = { 'Ecliptic Howl', 'Dark', 90, 92 }, [538] = { 'Heavenward Howl', 'Dark' },
    [548] = { 'Crimson Howl', 'Fire', 68, 91 }, [553] = { 'Inferno Howl', 'Fire', 94 },
    [564] = { 'Earthen Ward', 'Earth', 37 }, [569] = { 'Earthen Armor', 'Earth', 458 },
    [579] = { 'Spring Water', 'Water', 43, 541 }, [580] = { 'Slowga', 'Water' }, [585] = { 'Tidal Roar', 'Water' },
    [594] = { 'Whispering Wind', 'Wind' }, [595] = { 'Hastega', 'Wind', 33 },
    [596] = { 'Aerial Armor', 'Wind', 36 }, [601] = { 'Fleet Wind', 'Wind', 176 },
    [610] = { 'Frost Armor', 'Ice', 35 }, [611] = { 'Sleepga', 'Ice' }, [617] = { 'Diamond Storm', 'Ice' },
    [626] = { 'Rolling Thunder', 'Thunder', 98 }, [628] = { 'Lightning Armor', 'Thunder', 38 }, [633] = { 'Shock Squall', 'Thunder' },
    [657] = { 'Somnolence', 'Dark' }, [658] = { 'Nightmare', 'Dark' }, [659] = { 'Ultimate Terror', 'Dark' },
    [660] = { 'Noctoshield', 'Dark', 116 }, [661] = { 'Dream Shroud', 'Dark', 190, 191 },
    [666] = { 'Pavor Nocturnus', 'Dark' },
}

local slots, previous = {}, {}
local owner, sequence = nil, 0
local CAPTURE_SECONDS = 2

local function setOwner(id)
    if owner == id then return end
    owner, slots, previous, sequence = id, {}, {}, 0
end

-- Packet thread: retain only the packet's evidence. Read native status
-- timers on the render thread, where the buff list can update afterward.
local function observe(action, selfId)
    if action.category ~= D.CAT_AVATAR and action.category ~= D.CAT_MOBSKILL then return end
    local ward = WARDS[action.param]
    if ward == nil then return end
    setOwner(selfId)

    local effects = {}
    for _, target in ipairs(action.targets) do
        if target.server_id == selfId then
            for _, result in ipairs(target.actions) do
                if landed[result.message] and result.param and result.param > 0 and result.param < 1024 then
                    effects[result.param] = true
                elseif result.message ~= 75 and not tm.scMiss[result.message] then
                    for i = 3, #ward do effects[ward[i]] = true end
                end
            end
        end
    end
    local index, oldest = nil, 1
    for i = 1, 3 do
        local entry = slots[i]
        if entry and entry.id == action.param then
            index = i
            break
        end
        if entry == nil then
            index = index or i
        elseif slots[oldest] and entry.order < slots[oldest].order then
            oldest = i
        end
    end
    sequence = sequence + 1
    slots[index or oldest] = {
        id = action.param, name = ward[1], element = ward[2], order = sequence, effects = effects,
        before = previous, captureUntil = next(effects) and (os.clock() + CAPTURE_SECONDS) or nil,
    }
end

local function update(now, selfId)
    if selfId == 0 then return {} end
    setOwner(selfId)
    local stamps = U.safe(function()
        local p = U.player()
        local icons, timers = p:GetStatusIcons(), p:GetStatusTimers()
        local active = {}
        for i = 1, 32 do
            local id, stamp = icons and icons[i], timers and timers[i]
            if id and stamp and stamp ~= 0 then active[id] = stamp end
        end
        return active
    end, previous)
    local offset
    for _, entry in pairs(slots) do
        if entry.captureUntil then
            local longest = 0
            if now <= entry.captureUntil then
                for id in pairs(entry.effects) do
                    local stamp = stamps[id]
                    if stamp and stamp ~= entry.before[id] then
                        offset = offset or B.serverOffset()
                        longest = math.max(longest, B.timerToSeconds(stamp, offset))
                    end
                end
            end
            if longest > 0 then
                entry.duration, entry.expires = longest, now + longest
            end
            if longest > 0 or now > entry.captureUntil then
                entry.captureUntil, entry.before, entry.effects = nil, nil, nil
            end
        end
    end
    previous = stamps
    return slots
end

return { observe = observe, update = update }
