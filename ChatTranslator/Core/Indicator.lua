-- Chat-Translator - Core/Indicator.lua: the state indicator on the chat edit box (docs/SPEC.md 7.5).
-- A small button at the right end of the active edit box. "RU>EN" in green = what you type goes out
-- in English; "RU" in grey = sent as typed. Click toggles; a second click toggles back (house rule 5).
-- The text field has a left AND a right anchor, no wrap, one line (house rule 4).
--
-- Blizzard's edit box sets its text insets in ChatFrameEditBoxMixin:UpdateHeader()
-- (Blizzard_ChatFrameBase/Shared/ChatFrameEditBox.lua:613, the SetTextInsets call at line 710:
-- SetTextInsets(15 + header widths, 13, 0, 0)). Chat-Translator post-hooks UpdateHeader and widens the right
-- inset by 50 while the indicator is shown, so the player's text never runs under it.
local _, ns = ...
local L = ns.L

ChatTranslator.Indicator = {}
local Indicator = ChatTranslator.Indicator

local WIDTH, HEIGHT, INSET = 46, 16, 50
local ON_COLOR = { 0.4, 1.0, 0.4 }
local OFF_COLOR = { 0.6, 0.6, 0.6 }
local FLASHES, FLASH_PERIOD, FLASH_PEAK = 2, 0.4, 0.75   -- two blinks, 0.8 s in all, in the tag's own colour

local button          -- the ChatTranslatorIndicator frame, created on login
local activeBox       -- the edit box the indicator is anchored to
local lastBox, lastShown   -- the box the indicator left last, and whether it was showing then (a press closes the
                           -- box before the box reports the lost focus, so the press is read from these)
local baseInset = setmetatable({}, { __mode = "k" })   -- editBox -> Blizzard's own right inset
-- editBox -> the chat the player was typing in (chat type, whisper target, channel), noted while the box has the
-- keyboard: closing the box resets it to the sticky type, so the box a click reopens gets it back (0.7.9).
local typing = setmetatable({}, { __mode = "k" })
local pendingFlash = false   -- a language was picked; blink the next time the indicator shows

