CTD_MIGRATE_TEST = true
local M = dofile("../tools/migrate/ctd_migrate.lua")

local function packer()
  CTD_INFLATE = dofile("src/ctd/inflate.lua")
  return dofile("src/ctd/miz.lua")
end

local function readFile(path)
  local f = assert(io.open(path, "rb"))
  local data = f:read("*a")
  f:close()
  return data
end

local function memoryFs(files, dirs)
  local fs = { files = files, dirs = dirs }
  function fs.attr(path)
    if dirs[path] then return { mode = "directory" } end
    local f = files[path]
    if f then return { mode = "file", modification = f.time or 0 } end
    return nil
  end
  function fs.list(dir)
    local names = {}
    for path in pairs(files) do
      local name = path:sub(#dir + 2)
      if path:sub(1, #dir + 1) == dir .. "\\" and not name:find("\\", 1, true) then names[#names + 1] = name end
    end
    table.sort(names)
    return names
  end
  function fs.mkdir(path) dirs[path] = true end
  function fs.read(path) return files[path] and files[path].data end
  function fs.write(path, data) files[path] = { data = data, time = 99 } return true end
  function fs.remove(path) files[path] = nil end
  return fs
end

T.test("names move to CTD without touching words that only contain RH_", function()
  local text = '{ name = "RH_TPL_BLUE_SUPPLY", zone = "RH_FARP_Bassel", alias = "RH Pilot 3", other = "NORTH_GATE", ns = RH.state, path = [[Missions\\Rotorheads\\rh_loader.lua]], save = "rotorheads" }'
  local out = M.convertText(text)
  T.eq(out, '{ name = "CTD_TPL_BLUE_SUPPLY", zone = "CTD_FARP_Bassel", alias = "CTD Pilot 3", other = "NORTH_GATE", ns = CTD.state, path = [[Missions\\Thunderdome\\ctd_loader.lua]], save = "thunderdome" }')
end)

T.test("an empty mission title becomes the public title, a set one is kept", function()
  T.eq(M.setTitle('["DictKey_sortie_5"] = "",', M.title), '["DictKey_sortie_5"] = "Chuck\'s Thunderdome | Syria",')
  T.eq(M.setTitle('["DictKey_sortie_5"] = "My War",', M.title), '["DictKey_sortie_5"] = "My War",')
end)

T.test("the save folder and the newest campaign file are converted, old files stay", function()
  local p = packer()
  local root = "C:\\Saved\\"
  local files = {
    [root .. "rotorheads\\campaign.lua"] = { data = '{ farps = { RH_FARP_Bassel = { name = "RH_FARP_Bassel" } } }' },
    [root .. "rotorheads\\world.lua"] = { data = '{ groups = { "RH_TPL_BLUE_SUPPLY#001" } }' },
    [root .. "rotorheads\\world.lua.tmp"] = { data = "partial" },
    [root .. "Missions\\RH Campaign A.miz"] = { data = readFile("CTD_Syria_Start.miz"), time = 10 },
    [root .. "Missions\\RH Campaign B.miz"] = { data = readFile("CTD_Syria_Start.miz"), time = 20 },
  }
  local fs = memoryFs(files, { [root .. "rotorheads"] = true })
  local report, ok = M.run(root, p, fs)
  T.ok(ok, table.concat(report, " | "))
  T.eq(files[root .. "thunderdome\\campaign.lua"].data, '{ farps = { CTD_FARP_Bassel = { name = "CTD_FARP_Bassel" } } }')
  T.eq(files[root .. "thunderdome\\world.lua"].data, '{ groups = { "CTD_TPL_BLUE_SUPPLY#001" } }')
  T.ok(files[root .. "thunderdome\\world.lua.tmp"] == nil, "a partial .tmp file is not copied")
  T.ok(files[root .. "rotorheads\\campaign.lua"] ~= nil, "the old save stays as a backup")
  local converted = files[root .. "Missions\\CTD Syria A.miz"]
  T.ok(converted, "the newest slot is written as CTD Syria A.miz")
  T.ok(files[root .. "Missions\\CTD Syria B.miz"] == nil, "only one campaign file is written")
end)

T.test("a converted campaign file loads from the new folder and has no old names", function()
  local p = packer()
  local out = assert(M.convertMiz(p, readFile("CTD_Syria_Start.miz")))
  local text
  assert(p.rewriteBytes(out, M.wantsEntry, function(name, t)
    if name == "mission" then text = t end
    return nil
  end))
  T.ok(text:find("Missions\\\\Thunderdome\\\\ctd_loader.lua", 1, true) ~= nil, "loader path")
  T.ok(not text:find("Rotorheads", 1, true), "no old folder name")
  T.ok(not text:find('"RH_', 1, true), "no RH_ names")
  T.ok(text:find('"CTD_TPL_BLUE_HMMWV_TOW"', 1, true) ~= nil, "templates renamed")
end)

T.test("nothing is overwritten when the new files already exist", function()
  local p = packer()
  local root = "C:\\Saved\\"
  local files = {
    [root .. "rotorheads\\campaign.lua"] = { data = "old" },
    [root .. "thunderdome\\campaign.lua"] = { data = "new" },
    [root .. "Missions\\RH Campaign A.miz"] = { data = "old miz", time = 10 },
    [root .. "Missions\\CTD Syria B.miz"] = { data = "new miz", time = 20 },
  }
  local fs = memoryFs(files, { [root .. "rotorheads"] = true, [root .. "thunderdome"] = true })
  local _, ok = M.run(root, p, fs)
  T.ok(ok)
  T.eq(files[root .. "thunderdome\\campaign.lua"].data, "new")
  T.ok(files[root .. "Missions\\CTD Syria A.miz"] == nil, "an existing new campaign wins")
end)
