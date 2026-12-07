-- Chat-Translator - Core/History.lua: ElvUI ChatHistory coexistence.
--
-- Bug: ElvUI DisplayChatHistory replays old CHAT_MSG_* through message filters. CT used to
-- translate those lines and cache glosses by historical lineID. After /reload, live messages
-- reuse the same lineID space and pulled foreign glosses from that cache (e.g. an old party
-- line under a new whisper).
--
-- Contract:
--   1. During ElvUI history replay Incoming.Filter is silent (Incoming.historyReplay).
--   2. Live glosses are stored on ElvCharacterDB.ChatHistoryLog[n][54] when ElvUI saves.
--   3. On history display, after each restored line, [54] is AddMessage'd under it.
local _, ns = ...
local CT = ChatTranslator

CT.History = {}
local History = CT.History

local GLOSS_FIELD = 54
local hooked = false

local function Incoming()
  return CT.Incoming
end

local function ElvChat()
  local E = ElvUI and ElvUI[1]
  return E and E:GetModule("Chat", true) or nil
end

-- Build time|event|player|text -> gloss for one DisplayChatHistory pass.
local function GlossMap(data)
  local map = {}
  if type(data) ~= "table" then return map end
  for _, d in ipairs(data) do
    if type(d) == "table" and type(d[GLOSS_FIELD]) == "string" and d[GLOSS_FIELD] ~= "" then
      local key = tostring(d[51] or "") .. "\0" .. tostring(d[50] or "") .. "\0"
        .. tostring(d[2] or "") .. "\0" .. tostring(d[1] or "")
      map[key] = d[GLOSS_FIELD]
    end
  end
  return map
end

local function LookupGloss(map, event, text, playerName, historyTime)
  if not map then return nil end
  local key = tostring(historyTime or "") .. "\0" .. tostring(event or "") .. "\0"
    .. tostring(playerName or "") .. "\0" .. tostring(text or "")
  return map[key]
end

function History.HookElvUI()
  if hooked then return true end
  local CH = ElvChat()
  if not (CH and CH.DisplayChatHistory and CH.SaveChatHistory and CH.ChatFrame_MessageEventHandler) then
    return false
  end
  hooked = true

  local In = Incoming()
  local glossMap
  local origDisplay = CH.DisplayChatHistory
  CH.DisplayChatHistory = function(self)
    if In then
      In.historyReplay = true
      In.ClearCache()
      In.ClearGlossStash()
    end
    if CT.Both and CT.Both.ClearPending then CT.Both.ClearPending() end
    glossMap = GlossMap(ElvCharacterDB and ElvCharacterDB.ChatHistoryLog)
    origDisplay(self)
    glossMap = nil
    if In then
      In.historyReplay = false
      In.ClearCache()
      In.ClearGlossStash()
    end
  end

  local origHandler = CH.ChatFrame_MessageEventHandler
  CH.ChatFrame_MessageEventHandler = function(self, frame, event, arg1, arg2, arg3, arg4, arg5, arg6, arg7, arg8, arg9, arg10, arg11, arg12, arg13, arg14, arg15, arg16, arg17, isHistory, historyTime, historyName, historyBTag)
    origHandler(self, frame, event, arg1, arg2, arg3, arg4, arg5, arg6, arg7, arg8, arg9, arg10, arg11, arg12, arg13, arg14, arg15, arg16, arg17, isHistory, historyTime, historyName, historyBTag)
    if isHistory ~= "ElvUI_ChatHistory" then return end
    local gloss = LookupGloss(glossMap, event, arg1, arg2, historyTime)
    if type(gloss) == "string" and gloss ~= "" and frame and frame.AddMessage then
      local c = CT.GLOSS_COLOR or { r = 0.96, g = 0.97, b = 1 }
      frame:AddMessage(gloss, c.r, c.g, c.b)
    end
  end

  hooksecurefunc(CH, "SaveChatHistory", function(_, event, ...)
    local InMod = Incoming()
    if not InMod or not InMod.TakeGlossForSave then return end
    local text, playerName = ...
    local lineID = select(11, ...)
    local gloss = InMod.TakeGlossForSave(event, text, playerName, lineID)
    if not gloss then return end
    local data = ElvCharacterDB and ElvCharacterDB.ChatHistoryLog
    if type(data) ~= "table" or #data == 0 then return end
    local last = data[#data]
    if type(last) == "table" and last[50] == event and last[1] == text then
      last[GLOSS_FIELD] = gloss
    end
  end)

  return true
end

function History.OnLogin()
  if History.HookElvUI() then return end
  -- ElvUI may load after CT: retry a few times.
  local tries, frame = 0, CreateFrame("Frame")
  frame:SetScript("OnUpdate", function(self, elapsed)
    self.t = (self.t or 0) + elapsed
    if self.t < 0.5 then return end
    self.t = 0
    tries = tries + 1
    if History.HookElvUI() or tries >= 20 then
      self:SetScript("OnUpdate", nil)
    end
  end)
end
