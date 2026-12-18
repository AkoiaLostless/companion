-- The Summoner pet HUD, drawn inside the shared Companion window.
local imgui = require('imgui')
local config = require('cmp.config')
local tm = require('cmp.state')
local SF = require('cmp.ui.surface')
local wards = require('cmp.wards')

local WHITE = { 1, 1, 1, 1 }
local GRAY = { 0.65, 0.65, 0.65, 1 }
local MUTED_WHITE = { 0.73, 0.73, 0.73, 1 }
local BUTTON_GRAY = { 0.62, 0.62, 0.62, 0.30 }
local TICK = { 0.02, 0.02, 0.02, 0.50 }
local SEPARATOR = { 0.55, 0.55, 0.55, 0.50 }
local BLACK = { 0.08, 0.08, 0.08, 1 }
local GOLD = { 1, 0.80, 0.25, 1 }
local DIALS = {
    { key = 'bp_rage', label = 'R', fill = { 0.72, 0.14, 0.16, 1 }, name = 'Blood Pact: Rage' },
    { key = 'bp_ward', label = 'W', fill = WHITE, name = 'Blood Pact: Ward' },
    { key = 'astral_flow', label = '2Hr', fill = { 0.10, 0.22, 0.48, 1 }, name = 'Astral Flow' },
}

-- Draw text around a vertical center rather than around the font baseline.
local function textAt(dl, text, x, cy, size, color, align, bold, width)
    imgui.PushFont(bold and tm.fontBold or tm.font, size)
    local w, h = imgui.CalcTextSize(text)
    if width and w > width then
        while #text > 0 and imgui.CalcTextSize(text .. '...') > width do
            text = text:sub(1, -2)
        end
        text = text .. '...'
        w = imgui.CalcTextSize(text)
    end
    local tx, ty = x - w * align, cy - h / 2
    if color ~= BLACK then
        dl:AddText({ tx + tm.s(1), ty + tm.s(1) }, tm.SHADOW, text)
    end
    dl:AddText({ tx, ty }, tm.u32(color), text)
    imgui.PopFont()
end

local function setting(key, label, min, max, format)
    local value = { config[key] }
    if imgui.SliderInt(label, value, min, max, format) then
        config[key] = math.max(min, math.min(max, value[1]))
        return true
    end
    return false
end

local saveProfile = false
local PROFILE_PINK = { 0.76, 0.24, 0.48, 1 }
local PROFILE_PINK_HOVER = { 0.87, 0.32, 0.58, 1 }

local function profileButtons()
    local changed = false
    local saving = saveProfile
    local size = tm.dpx('label') + tm.s(8)
    if saving then
        imgui.PushStyleColor(ImGuiCol_Button, PROFILE_PINK)
        imgui.PushStyleColor(ImGuiCol_ButtonHovered, PROFILE_PINK_HOVER)
        imgui.PushStyleColor(ImGuiCol_ButtonActive, PROFILE_PINK)
    end
    for slot = 1, 3 do
        if imgui.Button(slot .. '##smn_profile', { size, size }) then
            changed = tm.smnProfile(slot, saving)
            saveProfile = false
        end
        imgui.SameLine()
    end
    if saving then imgui.PopStyleColor(3) end
    if imgui.Button('Save##smn_profile') then saveProfile = not saveProfile end
    imgui.Separator()
    return changed
end

