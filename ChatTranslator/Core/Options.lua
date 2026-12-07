-- Chat-Translator - Core/Options.lua: saved variables, shared constants, the secret-value guard and the
-- slash commands (docs/SPEC.md 6.2, 6.3, 7.1, 7.2; docs/SPEC-0.1.md 7). Loaded before Packs, Incoming,
-- Outgoing, Indicator and Both; defines functions and constants only, nothing runs until Init.lua
-- calls OnLogin().
local _, ns = ...
local L = ns.L
local CT = ChatTranslator

CT.Options = {}
local Options = CT.Options

-------------------------------------------------------------------------------
-- Shared constants (SPEC 6.3, 7.4)
-------------------------------------------------------------------------------

-- Gloss line prefix: three ASCII spaces, ">", space. ASCII because U+00BB showed as a box in front of
-- lines with Chinese in the game (6 Oct 2026; SPEC 6.3).
CT.GLOSS_PREFIX = "   > "
-- The head of a translated line in green (0.7.5): "   > RU: " for a line from another language, "   > PL: " for
-- English chat shown in the reader's language (0.8.2: every translated line names a language). The green is the chat box indicator's; the |r returns to the line's colour.
CT.GLOSS_HEAD_HEX = "|cff66ff66"
CT.GLOSS_ICON = "|TInterface\\AddOns\\ChatTranslator\\Media\\logo:0|t"   -- the logo, as high as the text (0.7.8)
-- `who` (0.7.6): a translation that arrives later than its line (it waited for its pack, Core/Incoming.lua) names
-- the sender, "   > FR (Daliranas): ", because it lands further down than the line it belongs to.
function CT.GlossHead(code, who)
  local mark = ""
  local named = type(who) == "string" and who ~= ""
  if code and code ~= "" then
    mark = " " .. code .. (named and (" (" .. who .. ")") or "") .. ":"
  elseif named then
    mark = " (" .. who .. "):"            -- an English line that waited for the reader's own pack (0.7.9)
  end
  return "   " .. CT.GLOSS_ICON .. " " .. CT.GLOSS_HEAD_HEX .. ">" .. mark .. "|r "
end
CT.GLOSS_COLOR = { r = 0.96, g = 0.97, b = 1.0 }
CT.GLOSS_HEX = "|cfff5f7ff"      -- fallback for the translated line when the channel has no colour
CT.DIM_HEX = "|cff9e9eb8"        -- the original line: dim, so the translated line is the one that stands out
-- Colour of Chat-Translator's own chat output (slash command replies). Brighter than the gloss colour
-- so the help table is readable.
CT.PRINT_COLOR = { r = 0.78, g = 0.82, b = 1.0 }

-- Chat types that Incoming glosses, in the order /ct channels lists them.
CT.CHANNEL_KEYS = { "SAY", "YELL", "PARTY", "RAID", "INSTANCE_CHAT", "WHISPER", "CHANNEL", "GUILD", "OFFICER" }
-- Slash word -> ChatTranslatorDB.channels key.
CT.CHANNEL_WORDS = {
  say = "SAY", yell = "YELL", party = "PARTY", raid = "RAID", instance = "INSTANCE_CHAT",
  whisper = "WHISPER", channel = "CHANNEL", guild = "GUILD", officer = "OFFICER",
}

-------------------------------------------------------------------------------
-- Secret values (SPEC 6.2): chat text is secret under chat messaging lockdown. Stay silent.
-------------------------------------------------------------------------------

function CT.IsSecret(...)
  if not issecretvalue then return false end
  for i = 1, select("#", ...) do
    if issecretvalue((select(i, ...))) then return true end
  end
  return false
end

-------------------------------------------------------------------------------
-- Output helpers
-------------------------------------------------------------------------------

function CT.Print(text)
  local frame = DEFAULT_CHAT_FRAME
  if frame and frame.AddMessage then
    local c = CT.PRINT_COLOR
    frame:AddMessage(text, c.r, c.g, c.b)
  end
end

local function Printf(key, ...)
  local s = L[key]
  if select("#", ...) > 0 then s = string.format(s, ...) end
  CT.Print(s)
end

-- Ring of recently unknown words (Incoming writes, /ct dump reads).
CT.recentUnknown = {}
local RECENT_MAX = 20

