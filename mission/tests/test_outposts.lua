local function setup()
  local w = T.fresh()
  w.zones = {
    { name = "CTD_OUTPOST_TAFTANAZ", point = { x = 0, y = 0 }, radius = 100 },
    { name = "CTD_AO_TAFTANAZ", point = { x = 3000, y = 0 }, radius = 2000 },
    { name = "CTD_REDHELI_ABU", point = { x = 50000, y = 0 }, radius = 300 },
  }
  for i = 1, 3 do w.statics["container" .. i] = { side = "red", point = { x = i, y = 0 }, alive = true } end
  CTD.outposts.start()
  return w
end

local function destroyAll(w)
  for i = 1, 3 do
    w.statics["container" .. i].alive = false
    CTD.events.dispatch({ id = "dead", initiatorName = "container" .. i })
  end
end

T.test("destroying all containers opens a yellow contested zone and launches a Havoc", function()
  local w = setup()
  local o = CTD.outposts.list[1]
  w.statics.container1.alive = false
  CTD.events.dispatch({ id = "dead", initiatorName = "container1" })
  T.eq(CTD.outposts.status(o), "intact")
  destroyAll(w)
  T.eq(CTD.outposts.status(o), "contested")
  T.eq(o.color, "yellow")
  T.ok(w.drawings["outpost-CTD_OUTPOST_TAFTANAZ"] ~= nil)
  local havocs = 0
  for _, g in pairs(w.groups) do if g.kind == "havoc" then havocs = havocs + 1 end end
  T.eq(havocs, 1)
end)

T.test("holding the zone with blue units captures the outpost after the hidden timer", function()
  local w = setup()
  destroyAll(w)
  w.addUnit("blue", { x = 500, y = 0 })
  w.advance(60)
  local o = CTD.outposts.list[1]
  T.eq(o.color, "blue")
  T.eq(CTD.outposts.status(o), "contested")
  w.advance(CTD.config.outpost.holdTimeMax + 60)
  T.eq(CTD.outposts.status(o), "captured")
  T.ok(CTD.outposts.areaCaptured(CTD.factories.areas[1] or { name = "CTD_AO_TAFTANAZ", point = { x = 3000, y = 0 } }))
  T.ok(w.anyMessage("captured"))
end)

T.test("red presence in the zone repairs the outpost", function()
  local w = setup()
  destroyAll(w)
  w.addUnit("red", { x = 500, y = 0 })
  w.advance(CTD.config.outpost.holdTimeMax + 120)
  local o = CTD.outposts.list[1]
  T.eq(CTD.outposts.status(o), "intact")
  T.ok(w.statics.container1.alive, "containers respawned")
  T.eq(w.drawings["outpost-CTD_OUTPOST_TAFTANAZ"], nil)
end)

T.test("mixed presence keeps the zone yellow and resets the timer", function()
  local w = setup()
  destroyAll(w)
  w.addUnit("blue", { x = 500, y = 0 })
  local red = w.addUnit("red", { x = -500, y = 0 })
  w.advance(CTD.config.outpost.holdTimeMax + 60)
  local o = CTD.outposts.list[1]
  T.eq(o.color, "yellow")
  T.eq(CTD.outposts.status(o), "contested")
  red.alive = false
  w.advance(60)
  T.eq(o.color, "blue")
end)

T.test("captured outposts stay captured after a restart", function()
  local w = setup()
  CTD.state.outposts.CTD_OUTPOST_TAFTANAZ.status = "captured"
  local saved = CTD.util.serialize(CTD.state)
  local w2 = T.fresh()
  w2.zones = w.zones
  for i = 1, 3 do w2.statics["container" .. i] = { side = "red", point = { x = i, y = 0 }, alive = true } end
  w2.files["save/campaign.lua"] = saved
  CTD.persistence.load()
  CTD.outposts.start()
  T.eq(CTD.outposts.status(CTD.outposts.list[1]), "captured")
  T.eq(w2.statics.container1.alive, false)
end)
