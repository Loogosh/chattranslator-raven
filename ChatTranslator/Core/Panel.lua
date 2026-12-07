-- Chat-Translator - Core/Panel.lua: the settings panel, for a player who knows no slash commands.
-- Opened by a left-click on the minimap button (a second click closes it), by /ct panel, by the key binding
-- "Open the Chat-Translator panel" and by the button in Blizzard's Settings > AddOns > Chat-Translator.
-- Esc closes it (UISpecialFrames: Blizzard_UIParentPanelManager/Shared/UIParentPanelManager.lua:1106,
-- CloseSpecialWindows hides every named frame in that table), so does the X. Draggable; the position is kept
-- in ChatTranslatorDB.panel. Content, top to bottom:
--   1. header: logo, "Chat-Translator", the version, the power button, the X. The power button turns the whole
--      addon on and off (Options.SetEnabled, the same as /ct on and /ct off): green while on, red while off.
--      While off, the version line under the title reads "Off" in red and everything below the header is
--      dimmed, but stays where it is and keeps working: a setting changed while off takes effect when the
--      addon is turned on again.
--   2. YOUR LANGUAGE: ten tiles (nine languages + Auto); one click selects, the panel re-renders in that
--      language; a tile whose pack is not installed is dimmed and its click prints the pack message. Under
--      "Auto" stands the language Auto is on this client, in the two letters the chat box indicator uses: "EN"
--      on an English client (where nothing is sent in English and the indicator stays away), "RU" on a
--      Russian one.
--   3. two big switches: "Send in English" and "Auto-translate chat"
--   4. MORE (collapsed by default): share the original, the nine chats, for an English reader the ten languages
--      that get a line underneath (one the reader can read is switched off), the indicator, the minimap button
-- Every label is set in Refresh() through L[], so a language change redraws the whole panel.
-- Blizzard Settings: Settings.RegisterCanvasLayoutCategory(frame, name) + Settings.RegisterAddOnCategory
-- (Blizzard_Settings_Shared/Blizzard_ImplementationReadme.lua, "Canvas": the frame is shown when the category
-- is selected, OnRefresh is called when the settings panel is shown; the category is registered last).
local _, ns = ...
local L = ns.L
local CT = ChatTranslator
local W = CT.Widgets
local S = W.Style

CT.Panel = {}
local Panel = CT.Panel

local NAME = "ChatTranslatorPanel"
local LOGO = "Interface\\AddOns\\ChatTranslator\\Media\\logo"
-- 340 wide: INNER 316, tiles 60 wide, so the tile label field is TILE_W - 4 = 56 px, room for "Português"
-- (50.6 px at size 10, measured) and "简体中文" (about 54 px: the family draws Han 3 px larger); the switch labels
-- get 210 px and may wrap onto two lines; the share row is 316 px and wraps onto two lines.
local WIDTH, PAD = 340, S.pad
local INNER = WIDTH - 2 * PAD
local TILE_COLS, TILE_GAP = 5, 4
local TILE_W = (INNER - (TILE_COLS - 1) * TILE_GAP) / TILE_COLS
local TILE_H = 56
local COL_GAP = 8
local COL_W = (INNER - COL_GAP) / 2
local HEADER_H = 48
local OFF_ALPHA = 0.45     -- everything below the header while Chat-Translator is off

-- The tiles, in the order they are drawn: Latin, Cyrillic, Hangul, Han, then Auto.
local TILES = { "de", "fr", "es", "it", "pl", "pt", "ru", "ko", "zhCN", "zhTW", "auto" }
local BADGE = { de = "DE", fr = "FR", es = "ES", it = "IT", pl = "PL", pt = "PT", ru = "RU", ko = "KO",
  zhCN = "\231\174\128", zhTW = "\231\185\129", auto = "A" }      -- 简, 繁

-- ChatTranslatorDB.channels key -> the short label (each value is an L[] key; Tests/harness.py reads this table).
local CHANNEL_LABELS = {
  SAY = "Say", YELL = "Yell", PARTY = "Party", RAID = "Raid", INSTANCE_CHAT = "Instance",
  WHISPER = "Whisper", CHANNEL = "Channels", GUILD = "Guild", OFFICER = "Officer",
}

local frame          -- the panel, built on first use
local ui = {}        -- its controls
local moreOpen = false

