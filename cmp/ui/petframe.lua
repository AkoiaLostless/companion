-- cmp/ui/petframe.lua - the pet window for every pet that is not an automaton
-- (cmp/pets.lua decides which, and builds tm.petView): the pet's name, how far
-- it is and its timer; HP, MP and TP; what is on it; what it is fighting; and
-- your recasts for its job as a list. Drawn in the main panel's window, so it
-- sits where the panel sits, and narrower than the panel: it carries less.
-- Exports draw().
local imgui = require('imgui')
local config = require('cmp.config')
local tm = require('cmp.state')
local SF = require('cmp.ui.surface')
local SMN = require('cmp.ui.summoner')
local COL_TEXT, COL_DIM, COL_GOOD, COL_WARN, COL_BAD = SF.COL_TEXT, SF.COL_DIM, SF.COL_GOOD, SF.COL_WARN, SF.COL_BAD
local COL_MP, COL_TP, COL_TPUP, HUD_FLAGS = SF.COL_MP, SF.COL_TP, SF.COL_TPUP, SF.HUD_FLAGS
local hudPad, hudInner, tip = SF.hudPad, SF.hudInner, SF.tip
local petStatusStrip = SF.petStatusStrip

-- The window's width at 100%, against the panel's config.base_width.
local PET_WIDTH = 420

local KIND_TAG = { jug = 'Jug', charmed = 'Charmed', wyvern = 'Wyvern' }
local NO_PET = { charmed = 'No Pet Out', wyvern = 'No Wyvern Out' }

-- The tag after the name is a bubble, light green for a jug pet and gold for
-- a charmed one, so which kind is out reads at a glance. Avatar and wyvern
-- tags stay plain.
local KIND_EDGE = { jug = { 0.55, 0.90, 0.55, 1.0 }, charmed = { 1.00, 0.80, 0.30, 1.0 } }

-- A wyvern or BST pet gets an MP bar once it reports a pool.
local function vitals(pet, showMp)
    local pad  = imgui.GetStyle().ItemSpacing.x
    local n    = showMp and 3 or 2
    local barW = (hudInner() - pad * (n - 1)) / n
    local hpp, tp = pet.hpp or 0, pet.tp or 0
    local hpCol = COL_GOOD
    if hpp < 40 then hpCol = COL_BAD elseif hpp < 75 then hpCol = COL_WARN end
    tm.bar(nil, hpp / 100, nil, hpCol, barW)
    if showMp then
        imgui.SameLine()
        tm.bar(nil, (pet.mpp or 0) / 100, nil, pet.mpp and COL_MP or COL_DIM, barW)
    end
    imgui.SameLine()
    tm.bar(nil, math.min(tp, 1000) / 1000, nil, (tp >= 1000) and COL_TPUP or COL_TP, barW)
    local function under(i, label, value)
        if i > 1 then imgui.SameLine(hudPad() + (i - 1) * (barW + pad), 0) end
        tm.text('label', COL_DIM, label)
        imgui.SameLine(0, tm.s(4))
        tm.text('label', COL_TEXT, value)
    end
    under(1, 'HP', ('%d%%'):format(hpp))
    if showMp then under(2, 'MP', pet.mpp and ('%d%%'):format(pet.mpp) or '?') end
    under(n, 'TP', ('%d'):format(tp))
end

-- The kind tag; a jug or charmed one is a filled bubble, light green or gold
-- with no rim, with the word in near-black on it so it reads against
-- the light fill. Drawn straight onto the draw list, with no shadow, since a
-- shadow under dark text on a light fill only smudges it.
local BUBBLE_TEXT = { 0.05, 0.05, 0.05, 1 }
local function tagText(kind)
    local fill = KIND_EDGE[kind]
    if fill == nil then
        tm.text('label', COL_DIM, KIND_TAG[kind])
        return
    end
    local s = KIND_TAG[kind]
    local padX, padY = tm.s(6), tm.s(1)
    imgui.PushFont(tm.font, tm.px('label'))
    local w, h = imgui.CalcTextSize(s)
    local x, y = imgui.GetCursorScreenPos()
    local dl = imgui.GetWindowDrawList()
    -- The font's line box carries room above the letters for accents, so a
    -- pill around the whole box sits high on the word. Its top is trimmed by
    -- that room, which centers the letters in it.
    local top, bottom = y + h * 0.2 - padY, y + h + padY
    local r = (bottom - top) / 2
    dl:AddRectFilled({ x, top }, { x + w + padX * 2, bottom }, tm.u32(fill), r)
    dl:AddText({ x + padX, y }, tm.u32(BUBBLE_TEXT), s)
    imgui.PopFont()
    imgui.Dummy({ w + padX * 2, h })
end

