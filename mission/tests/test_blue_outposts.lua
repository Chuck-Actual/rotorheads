local function hub()
  local w = T.fresh()
  CTD.logistics.register("LC Bassel", { x = 0, y = 0 }, { lc = true, airbase = "Bassel" })
  return w
end

local function edgeMile()
  return CTD.logistics.blueOutpostEdge()
end

local function reasons()
  return CTD.logistics.blueOutpostReasons()
end

T.test("the blue line is the square, and the corner is inside it", function()
  local w = hub()
  local edge, mile = edgeMile()
  T.eq(edge, 6437.376)
  T.eq(edge * 2, 12874.752)
  local corner = { x = edge, y = edge }
  T.ok(CTD.util.distance({ x = 0, y = 0 }, corner) > edge, "a circle of the half-edge misses the corner")
  local name = CTD.logistics.buildBlueOutpost(corner, "Viper")
  T.eq(name, "Blue Outpost 01")
  T.ok(CTD.logistics.inBlueZone(corner))
  local drawing = w.drawings["blueoutpost-" .. name]
  T.eq(drawing.kind, "rect")
  T.eq(drawing.edge, edge)
  T.eq(drawing.text, name)
  T.eq(drawing.radius, nil)
  T.eq(w.drawings["blueoutpost-hub-LC Bassel"].kind, "rect")
  T.eq(w.drawings["blueoutpost-hub-LC Bassel"].edge, edge)
  T.eq(w.outpostsSpawned[1], name)
  T.eq(CTD.state.blueOutposts[name].radius, nil)
  local onEdge = CTD.logistics.buildBlueOutpost({ x = -edge, y = 0 }, "Viper")
  T.eq(onEdge, "Blue Outpost 02")
  local outsidePoint = { x = 0, y = -(edge + 10) }
  local outside, why = CTD.logistics.buildBlueOutpost(outsidePoint, "Viper")
  T.eq(outside, nil)
  T.eq(why, reasons().outside)
  T.ok(not CTD.logistics.inBlueZone(outsidePoint))
  T.ok(mile > 0)
end)

T.test("a new outpost has to be at least 1 mile from the hub and from other outposts", function()
  hub()
  local _, mile = edgeMile()
  local tooClose, why = CTD.logistics.buildBlueOutpost({ x = mile - 1, y = 0 }, "Viper")
  T.eq(tooClose, nil)
  T.eq(why, reasons().close)
  local name = CTD.logistics.buildBlueOutpost({ x = mile, y = 0 }, "Viper")
  T.eq(name, "Blue Outpost 01")
  local near, nearWhy = CTD.logistics.buildBlueOutpost({ x = mile + mile - 1, y = 0 }, "Viper")
  T.eq(near, nil)
  T.eq(nearWhy, reasons().close)
  local nextName = CTD.logistics.buildBlueOutpost({ x = mile + mile, y = 0 }, "Viper")
  T.eq(nextName, "Blue Outpost 02")
end)

T.test("the sixth outpost in one area is refused and another hub can start its own line", function()
  hub()
  local _, mile = edgeMile()
  local spots = {
    { x = mile, y = 0 },
    { x = mile * 2, y = 0 },
    { x = mile * 3, y = 0 },
    { x = 0, y = mile },
    { x = 0, y = mile * 2 },
  }
  for i, spot in ipairs(spots) do
    T.eq(CTD.logistics.buildBlueOutpost(spot, "Viper"), string.format("Blue Outpost %02d", i))
  end
  local sixth, why = CTD.logistics.buildBlueOutpost({ x = mile, y = mile * 2 }, "Viper")
  T.eq(sixth, nil)
  T.eq(why, reasons().limit)
  T.eq(CTD.util.count(CTD.state.blueOutposts), 5)
  CTD.logistics.register("LC Aleppo", { x = 80000, y = 0 }, { lc = true, airbase = "Aleppo" })
  local other = CTD.logistics.buildBlueOutpost({ x = 80000 + mile, y = 0 }, "Viper")
  T.eq(other, "Blue Outpost 06")
end)

T.test("a point that would join two full areas is refused", function()
  hub()
  CTD.logistics.register("LC East", { x = 10000, y = 0 }, { lc = true })
  local _, mile = edgeMile()
  local west = { { x = mile, y = 0 }, { x = mile, y = 1700 }, { x = mile, y = -1700 } }
  local east = { { x = 8200, y = 0 }, { x = 8200, y = 1700 }, { x = 8200, y = -1700 } }
  for _, spot in ipairs(west) do T.ok(CTD.logistics.buildBlueOutpost(spot, "Viper")) end
  for _, spot in ipairs(east) do T.ok(CTD.logistics.buildBlueOutpost(spot, "Viper")) end
  local still = CTD.logistics.buildBlueOutpost({ x = 1700, y = 4000 }, "Viper")
  T.ok(still)
  local merged, why = CTD.logistics.buildBlueOutpost({ x = 5000, y = 0 }, "Viper")
  T.eq(merged, nil)
  T.eq(why, reasons().limit)
end)