-- The position lives in its own table (not in Options.DEFAULTS: a dragged position must never end up there).
local function Saved()
  local db = ChatTranslatorDB
  if type(db.panel) ~= "table" then db.panel = {} end
  return db.panel
end

local function MinimapHidden()
  local m = ChatTranslatorDB.minimap
  return type(m) == "table" and m.hide == true
end

-------------------------------------------------------------------------------
-- Actions (every one goes through the module that owns the setting, so chat prints and the indicator follow)
-------------------------------------------------------------------------------

local function PickLanguage(code)
  if code ~= "auto" then
    local status = CT.Packs and CT.Packs.Status(code) or "loaded"
    if status ~= "loaded" and status ~= "loadable" then
      if CT.Packs and CT.Packs.Report then CT.Packs.Report(code, status) end
      return
    end
  end
  CT.Options.SetLang(code)
  Panel.Refresh()
end

-------------------------------------------------------------------------------
-- Building
-------------------------------------------------------------------------------

local function BuildHeader(f)
  local logo = f:CreateTexture(nil, "ARTWORK")
  logo:SetTexture(LOGO)
  logo:SetSize(28, 28)
  logo:SetPoint("TOPLEFT", f, "TOPLEFT", PAD, -10)
  ui.logo = logo
  local close = W.CloseX(f, function() Panel.Hide() end)
  close:SetPoint("TOPRIGHT", f, "TOPRIGHT", -6, -6)
  ui.close = close
  -- one click turns Chat-Translator off, a second click turns it back on
  local power = W.PowerButton(f, function() CT.Options.SetEnabled(not CT.Options.IsEnabled()) end, function(self)
    if self.on then return L["Chat-Translator is on - click to turn it off"], S.green end
    return L["Chat-Translator is off - click to turn it on"], S.red
  end)
  power:SetPoint("RIGHT", close, "LEFT", -2, 0)
  ui.power = power
  local title = W.Text(f, S.size.title, S.gold)
  title:SetPoint("TOPLEFT", logo, "TOPRIGHT", 8, -1)
  title:SetPoint("RIGHT", power, "LEFT", -4, 0)
  title:SetText("Chat-Translator")
  ui.title = title
  -- the version, or "Off" in red while Chat-Translator is off
  local version = W.Text(f, S.size.tiny, S.muted)
  version:SetPoint("TOPLEFT", title, "BOTTOMLEFT", 0, -2)
  version:SetPoint("RIGHT", power, "LEFT", -4, 0)
  version:SetText(tostring(CT.VERSION or "dev"))
  ui.version = version
end

local function BuildTiles(f)
  ui.langHeader = W.SectionHeader(f)
  ui.tiles = {}
  for i, code in ipairs(TILES) do
    local tile = W.Tile(f, TILE_W, TILE_H, function() PickLanguage(code) end)
    tile.code = code
    ui.tiles[i] = tile
  end
end

local function BuildSwitches(f)
  ui.outRow = W.SwitchRow(f, "en", function(_, on) CT.Outgoing.Set(on) end)
  ui.inRow = W.SwitchRow(f, "lines", function(_, on) CT.Options.SetFlag("inbound", on) end)
end

local function BuildMore(f)
  ui.more = W.Disclosure(f, function()
    moreOpen = not moreOpen
    Panel.Refresh()
  end)
  -- two lines: the label is 274-342 px in six languages, the row is 286 px wide
  ui.bothRow = W.CheckRow(f, function(_, on) CT.Options.SetFlag("both", on) end, 2)
  ui.channelsCaption = W.Text(f, S.size.tiny, S.muted)
  ui.channelRows = {}
  for i, key in ipairs(CT.CHANNEL_KEYS) do
    local row = W.CheckRow(f, function(_, on) CT.Options.SetChannel(key, on) end)
    row.key = key
    ui.channelRows[i] = row
  end
  -- an English reader's languages, each under its own name, so no label needs a translation
  ui.sourcesCaption = W.Text(f, S.size.tiny, S.muted)
  -- anchored on both sides from the start: another reader never gets it placed by Layout
  ui.sourcesCaption:SetPoint("TOPLEFT", f, "TOPLEFT", PAD + 4, 0)
  ui.sourcesCaption:SetPoint("TOPRIGHT", f, "TOPRIGHT", -PAD, 0)
  ui.sourcesCaption:Hide()
  ui.sourceRows = {}
  for i, code in ipairs(CT.LANG_ORDER) do
    local row = W.CheckRow(f, function(_, on) CT.Options.SetSource(code, on) end)
    row.code = code
    ui.sourceRows[i] = row
  end
  ui.indicatorRow = W.CheckRow(f, function(_, on) CT.Options.SetFlag("indicator", on) end)
  ui.minimapRow = W.CheckRow(f, function(_, on)
    if (not MinimapHidden()) ~= (on and true or false) then CT.Minimap.Toggle() end
  end)
