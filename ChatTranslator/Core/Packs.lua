-- Chat-Translator - Core/Packs.lua: loads the LoadOnDemand language packs (docs/SPEC-0.1.md 2.2).
--
-- Every language lives in its own addon folder ChatTranslator_<locale> whose TOC says
--   ## LoadOnDemand: 1
--   ## Dependencies: ChatTranslator
-- The client lists such an addon but does not load it at login; it loads when code calls
-- C_AddOns.LoadAddOn(name) (Era builds without C_AddOns: the global LoadAddOn). How Blizzard does the
-- same, in wow-ui-source-forever (build 1.60.1.70205):
--   * Blizzard_Calendar/Blizzard_Calendar.toc: "## LoadOnDemand: 1" with "## Dep: Blizzard_FrameXMLUtil";
--     Blizzard_Calendar_Bootstrap.lua loads it on first use through LoadAddOnWithErrorHandling.
--   * Blizzard_SharedXML/AddOnUtil.lua:3-11: "local loaded, reason = C_AddOns.LoadAddOn(name)"; when
--     not loaded, the reason is a key whose text is _G["ADDON_" .. reason] (MISSING, DISABLED,
--     DEP_DISABLED, INTERFACE_VERSION, ...), localised by the client.
--   * Blizzard_APIDocumentationGenerated/AddOnsDocumentation.lua: LoadAddOn(name) -> loaded, value;
--     ADDON_LOADED is a SynchronousEvent, so the pack's files have run when LoadAddOn returns;
--     IsAddOnLoaded(name) -> loadedOrLoading, loaded; GetAddOnInfo(name) -> name, title, notes,
--     loadable, reason, security; DoesAddOnExist(name).
-- A dependency must be loaded before the dependent addon; the core is loaded at login, so the pack's
-- "Dependencies: ChatTranslator" is always satisfied and only guarantees load order and that the
-- AddOns list disables the packs together with the core.
--
-- Rules: one attempt per language per session; never while InCombatLockdown() is true (the request is
-- queued and retried on PLAYER_REGEN_ENABLED); callers never ask from a secret path (the chat filter
-- checks IsSecret before anything else); a pack that cannot be loaded is reported once, in the user's
-- language, with Blizzard's own localised reason.
local _, ns = ...
local L = ns.L
local CT = ChatTranslator

local Packs = {}
CT.Packs = Packs

local state = {}           -- code -> "loaded" | reason string of the failed attempt
local queued = {}          -- code -> true while waiting for combat to end
Packs.state = state
Packs.why = {}             -- code -> what asked for the pack first ("login", "incoming", ...), for /ct dump

-- The languages of the last days come back at login (0.7.6). A /reload empties every pack, and a pack is never
-- loaded in a fight, so the first line in that language after a /reload could arrive in a fight with no pack to
-- read it. ChatTranslatorDB.recentPacks holds, per language, when a line in it was last shown translated
-- (time(), seconds); at login every language used in the last RECENT_DAYS days is loaded again with the user's
-- own pack, and older ones are forgotten.
Packs.RECENT_DAYS = 7

local function now()
  if type(time) == "function" then return time() end
  if type(GetServerTime) == "function" then return GetServerTime() end
  return nil
end

local function addonApi()
  local A = C_AddOns
  return (A and A.LoadAddOn) or LoadAddOn,
         (A and A.IsAddOnLoaded) or IsAddOnLoaded,
         (A and A.GetAddOnInfo) or GetAddOnInfo
end

local function inCombat()
  return InCombatLockdown and InCombatLockdown() and true or false
end

local function reasonText(reason)
  local text = reason and _G["ADDON_" .. tostring(reason)]
  if type(text) == "string" and text ~= "" then return text end
  return tostring(reason or "?")
end

local function langName(code)
  local info = CT.LANGS[code]
  return info and info.nativeName or code
end

local function report(code, reason)
  local name = CT.PackName(code) or code
  if reason == "EMPTY" then
    CT.Print(string.format(L["Chat-Translator: the %s language pack (%s) has no dictionary yet."], langName(code), name))
  else
    CT.Print(string.format(L["Chat-Translator: the %s language pack (%s) could not be loaded: %s. Enable it in the AddOns list."],
      langName(code), name, reasonText(reason)))
  end
end

-- The panel prints the same line when a dimmed (not installed) tile is clicked.
Packs.Report = report

-- What the client says about a pack, without loading it:
-- "loaded" | "loadable" | "none" (no pack exists for this code, e.g. "en") | a Blizzard reason key.
function Packs.Status(code)
  if CT.Data.IsComplete(code) then return "loaded" end
  local name = CT.PackName(code)
  if not name then return "none" end
  if state[code] and state[code] ~= "loaded" then return state[code] end
  local _, isLoaded, getInfo = addonApi()
  if isLoaded then
    local loadedOrLoading, loaded = isLoaded(name)
    if loaded or (loaded == nil and loadedOrLoading) then return "EMPTY" end
  end
  if getInfo then
    local ok, n, _, _, loadable, reason = pcall(getInfo, name)
    if not ok or not n then return "MISSING" end
    if loadable or reason == "DEMAND_LOADED" or reason == nil or reason == "" then return "loadable" end
    return reason
  end
  return "loadable"
