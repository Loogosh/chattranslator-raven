-- Chat-Translator - Core/Widgets.lua: the style tokens and the drawn controls the settings panel is built
-- from (Core/Panel.lua). Hand-rolled, no libraries: one white pixel texture (Interface\Buttons\WHITE8x8)
-- behind BackdropTemplate for every surface, light and edges instead of art - a gradient sheen over a flat
-- fill, a hairline where a surface begins, a drawn ON state (gold edge + warm fill) for what is selected.
--
-- House rule for every text (Adam): a font string that holds variable or translated text is bounded on
-- BOTH sides - a LEFT and a RIGHT anchor - and either wraps inside its row or ends in an ellipsis
-- (SetWordWrap(false)). A font string with one anchor sizes itself to its text and walks over its
-- neighbour. Every control below anchors its label that way; W.Text leaves the anchors to the caller
-- and Tests/test_panel.py checks each one.
--
-- Fonts: every font string here is drawn through a FONT FAMILY object (W.ApplyFont), the way Blizzard's own UI
-- and the chat frame draw: one file per alphabet, and the game picks the member per glyph, so "Русский",
-- "한국어", "简体中文" and "繁體中文" draw on every client, next to Latin, in any label. A raw SetFont draws one
-- file only, and the Forever beta showed why that is not enough (docs/DEVIATIONS.md "Fonts"). The section
-- "Fonts" below has the members, the fallbacks and the self-test /ct dump runs.
--
-- Depends on Core/Namespace.lua and Locales/Locale.lua only; nothing here reads ChatTranslatorDB.
local _, ns = ...
local CT = ChatTranslator

local W = {}
CT.Widgets = W

-------------------------------------------------------------------------------
-- Style tokens
-------------------------------------------------------------------------------

local S = {
  -- the dark warm surfaces (Mimic's palette): window, raised rows, hover, sunken boxes, hairlines
  bg       = { 0.082, 0.075, 0.059, 0.97 },
  bgTop    = { 0.110, 0.100, 0.080, 0.97 },     -- the sheen's top, a shade over bg
  bgFoot   = { 0.062, 0.056, 0.044, 0.97 },     -- the sheen's foot
  raised   = { 0.122, 0.106, 0.082, 1 },
  raised2  = { 0.165, 0.145, 0.110, 1 },
  sunken   = { 0.055, 0.050, 0.040, 1 },
  line     = { 0.227, 0.196, 0.149, 1 },
  border   = { 0, 0, 0, 1 },
  -- the game's own gold (#ffd100) for what is selected and what can be pressed; a dimmer gold for labels
  gold     = { 1.0, 0.82, 0.0 },
  goldDim  = { 0.643, 0.541, 0.188 },
  litFill  = { 0.20, 0.165, 0.075, 1 },         -- the warm fill of a selected tile
  -- ink
  text     = { 0.910, 0.886, 0.840 },
  muted    = { 0.604, 0.565, 0.514 },
  faint    = { 0.430, 0.390, 0.340 },
  -- states
  green    = { 0.30, 0.78, 0.35 },
  greenDim = { 0.16, 0.42, 0.20 },
  grey     = { 0.30, 0.28, 0.25 },
  red      = { 0.87, 0.30, 0.28 },
  knob     = { 0.93, 0.91, 0.87 },
  gloss    = { 0.62, 0.62, 0.72 },              -- the colour of the line under English chat, as in chat
  -- the client's standard face (the roman FRIZQT__.TTF on a Latin client): only W.ApplyFont's last resort uses it
  font     = STANDARD_TEXT_FONT or "Fonts\\FRIZQT__.TTF",
  size     = { title = 14, body = 12, small = 11, tiny = 10, badge = 12 },
  pad      = 12,
}
W.Style = S

local WHITE = "Interface\\Buttons\\WHITE8x8"
local CHEVRON = "Interface\\ChatFrame\\ChatFrameExpandArrow"   -- Blizzard_Menu/MenuVariants.lua:36
local BACKDROP = { bgFile = WHITE, edgeFile = WHITE, edgeSize = 1 }

local function unpack4(c, alpha)
  return c[1], c[2], c[3], alpha or c[4] or 1
end
W.Unpack = unpack4

-------------------------------------------------------------------------------
-- Fonts
--
-- Measured in the Forever beta (1.60.1.70205, enUS client, 5 Oct 2026; docs/DEVIATIONS.md "Fonts"): a label
-- drawn with a raw SetFont("Fonts\\FRIZQT__.TTF") shows Russian, Korean and Chinese as empty boxes, and a raw
-- SetFont to Fonts\2002.ttf or Fonts\blei00d.TTF draws nothing at all on that client - not even Latin -
-- while the chat frame draws Hangul fine through Blizzard's FontFamily objects. So every font string of the
-- panel and the Settings canvas is drawn through a family of our own, made with CreateFontFamily(name,
-- members) (Blizzard_APIDocumentationGenerated/FontDocumentation.lua; a member is CreateFontFamilyMemberInfo
-- { alphabet, file, height, flags }). The members are those of SystemFont_Shadow_Med1, the family behind
-- GameFontNormal and GameFontHighlight (Blizzard_Fonts_Shared/Shared/Fonts.xml:275, Shared/FontStyles.xml:50
-- and :62): the same five files and the same height offsets from roman. No shadow: the panel's look.
-- One object per size and flags, made once (W.Font). Colours stay on each font string (SetTextColor).
-- A client without CreateFontFamily gets Blizzard's own family object nearest in size (FALLBACK below);
-- only when none of those exists the raw standard face (S.font) - the one raw SetFont of the panel.
-------------------------------------------------------------------------------

local FAMILY_MEMBERS = {
  { alphabet = "roman",              file = "Fonts\\FRIZQT__.TTF",     offset = 0 },
  { alphabet = "korean",             file = "Fonts\\2002.TTF",         offset = 0 },
  { alphabet = "simplifiedchinese",  file = "Fonts\\ARKai_T.ttf",      offset = 3 },
  { alphabet = "traditionalchinese", file = "Fonts\\blei00d.TTF",      offset = 3 },
  { alphabet = "russian",            file = "Fonts\\FRIZQT___CYR.TTF", offset = 0 },
}
W.FAMILY_MEMBERS = FAMILY_MEMBERS

-- Blizzard's family objects nearest each size the panel uses (Shared/FontStyles.xml: GameFontHighlight 12,
-- GameFontHighlightSmall 10, GameFontHighlightSmall2 11, GameFontHighlightMedium 14, GameFontHighlightLarge 16).
local FALLBACK = {
  [9]  = { "GameFontHighlightExtraSmall", "GameFontHighlightSmall", "GameFontHighlight" },
  [10] = { "GameFontHighlightSmall", "GameFontHighlight" },
  [11] = { "GameFontHighlightSmall2", "GameFontHighlightSmall", "GameFontHighlight" },
  [12] = { "GameFontHighlight" },
  [14] = { "GameFontHighlightMedium", "GameFontHighlightLarge", "GameFontHighlight" },
  [18] = { "GameFontHighlightLarge", "GameFontHighlightMedium", "GameFontHighlight" },
}
local FALLBACK_NAMES = {}
for _, list in pairs(FALLBACK) do for _, n in ipairs(list) do FALLBACK_NAMES[n] = true end end

