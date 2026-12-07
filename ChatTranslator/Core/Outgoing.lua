-- Chat-Translator - Core/Outgoing.lua: what the user types goes out in English (docs/SPEC.md 6.5, 7.4;
-- docs/SPEC-0.1.md 7.1). The chat line carries ONLY the English; the original travels as a hidden addon
-- message (Core/Both.lua) and is appended to the chat line only when the user opts in (/ct original on).
--
-- Blizzard's send path, Blizzard_ChatFrameBase/Shared/ChatFrameEditBox.lua:
--   ChatFrameEditBoxBaseMixin:SendText(addHistory)                     lines 291-321
--     self:ParseText(1)          -- slash commands run here and clear the box (lines 265-267)
--     self:OnPreSendText()       -- "Intentionally sequenced after ParseText and before GetText."
--     local type = self:GetChatType(); local text = self:GetText()
--     C_ChatInfo.SendChatMessage(text, type, self.languageID, target)
--   ChatFrameEditBoxMixin:OnPreSendText()                              lines 541-546
--     EventRegistry:TriggerEvent("ChatFrame.OnEditBoxPreSendText", self)
-- Tier 1 listens to that event, rewrites the box with SetText and lets Blizzard send; nothing of
-- Blizzard's is replaced, and the hardware event (Enter) stays Blizzard's.
-- Tier 2 (a client without the event) post-hooks ParseText with hooksecurefunc, which runs at the
-- same point of the sequence (between ParseText(1) and GetText()).
-- The chat type and target are the edit box attributes "chatType", "tellTarget", "channelTarget"
-- (ChatFrameEditBox.lua:14-15, 30-31, 44-45), present on all three clients.
local _, ns = ...
local L = ns.L

ChatTranslator.Outgoing = {}
local Outgoing = ChatTranslator.Outgoing

Outgoing.tier = nil        -- 1 or 2 after OnLogin (SPEC 6.5)
Outgoing.lastSent = nil    -- { english, sent, original, appended, parts, t, lang } or nil (SPEC 7.4); lang = the
                           -- language on the other side of English, for the head of the own-message line
Outgoing.pending = nil     -- { parts, index, chatType, t }: the rest of a split line, waiting in the chat box

-------------------------------------------------------------------------------
-- Helpers
-------------------------------------------------------------------------------

-- Target for the chat type: a player name for WHISPER, a channel number for CHANNEL, else nil.
local function TargetOf(editBox, chatType)
  if not editBox or not editBox.GetAttribute then return nil end
  if chatType == "WHISPER" then
    return editBox:GetAttribute("tellTarget")
  elseif chatType == "CHANNEL" then
    local target = editBox:GetAttribute("channelTarget")
    if type(target) == "string" and not tonumber(target) and GetChannelName then
      local id = GetChannelName(target)
      if type(id) == "number" and id > 0 then return id end
    end
    return tonumber(target) or target
  end
  return nil
end
Outgoing.TargetOf = TargetOf

-- Fits the English into one chat line. ChatTranslatorDB.split on (default ON since 0.4, tested in the game 6 Oct 2026):
-- a line longer than the limit is split by Fit.Split and the parts after the first come back as `rest`;
-- off: Fit.Compose cuts it with "..." as before. Returns out, appended, rest (nil or { part2, part3, ... }).
local function FitLine(translated, original, opts)
  local Fit, Utf8 = ChatTranslator.Fit, ChatTranslator.Utf8
  if ChatTranslatorDB.split and Fit.Split and Utf8 and Utf8.VisibleLen(translated) > Fit.LIMIT then
    local parts = Fit.Split(translated, Fit.LIMIT)
    if #parts > 1 then
      local rest = {}
      for k = 2, #parts do rest[k - 1] = parts[k] end
      return parts[1], false, rest
    end
  end
  local out, appended = Fit.Compose(translated, original, opts)
  return out, appended, nil
end