local function settings(width)
    local label = 'Settings'
    local x, y = imgui.GetCursorScreenPos()
    local dl = imgui.GetWindowDrawList()
    local style = imgui.GetStyle()
    local labelSize = tm.dpx('label')
    local buttonWidth = (tm.width('label', label) + 2 * style.FramePadding.x) * 0.7
    local buttonHeight = labelSize * 0.7
    local rowHeight = math.max(buttonHeight, tm.dpx('label'))
    textAt(dl, 'Summoner', x, y + rowHeight / 2, tm.px('label'), MUTED_WHITE, 0)
    imgui.SetCursorPosX(imgui.GetCursorPosX() + width - buttonWidth)
    local bx = x + width - buttonWidth
    local cy = y + rowHeight / 2
    dl:AddRectFilled({ bx, cy - buttonHeight / 2 }, { bx + buttonWidth, cy + buttonHeight / 2 },
                     tm.u32(BUTTON_GRAY), tm.s(2))
    local buttonFont = tm.px('label') * 0.7
    textAt(dl, label, bx + buttonWidth / 2, cy, buttonFont, WHITE, 0.5)
    if imgui.InvisibleButton(label .. '##smn', { buttonWidth, rowHeight }) then
        imgui.OpenPopup('smn_settings')
    end
    if not imgui.BeginPopup('smn_settings') then
        saveProfile = false
        return
    end
    local changed = profileButtons()
    changed = setting('smn_scale', 'Dashboard scale', 50, 200, '%d%%') or changed
    changed = setting('smn_bar_width', 'Bar width', 240, 800, '%d px') or changed
    changed = setting('smn_bar_height', 'Bar height', 8, 24, '%d px') or changed
    local dials = { config.smn_dials }
    if imgui.Checkbox('Clock dials for recasts', dials) then
        config.smn_dials = dials[1]
        changed = true
    end
    if not config.smn_dials then changed = tm.styleBoxes() or changed end
    local mp = { config.smn_show_mp }
    if imgui.Checkbox('Show avatar MP', mp) then
        config.smn_show_mp = mp[1]
        changed = true
    end
    local etaButton = config.smn_show_eta and 'Hide time to zero HP' or 'Show time to zero HP'
    if imgui.Button(etaButton .. '##smn_eta') then
        config.smn_show_eta = not config.smn_show_eta
        changed = true
    end
    changed = setting('smn_ward_text_pct', 'Ward countdown text / bar height', 20, 200, '%d%%') or changed
    changed = setting('smn_feedback_pct', 'Feedback text / bar height', 50, 200, '%d%%') or changed
    changed = setting('smn_effect_pct', 'Effect icons / bar height', 20, 200, '%d%%') or changed
    changed = setting('smn_target_tick_pct', 'Enemy tick text / bar height', 50, 200, '%d%%') or changed
    if config.smn_dials then
        changed = setting('smn_recast_pct', 'Recast text / bar height', 50, 200, '%d%%') or changed
        changed = setting('smn_radius_pct', 'Circle radius / bar height', 75, 150, '%d%%') or changed
    end
    imgui.EndPopup()
    if changed then tm.saveSettings() end
end

local function targetTickLabels(dl, x, y, width, height)
    local font = height * config.smn_target_tick_pct / 100 * tm.own / tm.draw
    imgui.PushFont(tm.font, font)
    local textWidth, textHeight = imgui.CalcTextSize('90%')
    imgui.PopFont()
    -- Fit neighboring labels on the same row.
    local fit = math.min(1, (width / 10 - tm.s(2)) / math.max(1, textWidth))
    local rowHeight = textHeight * fit
    for tick = 1, 9 do
        textAt(dl, ('%d%%'):format(tick * 10), x + width * tick / 10,
               y + rowHeight / 2, font * fit, WHITE, 0.5)
    end
    imgui.Dummy({ width, rowHeight })
end

local DAMAGE_THRESHOLD = 10 -- percentage points lost in one HP update
local DAMAGE_DURATION = 3
local AUTO_WINDOW = 10
local enemyDamage, avatarDamage = {}, {}