local families = {}       -- "size|flags" -> our family object, or false when none could be made
local ours = {}           -- our family object -> true

local function isFont(o)
  return type(o) == "table" and type(o.GetFont) == "function"
end

function W.FontName(size, flags)
  return "ChatTranslatorFont" .. tostring(size) .. ((flags or "") ~= "" and string.gsub(flags, "[^%w]", "") or "")
end

-- Our family object for a size (and flags, default ""), made on first use; nil without CreateFontFamily.
function W.Font(size, flags)
  size, flags = size or S.size.body, flags or ""
  local key = size .. "|" .. flags
  local f = families[key]
  if f ~= nil then return f or nil end
  f = nil
  if type(CreateFontFamily) == "function" then
    local name = W.FontName(size, flags)
    if isFont(_G[name]) then
      f = _G[name]
    else
      local members = {}
      for i, m in ipairs(FAMILY_MEMBERS) do
        members[i] = { alphabet = m.alphabet, file = m.file, height = size + m.offset, flags = flags }
      end
      local ok, obj = pcall(CreateFontFamily, name, members)
      if ok and isFont(obj) then f = obj end
    end
  end
  families[key] = f or false
  if f then ours[f] = true end
  return f
end

-- Blizzard's family object nearest a size, or nil.
function W.FallbackFont(size)
  for _, n in ipairs(FALLBACK[size] or FALLBACK[S.size.body]) do
    if isFont(_G[n]) then return _G[n] end
  end
  return nil
end

-- "family" (ours), "blizzard" (a GameFontHighlight* fallback) or nil for a font object.
function W.FontKind(obj)
  if obj == nil then return nil end
  if ours[obj] then return "family" end
  local ok, name = pcall(function() return obj:GetName() end)
  if ok and name and FALLBACK_NAMES[name] then return "blizzard" end
  return nil
end

