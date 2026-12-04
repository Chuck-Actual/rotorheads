RH = RH or {}

local util = RH.util

-- Chat commands arrive from the server hook (server/Hooks/ctd_hooks.lua) via net.dostring_in.
local chat = {}
RH.chat = chat

function chat.handle(playerName, text)
  local cmd = util.trim(text or ""):lower()
  if cmd == "-lives" then
    local left = RH.lives.remaining(playerName)
    local msg = string.format("%s: %d of %d lives.", playerName, left, RH.config.lives.max)
    if left < RH.config.lives.max then
      msg = msg .. " Next life returns in " .. util.formatDuration(RH.lives.nextRestoreIn(playerName)) .. "."
    end
    RH.dcs.message("blue", msg, 15)
  elseif cmd == "-farps" then
    local lines = {}
    for _, farp in ipairs(RH.logistics.farps()) do
      table.insert(lines, string.format("%s%s: %s", farp.name, farp.lc and " (LC)" or "", RH.logistics.stockText(farp)))
    end
    RH.dcs.message("blue", #lines > 0 and table.concat(lines, "\n") or "No FARPs yet.", 20)
  elseif cmd == "-mash" then
    local from
    if RH.dcs.players then
      for _, player in ipairs(RH.dcs.players()) do
        if player.name == playerName then from = player.pos break end
      end
    end
    RH.dcs.message("blue", RH.logistics.mashStatus(from), 15)
  elseif cmd == "-save" then
    RH.persistence.save()
    RH.dcs.message("all", "Campaign saved. The server writes CTD Syria A.miz or B.miz beside your mission. That file is the next launch and the one the Mission Editor opens.", 12)
  end
end

-- Called by the hook shortly before an automatic restart.
function RH.shutdown()
  RH.persistence.save()
  if RH.livemap then RH.livemap.export() end
  if RH.ctld and RH.ctld.instance then RH.ctld.instance:__Save(1) end
  if RH.csar and RH.csar.instance then RH.csar.instance:__Save(1) end
end

function RH.start()
  util.log("starting %s", RH.config.campaignName)
  -- math.randomseed is removed by DCS's MissionScripting.lua, and math.random works without it.
  if math.randomseed then math.randomseed(RH.dcs.wallclock()) end
  if not RH.dcs.filesEnabled() then
    util.log("io/lfs/os are sanitized: running WITHOUT saving. Edit Scripts\\MissionScripting.lua (see README).")
    RH.dcs.message("all", "THUNDERDOME WARNING: MissionScripting.lua is not desanitized, so the campaign will NOT be saved. See README step 1.", 60)
  end
  RH.persistence.load()
  -- The disk save in Saved Games\DCS\thunderdome is the only resume path. A DCS Save Mission
  -- also stores a copy inside the miz, and loading that copy put editor-deleted units back.
  if RH.world and RH.world.installOfficialSave then RH.world.installOfficialSave() end
  if RH.world and RH.world.restore then RH.world.restore() end
  RH.events.install()

  RH.logistics.start()
  RH.outposts.start()
  RH.factories.start()
  RH.redair.start()
  RH.paratroopers.spawn()
  RH.lives.start()
  RH.markers.start()
  RH.convoy.start()
  RH.ctld.create()
  RH.csar.start()
  RH.livemap.start()
  RH.persistence.start()

  RH.persistence.save()
  RH.dcs.message("all", RH.config.campaignName .. " is live. F10 > CSAR > Report on duty to hear downed pilots. Chat: -lives, -farps, -mash", 30)
end

return RH