end

local function Build()
  if frame then return frame end
  frame = W.Panel(UIParent, NAME)
  frame:SetSize(WIDTH, 200)
  frame:SetFrameStrata("DIALOG")
  if frame.SetToplevel then frame:SetToplevel(true) end
  if frame.SetClampedToScreen then frame:SetClampedToScreen(true) end
  frame:SetMovable(true)
  frame:EnableMouse(true)
  frame:RegisterForDrag("LeftButton")
  frame:SetScript("OnDragStart", function(self) self:StartMoving() end)
  frame:SetScript("OnDragStop", function(self)
    self:StopMovingOrSizing()
    local point, _, relPoint, x, y = self:GetPoint(1)
    local s = Saved()
    s.point, s.relPoint, s.x, s.y = point, relPoint, x, y
  end)
  frame:SetScript("OnShow", function() Panel.Refresh() end)
  local s = Saved()
  frame:SetPoint(s.point or "CENTER", UIParent, s.relPoint or s.point or "CENTER", s.x or 0, s.y or 0)
  if type(UISpecialFrames) == "table" then
    local listed = false
    for _, n in ipairs(UISpecialFrames) do if n == NAME then listed = true end end
    if not listed then table.insert(UISpecialFrames, NAME) end
  end
  BuildHeader(frame)
  -- everything below the header lives on one body frame, so a single SetAlpha dims it while the addon is off
  -- (a child's alpha is multiplied by its parent's). The body takes no mouse: a drag on it moves the panel.
  local body = CreateFrame("Frame", nil, frame)
  body:SetPoint("TOPLEFT", frame, "TOPLEFT", 0, -HEADER_H)
  body:SetPoint("BOTTOMRIGHT", frame, "BOTTOMRIGHT", 0, 0)
  body:Show()
  ui.body = body
  BuildTiles(body)
  BuildSwitches(body)
  BuildMore(body)
  frame:Hide()
  Panel.frame = frame
  return frame
end

-------------------------------------------------------------------------------
-- Layout: a cursor walks down the panel; hidden blocks take no room
-------------------------------------------------------------------------------

-- Every block is anchored on BOTH sides (TOPLEFT and TOPRIGHT), never one anchor plus a width: that is the
-- text rule, and it holds for the frames that carry the text as well.
local function Place(widget, y, x, width, height)
  x = x or PAD
  width = width or INNER
  widget:ClearAllPoints()
  widget:SetPoint("TOPLEFT", frame, "TOPLEFT", x, -y)
  widget:SetPoint("TOPRIGHT", frame, "TOPRIGHT", -(WIDTH - x - width), -y)
  if height then widget:SetHeight(height) end
  widget:Show()
end