-- Draws fs in the panel's font of that size; returns how: "family", "blizzard" or "raw".
function W.ApplyFont(fs, size, flags)
  size = size or S.size.body
  local obj, how = W.Font(size, flags), "family"
  if not obj then obj, how = W.FallbackFont(size), "blizzard" end
  if obj and fs.SetFontObject then
    fs:SetFontObject(obj)
    return how
  end
  -- the documented last resort (no family API and no Blizzard family object): one file, Latin only
  fs:SetFont(S.font, size, flags or "")
  return "raw"
end

-- The font self-test of /ct dump (Core/Panel.lua Panel.Probe): how wide each sample is laid out (a) through
-- our body-size family, (b) in each raw candidate file, (c) through GameFontHighlight, measured on a scratch
-- font string that is never seen (alpha 0). 0 or nil = nothing laid out. A box for a missing glyph has a
-- width too, so a width says the text was laid out, not that it was drawn; comparing the family's width with
-- the raw files' tells which member the family used. Raw files are measured at the height the family gives
-- their alphabet (body, +3 for the Chinese files), so a member's width equals the family's.
-- Returns test { [sample] = { family = w, raw = { [file] = w }, game = w } } and info (sizes, members,
-- SetFont answers).
W.SELFTEST_SAMPLES = { "Русский", "한국어", "简体中文", "繁體中文", "Deutsch" }
W.SELFTEST_RAW = {
  { file = "FRIZQT__.TTF", offset = 0 }, { file = "FRIZQT___CYR.TTF", offset = 0 },
  { file = "2002.TTF", offset = 0 }, { file = "2002.ttf", offset = 0 }, { file = "2002B.TTF", offset = 0 },
  { file = "ARKai_T.ttf", offset = 3 }, { file = "ARHei.ttf", offset = 3 }, { file = "ARKai_C.ttf", offset = 3 },
  { file = "blei00d.TTF", offset = 3 }, { file = "bHEI00M.TTF", offset = 3 }, { file = "bHEI01B.TTF", offset = 3 },
  { file = "bKAI00M.TTF", offset = 3 },
}
local scratch

local function measure(fs, text)
  fs:SetText(text)
  local w
  if fs.GetUnboundedStringWidth then w = fs:GetUnboundedStringWidth() end
  if type(w) ~= "number" and fs.GetStringWidth then w = fs:GetStringWidth() end
  if type(w) ~= "number" then return nil end
  return math.floor(w * 10 + 0.5) / 10
end

function W.FontSelfTest()
  local size = S.size.body
  local family = W.Font(size)
  local game = _G.GameFontHighlight
  local info = { size = size, api = type(CreateFontFamily) == "function", source = family and "family" or "none",
    family = family and W.FontName(size) or nil, members = {}, rawSize = {}, rawOk = {} }
  if family and family.GetFontObjectForAlphabet then
    for _, m in ipairs(FAMILY_MEMBERS) do
      local ok, member = pcall(family.GetFontObjectForAlphabet, family, m.alphabet)
      if ok and isFont(member) then
        local file, height = member:GetFont()
        info.members[m.alphabet] = { file = file, height = height }
      end
    end
  end
  if not scratch then
    local holder = CreateFrame("Frame", nil, UIParent)
    holder:SetSize(1, 1)
    holder:SetPoint("BOTTOMLEFT", UIParent, "BOTTOMLEFT", 0, 0)
    holder:SetAlpha(0)
    scratch = holder:CreateFontString(nil, "OVERLAY")
    -- SetText on a font string without a font errors ("Font not set"), even for ""
    W.ApplyFont(scratch, size)
    scratch.holder = holder
  end
  local fs = scratch
  scratch.holder:Show()           -- shown but invisible: a hidden string may not be laid out
  local test = {}
  -- the holder is hidden again whatever happens in the loop; an error is passed on to Panel.Probe's guard
  local done, err = pcall(function()
    for _, sample in ipairs(W.SELFTEST_SAMPLES) do
      local row = { raw = {} }
      fs:SetText("")
      if family then fs:SetFontObject(family); row.family = measure(fs, sample) end
      if isFont(game) then fs:SetText(""); fs:SetFontObject(game); row.game = measure(fs, sample) end
      for _, c in ipairs(W.SELFTEST_RAW) do
        local h = size + c.offset
        info.rawSize[c.file] = h
        fs:SetText("")
        local ok, answer = pcall(fs.SetFont, fs, "Fonts\\" .. c.file, h, "")
        info.rawOk[c.file] = ok and answer ~= false
        -- a refused file leaves the previous font on the string: its width would be another file's
        if info.rawOk[c.file] then row.raw[c.file] = measure(fs, sample) end
      end
      test[sample] = row
    end
  end)
  pcall(fs.SetText, fs, "")
  scratch.holder:Hide()
  if not done then error(err, 0) end
  return test, info