end

local regenFrame
local function queue(code)
  queued[code] = true
  if not regenFrame and CreateFrame then
    regenFrame = CreateFrame("Frame")
    regenFrame:SetScript("OnEvent", function(self)
      self:UnregisterEvent("PLAYER_REGEN_ENABLED")
      local list = {}
      for c in pairs(queued) do list[#list + 1] = c end
      table.sort(list)
      for i = 1, #list do
        queued[list[i]] = nil
        Packs.Load(list[i])
      end
    end)
  end
  if regenFrame then regenFrame:RegisterEvent("PLAYER_REGEN_ENABLED") end
end

-- Load the pack for `code` now: true when its data is complete afterwards. One attempt per session;
-- in combat the request is queued and false is returned with "COMBAT".
function Packs.Load(code, why)
  if CT.Data.IsComplete(code) then return true end
  local name = CT.PackName(code)
  if not name then return false, "NONE" end
  if why and not Packs.why[code] then Packs.why[code] = why end
  if state[code] then return state[code] == "loaded", state[code] end
  if inCombat() then
    queue(code)
    return false, "COMBAT"
  end
  local load = addonApi()
  if not load then
    state[code] = "NO_LOADER"
    return false, "NO_LOADER"
  end
  local ok, loaded, reason = pcall(load, name)
  if not ok then loaded, reason = false, "LOAD_ERROR" end
  if loaded and CT.Data.IsComplete(code) then
    state[code] = "loaded"
    if CT.Pivot and CT.Pivot.OnPackLoaded then CT.Pivot.OnPackLoaded(code) end
    if CT.Options and CT.Options.OnPackLoaded then CT.Options.OnPackLoaded(code) end
    -- lines in this language that arrived in a fight before the pack could load get their translation now
    if CT.Incoming and CT.Incoming.OnPackLoaded then CT.Incoming.OnPackLoaded(code) end
    return true
  end
  if loaded then reason = "EMPTY" end
  state[code] = reason or "MISSING"
  report(code, state[code])
  if CT.Incoming and CT.Incoming.OnPackFailed then CT.Incoming.OnPackFailed(code) end
  return false, state[code]
end

-- The pack is wanted (login, a language change, an incoming line): same as Load, named for callers
-- that do not need the answer right away.
function Packs.Want(code, why)
  return Packs.Load(code, why)
end

-- Codes whose packs are loaded, sorted.
function Packs.Loaded()
  local out = {}
  for _, code in ipairs(CT.LANG_ORDER) do
    if CT.Data.IsComplete(code) then out[#out + 1] = code end
  end
  return out
end

-- Codes whose packs exist on disk and can be loaded (loaded ones included), sorted.
function Packs.Installed()
  local out = {}
  for _, code in ipairs(CT.LANG_ORDER) do
    local s = Packs.Status(code)
    if s == "loaded" or s == "loadable" then out[#out + 1] = code end
  end
  return out
end

-- A line in `code` was shown translated: the language counts as in use (see RECENT_DAYS).
function Packs.MarkUsed(code)
  local db = ChatTranslatorDB
  if type(db) ~= "table" or type(code) ~= "string" or code == "en" or not CT.LANGS[code] then return end
  local t = now()
  if not t then return end
  if type(db.recentPacks) ~= "table" then db.recentPacks = {} end
  db.recentPacks[code] = t
end

-- The languages in use (codes, sorted), after dropping the ones not used for RECENT_DAYS days.
function Packs.Recent()
  local db = ChatTranslatorDB
  local recent = type(db) == "table" and db.recentPacks
  local out = {}
  if type(recent) ~= "table" then return out end
  local t = now()
  for code, stamp in pairs(recent) do
    if code == "en" or not CT.LANGS[code] or type(stamp) ~= "number"
       or (t and t - stamp > Packs.RECENT_DAYS * 86400) then
      recent[code] = nil                       -- clearing a field while traversing is allowed (Lua 5.1 next)
    else
      out[#out + 1] = code
    end
  end
  table.sort(out)
  return out
end

-- Called by Core/Init.lua on PLAYER_LOGIN: the user's own pack, then the languages in use.
function Packs.OnLogin()
  local lang = ChatTranslatorDB and ChatTranslatorDB.lang
  if lang and lang ~= "en" and CT.LANGS[lang] then Packs.Want(lang, "login") end
  -- English reader and Raven pivot (non-en user) both need recent source packs (e.g. zhCN for CN->RU)
  for _, code in ipairs(Packs.Recent()) do Packs.Want(code, "recent") end
end

-- For tests and /ct dump.
function Packs.Queued()
  local out = {}
  for c in pairs(queued) do out[#out + 1] = c end
  table.sort(out)
  return out
end