T.test("the rear tent packs into 1 crate and the tent holding the line does not", function()
  local w = hub()
  dofile("src/ctd/ctld.lua")
  local edge = edgeMile()
  local inner = CTD.logistics.buildBlueOutpost({ x = 6000, y = 0 }, "Viper")
  local rear = CTD.logistics.buildBlueOutpost({ x = 6000 + edge, y = 0 }, "Viper")
  T.eq(inner, "Blue Outpost 01")
  T.eq(rear, "Blue Outpost 02")
  T.ok(6000 + edge > edge, "the rear tent is outside the hub square")
  local allowed, why = CTD.logistics.canPackBlueOutpost(inner)
  T.eq(allowed, false)
  T.eq(why, reasons().pack)
  T.ok(CTD.logistics.canPackBlueOutpost(rear))

  CTD.state.farps["CTD_FARP_ALPHA"] = { name = "CTD_FARP_ALPHA", x = 40000, y = 0, crates = 2 }
  local calls = {}
  local replies = {}
  local cargo = { Name = "OUTPOST", GetName = function() return "OUTPOST" end, GetCratesNeeded = function() return 1 end }
  local inst = {
    Cargo_Crates = { cargo },
    _GetCrates = function(_, _, _, got, number, drop, pack, quiet)
      calls[#calls + 1] = { number = number, drop = drop, pack = pack, quiet = quiet, cargo = got }
      return true
    end,
    _SendMessage = function(_, text) replies[#replies + 1] = text end,
  }
  CTD.ctld.instance = inst
  local unit = { GetVec2 = function() return { x = 6040, y = 0 } end }
  local packed, found = CTD.ctld.packOutpostNearby(inst, {}, unit, true)
  T.eq(packed, false)
  T.eq(found, true)
  T.eq(#calls, 0)
  T.eq(replies[#replies], reasons().pack)
  T.ok(CTD.state.blueOutposts[inner])
  T.eq(w.statics[inner].alive, true)

  unit = { GetVec2 = function() return { x = 6000 + edge + 30, y = 0 } end }
  packed, found = CTD.ctld.packOutpostNearby(inst, {}, unit, true)
  T.eq(packed, true)
  T.eq(found, true)
  T.eq(calls[1].number, 1)
  T.eq(calls[1].pack, true)
  T.eq(calls[1].drop, false)
  T.eq(calls[1].cargo, cargo)
  T.ok(replies[#replies]:find("1 outpost crate"))
  T.eq(CTD.state.blueOutposts[rear], nil)
  T.eq(w.statics[rear].alive, false)
  T.eq(w.drawings["blueoutpost-" .. rear], nil)
  T.eq(CTD.state.farps["CTD_FARP_ALPHA"].crates, 2, "packing does not take FARP crates")
  T.ok(CTD.logistics.packBlueOutpost(inner))
  T.eq(CTD.state.blueOutposts[inner], nil)
end)

T.test("CTLD tells the pilot the reason instead of nil", function()
  hub()
  dofile("src/ctd/ctld.lua")
  local replies = {}
  local inst = { _SendMessage = function(_, text) replies[#replies + 1] = text end }
  CTD.ctld.instance = inst
  CTD.ctld.installHooks(inst)
  local vehicle = {
    destroyed = false,
    GetName = function() return "CTD_TPL_BLUE_OUTPOST_KIT#001" end,
    GetVec2 = function() return { x = 100, y = 0 } end,
    Destroy = function(self) self.destroyed = true end,
  }
  inst:OnAfterCratesBuild(nil, nil, nil, {}, { GetPlayerName = function() return "Viper" end }, vehicle)
  T.eq(vehicle.destroyed, false)
  T.ok(replies[#replies]:find("Too close", 1, true))
  T.ok(not replies[#replies]:find("nil", 1, true))
  local edge = edgeMile()
  vehicle.GetVec2 = function() return { x = edge + 20, y = 0 } end
  inst:OnAfterCratesBuild(nil, nil, nil, {}, { GetPlayerName = function() return "Viper" end }, vehicle)
  T.ok(replies[#replies]:find("Outside the blue line.", 1, true))
end)

T.test("outpost crates come from a logistics center or a FARP tent that has the crates", function()
  hub()
  dofile("src/ctd/ctld.lua")
  local farp = CTD.logistics.register("CTD_FARP_ALPHA", { x = 20000, y = 0 })
  farp.crates = 1
  local lc = CTD.state.farps["LC Bassel"]
  local replies = {}
  local inst = { _SendMessage = function(_, text) replies[#replies + 1] = text end }
  CTD.ctld.instance = inst
  CTD.ctld.installHooks(inst)
  local cargo = { GetName = function() return "OUTPOST" end, GetCratesNeeded = function() return 1 end }
  local function at(x)
    return { GetVec2 = function() return { x = x, y = 0 } end }
  end
  T.eq(CTD.config.kits.outpost.crates, 1)
  T.eq(inst:CanGetCrates({}, at(0), cargo, 1), true)
  T.eq(lc.crates, -1, "a logistics center does not spend crates")
  T.eq(inst:CanGetCrates({}, at(400), cargo, 1), true, "the logistics apron is 500 m")
  T.eq(inst:CanGetCrates({}, at(20000), cargo, 1), true)
  T.eq(farp.crates, 0)
  farp.crates = 0
  T.eq(inst:CanGetCrates({}, at(20000), cargo, 1), false)
  T.eq(farp.crates, 0)
  T.ok(replies[#replies]:find("0 crates left", 1, true))
  T.eq(inst:CanGetCrates({}, at(20180), cargo, 1), false, "past the 150 m tent circle")
  T.eq(replies[#replies], reasons().crates)
  local stock = farp.crates
  T.eq(inst:CanGetCrates({}, at(90000), cargo, 1, false, true), true, "placing packed crates does not draw stock")
  T.eq(farp.crates, stock)
  T.eq(inst:CanGetCrates({}, at(90000), cargo, 1), false)
  T.eq(replies[#replies], reasons().crates)
end)

T.test("a saved outpost comes back on the next launch with its square", function()
  local w = hub()
  local edge = edgeMile()
  CTD.state.blueOutposts["Blue Outpost 01"] = { x = 2000, y = 0, radius = 5000 }
  CTD.state.world = {
    objects = { { name = "Blue Outpost 01", x = 2000, y = 0 }, { name = "Humvee", x = 10, y = 10 } },
    baseline = { ["Blue Outpost 01"] = true },
  }
  w.statics["Blue Outpost 01"] = {
    alive = true, typeName = "Tent04", point = { x = 2000, y = 0 }, side = "blue",
  }
  CTD.logistics.start()
  T.eq(w.outpostsSpawned[1], "Blue Outpost 01")
  T.eq(w.statics["Blue Outpost 01"].alive, true)
  T.eq(#CTD.state.world.objects, 1)
  T.eq(CTD.state.world.objects[1].name, "Humvee")
  T.eq(CTD.state.world.baseline["Blue Outpost 01"], nil)
  T.ok(CTD.world.excluded("Blue Outpost 01"))
  T.ok(not CTD.world.excluded("CTD_FARP_Bassel Tent"))
  local drawing = w.drawings["blueoutpost-Blue Outpost 01"]
  T.eq(drawing.kind, "rect")
  T.eq(drawing.edge, edge)
  T.ok(CTD.logistics.inBlueZone({ x = 2000 + edge, y = edge }))
  T.ok(not CTD.logistics.inBlueZone({ x = 2000 + edge + 5, y = edge }))
end)

T.test("drawRect uses rectToAll from one corner to the opposite corner", function()
  T.fresh()
  local calls = {}
  trigger = { action = {
    rectToAll = function(side, id, startPoint, endPoint, color, fill, lineType, readOnly, message)
      calls[#calls + 1] = {
        side = side, id = id, startPoint = startPoint, endPoint = endPoint,
        lineType = lineType, readOnly = readOnly, message = message,
      }
    end,
    textToAll = function() end,
    removeMark = function() end,
  } }
  land = { getHeight = function() return 0 end }
  world = { event = {
    S_EVENT_BIRTH = 1, S_EVENT_DEAD = 2, S_EVENT_UNIT_LOST = 3, S_EVENT_PILOT_DEAD = 4,
    S_EVENT_EJECTION = 5, S_EVENT_CRASH = 6, S_EVENT_PLAYER_LEAVE_UNIT = 7, S_EVENT_KILL = 8,
    S_EVENT_SHOT = 9, S_EVENT_LAND = 10, S_EVENT_MARK_ADDED = 11, S_EVENT_MARK_CHANGE = 12,
    S_EVENT_MARK_REMOVED = 13,
  } }
  local saved = CTD.dcs
  dofile("src/ctd/dcs.lua")
  local edge = 6437.376
  CTD.dcs.drawRect("blueoutpost-hub-LC", "blue", { x = -edge, y = -edge }, { x = edge, y = edge },
    { 0, 0.4, 1, 1 }, { 0, 0.4, 1, 0.08 }, "LC Bassel")
  T.eq(#calls, 1)
  T.eq(calls[1].side, 2)
  T.eq(calls[1].lineType, 1)
  T.eq(calls[1].readOnly, true)
  T.eq(calls[1].message, "")
  T.eq(calls[1].startPoint.x, -edge)
  T.eq(calls[1].startPoint.z, -edge)
  T.eq(calls[1].endPoint.x, edge)
  T.eq(calls[1].endPoint.z, edge)
  CTD.dcs = saved
  trigger, land, world = nil, nil, nil
end)