end

-------------------------------------------------------------------------------
-- Depth: a gradient over a flat fill, a hairline where a surface begins
-------------------------------------------------------------------------------

-- WoW's VERTICAL gradient takes the BOTTOM colour first. SetGradient/CreateColor exist on the three target
-- clients; an older one gets the flat top colour.
function W.Sheen(frame, top, bottom)
  local t = frame:CreateTexture(nil, "BACKGROUND", nil, 1)
  t:SetAllPoints(frame)
  t:SetTexture(WHITE)
  if t.SetGradient and CreateColor then
    t:SetGradient("VERTICAL", CreateColor(unpack4(bottom)), CreateColor(unpack4(top)))
  else
    t:SetColorTexture(unpack4(top))
  end
  return t
end

function W.TopEdge(frame, color, alpha)
  local t = frame:CreateTexture(nil, "BORDER")
  t:SetPoint("TOPLEFT", frame, "TOPLEFT", 1, -1)
  t:SetPoint("TOPRIGHT", frame, "TOPRIGHT", -1, -1)
  t:SetHeight(1)
  local c = color or S.gold
  t:SetColorTexture(c[1], c[2], c[3], alpha or 0.13)
  return t
end

function W.Hairline(parent, color)
  local t = parent:CreateTexture(nil, "ARTWORK")
  t:SetTexture(WHITE)
  t:SetHeight(1)
  t:SetVertexColor(unpack4(color or S.line))
  return t
end

-- A flat fill texture (bars, knobs, glyph strokes).
function W.Fill(parent, color, layer)
  local t = parent:CreateTexture(nil, layer or "ARTWORK")
  t:SetTexture(WHITE)
  t:SetVertexColor(unpack4(color or S.text))
  return t
end

-------------------------------------------------------------------------------
-- Surfaces
-------------------------------------------------------------------------------

-- A backdrop frame: fill, 1px edge, sheen and the gold hairline at the top. kind = "Frame" | "Button".
function W.Surface(parent, kind, name, fill, edge)
  local f = CreateFrame(kind or "Frame", name, parent, "BackdropTemplate")
  if f.SetBackdrop then
    f:SetBackdrop(BACKDROP)
    f:SetBackdropColor(unpack4(fill or S.raised))
    f:SetBackdropBorderColor(unpack4(edge or S.border))
  end
  return f
end

-- The panel: the window surface, lit from above.
function W.Panel(parent, name)
  local f = W.Surface(parent, "Frame", name, S.bg, S.border)
  W.Sheen(f, S.bgTop, S.bgFoot)
  W.TopEdge(f)
  return f
end

-------------------------------------------------------------------------------
-- Text
-------------------------------------------------------------------------------

-- A one-line font string in the panel's family font (W.ApplyFont). The CALLER anchors it LEFT and RIGHT
-- (house rule).
function W.Text(parent, size, color)
  local fs = parent:CreateFontString(nil, "OVERLAY")
  W.ApplyFont(fs, size or S.size.body)
  local c = color or S.text
  fs:SetTextColor(c[1], c[2], c[3])
  fs:SetJustifyH("LEFT")
  fs:SetWordWrap(false)
  if fs.SetMaxLines then fs:SetMaxLines(1) end
  return fs
end

function W.Color(fs, c)
  fs:SetTextColor(c[1], c[2], c[3])
end

-- A section label with a hairline under it: "YOUR LANGUAGE". :SetLabel(text).
function W.SectionHeader(parent)
  local f = CreateFrame("Frame", nil, parent)
  f:SetHeight(22)
  local t = W.Text(f, S.size.tiny, S.goldDim)
  t:SetPoint("LEFT", f, "LEFT", 0, 2)
  t:SetPoint("RIGHT", f, "RIGHT", 0, 2)
  local line = W.Hairline(f)
  line:SetPoint("BOTTOMLEFT", f, "BOTTOMLEFT", 0, 0)
  line:SetPoint("BOTTOMRIGHT", f, "BOTTOMRIGHT", 0, 0)
  f.text, f.line = t, line
  function f:SetLabel(text) self.text:SetText(text or "") end
  return f
end

