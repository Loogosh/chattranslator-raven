-- Chat-Translator - Core/History.lua
-- Only silences Incoming during ElvUI DisplayChatHistory replay (lineID cache poison).
-- Does NOT persist glosses into ChatHistoryLog.
local _, ns = ...
local CT = ChatTranslator

CT.History = {}
local History = CT.History

local hooked = false

local function Incoming()
  return CT.Incoming
end

local function ElvChat()
  local E = ElvUI and ElvUI[1]
  return E and E:GetModule('Chat', true) or nil
end

function History.HookElvUI()
  if hooked then return true end
  local CH = ElvChat()
  if not (CH and CH.DisplayChatHistory) then
    return false
  end
  hooked = true

  local origDisplay = CH.DisplayChatHistory
  CH.DisplayChatHistory = function(self)
    local In = Incoming()
    if In then
      In.historyReplay = true
      if In.ClearCache then In.ClearCache() end
    end
    if CT.Both and CT.Both.ClearPending then CT.Both.ClearPending() end
    origDisplay(self)
    if In then
      In.historyReplay = false
      if In.ClearCache then In.ClearCache() end
    end
  end

  -- Wrap Initialize so the first DisplayChatHistory (end of CH:Initialize) is already silenced.
  if CH.Initialize and not History._initHooked then
    History._initHooked = true
    local origInit = CH.Initialize
    CH.Initialize = function(...)
      History.HookElvUI()
      return origInit(...)
    end
  end

  return true
end

function History.OnAddonLoaded(addon)
  if addon and addon ~= 'ElvUI' and addon ~= 'ChatTranslator' then return end
  History.HookElvUI()
end

function History.OnLogin()
  if History.HookElvUI() then return end
  local tries, frame = 0, CreateFrame('Frame')
  frame:SetScript('OnUpdate', function(self, elapsed)
    self.t = (self.t or 0) + elapsed
    if self.t < 0.5 then return end
    self.t = 0
    tries = tries + 1
    if History.HookElvUI() or tries >= 20 then
      self:SetScript('OnUpdate', nil)
    end
  end)
end
