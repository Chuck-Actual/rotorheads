-- One-time move of an existing war to the Chuck's Thunderdome names. install.ps1 -Migrate copies this
-- file into Saved Games\<DCS>\Scripts\Hooks. DCS runs it when the game starts, before any mission loads.
-- It reads the old save folder and the old mission files and writes converted copies under the new
-- names. The old files are left in place as a backup. On success it deletes itself from Hooks.

local M = {}

M.title = "Chuck's Thunderdome | Syria"
M.oldSave, M.newSave = "rotorheads", "thunderdome"
M.oldStart, M.newStart = "RH Manual.miz", "CTD Syria Start.miz"
M.oldSlots = { "RH Campaign A.miz", "RH Campaign B.miz" }
M.newSlots = { "CTD Syria A.miz", "CTD Syria B.miz" }
M.mizTextEntries = { mission = true, warehouses = true }

-- Same names the code now uses: the RH_ editor prefix, the RH Lua namespace and aliases, and the old folder and file names.
function M.convertText(text)
  text = text:gsub("Rotorheads", "Thunderdome")
  text = text:gsub("rotorheads", "thunderdome")
  text = text:gsub("rh_loader%.lua", "ctd_loader.lua")
  text = text:gsub("%f[%w_]RH_", "CTD_")
  text = text:gsub("%f[%w_]RH%f[^%w_]", "CTD")
  return text
end

function M.setTitle(dictionary, title)
  return (dictionary:gsub('(%["DictKey_sortie_%d+"%]%s*=%s*)""', function(key) return key .. string.format("%q", title) end))
end

function M.wantsEntry(name)
  return M.mizTextEntries[name] == true or name:match("^l10n/[^/]+/dictionary$") ~= nil
    or name:match("^l10n/[^/]+/mapResource$") ~= nil
end

function M.editEntry(name, text)
  local out = M.convertText(text)
  if name:match("/dictionary$") then out = M.setTitle(out, M.title) end
  return out
end

function M.convertMiz(packer, bytes)
  return packer.rewriteBytes(bytes, M.wantsEntry, M.editEntry)
end

local function defaultFs()
  local fs = {}
  function fs.attr(path) return lfs.attributes(path) end
  function fs.list(dir)
    local names = {}
    for name in lfs.dir(dir) do
      if name ~= "." and name ~= ".." then names[#names + 1] = name end
    end
    return names
  end
  function fs.mkdir(path) return lfs.mkdir(path) end
  function fs.read(path)
    local f = io.open(path, "rb")
    if not f then return nil end
    local data = f:read("*a")
    f:close()
    return data
  end
  function fs.write(path, data)
    local f = io.open(path, "wb")
    if not f then return false end
    f:write(data)
    f:close()
    return true
  end
  function fs.remove(path) return os.remove(path) end
  return fs
end

-- root is the Saved Games\<DCS>\ folder with a trailing slash. Returns the report lines and whether every step worked.
function M.run(root, packer, fs)
  fs = fs or defaultFs()
  local report, ok = {}, true
  local function note(line) report[#report + 1] = line end
  local function fail(line) ok = false; note("FAILED: " .. line) end
  local function isDir(path) local a = fs.attr(path); return a and a.mode == "directory" end
  local function isFile(path) local a = fs.attr(path); return a and a.mode == "file" end

  local oldSave, newSave = root .. M.oldSave, root .. M.newSave
  if isDir(newSave) then
    note("Save folder " .. newSave .. " already exists. Left it as it is.")
  elseif isDir(oldSave) then
    fs.mkdir(newSave)
    for _, name in ipairs(fs.list(oldSave)) do
      local from = oldSave .. "\\" .. name
      if isFile(from) and not name:match("%.tmp$") then
        local data = fs.read(from)
        if not data then
          fail("could not read " .. from)
        elseif fs.write(newSave .. "\\" .. name, M.convertText(data)) then
          note("Converted save file " .. name)
        else
          fail("could not write " .. newSave .. "\\" .. name)
        end
      end
    end
  else
    note("No old save folder at " .. oldSave .. ". The war starts fresh.")
  end

  local missions = root .. "Missions\\"
  local function convertFile(from, to)
    local bytes = fs.read(from)
    if not bytes then return fail("could not read " .. from) end
    local out, err = M.convertMiz(packer, bytes)
    if not out then return fail(from .. ": " .. tostring(err)) end
    if not fs.write(to, out) then return fail("could not write " .. to) end
    note("Wrote " .. to .. " from " .. from)
  end

  if isFile(missions .. M.newSlots[1]) or isFile(missions .. M.newSlots[2]) then
    note("A campaign file under the new name already exists. Old campaign files were not converted.")
  else
    local newest, newestTime
    for _, name in ipairs(M.oldSlots) do
      local a = fs.attr(missions .. name)
      if a and a.mode == "file" and (not newestTime or (a.modification or 0) > newestTime) then
        newest, newestTime = name, a.modification or 0
      end
    end
    if newest then
      convertFile(missions .. newest, missions .. M.newSlots[1])
    else
      note("No old campaign file found in " .. missions .. ".")
    end
  end

  if isFile(missions .. M.newStart) then
    note(M.newStart .. " already exists. Left it as it is.")
  elseif isFile(missions .. M.oldStart) then
    convertFile(missions .. M.oldStart, missions .. M.newStart)
  end

  return report, ok
end

local function hookMain()
  local root = lfs.writedir()
  if not root:match("[/\\]$") then root = root .. "\\" end
  local hooks = root .. "Scripts\\Hooks\\"
  local function log(line) if net and net.log then net.log("[CTD migrate] " .. line) end end

  local okI, inflate = pcall(dofile, hooks .. "inflate.lua")
  local okM, packer = pcall(dofile, hooks .. "ctd_miz.lua")
  if not okI or not okM or type(packer) ~= "table" or not packer.rewriteBytes then
    log("ctd_miz.lua or inflate.lua is missing or out of date. Run install.ps1 again. Nothing was converted.")
    return
  end
  if packer.use then packer.use(inflate) end

  local okRun, report, allOk = pcall(M.run, root, packer)
  if not okRun then
    report, allOk = { "FAILED: " .. tostring(report) }, false
  end
  for _, line in ipairs(report) do log(line) end
  local f = io.open(root .. M.newSave .. "\\migration.txt", "wb") or io.open(root .. "migration.txt", "wb")
  if f then
    f:write(os.date("%Y-%m-%d %H:%M:%S") .. "\r\n" .. table.concat(report, "\r\n") .. "\r\n")
    f:close()
  end
  if allOk then
    os.remove(hooks .. "ctd_migrate.lua")
    log("done, removed ctd_migrate.lua from Hooks")
  else
    log("not finished. ctd_migrate.lua stays in Hooks and runs again on the next DCS start.")
  end
end

if lfs and lfs.writedir and io and os and not CTD_MIGRATE_TEST then
  local ok, err = pcall(hookMain)
  if not ok and net and net.log then net.log("[CTD migrate] error: " .. tostring(err)) end
end

return M