-- The close X: a drawn glyph (the multiplication sign of the panel's own face), gold under the mouse.
function W.CloseX(parent, onClick)
  local b = CreateFrame("Button", nil, parent)
  b:SetSize(22, 22)
  local t = W.Text(b, 18, S.muted)
  t:SetPoint("LEFT", b, "LEFT", 0, 1)
  t:SetPoint("RIGHT", b, "RIGHT", 0, 1)
  t:SetJustifyH("CENTER")
  t:SetText("\195\151")              -- U+00D7
  b.text = t
  b:SetScript("OnEnter", function(self) W.Color(self.text, S.gold) end)
  b:SetScript("OnLeave", function(self) W.Color(self.text, S.muted) end)
  if onClick then b:SetScript("OnClick", onClick) end
  return b
end

-- The power button of the header, left of the X: the power glyph (Media/power.tga, drawn white and tinted here),
-- GREEN while Chat-Translator is on and RED while it is off, a faint plate and a lighter glyph under the mouse.
-- :SetOn(on) draws the state; the owner calls it after every change, so the glyph always follows the saved
-- state. onClick(self) runs on a click (the owner flips the state: a second click undoes the first).
-- tooltip(self) returns the tooltip's line and its colour; the colour and the header line say the state
-- without it.
local POWER = "Interface\\AddOns\\ChatTranslator\\Media\\power"
local POWER_SIZE, POWER_INSET = 22, 3

local function lighter(c, k)
  return { c[1] + (1 - c[1]) * k, c[2] + (1 - c[2]) * k, c[3] + (1 - c[3]) * k, 1 }
end

function W.PowerButton(parent, onClick, tooltip)
  local b = CreateFrame("Button", nil, parent)
  b:SetSize(POWER_SIZE, POWER_SIZE)
  local plate = W.Fill(b, { 1, 1, 1, 0.08 }, "BACKGROUND")
  plate:SetAllPoints(b)
  plate:Hide()
  local icon = b:CreateTexture(nil, "ARTWORK")
  icon:SetTexture(POWER)
  icon:SetPoint("TOPLEFT", b, "TOPLEFT", POWER_INSET, -POWER_INSET)
  icon:SetPoint("BOTTOMRIGHT", b, "BOTTOMRIGHT", -POWER_INSET, POWER_INSET)
  b.icon, b.plate = icon, plate
  b.on, b.hover = true, false

  local function paint(self)
    self.color = self.on and S.green or S.red
    self.colorName = self.on and "green" or "red"
    local c = self.hover and lighter(self.color, 0.3) or self.color
    self.icon:SetVertexColor(unpack4(c, 1))
    if self.hover then self.plate:Show() else self.plate:Hide() end
  end
  local function showTip(self)
    if not (tooltip and GameTooltip) then return end
    local text, c = tooltip(self)
    GameTooltip:SetOwner(self, "ANCHOR_BOTTOM")
    c = c or S.text
    GameTooltip:SetText(text or "", c[1], c[2], c[3], 1, true)
    GameTooltip:Show()
  end
  function b:SetOn(on)
    self.on = on and true or false
    paint(self)
    -- the tooltip of a hovered button follows the new state at once
    if self.hover and GameTooltip and GameTooltip:IsOwned(self) then showTip(self) end
  end
  b:SetScript("OnEnter", function(self) self.hover = true; paint(self); showTip(self) end)
  b:SetScript("OnLeave", function(self)
    self.hover = false
    paint(self)
    if GameTooltip and GameTooltip:IsOwned(self) then GameTooltip:Hide() end
  end)
  if onClick then b:SetScript("OnClick", onClick) end
  paint(b)
  return b
end

-- A text button on a raised surface: label bounded left and right, gold edge under the mouse.
function W.TextButton(parent, onClick)
  local b = W.Surface(parent, "Button", nil, S.raised, S.line)
  b:SetHeight(26)
  W.Sheen(b, S.raised2, S.raised)
  local t = W.Text(b, S.size.body)
  t:SetPoint("LEFT", b, "LEFT", 10, 0)
  t:SetPoint("RIGHT", b, "RIGHT", -10, 0)
  t:SetJustifyH("CENTER")
  b.text = t
  function b:SetLabel(text) self.text:SetText(text or "") end
  b:SetScript("OnEnter", function(self) if self.SetBackdropBorderColor then self:SetBackdropBorderColor(unpack4(S.gold)) end end)
  b:SetScript("OnLeave", function(self) if self.SetBackdropBorderColor then self:SetBackdropBorderColor(unpack4(S.line)) end end)
  if onClick then b:SetScript("OnClick", onClick) end
  return b
end

-------------------------------------------------------------------------------
-- Switch: a pill whose knob slides. Green track = ON, grey = OFF; :SetAccent(onColor, offColor) changes the
-- two colours. :SetOn(on, animate). onToggle(self, on) runs on a click; the owner sets the state back
-- through SetOn, so the drawn state always follows the saved one.
-------------------------------------------------------------------------------

local SWITCH_W, SWITCH_H, KNOB = 40, 20, 16
local SLIDE_SECONDS = 0.12

function W.Switch(parent, onToggle)
  local b = W.Surface(parent, "Button", nil, S.grey, S.border)
  b:SetSize(SWITCH_W, SWITCH_H)
  local knob = W.Fill(b, S.knob)
  knob:SetSize(KNOB, KNOB)
  knob:SetPoint("LEFT", b, "LEFT", 2, 0)
  b.knob = knob
  b.on = false
  b.onColor, b.offColor = S.green, S.grey
  b.knobX = 2

  local function paint(self)
    local c = self.on and self.onColor or self.offColor
    if self.SetBackdropColor then self:SetBackdropColor(unpack4(c)) end
  end
  local function place(self, x)
    self.knobX = x
    self.knob:ClearAllPoints()
    self.knob:SetPoint("LEFT", self, "LEFT", x, 0)
  end
  local function target(on) return on and (SWITCH_W - KNOB - 2) or 2 end

  function b:SetAccent(onColor, offColor)
    self.onColor, self.offColor = onColor or S.green, offColor or S.grey
    paint(self)
  end

  function b:SetOn(on, animate)
    self.on = on and true or false
    paint(self)
    local to = target(self.on)
    if animate and self:IsVisible() and self.knobX ~= to then
      local from, t = self.knobX, 0
      self:SetScript("OnUpdate", function(s, elapsed)
        t = t + (elapsed or 0)
        local k = t / SLIDE_SECONDS
        if k >= 1 then
          place(s, to)
          s:SetScript("OnUpdate", nil)
        else
          place(s, from + (to - from) * k)
        end
      end)
    else
      self:SetScript("OnUpdate", nil)
      place(self, to)
    end
  end
  b:SetOn(false)
  b:SetScript("OnEnter", function(self) if self.SetBackdropBorderColor then self:SetBackdropBorderColor(unpack4(S.gold)) end end)
  b:SetScript("OnLeave", function(self) if self.SetBackdropBorderColor then self:SetBackdropBorderColor(unpack4(S.border)) end end)
  b:SetScript("OnClick", function(self)
    if onToggle then onToggle(self, not self.on) end
  end)
  return b
end

-------------------------------------------------------------------------------
-- The drawn icons of the switch rows (30 x 18 badges)
--   "en":    a badge reading ->EN
--   "lines": two bars, a line of chat and the dim line under it
-------------------------------------------------------------------------------

local ICON_W, ICON_H = 38, 18          -- wide enough for the send row badge "AUTO" or "EN>RU" (0.7.9)

function W.Icon(parent, kind)
  local f = W.Surface(parent, "Frame", nil, S.sunken, S.line)
  f:SetSize(ICON_W, ICON_H)
  f.kind = kind
  if kind == "lines" then
    local a = W.Fill(f, S.text)
    a:SetSize(20, 3)
    a:SetPoint("TOPLEFT", f, "TOPLEFT", 5, -4)
    local b = W.Fill(f, S.gloss)
    b:SetSize(14, 3)
    b:SetPoint("TOPLEFT", f, "TOPLEFT", 5, -11)
    f.bar1, f.bar2 = a, b
  else
    local t = W.Text(f, 9, S.text)
    t:SetPoint("LEFT", f, "LEFT", 1, 0)
    t:SetPoint("RIGHT", f, "RIGHT", -1, 0)
    t:SetJustifyH("CENTER")
    t:SetText("->EN")
    f.text = t
  end
  function f:SetOn(on)
    local edge = on and S.greenDim or S.line
    if self.kind == "lines" then
      self.bar1:SetVertexColor(unpack4(on and S.text or S.faint))
      self.bar2:SetVertexColor(unpack4(on and S.gloss or S.faint))
    else
      W.Color(self.text, on and S.green or S.faint)
    end
    if self.SetBackdropBorderColor then self:SetBackdropBorderColor(unpack4(edge)) end
  end
  f:SetOn(false)
  return f
end

-- A row: icon left, label in the middle (bounded on both sides), switch right. Clicking anywhere on the
-- row toggles, like the switch. :SetOn(on, animate), :SetLabel(text), :SetAccent(on, off).
function W.SwitchRow(parent, iconKind, onToggle)
  local f = W.Surface(parent, "Button", nil, S.raised, S.border)
  f:SetHeight(36)
  W.Sheen(f, S.raised2, S.raised)
  local icon = W.Icon(f, iconKind)
  icon:SetPoint("LEFT", f, "LEFT", 8, 0)
  local switch = W.Switch(f, onToggle)
  switch:SetPoint("RIGHT", f, "RIGHT", -8, 0)
  local t = W.Text(f, S.size.body)
  t:SetPoint("LEFT", icon, "RIGHT", 10, 0)
  t:SetPoint("RIGHT", switch, "LEFT", -10, 0)
  -- a label longer than its field wraps onto a second line inside the 36 px row instead of ending in "..."
  t:SetWordWrap(true)
  if t.SetMaxLines then t:SetMaxLines(2) end
  f.icon, f.switch, f.text = icon, switch, t
  f.on = false
  function f:SetOn(on, animate)
    self.on = on and true or false
    self.icon:SetOn(self.on)
    self.switch:SetOn(self.on, animate)
    W.Color(self.text, self.on and S.text or S.muted)
  end
  function f:SetLabel(text) self.text:SetText(text or "") end
  function f:SetAccent(onColor, offColor) self.switch:SetAccent(onColor, offColor) end
  f:SetScript("OnClick", function(self) if onToggle then onToggle(self.switch, not self.on) end end)
  f:SetScript("OnEnter", function(self) if self.SetBackdropBorderColor then self:SetBackdropBorderColor(unpack4(S.line)) end end)
  f:SetScript("OnLeave", function(self) if self.SetBackdropBorderColor then self:SetBackdropBorderColor(unpack4(S.border)) end end)
  f:SetOn(false)
  return f
end

-------------------------------------------------------------------------------
-- Tile: a badge (two letters, or one Han character) over a native name. The selected tile is lit: gold
-- edge, warm fill, gold badge. :Set(badge, label), :SetLit(on), :SetDim(on). The family font draws every
-- alphabet, so a tile needs no face of its own. :SetSub(text) adds one more small line under the label (the
-- Auto tile: the language Auto stands for on this client). The badge then sits 1 px higher and the label
-- right under it, so the tallest case still ends inside the 56 px tile: without the family font a Han label
-- is drawn at 15 px and the line under it at 12, 6 + 22 + 15 + 12 = 55.
-------------------------------------------------------------------------------

function W.Tile(parent, width, height, onClick)
  local b = W.Surface(parent, "Button", nil, S.raised, S.line)
  b:SetSize(width, height)
  W.Sheen(b, S.raised2, S.raised)
  local badge = W.Surface(b, "Frame", nil, S.sunken, S.line)
  badge:SetSize(30, 22)
  badge:SetPoint("TOP", b, "TOP", 0, -7)
  local bt = W.Text(badge, S.size.badge, S.text)
  bt:SetPoint("LEFT", badge, "LEFT", 1, 0)
  bt:SetPoint("RIGHT", badge, "RIGHT", -1, 0)
  bt:SetJustifyH("CENTER")
  -- the label spans the tile minus 2 px each side: "简体中文" through the family is drawn at 10 + 3 px
  -- (ARKai_T member), about 54 px (measured 41.7 px at 10 in the beta), so the field is TILE_W - 4 = 56 px
  local label = W.Text(b, S.size.tiny, S.muted)
  label:SetPoint("TOPLEFT", badge, "BOTTOMLEFT", -(width - 30) / 2 + 2, -4)
  label:SetPoint("TOPRIGHT", badge, "BOTTOMRIGHT", (width - 30) / 2 - 2, -4)
  label:SetJustifyH("CENTER")
  b.badge, b.badgeText, b.label = badge, bt, label
  b.lit, b.dim = false, false

  local function paint(self, hover)
    local edge = self.lit and S.gold or (hover and S.goldDim or S.line)
    if self.SetBackdropBorderColor then self:SetBackdropBorderColor(unpack4(edge)) end
    if self.SetBackdropColor then self:SetBackdropColor(unpack4(self.lit and S.litFill or S.raised)) end
    W.Color(self.badgeText, self.lit and S.gold or S.text)
    W.Color(self.label, self.lit and S.text or S.muted)
    if self.sub then W.Color(self.sub, self.lit and S.gold or S.muted) end
    if self.badge.SetBackdropBorderColor then
      self.badge:SetBackdropBorderColor(unpack4(self.lit and S.goldDim or S.line))
    end
  end
  function b:Set(badgeText, labelText)
    self.badgeText:SetText(badgeText or "")
    self.label:SetText(labelText or "")
  end
  function b:SetSub(text)
    if not self.sub then
      local sub = W.Text(self, S.size.tiny, S.muted)
      sub:SetPoint("TOPLEFT", label, "BOTTOMLEFT", 0, 0)
      sub:SetPoint("TOPRIGHT", label, "BOTTOMRIGHT", 0, 0)
      sub:SetJustifyH("CENTER")
      self.sub = sub
      badge:ClearAllPoints()
      badge:SetPoint("TOP", self, "TOP", 0, -6)
      label:ClearAllPoints()
      label:SetPoint("TOPLEFT", badge, "BOTTOMLEFT", -(width - 30) / 2 + 2, 0)
      label:SetPoint("TOPRIGHT", badge, "BOTTOMRIGHT", (width - 30) / 2 - 2, 0)
    end
    self.sub:SetText(text or "")
    paint(self, false)
  end
  function b:SetLit(on) self.lit = on and true or false; paint(self, false) end
  function b:SetDim(on) self.dim = on and true or false; self:SetAlpha(self.dim and 0.4 or 1) end
  b:SetScript("OnEnter", function(self) paint(self, true) end)
  b:SetScript("OnLeave", function(self) paint(self, false) end)
  if onClick then b:SetScript("OnClick", onClick) end
  paint(b, false)
  return b
end

-------------------------------------------------------------------------------
-- CheckRow: a small drawn box and a label (bounded). :SetOn(on), :SetLabel(text). lines (default 1): a
-- label that may wrap onto that many lines; the row is 22 px plus 12 per extra line.
-------------------------------------------------------------------------------

function W.CheckRow(parent, onToggle, lines)
  lines = lines or 1
  local b = CreateFrame("Button", nil, parent)
  b:SetHeight(22 + 12 * (lines - 1))
  local box = W.Surface(b, "Frame", nil, S.sunken, S.line)
  box:SetSize(14, 14)
  box:SetPoint("LEFT", b, "LEFT", 4, 0)
  local mark = W.Fill(box, S.gold)
  mark:SetPoint("TOPLEFT", box, "TOPLEFT", 3, -3)
  mark:SetPoint("BOTTOMRIGHT", box, "BOTTOMRIGHT", -3, 3)
  mark:Hide()
  local t = W.Text(b, S.size.small, S.muted)
  t:SetPoint("LEFT", box, "RIGHT", 8, 0)
  t:SetPoint("RIGHT", b, "RIGHT", -4, 0)
  if lines > 1 then
    t:SetWordWrap(true)
    if t.SetMaxLines then t:SetMaxLines(lines) end
  end
  b.box, b.mark, b.text = box, mark, t
  b.on = false
  function b:SetOn(on)
    self.on = on and true or false
    if self.on then self.mark:Show() else self.mark:Hide() end
    W.Color(self.text, self.on and S.text or S.muted)
    if self.box.SetBackdropBorderColor then self.box:SetBackdropBorderColor(unpack4(self.on and S.goldDim or S.line)) end
  end
  function b:SetLabel(text) self.text:SetText(text or "") end
  b:SetScript("OnEnter", function(self) if self.box.SetBackdropBorderColor then self.box:SetBackdropBorderColor(unpack4(S.gold)) end end)
  b:SetScript("OnLeave", function(self) self:SetOn(self.on) end)
  b:SetScript("OnClick", function(self) if onToggle then onToggle(self, not self.on) end end)
  b:SetOn(false)
  return b
end

-------------------------------------------------------------------------------
-- Disclosure: the "MORE" header with a chevron; a second click closes what the first opened.
-- :SetOpen(open), :SetLabel(text). onClick(self) runs on a click; the owner flips the state.
-------------------------------------------------------------------------------

function W.Disclosure(parent, onClick)
  local b = CreateFrame("Button", nil, parent)
  b:SetHeight(22)
  local chevron = b:CreateTexture(nil, "ARTWORK")
  chevron:SetTexture(CHEVRON)
  chevron:SetSize(12, 12)
  chevron:SetPoint("LEFT", b, "LEFT", 2, 0)
  chevron:SetVertexColor(unpack4(S.goldDim))
  local t = W.Text(b, S.size.tiny, S.goldDim)
  t:SetPoint("LEFT", chevron, "RIGHT", 6, 0)
  t:SetPoint("RIGHT", b, "RIGHT", 0, 0)
  local line = W.Hairline(b)
  line:SetPoint("BOTTOMLEFT", b, "BOTTOMLEFT", 0, 0)
  line:SetPoint("BOTTOMRIGHT", b, "BOTTOMRIGHT", 0, 0)
  b.chevron, b.text, b.line = chevron, t, line
  b.open = false
  function b:SetOpen(open)
    self.open = open and true or false
    -- the arrow points right while closed, down while open
    if self.chevron.SetRotation then self.chevron:SetRotation(self.open and -math.pi / 2 or 0) end
  end
  function b:SetLabel(text) self.text:SetText(text or "") end
  b:SetScript("OnEnter", function(self) W.Color(self.text, S.gold); self.chevron:SetVertexColor(unpack4(S.gold)) end)
  b:SetScript("OnLeave", function(self) W.Color(self.text, S.goldDim); self.chevron:SetVertexColor(unpack4(S.goldDim)) end)
  if onClick then b:SetScript("OnClick", onClick) end
  b:SetOpen(false)
  return b
end