-- The jug's time left, or the charm's time so far, at the end of the name line.
local function timerText(t)
    if t == nil then return end
    imgui.SameLine(0, tm.s(8))
    if t.left ~= nil then
        local col = (t.left <= 60) and COL_BAD or (t.left <= 300) and COL_WARN or COL_TEXT
        tm.text('text', col, (t.charm and '~' or '') .. tm.fmtLeft(t.left))
        if t.charm then
            tip(('Estimated time before the charm wears off (%s in all), from\nthe server\'s formula: your CHR, your level against the mob\'s\n(from the /check on Charm) and your charm-time gear. It can\nbreak sooner.')
                :format(tm.fmtLeft(t.total)))
        else
            tip(('Time left before the jug pet leaves (%s in all).'):format(tm.fmtLeft(t.total)))
        end
    else
        tm.text('text', COL_TEXT, tm.fmtLeft(t.since))
        tip('Time since you charmed it. It counts down instead once a /check\nof the mob has said its level (charm check, Settings).')
    end
end

-- The idle-pet alert, as the Puppetmaster panel has it: while you are
-- engaged and your jug or charmed pet is out but fighting nothing, the name
-- row flashes red and black once a second. The row's height comes from the
-- last frame, so the fill goes down before the text.
local ALERT_RED, ALERT_BLACK = { 0.65, 0, 0, 1 }, { 0, 0, 0, 1 }
local alertAt, alertHeight

local function idleAlert(v)
    local player = (v.kind == 'jug' or v.kind == 'charmed') and v.pet ~= nil
                   and tm.demo == nil and GetPlayerEntity()
    if not (player and player.Status == 1 and tm.petTarget == 0) then
        alertAt = nil
        return nil
    end
    local now = os.clock()
    alertAt = alertAt or now
    return math.floor(now - alertAt) % 2 == 0 and ALERT_RED or ALERT_BLACK
end

local function body(v)
    local pet = v.pet
    if pet ~= nil then
        local wx, wy = imgui.GetWindowPos()
        local background = idleAlert(v)
        if background and alertHeight then
            imgui.GetWindowDrawList():AddRectFilled({ wx, wy },
                { wx + imgui.GetWindowSize(), wy + alertHeight },
                tm.u32(background), tm.s(6), (rawget(_G, 'ImDrawFlags_RoundCornersTop') or 0))
        end
        tm.head(COL_TEXT, pet.name or 'pet')
        if pet.dist ~= nil then
            imgui.SameLine(0, tm.s(6))
            tm.text('label', COL_DIM, ('%.1fy'):format(pet.dist))
            tip('Yalms between you and your pet.')
        end
        if KIND_TAG[v.kind] then
            imgui.SameLine(0, tm.s(6))
            tagText(v.kind)
        end
        timerText(v.timer)
        local _, rowEnd = imgui.GetCursorScreenPos()
        alertHeight = rowEnd - wy - imgui.GetStyle().ItemSpacing.y / 2
        vitals(pet, (pet.mpp or 0) > 0)
        petStatusStrip()
        tm.targetRow()
    elseif v.kind ~= nil then
        alertAt = nil
        -- out, but too far for the client to draw: nothing to read
        tm.text('text', COL_DIM, 'Pet Out of Range')
    else
        tm.text('text', COL_DIM, NO_PET[v.listKind] or 'No Pet Out')
    end
    if #v.rows > 0 then
        imgui.Separator()
        tm.jaGrid(nil, nil, nil, v.rows)
    end
    -- Right-click the window: how the cooldowns draw on this job.
    if imgui.IsWindowHovered() and imgui.IsMouseClicked(1) then
        imgui.OpenPopup('cmp_pet_style')
    end
    if imgui.BeginPopup('cmp_pet_style') then
        tm.styleBoxes()
        imgui.EndPopup()
    end
end

-- The panel's look and window, at the pet window's width. hudInner() and
-- every helper that sizes off it read config.base_width, so the width is
-- swapped for the draw and put back however the draw ends.
local function draw()
    local v = tm.petView
    if v == nil then return end
    local summoner = v.listKind == 'avatar'
    tm.rescale(summoner and config.smn_scale / 100)
    local width = config.base_width
    config.base_width = PET_WIDTH
    tm.panelPush()
    local initialWidth = tm.s(PET_WIDTH)
    if summoner then
        initialWidth = tm.s(config.smn_bar_width) / 0.9 + 2 * hudPad()
    end
    imgui.SetNextWindowSize({ initialWidth, 0 }, ImGuiCond_FirstUseEver)
    local ok, err = true, nil
    if imgui.Begin('companion', nil, HUD_FLAGS) then
        ok, err = pcall(summoner and SMN.draw or body, v)
    end
    imgui.End()
    tm.panelPop()
    config.base_width = width
    if summoner then tm.rescale() end
    if not ok then error(err, 0) end
end

return { draw = draw }