-------------------------------------------------------------------------------
-- Transform(text, chatType, target, force) -> outText or nil, reason, rest
--   outText nil = send the text unchanged. reason says why, so the caller can tell the user:
--   "en"       the user's language is English: nothing to translate
--   "notmine"  the line is not in the user's language (English typed by a German player): as typed
--   "nopack"   the line IS in the user's language but its pack is not loaded (missing, disabled, combat)
--   "unknown"  the line is in the user's language and no word of it is in the dictionary; outText is
--              the line with only its punctuation made ASCII, or nil
--   "latin"    as "unknown", but the client's transliterator wrote the words in Latin letters (Forever)
--   "same"     every glossed word is its own English ("ok"): as typed
--   "off"      the master switch is off (ChatTranslatorDB.enabled == false): as typed, and no notice
-- force (/ct <text>): the user asked for a translation, so the own-language check is skipped.
-- rest: only with ChatTranslatorDB.split on and an English longer than 255 visible bytes - the parts after
-- outText, which the callers put back into the chat box one by one (Outgoing.QueueRest).
-- Adam's rule: the chat line carries English only. The only ways the user's own words reach the chat
-- are "nopack", "unknown" and "latin", and the callers print a line saying so (never silently).
-------------------------------------------------------------------------------

-- The other way round (0.7.8, the indicator's "EN>DE"): English typed is sent in the user's language, the
-- translation alone. A line typed in the user's own language goes out as typed; a line with no known English word
-- too, with the same notice as any line that could not be translated.
local function Reverse(text, to)
  local Engine = ChatTranslator.Engine
  local lang = to or ChatTranslatorDB.lang
  if not Engine.CanTranslate("en", lang) and ChatTranslator.Packs then ChatTranslator.Packs.Want(lang, "send") end
  if Engine.LooksLike(text, lang) then return nil, "notmine" end
  if not Engine.CanTranslate("en", lang) then return nil, "nopack" end
  local translated, stats = Engine.Translate(text, "en", lang)
  stats = stats or {}
  if type(translated) ~= "string" or (stats.hit or 0) == 0 then return nil, "unknown" end
  if not stats.changed then return nil, "same" end
  local out, appended, rest = FitLine(translated, text, { appendOriginal = false })
  Outgoing.lastSent = { english = translated, sent = out, original = text, appended = appended and true or false,
    parts = rest and (#rest + 1) or 1, t = GetTime and GetTime() or 0, lang = lang }
  if rest then return out, nil, rest end
  return out
end

function Outgoing.Transform(text, chatType, target, force)
  local Engine, Fit = ChatTranslator.Engine, ChatTranslator.Fit
  if not (Engine and Engine.Translate and Engine.CanTranslate and Fit and Fit.Compose) then return nil, "en" end
  if type(text) ~= "string" or text == "" then return nil, "notmine" end
  if ChatTranslatorDB.enabled == false then return nil, "off" end
  local lang = ChatTranslatorDB.lang
  if lang == "en" then
    -- an English reader (0.7.9): the AUTO tag's "EN>DE" sends English in the language picked there
    local to = ChatTranslatorDB.sendLang
    if not force and ChatTranslatorDB.way == "from_en" and to and ChatTranslator.LANGS[to] then return Reverse(text, to) end
    return nil, "en"
  end
  if not ChatTranslator.LANGS[lang or ""] then return nil, "en" end
  -- the way (0.7.8): EN>DE sends English in the user's language; AUTO does that for every line that is not in the
  -- user's own language, and a line that is goes on to English below
  local way = ChatTranslatorDB.way
  if not force and (way == "from_en" or (way == "auto" and not Engine.LooksLike(text, lang))) then
    return Reverse(text)
  end
  -- 1. the user's language must translate to English (LooksLike needs no pack for its script and
  --    stopword tests, so a missing pack is still told apart from English typed by the user)
  if not Engine.CanTranslate(lang, "en") then
    if force or Engine.LooksLike(text, lang) then return nil, "nopack" end
    return nil, "notmine"
  end
  -- 2. only text written in the user's own language (plain English goes out as typed)
  if not force and not Engine.LooksLike(text, lang) then return nil, "notmine" end
  -- 3. translate
  local translated, stats = Engine.Translate(text, lang, "en")
  stats = stats or {}
  if type(translated) ~= "string" then return nil, "unknown" end
  if (stats.hit or 0) == 0 then
    if stats.changed then
      -- no known word, but the client's transliterator put unknown words in Latin letters ("latin")
      local out, _, rest = FitLine(translated, text)
      return out, ((stats.tiers and stats.tiers.translit or 0) > 0) and "latin" or "unknown", rest
    end
    return nil, "unknown"
  end
  if not stats.changed then return nil, "same" end
  -- 4. fit into 255 visible bytes (or split, see FitLine); the original is appended only when the user
  --    opted in and it fits
  local out, appended, rest = FitLine(translated, text, { appendOriginal = ChatTranslatorDB.original == true })
  -- 5. the companion addon message goes BEFORE the chat line so the receiver has it in time
  if ChatTranslatorDB.both and ChatTranslator.Both and ChatTranslator.Both.Announce then
    ChatTranslator.Both.Announce(lang, text, chatType, target)
  end
  -- 6. remember for Incoming's own-message line (SPEC 7.3.2). `sent` is the text as it leaves the
  --    box; it differs from `english` only when Fit had to truncate or split the translation.
  Outgoing.lastSent = { english = translated, sent = out, original = text, appended = appended and true or false,
    parts = rest and (#rest + 1) or 1, t = GetTime and GetTime() or 0, lang = lang }
  if rest then return out, nil, rest end
  return out
end

-------------------------------------------------------------------------------
-- The rest of a split line goes back into the chat box (fix/RECOMMENDATION.md 2.1 and rank 5;
-- fix/platform.md 1.5-1.6). Blizzard sends one message per Enter, and SAY, YELL, CHANNEL (and probably
-- GUILD) need a keypress for each send, so part 1 goes out on the user's Enter as before and part 2 waits
-- in the box for the next Enter - a real keypress on every channel. Blizzard_ChatFrameBase/Shared/:
--   ChatFrameEditBox.lua:416-440  SendMessage: SendText(1), then ClearChat() empties and hides the box,
--                                 so the box is reopened one frame later from C_Timer.After(0)
--   ChatFrameEditBox.lua:548-559  ClearChat: ResetChatTypeToSticky (:69-71) keeps a sticky type and its
--                                 tellTarget / channelTarget for the reopened box
--   ChatFrameUtil.lua:433-487     OpenChat(text, chatFrame): activates the frame's box with `text`
--   ChatTypeInfoConstants.lua:10, :15, :47  YELL, EMOTE, RAID_WARNING are not sticky (sticky = 0), so
--                                 the reopened text starts with their slash command
-- Era has no ChatFrameUtil; ChatFrame_OpenChat(text, chatFrame) is the same call there.
-- When that Enter comes, OnPreSend finds the text in Outgoing.pending and lets it go as it is (it is
-- English already; Engine.LooksLike says the same for the Latin-script languages).
-------------------------------------------------------------------------------

local REOPEN_SLASH = { YELL = "/y ", EMOTE = "/e ", RAID_WARNING = "/rw " }

function Outgoing.Reopen(editBox, chatType, text)
  local open = (ChatFrameUtil and ChatFrameUtil.OpenChat) or ChatFrame_OpenChat
  if type(open) ~= "function" or type(text) ~= "string" or text == "" then return end
  local chatFrame = editBox and (editBox.chatFrame or (editBox.GetParent and editBox:GetParent())) or nil
  open((REOPEN_SLASH[chatType] or "") .. text, chatFrame)
end

-- Put parts[index] into the chat box after Blizzard has cleared it; parts after it follow on later Enters.
function Outgoing.QueueRest(editBox, chatType, parts, index)
  local text = parts and parts[index]
  if not text then Outgoing.pending = nil; return end
  Outgoing.pending = { parts = parts, index = index, chatType = chatType, t = GetTime and GetTime() or 0 }
  if C_Timer and C_Timer.After then
    C_Timer.After(0, function() Outgoing.Reopen(editBox, chatType, text) end)
  end
end

-------------------------------------------------------------------------------
-- Mode toggle (SPEC 7.4, house rule 5: the second click turns it back off)
-------------------------------------------------------------------------------

function Outgoing.Set(on)
  ChatTranslatorDB.out = on and true or false
  ChatTranslatorDB.way = "to_en"              -- "Send in English" on or off is your language to English
  if ChatTranslatorDB.out then
    ChatTranslator.Print(L["Chat-Translator: sending in English is ON"])
  else
    ChatTranslator.Print(L["Chat-Translator: sending in English is OFF"])
  end
  -- the indicator, the minimap button and the panel follow
  if ChatTranslator.Options and ChatTranslator.Options.Changed then
    ChatTranslator.Options.Changed()
  elseif ChatTranslator.Indicator and ChatTranslator.Indicator.Update then
    ChatTranslator.Indicator.Update()
  end
end

function Outgoing.Toggle()
  Outgoing.Set(not ChatTranslatorDB.out)
end

-- The chat box indicator's click (0.7.8): "DE>EN" (your language sent in English) -> "EN>DE" (English sent in
-- your language) -> "AUTO" (both, by what is typed) -> "OFF" (0.7.15) -> "DE>EN". Sending as typed is the panel's
-- switch.
local NEXT_WAY = { to_en = "from_en", from_en = "auto", auto = "to_en" }

-- OFF on the tag (0.7.15) is the master switch: the whole addon pauses, and the way, sendLang and out stay as they
-- were, so the click that turns it on again resumes there. The tag then reads what it read before OFF (often AUTO);
-- the click after that goes on to the start of the cycle instead of back to OFF.
local justResumed = false

function Outgoing.JustResumed() return justResumed end

local function Changed()
  local CT = ChatTranslator
  if CT.Options and CT.Options.Changed then
    CT.Options.Changed()
  elseif CT.Indicator and CT.Indicator.Update then
    CT.Indicator.Update()
  end
end

function Outgoing.Pause()
  justResumed = false
  if ChatTranslator.Options and ChatTranslator.Options.SetEnabled then
    ChatTranslator.Options.SetEnabled(false)
  else
    ChatTranslatorDB.enabled = false
    Changed()
  end
end

function Outgoing.Resume()
  justResumed = true
  if ChatTranslator.Options and ChatTranslator.Options.SetEnabled then
    ChatTranslator.Options.SetEnabled(true)
  else
    ChatTranslatorDB.enabled = true
    Changed()
  end
end

-- One click on the tag: OFF turns the addon on again; otherwise the next step of the reader's cycle.
function Outgoing.Click(english)
  if ChatTranslatorDB.enabled == false then
    Outgoing.Resume()
  elseif english then
    Outgoing.CycleEnglish()
  else
    Outgoing.Cycle()
  end
end

-- An English reader's AUTO tag (0.7.9): AUTO -> "EN>xx" for each language read lately (the newest first; every
-- installed language when none was read yet) -> AUTO. The pack of the language picked is loaded at once.
function Outgoing.CycleEnglish()
  local CT, db = ChatTranslator, ChatTranslatorDB
  local recent = type(db.recentPacks) == "table" and db.recentPacks or {}
  local list = {}
  for code, t in pairs(recent) do
    if CT.LANGS[code] and code ~= "en" and type(t) == "number" then list[#list + 1] = code end
  end
  table.sort(list, function(a, b)
    if recent[a] ~= recent[b] then return recent[a] > recent[b] end
    return a < b
  end)
  if #list == 0 and CT.Packs and CT.Packs.Installed then
    for _, code in ipairs(CT.Packs.Installed()) do
      if code ~= "en" then list[#list + 1] = code end
    end
  end
  local sending = db.out and db.way == "from_en" and db.sendLang and CT.LANGS[db.sendLang]
  local resumed = justResumed
  justResumed = false
  if not sending and not resumed then              -- AUTO -> OFF (0.7.15)
    Outgoing.Pause()
    return
  end
  local nextCode
  if sending then
    for i, code in ipairs(list) do
      if code == db.sendLang then nextCode = list[i + 1] break end
    end
  else
    nextCode = list[1]
  end
  db.out = true
  if nextCode then
    db.way, db.sendLang = "from_en", nextCode
    if CT.Packs then CT.Packs.Want(nextCode, "send") end
  else
    db.way = "to_en"
  end
  Changed()
end

function Outgoing.Cycle()
  local db = ChatTranslatorDB
  local resumed = justResumed
  justResumed = false
  if not db.out then
    Outgoing.Set(true)
    return
  end
  if db.way == "auto" and not resumed then          -- AUTO -> OFF (0.7.15)
    Outgoing.Pause()
    return
  end
  db.way = NEXT_WAY[db.way or "to_en"] or "to_en"
  Changed()
end

-------------------------------------------------------------------------------
-- Notices: the user's own words went out (or nothing did), and the user is told so in their language.
-------------------------------------------------------------------------------

Outgoing.lastError = nil   -- the last error Transform raised (for /ct dump)

local function LangName()
  local lang = ChatTranslatorDB and ChatTranslatorDB.lang
  return ChatTranslator.LangName and ChatTranslator.LangName(lang) or tostring(lang)
end

-- reason from Transform (or "failed" after an error); sent = false when nothing was sent (/ct).
function Outgoing.Notice(reason, sent)
  local P = ChatTranslator.Print
  if reason == "nopack" then
    if sent == false then
      P(string.format(L["Chat-Translator: the %s language pack is not loaded, so nothing was sent."], LangName()))
    else
      P(string.format(L["Chat-Translator: the %s language pack is not loaded, so your message was sent as you typed it."], LangName()))
    end
  elseif reason == "unknown" then
    P(L["Chat-Translator: no word of your message is in the dictionary, so it was sent as you typed it."])
  elseif reason == "latin" then
    P(L["Chat-Translator: no word of your message is in the dictionary, so it was sent in Latin letters."])
  elseif reason == "failed" then
    P(L["Chat-Translator: the translation failed, so your message was sent as you typed it."])
  end
end

-- Transform under pcall: an error must not stop the send, and must not pass unnoticed.
local function SafeTransform(text, chatType, target, force)
  local ok, out, reason, rest = pcall(Outgoing.Transform, text, chatType, target, force)
  if ok then return out, reason, rest end
  Outgoing.lastError = tostring(out)
  return nil, "failed"
end

-------------------------------------------------------------------------------
-- The pre-send hook body (both tiers)
-------------------------------------------------------------------------------

function Outgoing.OnPreSend(editBox)
  if not ChatTranslatorDB or not ChatTranslatorDB.out or ChatTranslatorDB.enabled == false then return end
  if not editBox or not editBox.GetText then return end
  local text = editBox:GetText()
  if ChatTranslator.IsSecret(text) then return end
  if type(text) ~= "string" or text == "" or string.sub(text, 1, 1) == "/" then return end
  local chatType = editBox:GetAttribute("chatType")
  if chatType == "BN_WHISPER" then return end
  -- the next part of a split line, reopened by QueueRest: it is sent as it is, and the part after it
  -- (if any) comes back into the box. Any other text ends the queue.
  local pending = Outgoing.pending
  if pending then
    Outgoing.pending = nil
    if text == pending.parts[pending.index] then
      Outgoing.QueueRest(editBox, chatType, pending.parts, pending.index + 1)
      return
    end
  end
  local out, reason, rest = SafeTransform(text, chatType, TargetOf(editBox, chatType))
  if out and out ~= text then editBox:SetText(out) end
  if rest then Outgoing.QueueRest(editBox, chatType, rest, 1) end
  Outgoing.Notice(reason)
end

-------------------------------------------------------------------------------
-- /ct <text> (one-off send). Slash handlers receive (msg, editBox): ChatFrameEditBox.lua:267.
-------------------------------------------------------------------------------

local function Trim(s)
  return (string.gsub(s or "", "^[ \t\r\n]*(.-)[ \t\r\n]*$", "%1"))
end

function Outgoing.SendSlash(msg, editBox)
  msg = Trim(msg)
  if msg == "" then
    Outgoing.Toggle()
    return
  end
  local chatType = (editBox and editBox.GetAttribute and editBox:GetAttribute("chatType")) or "SAY"
  if chatType == "BN_WHISPER" then
    ChatTranslator.Print(L["Chat-Translator does not translate Battle.net whispers yet."])
    return
  end
  local target = TargetOf(editBox, chatType)
  -- the user asked for a translation: without the pack nothing is sent (they can type it again once it
  -- loads); a line with no known word goes out as typed, with the same notice as the Enter key
  local out, reason, rest = SafeTransform(msg, chatType, target, true)
  if reason == "nopack" then
    Outgoing.Notice(reason, false)
    return
  end
  local send = (C_ChatInfo and C_ChatInfo.SendChatMessage) or SendChatMessage
  if send then send(out or msg, chatType, nil, target) end
  if rest then Outgoing.QueueRest(editBox, chatType, rest, 1) end
  Outgoing.Notice(reason)
end

-------------------------------------------------------------------------------
-- /ct to <code> <text> (0.7.8): English typed, sent in another language: the translation alone (Adam, 14 Nov
-- 2026: no English after it). Nothing is sent when the pack is not there (it never loads in a fight) or no word
-- was known.
-------------------------------------------------------------------------------

function Outgoing.SendTo(code, msg, editBox)
  local CT = ChatTranslator
  msg = Trim(msg)
  if msg == "" then return end
  local chatType = (editBox and editBox.GetAttribute and editBox:GetAttribute("chatType")) or "SAY"
  if chatType == "BN_WHISPER" then
    CT.Print(L["Chat-Translator does not translate Battle.net whispers yet."])
    return
  end
  local Engine = CT.Engine
  if not (Engine and Engine.Translate and Engine.CanTranslate) then return end
  if not Engine.CanTranslate("en", code) then
    if CT.Packs then CT.Packs.Want(code, "send") end
    if not Engine.CanTranslate("en", code) then
      local name = CT.LangName and CT.LangName(code) or code
      CT.Print(string.format(L["Chat-Translator: the %s language pack is not loaded, so nothing was sent."], name))
      return
    end
  end
  local translated, stats = Engine.Translate(msg, "en", code)
  stats = stats or {}
  if type(translated) ~= "string" or (stats.hit or 0) == 0 or not stats.changed then
    CT.Print(string.format(L["Chat-Translator: nothing to translate in: %s"], msg))
    return
  end
  local out, appended, rest = FitLine(translated, msg, { appendOriginal = false })
  Outgoing.lastSent = { english = translated, sent = out, original = msg, appended = appended and true or false,
    parts = rest and (#rest + 1) or 1, t = GetTime and GetTime() or 0, lang = code }
  local target = TargetOf(editBox, chatType)
  local send = (C_ChatInfo and C_ChatInfo.SendChatMessage) or SendChatMessage
  if send then send(out, chatType, nil, target) end
  if rest then Outgoing.QueueRest(editBox, chatType, rest, 1) end
end

-------------------------------------------------------------------------------
-- Login: pick the hook tier (SPEC 6.5)
-------------------------------------------------------------------------------

function Outgoing.OnLogin()
  if EventRegistry and EventRegistry.RegisterCallback and ChatFrameEditBoxMixin
     and ChatFrameEditBoxMixin.OnPreSendText then
    -- Tier 1: the event Blizzard built for this (ChatFrameEditBox.lua:541-546). The registry calls
    -- func(owner, ...) (Blizzard_SharedXMLBase/CallbackRegistry.lua:210), so editBox is the 2nd arg.
    Outgoing.tier = 1
    EventRegistry:RegisterCallback("ChatFrame.OnEditBoxPreSendText", function(_, editBox)
      Outgoing.OnPreSend(editBox)
    end, Outgoing)
    return
  end
  -- Tier 2: post-hook ParseText; send == 1 is the call made from SendText (ChatFrameEditBox.lua:292).
  Outgoing.tier = 2
  local function AfterParse(editBox, send)
    if send == 1 then Outgoing.OnPreSend(editBox) end
  end
  local hooked = false
  if hooksecurefunc then
    if type(ChatEdit_ParseText) == "function" and type(ChatEdit_SendText) == "function" then
      hooksecurefunc("ChatEdit_ParseText", AfterParse)
      hooked = true
    else
      for i = 1, (NUM_CHAT_WINDOWS or 10) do
        local editBox = _G["ChatFrame" .. i .. "EditBox"]
        if editBox and type(editBox.ParseText) == "function" then
          hooksecurefunc(editBox, "ParseText", AfterParse)
          hooked = true
        end
      end
    end
  end
  if not hooked then Outgoing.tier = 0 end
end