function CT.RememberUnknown(list)
  if type(list) ~= "table" then return end
  local ring = CT.recentUnknown
  for i = 1, #list do
    local w = list[i]
    if type(w) == "string" and w ~= "" then
      ring[#ring + 1] = w
      if #ring > RECENT_MAX then table.remove(ring, 1) end
    end
  end
end

-------------------------------------------------------------------------------
-- SavedVariables. WoW: Forever's beta does not read SavedVariables at login (a client bug), so every
-- default below has to be right on its own: the language comes from the game client, sending in
-- English is on, the original is not appended.
-------------------------------------------------------------------------------

Options.DEFAULTS = {
  version = 2,
  enabled = true,      -- the master switch (0.3): off = nothing translated, no lines, the tag reads OFF
  lang = nil,          -- the effective language; from GetLocale() unless langSet
  langSet = false,     -- true while /ct lang <code> overrides the client language (/ct lang auto clears it)
  out = true,          -- Enter sends what you type in English (does nothing while lang is "en")
  way = "to_en",       -- with out (0.7.8): "to_en" your language is sent in English, "from_en" English is sent in
                       -- lang, "auto" both ways by what is typed (the chat box indicator's DE>EN, EN>DE, AUTO)
  inbound = true,
  original = false,    -- opt-in: append your original text to the English line when it fits
  split = true,        -- a long English line: part 1 is sent, the rest goes back into the chat box (beta test 6 Oct 2026)
  both = true,         -- the original travels as a hidden addon message to other Chat-Translator users
  indicator = true,
  render = "line",
  channels = {
    SAY = true, YELL = true, PARTY = true, RAID = true, INSTANCE_CHAT = true,
    WHISPER = true, CHANNEL = true, GUILD = true, OFFICER = true,
  },
  -- an English reader: the languages whose chat gets a line underneath; one the reader can read is
  -- switched off, and its lines are left as they are (its pack is not even loaded for them)
  sources = {
    de = true, es = true, fr = true, it = true, ko = true, pl = true, pt = true, ru = true, zhCN = true, zhTW = true,
  },
}

function Options.LocaleToLang(locale)
  return CT.LocaleToLang(locale)
end

-- The client's language code (GetLocale() mapped; "en" for English and anything unknown).
function Options.ClientLang()
  return CT.LocaleToLang(GetLocale and GetLocale() or "enUS")
end

local function HasData(lang)
  return CT.Data.IsComplete(lang) and true or false
end
CT.HasData = HasData

-- The language's own name for messages ("Русский").
local function LangName(lang)
  local info = CT.LANGS[lang or ""]
  if info then return info.nativeName end
  if lang == "en" then return "English" end
  return tostring(lang)
end
CT.LangName = LangName

function Options.ApplyDefaults()
  if type(ChatTranslatorDB) ~= "table" then ChatTranslatorDB = {} end
  local db = ChatTranslatorDB
  for k, v in pairs(Options.DEFAULTS) do
    if type(v) == "table" then
      if type(db[k]) ~= "table" then db[k] = {} end
      for ck, cv in pairs(v) do
        if db[k][ck] == nil then db[k][ck] = cv end
      end
    elseif db[k] == nil and v ~= nil then
      db[k] = v
    end
  end
  local code = db.langSet and CT.CanonicalCode(db.lang) or nil
  if code then
    db.lang = code
  else
    db.langSet = false
    db.lang = Options.ClientLang()
  end
  if db.render ~= "line" and db.render ~= "inline" then db.render = "line" end
  db.version = 2
  ns.SetUILanguage(db.lang)
  return db
end

-- /ct reset: restore defaults, keep the language and whether it was chosen by hand.
function Options.Reset()
  local db = ChatTranslatorDB
  local lang, langSet, dump, recent = db.lang, db.langSet, db.dump, db.recentPacks
  for k in pairs(db) do db[k] = nil end
  db.lang = lang
  db.langSet = langSet
  db.dump = dump
  db.recentPacks = recent          -- not a setting: which languages were in use (Core/Packs.lua)
  Options.ApplyDefaults()
  Options.Changed()
end

-- A setting changed (slash command, panel, minimap, key binding): everything that draws state redraws.
function Options.Changed()
  if CT.Indicator and CT.Indicator.Update then CT.Indicator.Update() end
  if CT.Minimap and CT.Minimap.Refresh then CT.Minimap.Refresh() end
  if CT.Panel and CT.Panel.Refresh then CT.Panel.Refresh() end
end

-- After a language change or a pack load: UI language, then everything that draws state.
local function Refresh()
  ns.SetUILanguage(ChatTranslatorDB.lang)
  Options.Changed()
end

-- The master switch (0.3). Off: Outgoing.Transform returns nil (the text goes out as typed, no notice),
-- Incoming adds no line, the chat box tag reads a grey OFF (0.7.15: a click on it turns the addon on again), the
-- minimap icon is desaturated. Nothing else is lost.
function Options.IsEnabled()
  return ChatTranslatorDB ~= nil and ChatTranslatorDB.enabled ~= false
end

function Options.SetEnabled(on)
  ChatTranslatorDB.enabled = on and true or false
  -- one literal per Printf, so Tests/harness.py ui_keys finds both keys
  if ChatTranslatorDB.enabled then Printf("Chat-Translator is on") else Printf("Chat-Translator is off") end
  Options.Changed()
end

-- code is a canonical code ("ru", "zhCN", "en") or "auto" (back to the client's language).
function Options.SetLang(code)
  local db = ChatTranslatorDB
  if code == "auto" then
    db.langSet = false
    db.lang = Options.ClientLang()
  else
    db.langSet = true
    db.lang = code
  end
  if db.lang ~= "en" and CT.Packs then CT.Packs.Want(db.lang, "lang") end
  Refresh()
  -- the chat box indicator blinks (now, or the next time the chat box opens) so the new code is seen (0.3.1)
  if CT.Indicator and CT.Indicator.Flash then CT.Indicator.Flash() end
  return db.lang
end

-- Core/Packs.lua calls this after a pack loaded: its UI strings may now exist.
function Options.OnPackLoaded(code)
  if ChatTranslatorDB and code == ChatTranslatorDB.lang then Refresh() end
end

-------------------------------------------------------------------------------
-- Parsing helpers
-------------------------------------------------------------------------------

local TRUE_WORDS = { on = true, ["1"] = true, ["true"] = true, yes = true, enable = true, enabled = true }
local FALSE_WORDS = { off = true, ["0"] = true, ["false"] = true, no = true, disable = true, disabled = true }

-- "on"/"off" and friends -> true/false; anything else -> nil.
function Options.ParseBool(word)
  if type(word) ~= "string" then return nil end
  word = string.lower(word)
  if TRUE_WORDS[word] then return true end
  if FALSE_WORDS[word] then return false end
  return nil
end

local function OnOff(v)
  return v and L["on"] or L["off"]
end

local function Trim(s)
  return (string.gsub(s or "", "^[ \t\r\n]*(.-)[ \t\r\n]*$", "%1"))
end

-- The codes a reader can name for another language (/ct to, /ct languages).
local TO_CODES = "de fr es it pl pt ru ko zhCN zhTW"

local function CodeList()
  local codes = {}
  for _, code in ipairs(CT.LANG_ORDER) do codes[#codes + 1] = code end
  codes[#codes + 1] = "en"
  return table.concat(codes, " ")
end

-------------------------------------------------------------------------------
-- /ct dump (SPEC 7.2.1): written to SavedVariables so it can be read from disk after /reload.
-- Since 0.3 it also holds dump.ui (what the player sees: panel, tiles, switches, indicator, minimap button,
-- Settings entry, key binding names) and dump.panel (every control and font string of the settings panel with
-- its text, screen box, widths, truncation, font file and font object; Core/Panel.lua Panel.Probe), and
-- dump.fontTest + dump.fontInfo (the font self-test: how wide Russian, Korean, Chinese and German samples are laid
-- out through the panel's family font, in each raw font file and through GameFontHighlight; Core/Widgets.lua
-- W.FontSelfTest). "/ct dump all" (a developer command, not in the help) adds dump.panels: the panel in every UI
-- language, More closed and open. Read the file with Tools/read_dump.py (docs/TEST-IN-GAME.md section 9).
-------------------------------------------------------------------------------

local function copy(t)
  if type(t) ~= "table" then return t end
  local out = {}
  for k, v in pairs(t) do out[k] = copy(v) end
  return out
end

-- Kilobytes used by the core and every pack after UpdateAddOnMemoryUsage, or nil when the client lacks the API.
local function MemoryKB()
  local update = UpdateAddOnMemoryUsage
  local get = (C_AddOns and C_AddOns.GetAddOnMemoryUsage) or GetAddOnMemoryUsage
  if type(update) ~= "function" or type(get) ~= "function" then return nil end
  pcall(update)
  local total = 0
  local names = { CT.ADDON or "ChatTranslator" }
  for _, code in ipairs(CT.LANG_ORDER) do names[#names + 1] = CT.PackName(code) end
  for _, name in ipairs(names) do
    local ok, kb = pcall(get, name)
    if ok and type(kb) == "number" then total = total + kb end
  end
  return total
end

-- mode "all": also snapshot the panel in every UI language and print one line instead of the field list.
function Options.Dump(mode)
  local db = ChatTranslatorDB
  local lang = db.lang
  local D = CT.Data.Get(lang)
  local build, toc
  if GetBuildInfo then _, build, _, toc = GetBuildInfo() end
  local lockdown = false
  if C_ChatInfo and C_ChatInfo.InChatMessagingLockdown then
    lockdown = C_ChatInfo.InChatMessagingLockdown() and true or false
  end
  local recent = {}
  for i = 1, #CT.recentUnknown do recent[i] = CT.recentUnknown[i] end
  local lastSent
  local ls = CT.Outgoing and CT.Outgoing.lastSent
  if ls then lastSent = { english = ls.english, original = ls.original, appended = ls.appended and true or false } end
  local packs = {}
  for _, code in ipairs(CT.LANG_ORDER) do packs[code] = CT.Packs and CT.Packs.Status(code) or "?" end
  local hookErrors = {}
  for k, v in pairs(CT.Engine and CT.Engine.hookErrors or {}) do hookErrors[k] = v end
  if CT.Outgoing and CT.Outgoing.lastError then hookErrors.outgoing = CT.Outgoing.lastError end
  if CT.Incoming and CT.Incoming.lastError then hookErrors.incoming = CT.Incoming.lastError end

  local dump = {
    version = CT.VERSION,
    build = build,
    toc = toc,
    locale = GetLocale and GetLocale() or nil,
    enabled = db.enabled ~= false,
    lang = lang,
    langSet = db.langSet and true or false,
    out = db.out and true or false,
    inbound = db.inbound and true or false,
    original = db.original and true or false,
    render = db.render,
    data = CT.Data.Languages(),
    packs = packs,
    counts = D and D.meta and D.meta.counts or nil,
    intl = (CT.Script and CT.Script.HasIntl and CT.Script.HasIntl()) and true or false,
    lockdown = lockdown,
    hookTier = CT.Outgoing and CT.Outgoing.tier or nil,
    filterApi = CT.Incoming and CT.Incoming.filterApi or nil,
    cacheSize = CT.Incoming and CT.Incoming.CacheSize and CT.Incoming.CacheSize() or 0,
    recentUnknown = recent,
    hookErrors = hookErrors,
    lastSent = lastSent,
    when = date and date("%Y-%m-%d %H:%M:%S") or "",
    both = db.both and true or false,
    indicator = db.indicator and true or false,
    channels = copy(db.channels),
    sources = copy(db.sources),
    minimap = copy(db.minimap),
    panelPos = copy(db.panel) or {},
    test = CT.Probe and CT.Probe.Snapshot and CT.Probe.Snapshot() or nil,   -- Tools/dev/Probe.lua, when a test copy loads it
  }
  db.dump = dump

  -- the panel probe (Core/Panel.lua); an error in it never takes the dump down
  local all = mode == "all"
  local count = 0
  if CT.Panel and CT.Panel.Probe then
    local ok, n = pcall(CT.Panel.Probe, dump, all)
    if ok then count = n or 0 else dump.probeError = tostring(n) end
  end
  if all then
    local kb = MemoryKB()
    dump.memoryKB = kb
    -- developer text, kept in English on purpose (not in the help, not translated)
    CT.Print("Chat-Translator: panel snapshots written for " .. count .. " languages - /reload saves them"
      .. (kb and string.format(" (addon memory now %.1f MB)", kb / 1024) or ""))
    if dump.probeError then CT.Print("  probe error = " .. dump.probeError) end
    return dump
  end

  Printf("Chat-Translator: dump written to SavedVariables (ChatTranslatorDB.dump).")
  local order = { "version", "build", "toc", "locale", "enabled", "lang", "langSet", "out", "inbound", "original", "render",
    "intl", "lockdown", "hookTier", "filterApi", "cacheSize", "when" }
  for _, k in ipairs(order) do
    CT.Print("  " .. k .. " = " .. tostring(dump[k]))
  end
  CT.Print("  data = " .. table.concat(dump.data, ", "))
  local ps = {}
  for _, code in ipairs(CT.LANG_ORDER) do ps[#ps + 1] = code .. "=" .. tostring(packs[code]) end
  CT.Print("  packs = " .. table.concat(ps, " "))
  if dump.counts then
    local parts = {}
    for k, v in pairs(dump.counts) do parts[#parts + 1] = k .. "=" .. tostring(v) end
    table.sort(parts)
    CT.Print("  counts = " .. table.concat(parts, " "))
  end
  if #recent > 0 then CT.Print("  recentUnknown = " .. table.concat(recent, " ")) end
  for k, v in pairs(hookErrors) do CT.Print("  hookError " .. k .. " = " .. v) end
  if lastSent then
    CT.Print("  lastSent = " .. tostring(lastSent.english) .. " / " .. tostring(lastSent.original)
      .. " / appended=" .. tostring(lastSent.appended))
  end
  local ui, snap = dump.ui, dump.panel
  if ui and snap then
    CT.Print("  panel = " .. (ui.shown and "shown" or "hidden") .. ", More " .. (ui.moreOpen and "open" or "closed")
      .. ", tile " .. tostring(ui.litTile) .. ", " .. #snap.elements .. " elements recorded")
  end
  local fi = dump.fontInfo
  if fi then
    CT.Print("  fonts = " .. (fi.family and ("family " .. fi.family) or "no family (CreateFontFamily "
      .. (fi.api and "failed" or "missing") .. ")") .. ", self-test written (Tools/read_dump.py prints it)")
  end
  if dump.fontTestError then CT.Print("  font self-test error = " .. dump.fontTestError) end
  if dump.probeError then CT.Print("  probe error = " .. dump.probeError) end
  return dump
end

-------------------------------------------------------------------------------
-- /ct test <text>: translate without sending. The direction is chosen like the chat does it:
-- the user's own language goes to English; English (or, for an English user, another language)
-- comes to the user.
-------------------------------------------------------------------------------

-- -> from, to or nil, plus the reason key when nil.
function Options.TestDirection(text)
  local user = ChatTranslatorDB.lang
  local Engine, Script = CT.Engine, CT.Script
  if user ~= "en" and Engine.LooksLike(text, user) then return user, "en" end
  local _, guess = Script.Detect(text, user)
  local src = Script.PackLang(guess)
  if not src or src == user then return nil end
  if src == "en" then
    if user == "en" then return nil end
    return "en", user
  end
  -- Raven pivot for non-English readers; English readers still take src -> en
  if user ~= "en" then return src, user end
  return src, "en"
end

function Options.Test(text)
  text = Trim(text)
  if text == "" then
    Printf("Chat-Translator: usage: /ct test <text>")
    return
  end
  local from, to = Options.TestDirection(text)
  if not from then
    Printf("Chat-Translator: nothing to translate in: %s", text)
    return
  end
  if CT.Packs then
    if from ~= "en" then CT.Packs.Want(from, "test") end
    if to ~= "en" then CT.Packs.Want(to, "test") end
  end
  if not CT.Engine.CanTranslate(from, to) then
    Printf("Chat-Translator: no dictionary for %s -> %s.", from, to)
    return
  end
  local out, stats = CT.Engine.Translate(text, from, to)
  stats = stats or {}
  Printf("Chat-Translator: %s -> %s: %s", from, to, tostring(out))
  Printf("Chat-Translator: %d/%d words glossed.", stats.hit or 0, stats.words or 0)
  if stats.unknownList and #stats.unknownList > 0 then
    Printf("Chat-Translator: unknown: %s", table.concat(stats.unknownList, " "))
  end
end

-------------------------------------------------------------------------------
-- Help: every command is listed here. Each row is one L[] key.
-------------------------------------------------------------------------------

local HELP_ROWS = {
  "Type in your language and press Enter: the chat gets the English.",
  "/ct panel - open the settings panel",
  "/ct on|off - turn Chat-Translator on or off",
  "/ct <text> - translate <text> and send it to the current chat",
  "/ct to <code> <text> - send English text in another language",
  "/ct lang [code|auto] - show or set your language",
  "/ct status - show your language, the settings and the loaded language packs",
  "/ct out on|off|toggle - send what you type in English",
  "/ct in on|off - add a line in your language under English chat",
  "/ct original on|off - also append your original text when it fits",
  "/ct both on|off - share the original with players who also run Chat-Translator",
  "/ct channels [name on|off] - which chats get a line underneath",
  "/ct languages [code on|off] - which languages get a line in English underneath",
  "/ct indicator on|off - the state indicator on the chat box",
  "/ct render line|inline - how the extra line is drawn",
  "/ct test <text> - translate without sending",
  "/ct dump - write diagnostics to SavedVariables",
  "/ct reset - restore defaults (keeps your language)",
  "/ct minimap - show or hide the minimap button",
  "/ct split on|off - put the rest of a long message back into the chat box",
}
Options.HELP_ROWS = HELP_ROWS

function Options.Help()
  Printf("Chat-Translator: commands (%s)", CT.VERSION or "dev")
  for _, row in ipairs(HELP_ROWS) do
    CT.Print("  " .. L[row])
  end
end

-------------------------------------------------------------------------------
-- Sub-commands
-------------------------------------------------------------------------------

local function LangLine()
  local lang = ChatTranslatorDB.lang
  if ChatTranslatorDB.langSet then
    Printf("Chat-Translator: your language is %s (%s), set by hand. /ct lang auto follows the game client.", lang, LangName(lang))
  else
    Printf("Chat-Translator: your language is %s (%s), from the game client.", lang, LangName(lang))
  end
end

local function PacksLine()
  local loaded = CT.Packs and CT.Packs.Loaded() or CT.Data.Languages()
  local installed = CT.Packs and CT.Packs.Installed() or loaded
  local function list(t) return #t > 0 and table.concat(t, " ") or "-" end
  Printf("Chat-Translator: language packs loaded: %s; installed: %s", list(loaded), list(installed))
end

local function ShowLang()
  LangLine()
  PacksLine()
  Printf("Chat-Translator: codes: %s", CodeList())
end

-- /ct status: the language, every switch, and which language packs are loaded / installed.
function Options.Status()
  local db = ChatTranslatorDB
  if db.enabled == false then Printf("Chat-Translator is off") end
  LangLine()
  Printf(db.out and "Chat-Translator: sending in English is ON" or "Chat-Translator: sending in English is OFF")
  for _, word in ipairs({ "in", "original", "both" }) do
    local spec = Options.FLAGS[word]
    Printf(db[spec[1]] and spec[2] or spec[3])
  end
  PacksLine()
end

local function SetFlag(key, v, onKey, offKey)
  ChatTranslatorDB[key] = v
  Printf(v and onKey or offKey)
  Options.Changed()
end

-- For the panel: the same switch as the slash word ("inbound", "both", "indicator"), same chat line.
function Options.SetFlag(word, v)
  local spec = Options.FLAGS[word]
  if not spec then return end
  SetFlag(spec[1], v and true or false, spec[2], spec[3])
end

local function Channels(name, word)
  if not name or name == "" then
    Printf("Chat-Translator: chats with a line underneath:")
    for _, key in ipairs(CT.CHANNEL_KEYS) do
      CT.Print("  " .. string.lower(key) .. ": " .. OnOff(ChatTranslatorDB.channels[key]))
    end
    return
  end
  local key = CT.CHANNEL_WORDS[string.lower(name)]
  local v = Options.ParseBool(word)
  if not key or v == nil then
    Printf("Chat-Translator: usage: /ct channels <say|yell|party|raid|instance|whisper|channel|guild|officer> on|off")
    return
  end
  Options.SetChannel(key, v)
end

-- One chat's switch (key = a CT.CHANNEL_KEYS entry), from /ct channels and from the panel's rows.
function Options.SetChannel(key, v)
  ChatTranslatorDB.channels[key] = v and true or false
  Printf("Chat-Translator: %s lines are %s.", string.lower(key), OnOff(v))
  Options.Changed()
end

-- An English reader's languages: true when chat in `code` gets a line underneath. Anything but an explicit
-- false is on, so a language added later is translated until the reader switches it off.
function Options.Translates(code)
  local s = ChatTranslatorDB and ChatTranslatorDB.sources
  return not (type(s) == "table" and s[code] == false)
end

-- The English name for the chat line ("Spanish lines are off."): the choice is an English reader's.
local function EnglishName(code)
  local info = CT.LANGS[code or ""]
  return info and info.name or tostring(code)
end

-- One language's switch, from /ct languages and from the panel's rows.
function Options.SetSource(code, v)
  if type(ChatTranslatorDB.sources) ~= "table" then ChatTranslatorDB.sources = {} end
  ChatTranslatorDB.sources[code] = v and true or false
  Printf("Chat-Translator: %s lines are %s.", EnglishName(code), OnOff(v))
  Options.Changed()
end

-- /ct languages [code on|off]: false when the words are not this command (they are then sent as text).
local function Sources(word, onoff)
  if word == "" then
    Printf("Chat-Translator: languages with a line in English underneath:")
    for _, code in ipairs(CT.LANG_ORDER) do
      CT.Print("  " .. code .. " (" .. LangName(code) .. "): " .. OnOff(Options.Translates(code)))
    end
    return true
  end
  local code = CT.CanonicalCode(word)
  if not code or code == "en" or not CT.LANGS[code] then return false end
  local v = Options.ParseBool(onoff)
  if v == nil then
    Printf("Chat-Translator: usage: /ct languages <code> on|off, code one of: %s", TO_CODES)
    return true
  end
  Options.SetSource(code, v)
  return true
end

-- Each handler gets (rest, words) and returns true when it took the command. /ct passes whatever a
-- handler refuses to Outgoing as text to send, so "/ct in 5 min" (German, Italian) is sent, not parsed.
local FLAGS = {
  ["in"] = { "inbound", "Chat-Translator: lines under English chat are ON", "Chat-Translator: lines under English chat are OFF" },
  inbound = { "inbound", "Chat-Translator: lines under English chat are ON", "Chat-Translator: lines under English chat are OFF" },
  original = { "original", "Chat-Translator: your original text is appended when it fits.", "Chat-Translator: your original text is not appended." },
  both = { "both", "Chat-Translator: sharing the original with other Chat-Translator users is ON",
    "Chat-Translator: sharing the original with other Chat-Translator users is OFF" },
  indicator = { "indicator", "Chat-Translator: the indicator is shown.", "Chat-Translator: the indicator is hidden." },
  -- Off by default: the "rest back into the chat box" path (Core/Outgoing.lua) has not been tried in the game yet.
  split = { "split", "Chat-Translator: the rest of a long message goes back into the chat box.", "Chat-Translator: long messages are cut to fit one chat line." },
}

Options.FLAGS = FLAGS

local COMMANDS = {}

COMMANDS.help = function(rest) if rest ~= "" then return false end Options.Help() return true end

COMMANDS.lang = function(rest, w1, w2)
  if rest == "" then ShowLang() return true end
  if w2 ~= "" then return false end
  local code = (string.lower(w1) == "auto") and "auto" or CT.CanonicalCode(w1)
  if not code then
    Printf("Chat-Translator: unknown language code %s. Codes: %s", w1, CodeList())
    return true
  end
  local lang = Options.SetLang(code)
  Printf("Chat-Translator: your language is now %s (%s).", lang, LangName(lang))
  return true
end

COMMANDS.out = function(rest, w1, w2)
  if w2 ~= "" then return false end
  local w = string.lower(w1)
  if w == "" or w == "toggle" then
    CT.Outgoing.Toggle()
    return true
  end
  local v = Options.ParseBool(w)
  if v == nil then return false end
  CT.Outgoing.Set(v)
  return true
end

for word, spec in pairs(FLAGS) do
  COMMANDS[word] = function(rest, w1, w2)
    local v = Options.ParseBool(w1)
    if v == nil or w2 ~= "" then return false end
    SetFlag(spec[1], v, spec[2], spec[3])
    return true
  end
end

COMMANDS.channels = function(rest, w1, w2, w3)
  if w3 ~= "" then return false end
  Channels(w1, w2)
  return true
end
COMMANDS.channel = COMMANDS.channels

-- /ct languages [code on|off]; "/ct languages de off please" has words after it and is sent as text.
COMMANDS.languages = function(rest, w1, w2, w3)
  if w3 ~= "" then return false end
  return Sources(w1, w2)
end

COMMANDS.render = function(rest, w1, w2)
  local w = string.lower(w1)
  if (w ~= "line" and w ~= "inline") or w2 ~= "" then return false end
  ChatTranslatorDB.render = w
  Printf("Chat-Translator: extra lines are drawn as: %s", w)
  return true
end

COMMANDS.status = function(rest) if rest ~= "" then return false end Options.Status() return true end
COMMANDS.test = function(rest) Options.Test(rest) return true end
-- /ct dump all: the developer variant (every UI language; docs/TEST-IN-GAME.md section 9), not in HELP_ROWS.
COMMANDS.dump = function(rest, w1, w2)
  if rest == "" then Options.Dump() return true end
  if string.lower(w1) == "all" and w2 == "" then Options.Dump("all") return true end
  return false
end
COMMANDS.minimap = function(rest) if rest ~= "" then return false end CT.Minimap.Toggle() return true end
-- /ct panel opens the settings panel; a second /ct panel closes it (house rule 5).
COMMANDS.panel = function(rest) if rest ~= "" then return false end CT.Panel.Toggle() return true end
-- /ct on, /ct off: the master switch. "/ct on y va" (French) has words after it and is sent as text.
COMMANDS.on = function(rest) if rest ~= "" then return false end Options.SetEnabled(true) return true end
COMMANDS.off = function(rest) if rest ~= "" then return false end Options.SetEnabled(false) return true end
COMMANDS.reset = function(rest)
  if rest ~= "" then return false end
  Options.Reset()
  Printf("Chat-Translator: defaults restored. Your language is still %s.", ChatTranslatorDB.lang)
  return true
end

-- Run msg as a command. Returns true when a command took it.
function Options.Command(msg)
  msg = Trim(msg)
  local cmd, rest = string.match(msg, "^([^ \t]+)[ \t]*(.-)$")
  if not cmd then return false end
  local fn = COMMANDS[string.lower(cmd)]
  if not fn then return false end
  local w1, w2, w3 = string.match(rest, "^([^ \t]*)[ \t]*([^ \t]*)[ \t]*(.-)$")
  return fn(rest, w1 or "", w2 or "", w3 or "") and true or false
end

-- /ct to <code> <text> (0.7.8): true when it was handled. A first word that is not a language code is the user's
-- own text for a reader of another language ("to indo" is Portuguese) and goes on as text; an English user,
-- whose "/ct to ..." could only be this command, gets the usage instead of a line sent by mistake.
local function SendToCommand(first, after, editBox)
  if not first or string.lower(first) ~= "to" then return false end
  local word, text = string.match(after or "", "^([^ \t]+)[ \t]*(.-)$")
  local code = word and CT.CanonicalCode(word)
  if code and code ~= "en" and CT.LANGS[code] and text ~= "" then
    CT.Outgoing.SendTo(code, text, editBox)
    return true
  end
  if (code and code ~= "en" and CT.LANGS[code]) or ChatTranslatorDB.lang == "en" then
    Printf("Chat-Translator: usage: /ct to <code> <text>, code one of: %s", TO_CODES)
    return true
  end
  return false
end

-- /ct: "" -> help; a command -> run it; "send <text>" or anything else -> translate and send.
function Options.SlashCT(msg, editBox)
  msg = Trim(msg)
  if msg == "" then Options.Help() return end
  local first, after = string.match(msg, "^([^ \t]+)[ \t]*(.-)$")
  if first and string.lower(first) == "send" and after ~= "" then
    CT.Outgoing.SendSlash(after, editBox)
    return
  end
  if SendToCommand(first, after, editBox) then return end
  if Options.Command(msg) then return end
  CT.Outgoing.SendSlash(msg, editBox)
end

-- /chattranslator: settings only; anything that is not a command prints the help. "send <text>" sends.
function Options.Slash(msg, editBox)
  msg = Trim(msg)
  local first, after = string.match(msg, "^([^ \t]+)[ \t]*(.-)$")
  if first and string.lower(first) == "send" and after ~= "" then
    CT.Outgoing.SendSlash(after, editBox)
    return
  end
  if SendToCommand(first, after, editBox) then return end
  if msg ~= "" and Options.Command(msg) then return end
  Options.Help()
end

-------------------------------------------------------------------------------
-- Login (called by Core/Init.lua on PLAYER_LOGIN)
-------------------------------------------------------------------------------

function Options.OnLogin()
  ns.SetUILanguage(ChatTranslatorDB.lang)
  -- The client's own raid-target names ("{звезда}" on a Russian client), for Engine's {rtN} rewrite.
  -- Blizzard_ChatFrameBase/Shared/ChatFrameConstants.lua:42 builds ICON_TAG_LIST: lowercased name -> 1..8.
  if type(ICON_TAG_LIST) == "table" then
    local icons = {}
    for name, index in pairs(ICON_TAG_LIST) do
      if type(name) == "string" and type(index) == "number" then icons[CT.Utf8.Lower(name)] = index end
    end
    CT.RAID_ICONS = icons
  end
  -- Slash commands. The edit box calls hash_SlashCmdList[command](strtrim(msg), self)
  -- (Blizzard_ChatFrameBase/Shared/ChatFrameEditBox.lua:265-267), so handlers get (msg, editBox).
  SLASH_CHATTRANSLATOR1 = "/chattranslator"
  SlashCmdList["CHATTRANSLATOR"] = function(msg, editBox) Options.Slash(msg, editBox) end
  SLASH_CHATTRANSLATORCT1 = "/ct"
  SlashCmdList["CHATTRANSLATORCT"] = function(msg, editBox) Options.SlashCT(msg, editBox) end
end
