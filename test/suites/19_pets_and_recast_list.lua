-- ------------------------------------------- the pet window and the list --
-- cmp/pets.lua and cmp/ui/petframe.lua: which pet is which, the window every
-- pet but the automaton gets, its timer, the packet thread's light path for
-- it; and the recasts as a PetsReborn-style list (config.cd_list).
do
    local tm     = require('cmp.state')
    local config = require('cmp.config')
    local PETS   = require('cmp.pets')
    local kindOf = PETS.kindOf
    local BST, SMN, DRG, PUP, WAR, WHM = 9, 15, 14, 18, 1, 3

    -- ------------------------------------------------------ which kind --
    check('kind: PUP main is always the automaton', kindOf('Carbuncle', PUP, SMN), 'automaton')
    check('kind: an avatar by name', kindOf('Carbuncle', SMN, WHM), 'avatar')
    check('kind: a spirit by name', kindOf('Fire Spirit', SMN, WHM), 'avatar')
    check('kind: a jug by name', kindOf('CourierCarrie', BST, WHM), 'jug')
    check('kind: a jug with spaces in the name', kindOf('Sheep Familiar', BST, WHM), 'jug')
    check('kind: DRG main brings a wyvern', kindOf('Bahamut', DRG, WAR), 'wyvern')
    check('kind: WAR/PUP brings an automaton', kindOf('Ferdinand', WAR, PUP), 'automaton')
    check('kind: BST/PUP, a mob it charmed', kindOf('Forest Hare', BST, PUP), 'charmed')
    check('kind: WAR/BST charms', kindOf('Forest Hare', WAR, BST), 'charmed')
    check('kind: nothing a job explains', kindOf('Mystery', WAR, WHM), 'pet')
    check('kind: jug durations from pet_list', PETS.JUGS.CourierCarrie, 1800)

    local function petAs(name, main, sub)
        world.mainjob, world.subjob, world.petName = main, sub, name
        world.petIndex, world.petId = 5, PET + 900
        world.mobIndex, world.mobId = 9, MOB + 900
        world.petHpp, world.petMpp = 80, 0
    end
    local function clearPet()
        world.petIndex, world.petId, world.petName = 0, 0, nil
        world.recast, world.abilities = {}, {}
        world.mainjob, world.subjob = 18, 0
        tm.petTarget = 0
        handlers['d3d_present']()
    end

    -- --------------------------------------------------- the window --
    config.cd_list = true
    tm.styleDefaults.cd_list = true
    api.resetSwallowed()
    PETS.resetTimer()
    world.abilities = { [0x200 + 85] = true, [0x200 + 78] = true, [0x200 + 72] = true,
                       [0x200 + 53] = true, [0x200 + 54] = true }
    world.recast = { [1] = { 104, 60 * 200 }, [2] = { 99, 60 * 425 } }    -- Call Beast 200 s, Tame 425 s
    tm.petSummonAt = nil
    tm.noteSummon(85)                              -- you just used Call Beast
    petAs('CourierCarrie', BST, WHM)
    frame('pets: a jug out')
    check('pets: the view is the pet window', tm.view, 'pet')
    check('pets: the packet thread follows it', tm.snap.other, true)
    check('pets: ...and not as an automaton', tm.snap.is_pup, false)
    check('pets: the window is drawn', saw('WINDOW:companion'), true)
    check('pets: its name', saw('CourierCarrie'), true)
    check('pets: tagged as a jug', saw('Jug'), true)
    check('pets: the jug clock starts full', saw('30:00'), true)
    check('pets: no MP bar for a jug with no MP', saw('MP'), false)
    -- Engaged with the jug fighting nothing: the name row flashes (one more
    -- filled rect, from the second frame, once the row's height is known).
    local idleRects, petTargetWas = countExact('RECT'), tm.petTarget
    tm.petTarget = 0
    world.playerStatus = 1
    frame('pets: engaged, jug idle')
    frame('pets: engaged, jug idle, row measured')
    check('pets: idle jug flashes while you are engaged', countExact('RECT'), idleRects + 1)
    tm.petTarget = 0x01000123
    frame('pets: engaged, jug fighting')
    check('pets: no flash once the jug has a target', countExact('RECT'), idleRects)
    tm.petTarget = 0
    world.playerStatus = 0
    frame('pets: not engaged')
    check('pets: no flash when you are not engaged', countExact('RECT'), idleRects)
    tm.petTarget = petTargetWas
    tm.targetGone.at, tm.targetGone.id, tm.targetGone.checkAt = nil, nil, nil
    tm.mobScanAt, tm.mobIndexFor, tm.mobIndex = nil, nil, nil

    -- The cooldowns' style is saved per main job: the right-click menu on
    -- BST, then DRG, then back.
    check('style: the menu offers the list switch', sawExact('CHK:Cooldowns as a list'), true)
    clicks['Cooldowns as a list'] = true
    frame('style: list off on BST')
    check('style: list off on BST', config.cd_list, false)
    check('style: remembered for BST', config.job_style[BST].cd_list, false)
    world.mainjob = DRG
    frame('style: DRG, never set')
    check('style: a job never set gets the countdown list', config.cd_list, true)
    clicks['Cooldowns as a list'] = true
    frame('style: list off for DRG')
    check('style: remembered for DRG', config.job_style[DRG].cd_list, false)
    clicks['Cooldowns as a list'] = true
    frame('style: list on for DRG')
    check('style: DRG back on the list', config.job_style[DRG].cd_list, true)
    world.mainjob = BST
    frame('style: back on BST')
    check('style: BST gets its own style back', config.cd_list, false)
    api.saveSettings()
    config.job_style = {}
    api.loadSettings()
    check('style: BST style survives a reload', config.job_style[BST].cd_list, false)
    check('style: DRG style survives a reload', config.job_style[DRG].cd_list, true)
    config.job_style, config.cd_list = {}, true
    frame('style: list back on')
    check('pets: TP', saw('TP'), true)
    check('pets: Call Beast counting, as a list row', saw('3:20'), true)
    check('pets: ...named', saw('Call Beast'), true)
    check('pets: Reward ready', saw('Reward'), true)
    check('pets: ready reads Ready', saw('Ready'), true)
    check('pets: unlearned Charm is left out', saw('Charm'), false)
    check('pets: Gauge listed', saw('Gauge'), true)
    check('pets: Tame listed', saw('Tame'), true)
    check('pets: Tame counting', saw('7:05'), true)
    check('pets: no maneuver table', saw('burden'), false)
    check('pets: no swallowed reads', api.swallowed(), 0)

    -- the timer survives a reload: same pet, no summon seen
    PETS.resetTimer()
    tm.petSummonAt = nil
    world.petId = PET + 901                        -- a zone gives it a new id
    frame('pets: the jug after a reload')
    check('pets: the saved clock is believed', saw('30:00') or saw('29:59'), true)

    -- Ready instead of Sic where the server grants it: listed with Ready
    -- alone learned, with its charges
    world.abilities[0x200 + 72] = nil
    world.abilities[0x200 + 251] = true
    world.recast = {}
    frame('pets: Ready, full')
    check('pets: Ready listed with only Ready learned', saw('Ready'), true)
    check('pets: three charges', saw('3/3'), true)
    world.recast = { [2] = { 102, 60 * 40 } }     -- one used: 40 s to refill (learns 40 s a charge)
    frame('pets: Ready, one used')
    check('pets: two charges left', saw('2/3'), true)
    check('pets: time to the next charge', saw('40s'), true)
    world.recast = { [2] = { 102, 60 * 100 } }    -- two more used: 100 s for all three back
    frame('pets: Ready, none left')
    check('pets: none left', saw('0/3'), true)
    check('pets: the next charge in 20s', saw('20s'), true)
    -- the client's own per-charge figure beats the learned one: 30 s a
    -- charge, all three used, 70 s to go: none left, 10 s to the next
    world.recast = { [2] = { 102, 60 * 70, 30 } }
    frame('pets: Ready, the client says 30 s a charge')
    check('pets: none left by the client\'s figure', saw('0/3'), true)
    check('pets: ...the next in 10s', saw('10s'), true)
    world.recast = { [1] = { 104, 60 * 200 } }
    world.abilities[0x200 + 72] = true

    -- the pet's target and its status, through the light path
    send028({ actor = world.petId, category = 1, param = 0,
              targets = { { id = MOB + 900, actions = { { message = 1, param = 30 } } } } })
    check('pets: what the pet hits is its target', tm.petTarget, MOB + 900)
    send028({ actor = MOB + 900, category = 11, param = 0,
              targets = { { id = world.petId, actions = { { message = 242, param = 4 } } } } })
    world.iconsAvailable = true
    frame('pets: paralyzed')
    check('pets: a status landing on it is in its strip', tm.petLive(4, os.clock()), true)
    world.iconsAvailable = nil

    -- an avatar: MP shown, the summoner's recasts
    clearPet()
    world.abilities = { [0x200 + 91] = true, [0x200 + 172] = true }
    petAs('Garuda', SMN, WHM)
    world.petMpp = 56
    frame('pets: an avatar')
    check('pets: enemy minor ticks have no labels', countExact('5%'), 0)
    check('pets: target and avatar both have HP descriptions', countExact('HP'), 2)
    check('pets: enemy major tick is labeled', sawExact('90%'), true)
    check('pets: enemy tick text slider is available', sawExact('SLIDER:Enemy tick text / bar height'), true)
    check('pets: active-avatar header', sawExact('Summoner'), true)
    check('pets: avatar name on the separator', sawExact('Garuda'), true)
    check('pets: avatar MP shown', sawExact('56%'), true)
    check('pets: BP Rage in the Cooldowns grid', saw('BP: Rage'), true)
    check('pets: no jug clock', saw('30:00'), false)

    tm.petTarget = world.mobId
    world.mobHpp = 100
    frame('pets: establish enemy HP baseline')
    check('pets: empty Summoner name rows draw no icons', saw('IMG:'), false)
    world.iconsAvailable = true
    send028({ actor = world.mobId, category = 11, param = 0,
              targets = { { id = world.petId, actions = { { message = 242, param = 3 } } } } })
    send028({ actor = world.petId, category = 11, param = 0,
              targets = { { id = world.mobId, actions = { { message = 242, param = 6 } } } } })
    frame('pets: enemy and avatar effects')
    check('pets: Summoner tracks a status on the enemy', tm.targetEffects(os.clock())[1], 6)
    check('pets: Summoner tracks a status on the avatar', tm.petLive(3, os.clock()), true)
    check('pets: Summoner renders status textures', saw('IMG:'), true)
    tm.mobWearOff(world.mobId, 6)
    frame('pets: enemy effect wears off')
    check('pets: worn enemy effect is gone', #tm.targetEffects(os.clock()), 0)
    world.iconsAvailable = nil

    world.petHpp, world.mobHpp = 60, 85
    world.captureGradients = {}
    frame('pets: both HP bars take heavy damage')
    local gradients = world.captureGradients
    check('pets: enemy trail spans 15% of the enemy bar', math.floor(gradients[2].width + 0.5),
          math.floor(tm.s(config.smn_bar_width) * 0.15 + 0.5))
    check('pets: avatar trail starts at 90% bar height', math.floor(gradients[4].height * 10 + 0.5),
          tm.s(config.smn_bar_height) * 9)
    advance(1.5)
    world.captureGradients = {}
    frame('pets: damage trails halfway through')
    check('pets: trail halfway height is 55%', math.floor(world.captureGradients[4].height * 100 + 0.5),
          tm.s(config.smn_bar_height) * 55)
    advance(1.5)
    world.captureGradients = {}
    frame('pets: damage trails expired')
    check('pets: both expired trails are gone', #world.captureGradients, #gradients - 2)
    world.captureGradients = nil

    send028({ actor = world.mobId, category = 1, param = 0,
              targets = { { id = world.petId, actions = { { message = 1, param = 30 } } } } })
    world.petHpp = 55
    frame('pets: auto attack lowers avatar HP')
    check('pets: 10-second HP loss includes melee', sawExact(' [5%/10s (110s)]'), true)
    send028({ actor = world.mobId, category = 4, param = 1,
              targets = { { id = world.petId, actions = { { message = 2, param = 120 } } } } })
    world.petHpp = 43
    frame('pets: magic causes a big hit')
    check('pets: spell is shown as a big hit, outside the melee average',
          sawExact(' [5%/10s (86s)] [12%]'), true)
    send028({ actor = world.mobId, category = 3, param = 1,
              targets = { { id = world.petId, actions = { { message = 185, param = 120 } } } } })
    world.petHpp = 30
    frame('pets: weapon skill causes a second big hit')
    check('pets: two big hits are listed newest first', sawExact(' [5%/10s (60s)] [13%, 12%]'), true)
    clicks['Hide time to zero HP##smn_eta'] = true
    frame('pets: hide the HP estimate')
    check('pets: hiding the estimate keeps the melee rate and big hits',
          sawExact(' [5%/10s] [13%, 12%]'), true)
    clicks['Show time to zero HP##smn_eta'] = true
    frame('pets: show the HP estimate again')
    advance(10)
    frame('pets: rolling melee window expires')
    check('pets: expired melee window leaves the avatar ETA blank', sawExact(' [0%/10s (--)]'), true)

    world.captureGradients = {}
    frame('pets: measure unscaled Summoner bars')
    local baseBar = world.captureGradients[1]
    world.captureGradients = {}
    config.smn_scale = 150
    frame('pets: scale the Summoner dashboard')
    local scaledBar = world.captureGradients[1]
    check('pets: global scale increases bar width proportionally',
          math.floor(scaledBar.width / baseBar.width * 100 + 0.5), 150)
    check('pets: global scale increases bar height proportionally',
          math.floor(scaledBar.height / baseBar.height * 100 + 0.5), 150)
    config.smn_scale, world.captureGradients = 100, nil

    config.smn_feedback_pct = 200
    frame('pets: avatar with larger feedback')
    check('pets: larger feedback still displays MP', sawExact('56%'), true)
    config.smn_feedback_pct = 100

    config.smn_show_mp = false
    frame('pets: avatar with MP hidden')
    check('pets: MP label hidden', sawExact('MP'), false)
    check('pets: MP value hidden', sawExact('56%'), false)
    check('pets: HP and TP survive the MP toggle', sawExact('HP') and sawExact('TP'), true)
    config.smn_show_mp = true

    local wards = require('cmp.wards')
    local serverOffset = require('cmp.burden').serverOffset
    local selfId = tm.ids.self_id
    local function pact(id, effect)
        send028({ actor = world.petId, category = 13, param = id,
                  targets = { { id = selfId, actions = { { message = 278, param = effect } } } } })
    end
    world.icons, world.timers = {}, {}
    frame('pets: Ward baseline')
    pact(595, 33)
    frame('pets: Ward action before buff list updates')
    world.icons, world.timers = { 33 }, { serverOffset() + 180 * 60 }
    frame('pets: Ward buff is visible')
    check('pets: Hastega uses the actual starting duration', sawExact('3m'), true)
    pact(596, 36)
    world.icons, world.timers = { 36 }, { serverOffset() + 900 * 60 }
    frame('pets: a different Ward lands')
    pact(595, 33)
    world.icons, world.timers = { 33 }, { serverOffset() + 200 * 60 }
    frame('pets: recasting a Ward keeps its slot')
    local slots = wards.update(os.clock(), selfId)
    check('pets: recast Hastega stays in slot one', slots[1].name, 'Hastega')
    check('pets: Aerial Armor stays in slot two', slots[2].name, 'Aerial Armor')
    check('pets: Garuda Wards retain the Wind theme', slots[2].element, 'Wind')
    check('pets: refreshed Ward captures its new duration', slots[1].duration, 200)
    pact(564, 37)
    world.icons, world.timers = { 37 }, { serverOffset() + 300 * 60 }
    frame('pets: third Ward')
    check('pets: third Ward fills slot three', slots[3].name, 'Earthen Ward')
    pact(579, 43)
    world.icons, world.timers = { 43 }, { serverOffset() + 180 * 60 }
    frame('pets: fourth distinct Ward replaces the oldest')
    check('pets: oldest Ward is replaced in its own slot', slots[2].name, 'Spring Water')
    check('pets: replacing a Ward switches to its avatar theme', slots[2].element, 'Water')
    check('pets: the other two Ward slots do not move',
          slots[1].name .. '/' .. slots[3].name, 'Hastega/Earthen Ward')


    world.icons, world.timers = {}, {}
    advance(2)
    clearPet()
    world.mainjob, world.subjob = SMN, WHM
    world.abilities = { [0x200 + 30] = true } -- pet command list unavailable
    world.recast = { [0] = { 0, 60 * 1517 }, [1] = { 173, 60 * 12 + 12 } }
    local hideReady = config.cd_hide_ready
    config.cd_hide_ready = true
    frame('pets: SMN without an avatar')
    check('pets: Ward countdown survives dispel and dismissal', sawExact('3m'), true)
    check('pets: enemy tick labels are absent without an avatar', sawExact('10%'), false)
    check('pets: no-avatar header', sawExact('Summoner'), true)
    check('pets: previous no-avatar text is gone', sawExact('No Avatar Out'), false)
    check('pets: global dashboard scale is available', sawExact('SLIDER:Dashboard scale'), true)
    check('pets: feedback size is adjustable without an avatar', sawExact('SLIDER:Feedback text / bar height'), true)
    check('pets: counting recasts stay in the grid', saw('BP: Rage') and saw('Astral Flow'), true)
    check('pets: Rage cooldown survives dismissal', sawExact('13s'), true)
    check('pets: a ready Ward follows the hide-ready setting', saw('BP: Ward'), false)
    check('pets: Astral Flow still counts down', saw('25:'), true)
    check('pets: dial-only sliders hidden with the grid', sawExact('SLIDER:Circle radius / bar height'), false)
    config.smn_dials = true
    frame('pets: SMN without an avatar, clock dials')
    check('pets: all three dials remain visible', sawExact('R') and sawExact('W') and sawExact('2Hr'), true)
    check('pets: a ready Ward dial survives the hide-ready setting', sawExact('0s'), true)
    check('pets: Astral Flow dial counts down', sawExact('25m'), true)
    check('pets: dial-only sliders shown with the dials', sawExact('SLIDER:Circle radius / bar height'), true)
    config.smn_dials = false
    config.cd_hide_ready = hideReady

    check('pets: Settings is available without an avatar', sawExact('BTN:Settings##smn'), true)
    local saves = tm.saveCount
    clicks['Show avatar MP'] = true
    frame('pets: change MP in SMN Settings')
    check('pets: Settings checkbox updates config', config.smn_show_mp, false)
    check('pets: Settings checkbox saves', tm.saveCount, saves + 1)
    check('pets: Ward countdown text slider is available',
          sawExact('SLIDER:Ward countdown text / bar height'), true)
    config.smn_ward_text_pct, config.smn_show_eta = 190, false
    clicks['Save##smn_profile'] = true
    frame('pets: arm profile save')
    clicks['2##smn_profile'] = true
    frame('pets: save profile two')
    config.smn_ward_text_pct, config.smn_show_eta = 50, true
    tm.saveSettings()
    tm.loadSettings()
    clicks['2##smn_profile'] = true
    frame('pets: load profile two after reading settings from disk')
    check('pets: profile restores Ward countdown size', config.smn_ward_text_pct, 190)
    check('pets: profile restores false for the HP estimate', config.smn_show_eta, false)
    config.smn_ward_text_pct, config.smn_show_eta = 100, true
    clicks['Show avatar MP'] = true
    frame('pets: restore MP in SMN Settings')

    -- a wyvern
    clearPet()
    world.abilities = { [0x200 + 61] = true, [0x200 + 80] = true }
    petAs('Bahamut', DRG, WAR)
    frame('pets: a wyvern')
    check('pets: wyvern tagged', saw('Wyvern'), true)
    check('pets: Spirit Link listed', saw('Spirit Link'), true)

    -- BST with nothing out keeps the window, for Call Beast
    clearPet()
    world.mainjob, world.subjob = BST, WHM
    world.abilities = { [0x200 + 85] = true }
    frame('pets: BST, no pet')
    check('pets: the window stays for a pet job', saw('No Pet Out'), true)
    check('pets: ...with Call Beast in it', saw('Call Beast'), true)

    -- ...but not for a job that only charms on the side
    world.mainjob, world.subjob = WAR, BST
    frame('pets: WAR/BST, no pet')
    check('pets: no window for /BST with nothing out', saw('WINDOW:companion'), false)

    -- switched off
    petAs('CourierCarrie', BST, WHM)
    config.pet_window = false
    frame('pets: switched off')
    check('pets: pet_window off draws nothing', saw('WINDOW:companion'), false)
    check('pets: ...and the packet thread stands down', tm.snap.other, false)
    config.pet_window = true

    -- an automaton on /PUP is the panel's, not this window's
    clearPet()
    petAs('Ferdinand', WAR, PUP)
    frame('pets: WAR/PUP automaton')
    check('pets: the automaton gets the panel', tm.view, 'pup')
    check('pets: the panel draws', saw('burden') or saw('no maneuvers'), true)

    -- --------------------------------------------- the charm countdown --
    check('charm: even levels, CHR 60', PETS.charmSeconds(60, 75, 75, 0), 224)
    check('charm: 9 levels down caps at 6x', PETS.charmSeconds(60, 75, 66, 0), 1350)
    check('charm: 7 levels up is a 24th', PETS.charmSeconds(60, 75, 82, 0), 9)
    check('charm: 4 gear points add 20%', PETS.charmSeconds(60, 75, 66, 4), 1620)
    check('charm: Beast Helm counts 4', PETS.CHARM_GEAR[12517], 4)

    clearPet()
    world.mainjob, world.subjob = BST, WHM
    world.stats, world.statMods = { [6] = 60 }, { [6] = 0 }
    world.mainlvl = 75
    world.commands = {}
    PETS.resetTimer()
    local CHARMED = MOB + 960
    local function out(id, bytes) local e = { id = id, injected = false, data = bytes } handlers['packet_out'](e) return e end
    local function u32s(v) return string.char(v % 256, math.floor(v / 256) % 256, math.floor(v / 65536) % 256, math.floor(v / 16777216) % 256) end
    -- 0x001A: target, index, ActionID 9 (job ability), Charm (52)
    out(0x01A, ('\0'):rep(4) .. u32s(CHARMED) .. string.char(0xC0, 0x03, 9, 0, 52, 0) .. ('\0'):rep(10))
    check('charm: your Charm asks for a check', tm.charmWant ~= nil and tm.charmWant.id, CHARMED)
    frame('charm: the frame after Charm')
    check('charm: a /check goes out', world.commands[1], '/check <t>')
    -- the client's 0x00DD, aimed at something else: pointed at the mob
    local e = out(0x0DD, ('\0'):rep(4) .. u32s(MOB + 1) .. u32s(1) .. ('\0'):rep(8))
    check('charm: the check is pointed at the charmed mob',
          type(e.data_modified) == 'table' and e.data_modified[5] == CHARMED % 256, true)
    send029(0x01000001, CHARMED, 75, 0xAD)       -- "...decent challenge", level 75
    check('charm: the level is kept', tm.checked[CHARMED], 75)
    check('charm: the check is answered', tm.charmWant, nil)
    tm.noteSummon(52)
    petAs('Forest Hare', BST, WHM)
    world.petId = CHARMED
    frame('charm: charmed')
    check('charm: charmed tag', saw('Charmed'), true)
    check('charm: counts down from the estimate', saw('~3:44') or saw('~3:43'), true)
    -- Familiar: about thirty minutes from its use
    tm.noteSummon(24)
    frame('charm: Familiar')
    check('charm: Familiar puts it at thirty minutes', saw('~30:00') or saw('~29:59'), true)
    world.stats, world.statMods = nil, nil

    -- the light path parses nothing with no pet out but your own abilities
    clearPet()
    world.mainjob, world.subjob = BST, WHM
    frame('pets: BST again')
    tm.petSummonAt = nil
    send028({ actor = MOB + 5, category = 6, param = 85, targets = { { id = MOB, actions = { { } } } } })
    check('pets: someone else\'s Call Beast is not yours', tm.petSummonAt, nil)
    send028({ actor = 0x01000001, category = 6, param = 85, targets = { { id = 0x01000001, actions = { { } } } } })
    check('pets: your own Call Beast stamps the summon', tm.petSummonAt ~= nil, true)
    check('pets: no swallowed reads at the end', api.swallowed(), 0)
    clearPet()

    world.mainjob, world.subjob = BST, WHM
    world.abilities = { [0x200 + 85] = true }
    frame('pets: back on BST')        -- the job change applies BST's style first
    config.cd_list = false
    frame('pets: cells instead')
    check('pets: with the list off, the cells say ready', saw('ready'), true)
    check('pets: ...and not the list\'s Ready', saw('Ready'), false)
    clearPet()

    -- ------------------------------------------------- the recast list --
    -- The automaton's recasts and yours as rows: the time right-aligned in
    -- its own column, then the name.
    petOut(PET + 950, MOB + 950)
    config.cd_list = true
    world.abilities = { [0x200 + 136] = true, [0x200 + 137] = true }   -- Activate, Repair
    world.recast = { [3] = { 206, 60 * 47 } }      -- Repair, 47 s
    api.selectTab('status')
    frame('list: status tab')
    check('list: your counting ability shows its time', saw('47s'), true)
    check('list: a ready one says Ready', saw('Ready'), true)
    check('list: the Cooldowns label', saw('Cooldowns'), true)
    check('list: no dial wedges', saw('WEDGE'), false)
    config.cd_list = false
    tm.styleDefaults.cd_list = false
    world.recast, world.abilities = {}, {}
    petIn()
end

-- ------------------------------------------ settings from Clockwork --
-- The first load after Clockwork brings its settings file and saved sets
-- across, once, and never over Companion's own.
do
    local tm = require('cmp.state')
    local old = SCRATCH .. '/config/addons/clockwork/'
    handlers['load']()   -- nothing to bring: no Clockwork folder
    os.execute(POSIX and ('mkdir -p "' .. old .. 'sets"') or ('mkdir "' .. (old .. 'sets'):gsub('/', '\\') .. '"'))
    local function put(path, text) local f = assert(io.open(path, 'w')) f:write(text) f:close() end
    local function read(path) local f = io.open(path, 'r') if f == nil then return nil end local t = f:read('*a') f:close() return t end
    put(old .. 'settings.txt', 'ui_scale = 130\n')
    put(old .. 'sets/tank.txt', 'head = Valoredge Head\n')
    check('migrate: companion already has settings, so nothing comes', tm.migrateFromClockwork(), false)
    os.remove(tm.settingsPath())
    printed = {}
    check('migrate: with none of its own, it brings them', tm.migrateFromClockwork(), true)
    check('migrate: the settings file came', read(tm.settingsPath()), 'ui_scale = 130\n')
    local setsDir = tm.settingsPath():gsub('settings%.txt$', 'sets/')
    check('migrate: the set came', read(setsDir .. 'tank.txt'), 'head = Valoredge Head\n')
    check('migrate: and says so', printed[1] ~= nil and printed[1]:find('1 saved sets', 1, true) ~= nil, true)
    check('migrate: only once', tm.migrateFromClockwork(), false)
    os.remove(tm.settingsPath())
    os.remove(setsDir .. 'tank.txt')
end

-- ------------------------------------------------------- /cmp pets --
do
    local config = require('cmp.config')
    handlers['command']({ command = '/cmp pets' })
    check('/cmp pets turns the pet window off', config.pet_window, false)
    handlers['command']({ command = '/cmp pets' })
    check('...and on again', config.pet_window, true)
end