-------------------------------------------------------------------------------
-- Text insets (house rule 4 for the player's own text)
-------------------------------------------------------------------------------

local function ApplyInsets(editBox)
  if not editBox or not (editBox.GetTextInsets and editBox.SetTextInsets) then return end
  local l, r, t, b = editBox:GetTextInsets()
  if type(r) ~= "number" then return end
  local base = baseInset[editBox]
  if base == nil then base = r; baseInset[editBox] = r end
  local shown = button and button:IsShown() and activeBox == editBox
  local want = base + (shown and INSET or 0)
  if r ~= want then editBox:SetTextInsets(l, want, t, b) end
end

-------------------------------------------------------------------------------
-- State
-------------------------------------------------------------------------------

-- Auto on an English client: nothing of what the player types is translated, but chat in other languages is
-- (lines under it). The indicator then reads "AUTO" in green, so the player sees the addon is on.
function Indicator.IsAuto()
  local db = ChatTranslatorDB
  return db ~= nil and db.lang == "en" and not db.langSet and db.inbound ~= false
end

function Indicator.IsVisible()
  if not ChatTranslatorDB or not ChatTranslatorDB.indicator then return false end
  -- the master switch off (0.3) keeps the tag: it reads a grey OFF, and a click turns the addon on again (0.7.15)
  local lang = ChatTranslatorDB.lang
  if not Indicator.IsAuto() and (lang == "en" or not ChatTranslator.HasData(lang)) then return false end
  if not activeBox then return false end
  if activeBox.IsShown and not activeBox:IsShown() then return false end
  return true
end

function Indicator.Code()
  local code = string.upper(tostring(ChatTranslatorDB and ChatTranslatorDB.lang or ""))
  return string.sub(code, 1, 2)
end

-------------------------------------------------------------------------------
-- The blink after a language change (0.3.1)
-------------------------------------------------------------------------------

local function StopFlash()
  if not button then return end
  button:SetScript("OnUpdate", nil)
  button.Flash:SetAlpha(0)
  button.Flash:Hide()
end

-- A glow behind the code, in the code's own colour, that rises and falls FLASHES times, then goes away.
local function FlashUpdate(self, elapsed)
  self.flashTime = self.flashTime + (elapsed or 0)
  if self.flashTime >= FLASHES * FLASH_PERIOD then
    StopFlash()
    return
  end
  local phase = (self.flashTime % FLASH_PERIOD) / FLASH_PERIOD
  self.Flash:SetAlpha(FLASH_PEAK * 0.5 * (1 - math.cos(phase * 2 * math.pi)))
end

local function PlayFlash()
  pendingFlash = false
  local _, lit = Indicator.TagText()
  local c = lit and ON_COLOR or OFF_COLOR                     -- the tag's own colour: green when lit, grey when not
  if button.Flash.SetColorTexture then button.Flash:SetColorTexture(c[1], c[2], c[3], 1) end
  button.flashTime = 0
  button.Flash:SetAlpha(0)
  button.Flash:Show()
  button:SetScript("OnUpdate", FlashUpdate)
end

-- A language was picked (panel tile, /ct lang): the indicator blinks so the new code is seen. The chat box is
-- usually closed at that moment, so the blink waits for the next time the indicator shows. Back to English
-- there is no indicator, and nothing waits.
function Indicator.Flash()
  pendingFlash = ChatTranslatorDB ~= nil and ChatTranslatorDB.lang ~= "en"
  Indicator.Update()
end

function Indicator.IsFlashPending() return pendingFlash end

-- The click catcher (see Create) shows with the button and goes one frame after it, so the press that closed the
-- box still lands on it.
local function SyncCatcher()
  local c = button and button.Catcher
  if not c then return end
  if button:IsShown() then
    c:Show()
  elseif C_Timer and C_Timer.After then
    C_Timer.After(0, function() if not button:IsShown() then c:Hide() end end)
  else
    c:Hide()
  end
end

-- What the tag says, and whether it is lit (green): also the badge of the panel's send row (Core/Panel.lua), so
-- the panel follows every click on the tag (0.7.9).
function Indicator.TagText()
  local db = ChatTranslatorDB
  if not db then return "->EN", false end
  if db.enabled == false then return "OFF", false end          -- paused by the tag or the settings (0.7.15)
  local code = Indicator.Code()
  if Indicator.IsAuto() then
    local to = db.sendLang
    if db.out and db.way == "from_en" and to and ChatTranslator.LANGS[to] then
      return "EN>" .. string.upper(string.sub(to, 1, 2)), true
    end
    return "AUTO", true
  end
  if db.lang == "en" then return "->EN", db.out and true or false end
  if db.out and db.way == "from_en" then return "EN>" .. code, true end
  if db.out and db.way == "auto" then return "AUTO", true end
  if db.out then return code .. ">EN", true end
  return code, false
end

function Indicator.Update()
  if not button then return end
  if not Indicator.IsVisible() then
    StopFlash()
    button:Hide()
    SyncCatcher()
    if activeBox then ApplyInsets(activeBox) end
    return
  end
  local text, lit = Indicator.TagText()
  local c = lit and ON_COLOR or OFF_COLOR
  button.Text:SetText(text)
  button.Text:SetTextColor(c[1], c[2], c[3])
  button:Show()
  SyncCatcher()
  ApplyInsets(activeBox)
  if pendingFlash then PlayFlash() end
end

-- What a click on the indicator does: the next step of the cycle (Outgoing.Click); from OFF it turns the addon on
-- again.
-- The press took the keyboard from the chat box, and an empty box closes when that happens. The player is typing:
-- the box comes back, with the cursor in it, so the new way shows on the tag at once (Adam, 14 Nov 2026).
local function KeepOpen(box)
  if not box then return end
  local was = typing[box]
  local function reopen()
    if box.IsShown and not box:IsShown() then
      local activate = (ChatFrameUtil and ChatFrameUtil.ActivateChat) or ChatEdit_ActivateChat
      if type(activate) == "function" then pcall(activate, box) end
      -- back in the chat the player was typing in (party, guild, a whisper ...), not the box's default
      if was and was.chatType and box.SetAttribute then
        box:SetAttribute("chatType", was.chatType)
        box:SetAttribute("tellTarget", was.tellTarget)
        box:SetAttribute("channelTarget", was.channelTarget)
        if type(box.UpdateHeader) == "function" then pcall(box.UpdateHeader, box)
        elseif type(ChatEdit_UpdateHeader) == "function" then pcall(ChatEdit_UpdateHeader, box) end
      end
    elseif box.SetFocus then
      box:SetFocus()
    end
  end
  if C_Timer and C_Timer.After then C_Timer.After(0, reopen) else reopen() end
end

local lastPress = -1
function Indicator.Press()
  local now = GetTime and GetTime() or 0
  if now - lastPress < 0.3 then return end      -- one press, even if two of the paths below see it
  lastPress = now
  -- shift-click: the settings (0.7.9: for an English reader's AUTO tag too)
  if type(IsShiftKeyDown) == "function" and IsShiftKeyDown() then
    if ChatTranslator.Panel and ChatTranslator.Panel.Toggle then ChatTranslator.Panel.Toggle() end
    return
  end
  ChatTranslator.Outgoing.Click(Indicator.IsAuto())
  KeepOpen(activeBox or lastBox)
end

function Indicator.Tooltip()
  if ChatTranslatorDB.enabled == false then
    return L["Chat-Translator is paused: chat is not translated and messages are sent as typed. Click to turn it on again. Shift-click: settings."]
  end
  -- AUTO pauses on the next click, unless the player has just turned the addon on again (Outgoing.Click)
  local resumed = ChatTranslator.Outgoing.JustResumed and ChatTranslator.Outgoing.JustResumed()
  if Indicator.IsAuto() then
    local to = ChatTranslatorDB.sendLang
    if ChatTranslatorDB.out and ChatTranslatorDB.way == "from_en" and to and ChatTranslator.LANGS[to] then
      return string.format(L["Chat-Translator: what you type in English is sent in %s. Click: the next language, then Auto. Shift-click: settings."], ChatTranslator.LangName and ChatTranslator.LangName(to) or to)
    end
    if not resumed then
      return L["Chat-Translator: Auto is on. Chat in other languages is translated for you. Click: pause Chat-Translator. Shift-click: settings."]
    end
    return L["Chat-Translator: Auto is on. Chat in other languages is translated for you. Click: send in another language. Shift-click: settings."]
  end
  local lang = ChatTranslatorDB.lang
  local name = ChatTranslator.LangName and ChatTranslator.LangName(lang) or lang
  if ChatTranslatorDB.out and ChatTranslatorDB.way == "from_en" then
    return string.format(L["Chat-Translator: what you type in English is sent in %s. Click: both ways, by itself. Shift-click: settings."], name)
  end
  if ChatTranslatorDB.out and ChatTranslatorDB.way == "auto" and not resumed then
    return string.format(L["Chat-Translator: AUTO, your language is sent in English and English in %s. Click: pause Chat-Translator. Shift-click: settings."], name)
  end
  if ChatTranslatorDB.out and ChatTranslatorDB.way == "auto" then
    return string.format(L["Chat-Translator: AUTO, your language is sent in English and English in %s. Click: your language to English. Shift-click: settings."], name)
  end
  if ChatTranslatorDB.out then
    return L["Chat-Translator: what you type in your language is sent in English. Click: the other way round. Shift-click: settings."]
  end
  return L["Chat-Translator: messages are sent as typed. Click to send in English."]
end

-------------------------------------------------------------------------------
-- Anchoring to the active edit box
-------------------------------------------------------------------------------

-- The chat edit box template is toplevel="true" on the DIALOG strata (ChatFrameEditBox.xml:3): a
-- click raises it above every sibling, so a UIParent child would end up under its background. The
-- indicator is therefore a CHILD of the active edit box, two frame levels above it.
local function Attach(editBox)
  activeBox = editBox
  if button and editBox then
    if button.SetParent then button:SetParent(editBox) end
    if button.SetFrameLevel and editBox.GetFrameLevel then
      local level = editBox:GetFrameLevel()
      if type(level) == "number" then button:SetFrameLevel(level + 2) end
    end
    button:ClearAllPoints()
    button:SetPoint("RIGHT", editBox, "RIGHT", -8, 0)
  end
  Indicator.Update()
end

local function Detach(editBox)
  if activeBox == editBox then
    lastBox, lastShown = editBox, (button and button:IsShown()) and true or false
    StopFlash()
    if button then button:Hide() end
    SyncCatcher()
    ApplyInsets(editBox)
    activeBox = nil
  end
end

-- After Blizzard's UpdateHeader: its right inset is the new base, then Chat-Translator's widening goes on top.
local function AfterUpdateHeader(editBox)
  if not editBox or not editBox.ctHooked then return end
  if editBox.HasFocus and editBox:HasFocus() and editBox.GetAttribute then
    typing[editBox] = { chatType = editBox:GetAttribute("chatType"), tellTarget = editBox:GetAttribute("tellTarget"),
      channelTarget = editBox:GetAttribute("channelTarget") }
  end
  if editBox.GetTextInsets then
    local _, r = editBox:GetTextInsets()
    if type(r) == "number" then baseInset[editBox] = r end
  end
  ApplyInsets(editBox)
end

local globalHeaderHooked = false   -- Classic Era: ChatEdit_UpdateHeader(editBox) is a global function

local function HookEditBox(editBox)
  if not editBox or editBox.ctHooked then return end
  editBox.ctHooked = true
  if editBox.HookScript then
    editBox:HookScript("OnShow", function(self) Attach(self) end)
    editBox:HookScript("OnHide", function(self) Detach(self) end)
    -- In the game a press anywhere but on the text takes the keyboard focus from the chat box, and the box closes
    -- at once. A press on the indicator is caught right there: the focus is lost while the left button is down
    -- and the pointer is on the indicator (Enter, Escape or a click elsewhere never are both).
    editBox:HookScript("OnEditFocusLost", function(self)
      if not button then return end
      local showing = activeBox == self and button:IsShown()
      local justClosed = activeBox == nil and lastBox == self and lastShown
      if not (showing or justClosed) then return end
      if not (IsMouseButtonDown and IsMouseButtonDown("LeftButton")) then return end
      if button.IsMouseOver and button:IsMouseOver() then Indicator.Press() end
    end)
    editBox:HookScript("OnMouseUp", function(self, mouseButton)
      if not (button and button.clicksThrough) or activeBox ~= self or not button:IsShown() then return end
      if mouseButton ~= nil and mouseButton ~= "LeftButton" then return end
      if button.IsMouseOver and button:IsMouseOver() then Indicator.Press() end
    end)
  end
  if hooksecurefunc then
    if type(editBox.UpdateHeader) == "function" then
      hooksecurefunc(editBox, "UpdateHeader", AfterUpdateHeader)
    elseif not globalHeaderHooked and type(ChatEdit_UpdateHeader) == "function" then
      globalHeaderHooked = true
      hooksecurefunc("ChatEdit_UpdateHeader", AfterUpdateHeader)
    end
  end
  if editBox.IsShown and editBox:IsShown() then Attach(editBox) end
end

-------------------------------------------------------------------------------
-- Creation and login
-------------------------------------------------------------------------------

local function Create()
  local b = CreateFrame("Button", "ChatTranslatorIndicator", UIParent)
  b:SetSize(WIDTH, HEIGHT)
  b:SetFrameStrata("DIALOG")
  if b.EnableMouse then b:EnableMouse(true) end
  if b.RegisterForClicks then b:RegisterForClicks("LeftButtonUp") end

  -- no background box (Adam, 13 Nov 2026): the code stands on the chat box as plain text

  -- the blink after a language change: above the background, under the text
  local flash = b:CreateTexture(nil, "ARTWORK")
  if flash.SetAllPoints then flash:SetAllPoints(b) end
  if flash.SetColorTexture then
    flash:SetColorTexture(ON_COLOR[1], ON_COLOR[2], ON_COLOR[3], 1)
  elseif flash.SetTexture then
    flash:SetTexture(ON_COLOR[1], ON_COLOR[2], ON_COLOR[3], 1)
  end
  if flash.SetBlendMode then flash:SetBlendMode("ADD") end
  flash:SetAlpha(0)
  flash:Hide()
  b.Flash = flash

  local text = b:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
  text:SetPoint("LEFT", b, "LEFT", 3, 0)
  text:SetPoint("RIGHT", b, "RIGHT", -3, 0)
  text:SetJustifyH("CENTER")
  if text.SetWordWrap then text:SetWordWrap(false) end
  if text.SetMaxLines then text:SetMaxLines(1) end
  b.Text = text

  -- A click on the indicator must not close the chat box. The chat box closes when the keyboard focus leaves it,
  -- and in the game a press on any other frame takes the focus, so the box (and this button with it) is gone
  -- before the click lands. The button therefore takes no clicks: they fall through to the chat box under it, which
  -- keeps the focus, and the box's own mouse-up (HookEditBox) checks whether the pointer is on the button. The
  -- button still takes the pointer, so the tooltip shows. A client without SetMouseClickEnabled clicks the button.
  if b.SetMouseClickEnabled then
    b:SetMouseClickEnabled(false)
    b.clicksThrough = true
  end
  b:SetScript("OnClick", function() Indicator.Press() end)
  -- a slightly larger target than the text, and the text lights up white under the pointer
  if b.SetHitRectInsets then b:SetHitRectInsets(-4, -4, -4, -4) end
  b:SetScript("OnEnter", function(self)
    if self.Text and self.Text.SetTextColor then self.Text:SetTextColor(1, 1, 1) end
    if GameTooltip and GameTooltip.SetOwner then
      GameTooltip:SetOwner(self, "ANCHOR_TOP")
      GameTooltip:SetText(Indicator.Tooltip(), 1, 1, 1, 1, true)
      GameTooltip:Show()
    end
  end)
  b:SetScript("OnLeave", function()
    if GameTooltip and GameTooltip.Hide then GameTooltip:Hide() end
    Indicator.Update()                                       -- back to green or grey
  end)
  b:Hide()

  -- The click catcher (13 Nov 2026): the game takes the keyboard focus from the chat box at the press and closes
  -- the box at once, and the button goes with the box, so the button itself never sees the press. The catcher lies
  -- over the button but belongs to UIParent on a higher strata: it stays a frame longer than the box, gets the
  -- press, and hands the pointer on to the button's tooltip.
  local c = CreateFrame("Button", "ChatTranslatorIndicatorClick", UIParent)
  c:SetFrameStrata("FULLSCREEN_DIALOG")
  if c.EnableMouse then c:EnableMouse(true) end
  c:SetAllPoints(b)
  if c.SetHitRectInsets then c:SetHitRectInsets(-4, -4, -4, -4) end
  c:SetScript("OnMouseDown", function(_, mouseButton)
    if mouseButton ~= nil and mouseButton ~= "LeftButton" then return end
    if b:IsShown() or (activeBox == nil and lastShown) then Indicator.Press() end
  end)
  c:SetScript("OnEnter", function() local f = b:GetScript("OnEnter") if f then f(b) end end)
  c:SetScript("OnLeave", function() local f = b:GetScript("OnLeave") if f then f(b) end end)
  c:Hide()
  b.Catcher = c
  return b
end

function Indicator.OnLogin()
  if not button then button = Create() end
  Indicator.button = button
  for i = 1, (NUM_CHAT_WINDOWS or 10) do
    HookEditBox(_G["ChatFrame" .. i .. "EditBox"])
  end
  Indicator.Update()
end

-- For tests and /ct dump.
function Indicator.ActiveBox() return activeBox end