local function trackDamage(state, key, id, hp, now)
    local actions = tm.smnHpActions or {}
    if tm.demo ~= state.source or id ~= state.id or hp == nil or state.hp == nil then
        state.source, state.id, state.hp = tm.demo, id, hp
        state.hits, state.auto, state.average = {}, {}, 0
        actions[key] = nil
        return
    end
    local lost = state.hp - hp
    if lost ~= 0 then
        local sample = actions[key]
        actions[key] = nil
        if lost > 0 and tm.demo == nil and sample and sample.id == id
           and now - sample.at <= 2 and sample.melee and not sample.other then
            state.auto[#state.auto + 1] = { at = now, lost = lost }
        end
    end
    if lost >= DAMAGE_THRESHOLD then
        state.hits[#state.hits + 1] = { low = hp, high = state.hp, at = now }
    end
    state.hp = hp

    local hits, auto = state.hits, state.auto
    while hits[1] and now - hits[1].at >= DAMAGE_DURATION do table.remove(hits, 1) end
    while auto[1] and now - auto[1].at >= AUTO_WINDOW do table.remove(auto, 1) end
    local total = 0
    for _, sample in ipairs(auto) do total = total + sample.lost end
    state.average = total
end

local function damageTrail(dl, state, x, y, width, height, now)
    local bottom = y + height
    for _, hit in ipairs(state.hits) do
        local low = math.max(hit.low, state.hp)
        if low < hit.high then
            local progress = (now - hit.at) / DAMAGE_DURATION
            local top = bottom - height * (0.9 - 0.7 * progress)
            local alpha = 1 - progress
            local white = imgui.GetColorU32({ 1, 1, 1, alpha })
            local gray = imgui.GetColorU32({ 0.55, 0.55, 0.55, alpha })
            dl:AddRectFilledMultiColor({ x + width * low / 100, top },
                { x + width * hit.high / 100, bottom }, white, white, gray, gray)
        end
    end
end

local function bar(width, height, label, value, frac, color, damage, now)
    local x, y = imgui.GetCursorScreenPos()
    local dl = imgui.GetWindowDrawList()
    local labelSize = tm.px('label')
    if not label then
        targetTickLabels(dl, x, y, width, height)
        x, y = imgui.GetCursorScreenPos()
    end
    local edge = x + width
    local feedbackHeight = height * config.smn_feedback_pct / 100
    local extra = math.max(0, feedbackHeight - height)
    local cy = y + (height + extra) / 2
    if extra > 0 then
        imgui.Dummy({ 0, extra / 2 })
        imgui.SetCursorPosY(imgui.GetCursorPosY() - imgui.GetStyle().ItemSpacing.y)
        y = y + extra / 2
    end
    local toFontSize = tm.own / tm.draw
    local tickWidth = tm.s(1)
    tm.bar(nil, frac, nil, color, width, height)
    if damage then damageTrail(dl, damage, x, y, width, height, now) end
    for tick = 1, 19 do
        local tx = x + width * tick / 20
        local tickHeight = height * (tick % 2 == 0 and 0.5 or 0.25)
        local tickColor = tm.u32(not label and tick % 2 == 1 and WHITE or TICK)
        dl:AddRectFilled({ tx - tickWidth / 2, y }, { tx + tickWidth / 2, y + tickHeight }, tickColor)
    end
    if not label then
        textAt(dl, value, x + tm.s(3), cy, height * 0.7 * toFontSize, WHITE, 0)
    end
    textAt(dl, label or 'HP', edge + width / 18, y + height / 2, labelSize, GRAY, 0.5)
    textAt(dl, value, edge - tm.s(3), cy, feedbackHeight * toFontSize, WHITE, 1)
    imgui.SameLine(0, 0)
    imgui.Dummy({ width / 9, height + extra / 2 })
end

local function effectTextures(ids)
    local textures = {}
    for _, id in ipairs(ids) do
        local texture = SF.statusIcon(id)
        if texture then textures[#textures + 1] = texture end
    end
    return textures
end

local function damageLabel(state, showTimeToZero)
    local label = (' [%.0f%%/10s'):format(state.average)
    if showTimeToZero then
        local seconds = state.average > 0 and math.ceil(10 * state.hp / state.average)
        label = label .. (seconds and (' (%ds)'):format(seconds) or ' (--)')
    end
    label = label .. ']'
    local recent = {}
    for i = #state.hits, 1, -1 do
        local hit = state.hits[i]
        local lost = hit.high - math.max(hit.low, state.hp)
        if lost > 0 then recent[#recent + 1] = ('%d%%'):format(lost) end
        if #recent == 2 then break end
    end
    if #recent > 0 then label = label .. ' [' .. table.concat(recent, ', ') .. ']' end
    return label
end

local function nameRow(dl, x, y, width, name, textures, requestedSize, enemy, damage)
    local size = tm.px('label')
    local iconSize, gap, stripWidth = 0, 0, 0
    if #textures > 0 then
        iconSize = math.min(requestedSize, width / (3 * #textures))
        gap = math.min(tm.s(2), iconSize / 4)
        stripWidth = #textures * iconSize + (#textures - 1) * gap
    end
    local height = math.max(tm.dpx('label'), iconSize)
    local edge = x + width
    local available = width - stripWidth - (#textures > 0 and tm.s(4) or 0)
    local suffix = damage and damageLabel(damage, not enemy and config.smn_show_eta)
    imgui.PushFont(tm.fontBold, size)
    local nameWidth = imgui.CalcTextSize(name)
    local suffixWidth = suffix and imgui.CalcTextSize(suffix) or 0
    if suffix and nameWidth < available then
        local room = available - nameWidth
        local shown = math.min(room, suffixWidth)
        local tx = enemy and edge - nameWidth - shown or x
        textAt(dl, name, tx, y + height / 2, size, enemy and GRAY or WHITE, 0, true)
        tx = tx + nameWidth
        if suffixWidth <= room then
            textAt(dl, suffix, tx, y + height / 2, size, WHITE, 0, true)
        else
            -- Fade the tail before it meets the effect icons or bar edge.
            local _, textHeight = imgui.CalcTextSize(suffix)
            local ty = y + (height - textHeight) / 2
            local fadeWidth = tm.s(24)
            for i = 1, #suffix do
                local glyph = suffix:sub(i, i)
                local offset = imgui.CalcTextSize(suffix:sub(1, i - 1))
                local glyphWidth = imgui.CalcTextSize(glyph)
                if offset + glyphWidth > room then break end
                local alpha = math.min(1, (room - offset - glyphWidth) / fadeWidth)
                dl:AddText({ tx + offset, ty }, imgui.GetColorU32({ 1, 1, 1, alpha }), glyph)
            end
        end
    else
        textAt(dl, name, enemy and edge or x, y + height / 2, size,
               enemy and GRAY or WHITE, enemy and 1 or 0, true, available)
    end
    imgui.PopFont()
    local left = enemy and x or edge - stripWidth
    local top = y + (height - iconSize) / 2
    for i, texture in ipairs(textures) do
        local ix = left + (i - 1) * (iconSize + gap)
        dl:AddImage(texture, { ix, top }, { ix + iconSize, top + iconSize },
                    { 0, 0 }, { 1, 1 }, 0xFFFFFFFF)
    end
    return height
end

local function names(width, barHeight, target, avatar, showEnemyEffects, now)
    local x, y = imgui.GetCursorScreenPos()
    local dl = imgui.GetWindowDrawList()
    local iconSize = barHeight * config.smn_effect_pct / 100
    local targetHeight = tm.dpx('label')
    if target then
        local textures = effectTextures(showEnemyEffects and tm.targetEffects(now) or {})
        targetHeight = nameRow(dl, x, y, width, target, textures, iconSize, true, enemyDamage.hp and enemyDamage)
    end
    local line = y + targetHeight + tm.s(2)
    dl:AddRectFilled({ x, line }, { x + width, line + tm.s(1) }, tm.u32(SEPARATOR))
    local buffs, debuffs = tm.petStrip(now)
    local ids = {}
    for _, effect in ipairs(buffs) do ids[#ids + 1] = effect.id end
    for _, effect in ipairs(debuffs) do ids[#ids + 1] = effect.id end
    local avatarHeight = nameRow(dl, x, line + tm.s(2), width, avatar,
                                 effectTextures(ids), iconSize, false, avatarDamage.hp and avatarDamage)
    imgui.Dummy({ width, targetHeight + avatarHeight + tm.s(4) })
end

local function fillDial(dl, center, radius, frac, color)
    if frac >= 1 then
        dl:AddCircleFilled(center, radius, color, 48)
    elseif frac > 0 then
        -- ImGui fills convex paths. Split a sweep larger than half a circle.
        local top = -math.pi / 2
        local finish = top + 2 * math.pi * frac
        local function wedge(first, last)
            dl:PathClear()
            dl:PathLineTo(center)
            dl:PathArcTo(center, radius, first, last,
                         math.max(3, math.ceil((last - first) * 24 / math.pi)))
            dl:PathFillConvex(color)
        end
        if dl.PathClear then
            local half = top + math.pi
            wedge(top, math.min(half, finish))
            if finish > half then wedge(half, finish) end
        end
    end
end

local function countdown(seconds)
    if seconds >= 180 then return ('%dm'):format(math.floor(seconds / 60)) end
    local whole = math.ceil(seconds)
    if whole < 60 then return ('%ds'):format(whole) end
    return ('%dm%02ds'):format(math.floor(whole / 60), whole % 60)
end

local function wardBars(dl, x, y, width, height, slots, now)
    local padding, gap = tm.s(2), tm.s(2)
    local barHeight = (height - 2 * padding - 2 * gap) / 3
    if barHeight <= 0 then return height end
    local font = barHeight * config.smn_ward_text_pct / 100 * tm.own / tm.draw
    imgui.PushFont(tm.font, font)
    local sampleWidth, textHeight = imgui.CalcTextSize('2m59s')
    local timerWidth = math.max(sampleWidth, (imgui.CalcTextSize('120m')))
    imgui.PopFont()
    local rowHeight = math.max(barHeight, textHeight)
    local barWidth = width - 3 * padding - timerWidth
    if barWidth <= 0 then return height end
    local left = x + padding
    local tickWidth, tickColor = tm.s(1), tm.u32(BLACK)
    for i = 1, 3 do
        local top = y + padding + (i - 1) * (rowHeight + gap) + (rowHeight - barHeight) / 2
        local ward = slots[i]
        local remaining = ward and ward.expires and math.max(0, ward.expires - now)
        local fraction = remaining and remaining / ward.duration or 0
        SF.barAt(dl, left, top, barWidth, barHeight, fraction,
                 ward and SF.EL_COLOR[ward.element] or GRAY)
        if ward then
            if remaining then
                for second = 30, ward.duration - 1, 30 do
                    local tx = left + barWidth * second / ward.duration
                    local depth = second % 60 == 0 and barHeight or barHeight / 2
                    dl:AddRectFilled({ tx - tickWidth / 2, top },
                                     { tx + tickWidth / 2, top + depth }, tickColor)
                end
            end
            local color = remaining and (remaining <= 12 and SF.COL_BAD
                                      or remaining <= 20 and SF.COL_WARN) or WHITE
            textAt(dl, remaining and countdown(remaining) or '-', x + width - padding,
                   top + barHeight / 2, font, color, 1)
        end
    end
    return 2 * padding + 3 * rowHeight + 2 * gap
end

-- Default: the Ward timers across the full width, then the same Cooldowns
-- grid of boxes every other pet window uses. smn_dials: three clock dials
-- with the Ward timers beside them.
local function gridCooldowns(rows, fullWidth, height, slots, now)
    local x, y = imgui.GetCursorScreenPos()
    local wardHeight = wardBars(imgui.GetWindowDrawList(), x, y, fullWidth,
                                3 * height + tm.s(8), slots, now)
    imgui.Dummy({ fullWidth, wardHeight })
    if #rows > 0 then
        imgui.Separator()
        tm.jaGrid(nil, fullWidth, nil, rows)
    end
end

local function dialCooldowns(rows, fullWidth, height, slots, now)
    local border = tm.s(2)
    local maxRadius = (fullWidth - tm.s(72)) / 8 - border / 2
    local radius = math.min(height * config.smn_radius_pct / 100, maxRadius)
    local outer = radius + border / 2
    local offsets = { outer, 5 * outer, fullWidth - outer }
    local timerHeight = height * config.smn_recast_pct / 100
    local timerFont = timerHeight * tm.own / tm.draw
    local x, y = imgui.GetCursorScreenPos()
    local dl = imgui.GetWindowDrawList()
    local dialHeight = 2 * (radius + border) + timerHeight
    local wardStart = offsets[2] + outer
    local wardWidth = fullWidth - 2 * outer - wardStart
    local wardHeight = wardBars(dl, x + wardStart, y, wardWidth, dialHeight, slots, now)
    local rowHeight = math.max(dialHeight, wardHeight)
    local byKey = {}
    for _, row in ipairs(rows) do byKey[row.key] = row end
    for i, dial in ipairs(DIALS) do
        local cx = x + offsets[i]
        local center = { cx, y + radius + border }
        local row = byKey[dial.key]
        local ready = row and row.state == 'ready'
        local left = row and row.remaining
        local elapsed = ready and 1 or 0
        if left and row.total and row.total > 0 then
            elapsed = math.max(0, math.min(1, 1 - left / row.total))
        end
        dl:AddCircleFilled(center, radius, tm.u32(tm.col.track), 48)
        if i == 2 then
            -- A light track keeps the black W legible through the white sweep.
            dl:AddCircleFilled(center, radius, tm.u32(GRAY), 48)
        end
        fillDial(dl, center, radius, elapsed, tm.u32(dial.fill))
        dl:AddCircle(center, radius, tm.u32(ready and GOLD or tm.col.edge), 48, ready and border or tm.s(1))
        textAt(dl, dial.label, cx, center[2], math.min(height, radius * 1.05) * tm.own / tm.draw, i == 2 and BLACK or WHITE, 0.5, true)
        local timerColor = ready and SF.COL_GOOD or (left and left < 15 and SF.COL_WARN or GRAY)
        local timer = ready and countdown(0) or (left and countdown(left) or '-')
        textAt(dl, timer, cx, center[2] + radius + border + timerHeight / 2, timerFont, timerColor, 0.5)
        if i > 1 then imgui.SameLine(offsets[i] - outer + SF.hudPad(), 0) end
        imgui.Dummy({ outer * 2, rowHeight })
        SF.tip(dial.name)
    end
end

local function draw(v)
    local width, height = tm.s(config.smn_bar_width), tm.s(config.smn_bar_height)
    local fullWidth = width / 0.9
    local pet = v.pet
    settings(fullWidth)
    local now = os.clock()
    local slot = pet and config.show_target and tm.petTarget ~= 0 and tm.mobSlot()
    local hpp = slot and tm.mobHpp(slot) or nil
    trackDamage(enemyDamage, 'enemy', tm.petTarget, hpp, now)
    trackDamage(avatarDamage, 'avatar', tm.ids.pet_id, pet and pet.hpp, now)
    if pet then
        local target
        if config.show_target then
            target = tm.petTarget ~= 0 and tm.targetName() or 'Not engaged'
            bar(width, height, nil, hpp and ('%d%%'):format(hpp) or '-',
                (hpp or 0) / 100, SF.COL_MOB, enemyDamage, now)
        end
        names(width, height, target, pet.name or 'Avatar', hpp and hpp > 0, now)
        local hp, mp, tp = pet.hpp or 0, pet.mpp, pet.tp or 0
        local hpColor = hp < 40 and SF.COL_BAD or (hp < 75 and SF.COL_WARN or SF.COL_GOOD)
        bar(width, height, 'HP', ('%d%%'):format(hp), hp / 100, hpColor, avatarDamage, now)
        if config.smn_show_mp then
            bar(width, height, 'MP', mp and ('%d%%'):format(mp) or '?', (mp or 0) / 100, SF.COL_MP)
        end
        bar(width, height, 'TP', ('%d'):format(tp), tp / 1000, tp >= 1000 and SF.COL_TPUP or SF.COL_TP)
    end
    local slots = tm.demo == nil and wards.update(now, tm.ids.self_id) or {}
    if config.smn_dials then
        dialCooldowns(v.rows, fullWidth, height, slots, now)
    else
        gridCooldowns(v.rows, fullWidth, height, slots, now)
    end
end

return { draw = draw }