local function Layout()
  local y = HEADER_H
  local show = true
  local function block(widget, height, gapAfter, x, width)
    if show then
      Place(widget, y, x, width or INNER, height)
      y = y + height + (gapAfter or 0)
    else
      widget:Hide()
    end
  end
  -- 2. language
  block(ui.langHeader, 22, 6)
  for i, tile in ipairs(ui.tiles) do
    local col, row = (i - 1) % TILE_COLS, math.floor((i - 1) / TILE_COLS)
    if show then
      Place(tile, y + row * (TILE_H + TILE_GAP), PAD + col * (TILE_W + TILE_GAP), TILE_W, TILE_H)
    else
      tile:Hide()
    end
  end
  if show then
    local rows = math.ceil(#ui.tiles / TILE_COLS)
    y = y + rows * TILE_H + (rows - 1) * TILE_GAP + 10
  end
  -- 3. switches
  block(ui.outRow, 36, 6)
  block(ui.inRow, 36, 10)
  -- 4. more (on or off alike: only a click opens or closes it)
  local open = moreOpen
  ui.more:SetOpen(open)
  block(ui.more, 22, open and 6 or 0)
  show = open
  block(ui.bothRow, 34, 2)
  block(ui.channelsCaption, 16, 2, PAD + 4, INNER - 4)
  local rowsTop = y
  local half = math.ceil(#ui.channelRows / 2)
  for i, row in ipairs(ui.channelRows) do
    if show then
      local col = (i > half) and 1 or 0
      local r = (i - 1) % half
      Place(row, rowsTop + r * 22, PAD + col * (COL_W + COL_GAP), COL_W, 22)
    else
      row:Hide()
    end
  end
  if show then y = y + half * 22 + 2 end
  -- the languages: only an English reader gets other languages translated; another reader's only source is
  -- English, and "Auto-translate chat" is that switch
  local before = show
  show = before and ChatTranslatorDB.lang == "en"
  block(ui.sourcesCaption, 16, 2, PAD + 4, INNER - 4)
  local srcTop = y
  local srcHalf = math.ceil(#ui.sourceRows / 2)
  for i, row in ipairs(ui.sourceRows) do
    if show then
      local col = (i > srcHalf) and 1 or 0
      local r = (i - 1) % srcHalf
      Place(row, srcTop + r * 22, PAD + col * (COL_W + COL_GAP), COL_W, 22)
    else
      row:Hide()
    end
  end
  if show then y = y + srcHalf * 22 + 2 end
  show = before
  block(ui.indicatorRow, 22, 2)
  block(ui.minimapRow, 22, 0)
  frame:SetHeight(y + PAD)
end

-------------------------------------------------------------------------------
-- Refresh: every label from L[], every state from ChatTranslatorDB
-------------------------------------------------------------------------------

function Panel.Refresh()
  if not frame then return end
  local db = ChatTranslatorDB
  local enabled = db.enabled ~= false
  -- the state is drawn twice without a tooltip: the power glyph's colour and the line under the title
  ui.power:SetOn(enabled)
  if enabled then
    ui.version:SetText(tostring(CT.VERSION or "dev"))
    W.Color(ui.version, S.muted)
  else
    ui.version:SetText(L["Off"])
    W.Color(ui.version, S.red)
  end
  ui.body:SetAlpha(enabled and 1 or OFF_ALPHA)
  ui.langHeader:SetLabel(L["Your language"])
  local selected = db.langSet and db.lang or "auto"
  for _, tile in ipairs(ui.tiles) do
    local code = tile.code
    if code == "auto" then
      tile:Set(BADGE.auto, L["Auto"])
      tile:SetSub(string.upper(string.sub(CT.Options.ClientLang(), 1, 2)))   -- what Auto is on this client
      tile:SetDim(false)
    else
      local info = CT.LANGS[code]
      tile:Set(BADGE[code], info and info.nativeName or code)
      local status = CT.Packs and CT.Packs.Status(code) or "loaded"
      tile:SetDim(status ~= "loaded" and status ~= "loadable")
    end
    tile:SetLit(code == selected)
  end
  ui.outRow:SetLabel(L["Send in English"])
  ui.outRow:SetOn(db.out and true or false, true)
  -- the row's badge says what the chat box tag says (DE>EN, EN>DE, AUTO) and follows its clicks (0.7.9)
  if ui.outRow.icon and ui.outRow.icon.text and CT.Indicator and CT.Indicator.TagText then
    ui.outRow.icon.text:SetText((CT.Indicator.TagText()))
  end
  ui.inRow:SetLabel(L["Auto-translate chat"])
  ui.inRow:SetOn(db.inbound and true or false, true)
  ui.more:SetLabel(L["More"])
  ui.bothRow:SetLabel(L["Share my original with other Chat-Translator users"])
  ui.bothRow:SetOn(db.both)
  ui.channelsCaption:SetText(L["Chats with a line underneath"])
  for _, row in ipairs(ui.channelRows) do
    row:SetLabel(L[CHANNEL_LABELS[row.key]])
    row:SetOn(db.channels[row.key])
  end
  ui.sourcesCaption:SetText(L["Languages with a line in English underneath"])
  for _, row in ipairs(ui.sourceRows) do
    local info = CT.LANGS[row.code]
    row:SetLabel(info and info.nativeName or row.code)
    row:SetOn(CT.Options.Translates(row.code))
  end
  ui.indicatorRow:SetLabel(L["Indicator on the chat box"])
  ui.indicatorRow:SetOn(db.indicator)
  ui.minimapRow:SetLabel(L["Minimap button"])
  ui.minimapRow:SetOn(not MinimapHidden())
  Layout()
end

-------------------------------------------------------------------------------
-- Open / close (a second call of Toggle closes what the first opened)
-------------------------------------------------------------------------------

function Panel.Show()
  Build()
  if not frame:IsShown() then frame:Show() end
end

function Panel.Hide()
  if frame and frame:IsShown() then frame:Hide() end
end

function Panel.Toggle()
  if frame and frame:IsShown() then Panel.Hide() else Panel.Show() end
end

function Panel.IsShown()
  return frame ~= nil and frame:IsShown() and true or false
end

function Panel.IsMoreOpen() return moreOpen end

-- For tests: the control table (Tests/test_panel.py reads states and labels through it).
function Panel.UI() return ui end

-------------------------------------------------------------------------------
-- The /ct dump probe (developer): what a player would SEE, written as numbers so the panel can be checked from
-- SavedVariables (Tools/read_dump.py) instead of a screenshot. Modelled on StatCoach's /stc dump. It never
-- writes ChatTranslatorDB: it reads the controls, and for a snapshot it shows the panel (building it when
-- needed), redraws it, records every control and font string, and puts the shown state, the More state and
-- the UI language back exactly. Every widget method is called through a guard (a client without it leaves
-- the field out).
-------------------------------------------------------------------------------

local function call(o, method, ...)
  local fn = o and o[method]
  if type(fn) ~= "function" then return nil end
  local function out(ok, ...)
    if ok then return ... end
    return nil
  end
  return out(pcall(fn, o, ...))
end

local function r1(v)
  if type(v) ~= "number" then return nil end
  return math.floor(v * 10 + 0.5) / 10
end

local function r2(v)
  if type(v) ~= "number" then return nil end
  return math.floor(v * 100 + 0.5) / 100
end

-- A colour token as { r, g, b } with two decimals, or nil.
local function Rgb(c)
  if type(c) ~= "table" then return nil end
  return { r2(c[1]), r2(c[2]), r2(c[3]) }
end

-- The screen box { l, r, t, b } (the game's GetLeft/GetRight/GetTop/GetBottom), or nil.
local function Box(o)
  local l, r, t, b = call(o, "GetLeft"), call(o, "GetRight"), call(o, "GetTop"), call(o, "GetBottom")
  if type(l) ~= "number" or type(r) ~= "number" or type(t) ~= "number" or type(b) ~= "number" then return nil end
  return { l = r1(l), r = r1(r), t = r1(t), b = r1(b) }
end

-- Drawn = this object and every parent up to the panel are shown (IsVisible, but blind to UIParent's Alt-Z).
local function Drawn(o)
  local guard = 0
  while o and guard < 30 do
    if call(o, "IsShown") == false then return false end
    if o == frame then return true end
    o = call(o, "GetParent")
    guard = guard + 1
  end
  return false
end

-- One record per control or font string. key: the L[] key behind a label; tr: the active UI language has it.
local function Record(list, seen, o, name, parent, key)
  if type(o) ~= "table" or seen[o] then return end
  seen[o] = name
  local kind = call(o, "GetObjectType") or "?"
  local e = { name = name, kind = kind, parent = parent, shown = Drawn(o) }
  -- an element that is not drawn keeps its name (the names line up across snapshots) and nothing else:
  -- /ct dump all writes 21 snapshots, and the hidden half of them would double the file
  if not e.shown then
    list[#list + 1] = e
    return
  end
  e.box = Box(o)
  e.w, e.h = r1(call(o, "GetWidth")), r1(call(o, "GetHeight"))
  local alpha = r1(call(o, "GetAlpha"))
  if alpha and alpha < 1 then e.alpha = alpha end
  if kind == "FontString" then
    e.text = call(o, "GetText") or ""
    e.sw = r1(call(o, "GetStringWidth"))
    e.uw = r1(call(o, "GetUnboundedStringWidth"))
    local cut = call(o, "IsTruncated")
    if cut ~= nil then e.trunc = cut and true or false end
    local wrap = call(o, "CanWordWrap")
    if wrap ~= nil then e.wrap = wrap and true or false end
    e.maxLines = call(o, "GetMaxLines")
    e.lines = call(o, "GetNumLines")
    local font, size = call(o, "GetFont")
    e.font, e.size = font, r1(size)
    -- the font OBJECT behind it: a family (ours, or Blizzard's fallback) draws every alphabet whatever file
    -- GetFont names (the roman member)
    local obj = call(o, "GetFontObject")
    if obj then
      e.fontObject = call(obj, "GetName")
      local kind = W.FontKind(obj)
      if kind then e.family = kind end
    end
    if key then
      e.key = key
      local t = ns.locales[ns.uiLang]
      e.tr = (t ~= nil and t[key] ~= nil) and true or false
    end
  end
  list[#list + 1] = e
end

-- Every font string under o that the named walk did not reach, so none escapes the report.
local function Sweep(list, seen, o, name, depth)
  if depth > 12 then return end
  local regions = { call(o, "GetRegions") }
  local n = 0
  for _, r in ipairs(regions) do
    if not seen[r] and call(r, "GetObjectType") == "FontString" then
      n = n + 1
      Record(list, seen, r, name .. ".text" .. n, name)
    end
  end
  local kids = { call(o, "GetChildren") }
  for i, k in ipairs(kids) do
    Sweep(list, seen, k, seen[k] or (name .. ".child" .. i), depth + 1)
  end
end

-- The panel as it is drawn right now.
local function Snapshot()
  local list, seen = {}, {}
  local function add(o, name, parent, key) Record(list, seen, o, name, parent, key) end
  local function switchRow(row, n, key)
    add(row, n, "panel")
    add(row.icon, n .. ".icon", n)
    if row.icon then add(row.icon.text, n .. ".icon.label", n .. ".icon") end
    add(row.text, n .. ".label", n, key)
    add(row.switch, n .. ".switch", n)
    if row.switch then add(row.switch.knob, n .. ".switch.knob", n .. ".switch") end
  end
  local function checkRow(row, n, key)
    add(row, n, "panel")
    add(row.box, n .. ".box", n)
    add(row.text, n .. ".label", n, key)
  end
  local enabled = ChatTranslatorDB.enabled ~= false
  add(frame, "panel", nil)
  add(ui.logo, "header.logo", "panel")
  add(ui.title, "header.title", "panel")
  -- the line under the title: the version (no L[] key) or "Off"
  add(ui.version, "header.version", "panel", (not enabled) and "Off" or nil)
  add(ui.power, "header.power", "panel")
  local p = list[#list]
  if p and p.name == "header.power" then
    p.on, p.color, p.rgb = ui.power.on and true or false, ui.power.colorName, Rgb(ui.power.color)
  end
  add(ui.power.icon, "header.power.icon", "header.power")
  add(ui.close, "header.close", "panel")
  add(ui.close.text, "header.close.label", "header.close")
  add(ui.langHeader, "lang.header", "panel")
  add(ui.langHeader.text, "lang.header.label", "lang.header", "Your language")
  add(ui.langHeader.line, "lang.header.line", "lang.header")
  for _, tile in ipairs(ui.tiles) do
    local n = "tile." .. tile.code
    add(tile, n, "panel")
    add(tile.badge, n .. ".badge", n)
    add(tile.badgeText, n .. ".badge.label", n .. ".badge")
    add(tile.label, n .. ".label", n, tile.code == "auto" and "Auto" or nil)
    if tile.sub then add(tile.sub, n .. ".sub", n) end
  end
  switchRow(ui.outRow, "switch.out", "Send in English")
  switchRow(ui.inRow, "switch.in", "Auto-translate chat")
  add(ui.more, "more.header", "panel")
  add(ui.more.chevron, "more.header.chevron", "more.header")
  add(ui.more.text, "more.header.label", "more.header", "More")
  add(ui.more.line, "more.header.line", "more.header")
  checkRow(ui.bothRow, "more.row.share", "Share my original with other Chat-Translator users")
  add(ui.channelsCaption, "more.caption", "panel", "Chats with a line underneath")
  for _, row in ipairs(ui.channelRows) do
    checkRow(row, "more.row.channels." .. row.key, CHANNEL_LABELS[row.key])
  end
  add(ui.sourcesCaption, "more.sources.caption", "panel", "Languages with a line in English underneath")
  for _, row in ipairs(ui.sourceRows) do
    checkRow(row, "more.row.sources." .. row.code, nil)
  end
  checkRow(ui.indicatorRow, "more.row.indicator", "Indicator on the chat box")
  checkRow(ui.minimapRow, "more.row.minimap", "Minimap button")
  Sweep(list, seen, frame, "panel", 0)
  return {
    lang = ns.uiLang, strings = ns.locales[ns.uiLang] ~= nil, enabled = enabled, moreOpen = moreOpen,
    open = moreOpen and true or false, bodyAlpha = r2(call(ui.body, "GetAlpha")),
    frame = Box(frame), scale = r1(call(frame, "GetEffectiveScale")), elements = list,
  }
end

-- /ct dump all: the panel in every UI language, More closed and open. The pack is loaded the way a tile click
-- loads it (out of combat only); its strings then draw the panel. Returns { [code] = { pack, uiLang, strings,
-- closed, open } } and the count. The caller restores the UI language and More.
local function SnapshotLanguages()
  local panels, n = {}, 0
  local codes = { "en" }
  for _, code in ipairs(CT.LANG_ORDER) do codes[#codes + 1] = code end
  for _, code in ipairs(codes) do
    local status = "none"
    if code ~= "en" and CT.Packs then
      status = CT.Packs.Status(code)
      if status == "loadable" then
        if InCombatLockdown and InCombatLockdown() then
          status = "COMBAT"
        else
          CT.Packs.Load(code, "dump")
          status = CT.Packs.Status(code)
        end
      end
    end
    ns.SetUILanguage(code)
    local entry = { pack = status, uiLang = ns.uiLang, strings = ns.locales[code] ~= nil }
    moreOpen = false
    Panel.Refresh()
    entry.closed = Snapshot()
    moreOpen = true
    Panel.Refresh()
    entry.open = Snapshot()
    panels[code] = entry
    n = n + 1
  end
  return panels, n
end

-- Fills dump.ui (the state a player sees), dump.panel (a snapshot as the panel is now), dump.fontTest and
-- dump.fontInfo (the font self-test, Core/Widgets.lua W.FontSelfTest) and, when all is true, dump.panels (every
-- UI language). Returns the number of languages snapshotted (0 without all).
function Panel.Probe(dump, all)
  local db = ChatTranslatorDB
  local state = { built = frame ~= nil, shown = Panel.IsShown(), moreOpen = moreOpen, uiLang = ns.uiLang }
  local count = 0
  -- the self-test first and on its own: an error in it is recorded and the panel probe still runs
  local tested, test, info = pcall(W.FontSelfTest)
  if tested then
    dump.fontTest, dump.fontInfo = test, info
  else
    dump.fontTestError = tostring(test)
  end
  local hadPos = db.panel ~= nil        -- Build() makes an empty position table; the dump leaves none behind
  Build()
  local wasShown = frame:IsShown() and true or false
  local prevMore, prevUi = moreOpen, ns.uiLang
  local ok, err = pcall(function()
    if not wasShown then frame:Show() end         -- OnShow redraws; an error there still reaches the restore
    Panel.Refresh()
    dump.panel = Snapshot()
    if all then dump.panels, count = SnapshotLanguages() end
  end)
  -- the restore runs whatever happened above, and a failing redraw cannot leave the panel shown
  moreOpen, ns.uiLang = prevMore, prevUi
  local redrawn, redrawErr = pcall(Panel.Refresh)
  if not wasShown then frame:Hide() end
  if ok and not redrawn then ok, err = false, redrawErr end
  if not hadPos and type(db.panel) == "table" and next(db.panel) == nil then db.panel = nil end
  if not ok then dump.probeError = tostring(err) end

  -- what the panel shows (read after the restore, so it is the player's state)
  state.box = dump.panel and dump.panel.frame or nil
  state.w, state.h = r1(call(frame, "GetWidth")), r1(call(frame, "GetHeight"))
  state.scale = r1(call(frame, "GetEffectiveScale"))
  if UIParent then
    state.parent = { w = r1(call(UIParent, "GetWidth")), h = r1(call(UIParent, "GetHeight")),
      scale = r1(call(UIParent, "GetEffectiveScale")) }
  end
  state.tiles = {}
  for i, tile in ipairs(ui.tiles) do
    state.tiles[i] = { code = tile.code, lit = tile.lit and true or false, dim = tile.dim and true or false }
    if tile.lit then state.litTile = tile.code end
  end
  local function sw(row)
    return { on = row.on and true or false, switchOn = row.switch.on and true or false, knobX = r1(row.switch.knobX),
      label = call(row.text, "GetText") }
  end
  state.switches = { out = sw(ui.outRow), ["in"] = sw(ui.inRow) }
  -- the power button and what the header says (Chat-Translator on or off)
  state.enabled = db.enabled ~= false
  state.power = { shown = Drawn(ui.power), on = ui.power.on and true or false, color = ui.power.colorName,
    rgb = Rgb(ui.power.color), box = Box(ui.power) }
  state.header = { line = call(ui.version, "GetText"), off = not state.enabled, color = Rgb({ call(ui.version, "GetTextColor") }),
    bodyAlpha = r2(call(ui.body, "GetAlpha")) }
  state.checks = { share = ui.bothRow.on and true or false, indicator = ui.indicatorRow.on and true or false,
    minimap = ui.minimapRow.on and true or false, channels = {} }
  for _, row in ipairs(ui.channelRows) do state.checks.channels[row.key] = row.on and true or false end
  state.checks.sources = {}
  for _, row in ipairs(ui.sourceRows) do state.checks.sources[row.code] = row.on and true or false end

  -- the indicator on the chat box
  local ind = CT.Indicator and CT.Indicator.button
  state.indicator = { built = ind ~= nil, visible = CT.Indicator and CT.Indicator.IsVisible() and true or false }
  if ind then
    state.indicator.shown = call(ind, "IsShown") and true or false
    state.indicator.text = ind.Text and call(ind.Text, "GetText") or nil
  end
  -- the minimap button: where it sits (angle and distance from the minimap centre) and whether it is grey
  local mb = _G["ChatTranslatorMinimapButton"]
  state.minimap = { built = mb ~= nil, hide = type(db.minimap) == "table" and db.minimap.hide == true or false }
  if mb then
    state.minimap.shown = call(mb, "IsShown") and true or false
    if mb.icon then state.minimap.desaturated = call(mb.icon, "IsDesaturated") end
    local _, _, _, x, y = call(mb, "GetPoint", 1)
    if type(x) == "number" and type(y) == "number" then
      state.minimap.angle = r1(math.deg(math.atan2(y, x)) % 360)
      state.minimap.radius = r1(math.sqrt(x * x + y * y))
    end
  end
  state.settingsCategory = Panel.settingsCategory ~= nil
  state.bindings = {
    header = BINDING_HEADER_CHATTRANSLATOR,
    toggleOut = BINDING_NAME_CHATTRANSLATOR_TOGGLE_OUT,
    panel = BINDING_NAME_CHATTRANSLATOR_PANEL,
  }
  if type(GetBindingKey) == "function" then
    state.bindings.toggleOutKey = GetBindingKey("CHATTRANSLATOR_TOGGLE_OUT")
    state.bindings.panelKey = GetBindingKey("CHATTRANSLATOR_PANEL")
  end
  state.hookErrors = {}
  for k, v in pairs(dump.hookErrors or {}) do state.hookErrors[k] = v end
  dump.ui = state
  return count, ok
end

-------------------------------------------------------------------------------
-- Blizzard Settings > AddOns > Chat-Translator: one line and a button that opens the panel
-------------------------------------------------------------------------------

function Panel.RegisterSettings()
  if not (Settings and Settings.RegisterCanvasLayoutCategory and Settings.RegisterAddOnCategory) then return false end
  local canvas = CreateFrame("Frame", "ChatTranslatorSettingsCanvas")
  canvas:Hide()
  local text = W.Text(canvas, S.size.body)
  text:SetPoint("TOPLEFT", canvas, "TOPLEFT", 16, -16)
  text:SetPoint("TOPRIGHT", canvas, "TOPRIGHT", -16, -16)
  text:SetWordWrap(true)
  if text.SetMaxLines then text:SetMaxLines(4) end
  text:SetJustifyH("LEFT")
  local button = W.TextButton(canvas, function() Panel.Toggle() end)   -- a second click closes what the first opened
  button:SetPoint("TOPLEFT", text, "BOTTOMLEFT", 0, -12)
  button:SetWidth(280)
  canvas.text, canvas.button = text, button
  local function refresh()
    text:SetText(L["Type in your language, the chat gets English. Every setting is in the Chat-Translator panel."])
    button:SetLabel(L["Open the Chat-Translator panel"])
  end
  canvas.OnRefresh = refresh
  refresh()
  local ok, category = pcall(Settings.RegisterCanvasLayoutCategory, canvas, "Chat-Translator")
  if not ok or not category then return false end
  pcall(Settings.RegisterAddOnCategory, category)
  Panel.settingsCategory = category
  Panel.settingsCanvas = canvas
  return true
end

function Panel.OnLogin()
  Panel.RegisterSettings()
end
