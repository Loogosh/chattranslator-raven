-- Chat-Translator - Core/Minimap.lua: the minimap button and the addon compartment entry.
-- Hand-rolled like Mimic's (no LibDBIcon: the addon ships no libraries, and this one has survived square
-- and oversized minimaps). Left click opens the settings panel (Core/Panel.lua; a second click closes it).
-- Right click hides the button, /ct minimap brings it back; drag moves it, and the angle and distance are
-- kept in ChatTranslatorDB.minimap. The icon is desaturated while Chat-Translator is off (0.3: the panel's
-- power button, /ct off).
local _, ns = ...
local L = ns.L
local CT = ChatTranslator

CT.Minimap = {}
local MinimapButton = CT.Minimap

local ICON = "Interface\\AddOns\\ChatTranslator\\Media\\logo"
local RADIUS, DEFAULT_ANGLE = 80, 200
local MIN_RADIUS, MAX_RADIUS = 70, 160

local button

-- The settings live in their own table, created here and not in Options.DEFAULTS: ApplyDefaults copies a
-- default by reference, and a dragged position must never end up inside the defaults.
local function Settings()
  local db = ChatTranslatorDB
  if type(db.minimap) ~= "table" then db.minimap = { hide = false } end
  return db.minimap
end

local function PositionAt(angle, radius)
  local rad = math.rad(angle)
  radius = radius or RADIUS
  button:ClearAllPoints()
  button:SetPoint("CENTER", Minimap, "CENTER", math.cos(rad) * radius, math.sin(rad) * radius)
end

local function OnUpdateDrag()
  local mx, my = Minimap:GetCenter()
  local px, py = GetCursorPosition()
  local scale = Minimap:GetEffectiveScale()
  if not (mx and px and scale and scale > 0) then return end
  px, py = px / scale, py / scale
  local angle = math.deg(math.atan2(py - my, px - mx))
  local dist = math.sqrt((px - mx) ^ 2 + (py - my) ^ 2)
  local radius = math.max(MIN_RADIUS, math.min(MAX_RADIUS, dist))
  PositionAt(angle, radius)
  local s = Settings()
  s.angle, s.radius = angle, radius
end

-- The one action: the settings panel (a second click closes it). The quick sending switch stays on the
-- chat-box indicator and on /ct out.
function MinimapButton.Action()
  CT.Panel.Toggle()
end

local function OnEnter(self)
  local db = ChatTranslatorDB
  GameTooltip:SetOwner(self, "ANCHOR_LEFT")
  GameTooltip:AddLine("Chat-Translator")
  if db.enabled == false then
    GameTooltip:AddLine(L["Chat-Translator is off"], 1, 0.4, 0.4)
  end
  GameTooltip:AddLine(string.format(L["Your language: %s"], CT.LangName and CT.LangName(db.lang) or tostring(db.lang)), 1, 1, 1)
  if db.lang ~= "en" and db.enabled ~= false then      -- while off nothing is sent in English, so no such line
    GameTooltip:AddLine(db.out and L["Sending in English: ON"] or L["Sending in English: OFF"], 1, 1, 1)
  end
  GameTooltip:AddLine(L["Left-click: open the settings panel"], 1, 1, 1)
  GameTooltip:AddLine(L["Drag to move, right-click to hide"], 0.7, 0.7, 0.7)
  GameTooltip:Show()
end

function MinimapButton.Build()
  if button or not Minimap then return end
  button = CreateFrame("Button", "ChatTranslatorMinimapButton", Minimap)
  button:SetSize(31, 31)
  button:SetFrameStrata("MEDIUM")
  button:SetFrameLevel(8)
  button:RegisterForClicks("LeftButtonUp", "RightButtonUp")
  button:RegisterForDrag("LeftButton")
  button:SetMovable(true)
  local icon = button:CreateTexture(nil, "ARTWORK")
  icon:SetTexture(ICON)
  icon:SetAllPoints()
  button.icon = icon
  button:SetScript("OnMouseDown", function(self) self.icon:SetPoint("CENTER", 1, -1) end)
  button:SetScript("OnMouseUp", function(self) self.icon:ClearAllPoints(); self.icon:SetAllPoints() end)
  button:SetScript("OnDragStart", function(self) self:SetScript("OnUpdate", OnUpdateDrag) end)
  button:SetScript("OnDragStop", function(self) self:SetScript("OnUpdate", nil) end)
  button:SetScript("OnClick", function(self, mouseButton)
    if mouseButton == "RightButton" then
      Settings().hide = true
      self:Hide()
      GameTooltip:Hide()
      CT.Print(L["Chat-Translator: minimap button hidden. Type /ct minimap to bring it back."])
      return
    end
    MinimapButton.Action()
    if GameTooltip:IsOwned(self) then OnEnter(self) end   -- the tooltip shows the new state at once
  end)
  button:SetScript("OnEnter", OnEnter)
  button:SetScript("OnLeave", function() GameTooltip:Hide() end)
  MinimapButton.Refresh()
end

-- Position, visibility and the icon's state from the settings (after login, /ct reset, and every change
-- through Options.Changed).
function MinimapButton.Refresh()
  if not button then return end
  local s = Settings()
  PositionAt(s.angle or DEFAULT_ANGLE, s.radius)
  if s.hide then button:Hide() else button:Show() end
  if button.icon.SetDesaturated then button.icon:SetDesaturated(ChatTranslatorDB.enabled == false) end
end

-- /ct minimap: shows a hidden button, hides a shown one (a second /ct minimap undoes the first).
function MinimapButton.Toggle()
  if not button then MinimapButton.Build() end
  local s = Settings()
  s.hide = not s.hide
  if button then
    if s.hide then button:Hide() else button:Show() end
  end
  CT.Print(s.hide and L["Chat-Translator: minimap button hidden. Type /ct minimap to bring it back."]
    or L["Chat-Translator: minimap button shown."])
  if CT.Panel and CT.Panel.Refresh then CT.Panel.Refresh() end   -- the panel's "Minimap button" row follows
end

function MinimapButton.OnLogin()
  MinimapButton.Build()
end

-- Addon compartment (the drop-down next to the minimap on retail and WoW: Forever): ## AddonCompartmentFunc
function ChatTranslator_CompartmentClick()
  MinimapButton.Action()
end
