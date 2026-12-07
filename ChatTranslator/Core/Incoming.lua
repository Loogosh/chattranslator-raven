-- Chat-Translator - Core/Incoming.lua: English chat lines get a dim line in the user's language underneath
-- (docs/SPEC.md 6.1, 6.4, 7.3).
--
-- Blizzard contract (Blizzard_ChatFrameBase/Shared/ChatFrameFilters.lua):
--   * ChatFrameUtil.AddMessageEventFilter(event, callback)            line 202
--   * the callback is wrapped in "if canaccessvalue(...) then"         line 116
--     so it is silently skipped when any payload value is secret
--   * return true            -> the line is dropped                    lines 150-154
--   * return false, newText  -> replaces the arguments from here on     lines 156-164
--   * return nothing/false   -> no change
-- The callback signature is (chatFrame, event, text, playerName, languageName, channelName,
-- playerName2, specialFlags, zoneChannelID, channelIndex, channelBaseName, languageID, lineID, guid,
-- bnSenderID, isMobile): the 14 payload fields of CHAT_MSG_* as forwarded by
-- Blizzard_ChatFrameBase/Mainline/ChatFrameOverrides.lua:313.
-- Blizzard adds the original line AFTER the filters return (ChatFrameOverrides.lua:677), escapes "%"
-- after them (line 566) and turns {rt1} into textures after them (line 570). Hence the deferred
-- AddMessage in Render() below, and no pre-escaping of "%" in anything a filter returns.
ChatTranslator.Incoming = {}
local Incoming = ChatTranslator.Incoming

local EVENTS = {
  "CHAT_MSG_SAY", "CHAT_MSG_YELL", "CHAT_MSG_PARTY", "CHAT_MSG_PARTY_LEADER",
  "CHAT_MSG_RAID", "CHAT_MSG_RAID_LEADER", "CHAT_MSG_INSTANCE_CHAT", "CHAT_MSG_INSTANCE_CHAT_LEADER",
  "CHAT_MSG_WHISPER", "CHAT_MSG_WHISPER_INFORM", "CHAT_MSG_CHANNEL", "CHAT_MSG_GUILD", "CHAT_MSG_OFFICER",
}
Incoming.EVENTS = EVENTS

-- Event -> ChatTranslatorDB.channels key (SPEC 7.3).
local CHANNEL_OF = {
  CHAT_MSG_SAY = "SAY", CHAT_MSG_YELL = "YELL",
  CHAT_MSG_PARTY = "PARTY", CHAT_MSG_PARTY_LEADER = "PARTY",
  CHAT_MSG_RAID = "RAID", CHAT_MSG_RAID_LEADER = "RAID",
  CHAT_MSG_INSTANCE_CHAT = "INSTANCE_CHAT", CHAT_MSG_INSTANCE_CHAT_LEADER = "INSTANCE_CHAT",
  CHAT_MSG_WHISPER = "WHISPER", CHAT_MSG_WHISPER_INFORM = "WHISPER",
  CHAT_MSG_CHANNEL = "CHANNEL", CHAT_MSG_GUILD = "GUILD", CHAT_MSG_OFFICER = "OFFICER",
}
Incoming.CHANNEL_OF = CHANNEL_OF

-------------------------------------------------------------------------------
-- Cache keyed by lineID (SPEC 7.3): one translation per line, one render per chat frame.
-- At most 300 entries; when full, the oldest 100 go. Negative entries are false.
-------------------------------------------------------------------------------

local cache = {}          -- lineID -> entry | false
local order = {}          -- lineIDs in insertion order
local CACHE_MAX, CACHE_DROP = 300, 100

local function Remember(lineID, entry)
  if lineID == nil then return entry end
  if cache[lineID] == nil then
    order[#order + 1] = lineID
    if #order > CACHE_MAX then
      for i = 1, CACHE_DROP do cache[order[i]] = nil end
      local rest = {}
      for i = CACHE_DROP + 1, #order do rest[#rest + 1] = order[i] end
      order = rest
    end
  end
  cache[lineID] = entry
  return entry
end

function Incoming.CacheSize()
  return #order
end

function Incoming.ClearCache()
  cache, order = {}, {}
end

-- ElvUI ChatHistory replay (Core/History.lua): Filter must not translate or cache by historical
-- lineIDs — those IDs collide with live chat after /reload and glue foreign glosses under new lines.
Incoming.historyReplay = false

-- Live gloss stash for ElvUI SaveChatHistory -> ChatHistoryLog[54] (Core/History.lua).
local glossByLineID = {}
local lastGloss = nil

function Incoming.NoteGlossForSave(lineID, event, text, playerName, glossLine)
  if type(glossLine) ~= "string" or glossLine == "" then return end
  if lineID ~= nil then glossByLineID[lineID] = glossLine end
  lastGloss = {
    lineID = lineID,
    event = event,
    text = text,
    player = playerName,
    gloss = glossLine,
    t = (GetTime and GetTime()) or 0,
  }
end

-- Take a stashed gloss for the chat line ElvUI just saved (match lineID, else last event/text).
function Incoming.TakeGlossForSave(event, text, playerName, lineID)
  local gloss
  if lineID ~= nil and glossByLineID[lineID] then
    gloss = glossByLineID[lineID]
    glossByLineID[lineID] = nil
  end
  if not gloss and lastGloss and lastGloss.event == event and lastGloss.text == text
     and (((GetTime and GetTime()) or 0) - (lastGloss.t or 0)) < 2 then
    if not playerName or not lastGloss.player or lastGloss.player == playerName then
      gloss = lastGloss.gloss
    end
  end
  if lastGloss and lastGloss.event == event and lastGloss.text == text then
    lastGloss = nil
  end
  return gloss
end

function Incoming.ClearGlossStash()
  glossByLineID, lastGloss = {}, nil
end

-------------------------------------------------------------------------------
-- Rendering (SPEC 6.4)
-------------------------------------------------------------------------------

local function IconExpand(line)
  if C_ChatInfo and C_ChatInfo.ReplaceIconAndGroupExpressions then
    local ok, out = pcall(C_ChatInfo.ReplaceIconAndGroupExpressions, line)
    if ok and type(out) == "string" then return out end
  end
  return line
end

-- Primary mechanism: a second AddMessage on the same chat frame, deferred one frame so it lands
-- UNDER the original line that Blizzard adds after the filter returns (ChatFrameOverrides.lua:677).
-- Blizzard_ChatFrame/Mainline/BattlegroundChatFilters.lua:92-98 adds lines from inside a filter too.
-- Colours (0.7.5): the translated line is the one the reader needs, so it takes the colour of the channel
-- (what the original line used to have) and the original line is dimmed. Blizzard passes the message body to the
-- filters on its own: the "[channel] [Name]:" in front is added later and keeps its colours.
local curEvent, curIndex     -- the event of the line being filtered, set by Incoming.Filter

local function LineColor(event, index)
  local info = _G.ChatTypeInfo
  if type(info) == "table" and type(event) == "string" then
    local t = info[string.sub(event, 10)]                    -- "CHAT_MSG_" is 9 characters
    if event == "CHAT_MSG_CHANNEL" and index then t = info["CHANNEL" .. tostring(index)] or t end
    if type(t) == "table" and type(t.r) == "number" and type(t.g) == "number" and type(t.b) == "number" then
      return t.r, t.g, t.b
    end
  end
  local c = ChatTranslator.GLOSS_COLOR
  return c.r, c.g, c.b
end

local function ColorHex(r, g, b)
  local function byte(x) return math.floor(math.max(0, math.min(1, x)) * 255 + 0.5) end
  return string.format("|cff%02x%02x%02x", byte(r), byte(g), byte(b))
end

-- The original text in the dim colour. A "|r" inside the text (an item link's own colour ends with one) would
-- bring the line back to the channel colour, so the dim colour is set again after every real "|r"; a "||r" is
-- the characters | and r, not a code.
function Incoming.Dim(text)
  if type(text) ~= "string" or text == "" then return text end
  local hex = ChatTranslator.DIM_HEX
  local body = string.gsub(text, "(%|+)r", function(bars)
    if #bars % 2 == 1 then return bars .. "r" .. hex end
  end)
  return hex .. body .. "|r"
end

local function Schedule(chatFrame, line)
  local r, g, b = LineColor(curEvent, curIndex)
  local text = IconExpand(line)
  if C_Timer and C_Timer.After then
    C_Timer.After(0, function()
      if chatFrame and chatFrame.AddMessage then chatFrame:AddMessage(text, r, g, b) end
    end)
  elseif chatFrame and chatFrame.AddMessage then
    chatFrame:AddMessage(text, r, g, b)
  end
end

-- Render `entry` for `chatFrame` once. Returns the filter's return values.
-- "line": schedule the extra line and let the original pass untouched (returns nothing).
-- "inline": replace the text with original .. "\n" .. coloured extra line (SPEC 6.4 fallback).
-- ChatFrameFilters.lua:160-162 replaces ALL arguments with what follows the first return value
-- ("transformedArguments = SafePack(SafeUnpack(results, 2))"), so the inline return must carry
-- every argument after the text (playerName ... isMobile and beyond), not just the new text.
local function Render(chatFrame, entry, text, ...)
  if entry.frames[chatFrame] then
    if entry.inline then return false, entry.inline, ... end
    return false, Incoming.Dim(text), ...
  end
  entry.frames[chatFrame] = true
  if ChatTranslatorDB.render == "inline" then
    entry.inline = entry.inline or (Incoming.Dim(text) .. "\n" .. ColorHex(LineColor(curEvent, curIndex)) .. entry.line .. "|r")
    return false, entry.inline, ...
  end
  Schedule(chatFrame, entry.line)
  return false, Incoming.Dim(text), ...
end

-- Text that came in an addon message (Core/Both.lua) is not checked by the server the way a chat line
-- is: any client can put textures (|T...|t), fake links, colours or line breaks into it. Shown as plain
-- text: codes removed, links reduced to their [text], control characters made spaces, every remaining
-- "|" escaped so AddMessage draws it as a character.
function Incoming.Plain(s)
  if type(s) ~= "string" then return "" end
  local Utf8 = ChatTranslator.Utf8
  if Utf8 and Utf8.StripCodes then s = Utf8.StripCodes(s) end
  s = string.gsub(s, "[%z\1-\31\127]", " ")       -- never %c: locale-dependent, it eats UTF-8 bytes 80-9F
  return (string.gsub(s, "|", "||"))
end

-------------------------------------------------------------------------------
-- Direction (docs/SPEC-0.1.md 7.2 + Raven pivot)
--   English line, user not English          -> en -> user (the user's pack is loaded at login)
--   another language, user English         -> that language -> en (its pack is loaded now, once)
--   another language, user not English     -> that language -> user via English (Raven pivot)
--   the user's own language                -> nothing
-- A Latin-script user's own language is recognised with Engine.LooksLike, so a German line without
-- stopwords is not taken for English.
-------------------------------------------------------------------------------

-- -> from, to; or nil when this line is not for Chat-Translator; or nil, "wait", code when the line is for an
-- English reader but the pack of its language cannot load before the fight ends (Core/Packs.lua queues it).
local function Direction(text, script, guess, user)
  local CT = ChatTranslator
  local Engine, Script = CT.Engine, CT.Script
  if not (Engine and Engine.CanTranslate and Script) then return nil end
  local src = Script.PackLang(guess)
  if not src or src == user then return nil end
  if src == "en" then
    if user == "en" then return nil end
    if CT.LANG_SCRIPT[user] == "Latn" and Engine.LooksLike(text, user) then return nil end
    if not Engine.CanTranslate("en", user) then
      -- the reader's own pack is queued for the end of a fight (a login or a language change in one): the line
      -- waits for it like a line for an English reader does (0.7.9)
      if CT.Packs then
        local ok, why = CT.Packs.Want(user, "incoming")
        if not ok and why == "COMBAT" then return nil, "wait", "en" end
      end
      if not Engine.CanTranslate("en", user) then return nil end
    end
    return "en", user
  end
  -- a language the reader switched off (the reader can read it): no line, and its pack is not loaded for it
  if CT.Options and CT.Options.Translates and not CT.Options.Translates(src) then return nil end
  if user == "en" then
    if not Engine.CanTranslate(src, "en") and CT.Packs then
      local ok, why = CT.Packs.Want(src, "incoming")
      if not ok and why == "COMBAT" then return nil, "wait", src end
    end
    if Engine.CanTranslate(src, "en") then return src, "en" end
    return nil
  end
  -- Raven pivot: src -> en -> user (needs both packs)
  if CT.Packs then
    if not Engine.CanTranslate(src, "en") then
      local ok, why = CT.Packs.Want(src, "incoming")
      if not ok and why == "COMBAT" then return nil, "wait", src end
    end
    if not Engine.CanTranslate("en", user) then
      local ok, why = CT.Packs.Want(user, "incoming")
      if not ok and why == "COMBAT" then return nil, "wait", "en" end
    end
  end
  if Engine.CanTranslate(src, user) then return src, user end
  return nil
end
Incoming.Direction = Direction

-- The translation of a line, or nil when it is not good enough to show: too few known words, or (for an English
-- reader) a Latin-script line whose words the pack knows as English at least as often as in its own language,
-- English trade chat the vote misread ("per run", "MS>OS"), not Italian.
local function Accept(text, from, to)
  local Engine = ChatTranslator.Engine
  local gloss, stats = Engine.Translate(text, from, to)
  stats = stats or {}
  local words, hit = stats.words or 0, stats.hit or 0
  local minRatio = Engine.MIN_HIT_RATIO or 0.4
  if not stats.changed or hit == 0 or words == 0 or (hit / words) < minRatio then return nil end
  if to == "en" and ChatTranslator.LANG_SCRIPT[from] == "Latn" and Engine.EnglishWords
     and Engine.EnglishWords(text, from) >= hit then
    return nil
  end
  return gloss, stats
end

-------------------------------------------------------------------------------
-- Lines that wait for their pack (0.7.6). A line in a language whose pack is not loaded yet can arrive in a fight,
-- and a pack never loads in a fight (Core/Packs.lua queues it until PLAYER_REGEN_ENABLED). Such a line is not
-- given up: it waits, and when its pack has loaded its translation is added to every chat frame that showed it.
-- It then lands further down than the line itself, so it names the sender ("   > FR (Daliranas): ...").
-- At most WAIT_MAX lines wait (the newest); one older than WAIT_AGE seconds when its pack arrives is dropped, so a
-- long fight does not end in a wall of old trade chat.
-------------------------------------------------------------------------------

local waiting = {}        -- { lineID, text, from, event, index, who, t, frames = { [chatFrame] = true } }, oldest first
local WAIT_MAX, WAIT_AGE = 10, 300
Incoming.WAIT_MAX, Incoming.WAIT_AGE = WAIT_MAX, WAIT_AGE

-- The sender as the chat shows it: the name without the realm.
local function ShortName(name)
  if type(name) ~= "string" or name == "" then return nil end
  local short = (type(Ambiguate) == "function" and Ambiguate(name, "short")) or (string.gsub(name, "%-.*$", ""))
  if type(short) ~= "string" or short == "" then return nil end
  return (string.gsub(short, "|", "||"))
end

-- `pack` is the pack the line waits for: the sender's language's, or for an English line the reader's own (0.7.9).
local function Wait(chatFrame, lineID, text, from, pack, event, index, who)
  if lineID == nil then return end          -- without a line number two frames' copies cannot be told apart
  for _, w in ipairs(waiting) do
    if w.lineID == lineID then w.frames[chatFrame] = true return end
  end
  waiting[#waiting + 1] = { lineID = lineID, text = text, from = from, pack = pack, event = event, index = index,
    who = who, t = GetTime and GetTime() or 0, frames = { [chatFrame] = true } }
  while #waiting > WAIT_MAX do table.remove(waiting, 1) end
end

-- One waiting line, now that its pack is loaded: the same rules as a line translated at once.
local function Late(w)
  local CT, db = ChatTranslator, ChatTranslatorDB
  if not db or db.enabled == false or not db.inbound then return end
  -- the reader must still be the one the line waited for: English reader for a foreign line, the same language
  -- for an English line
  local to = (w.from == "en") and w.pack or "en"
  if db.lang ~= to then return end
  if to == "en" and CT.Options and CT.Options.Translates and not CT.Options.Translates(w.from) then return end
  local key = CHANNEL_OF[w.event]
  if not key or not db.channels[key] then return end
  if not (CT.Engine and CT.Engine.CanTranslate and CT.Engine.CanTranslate(w.from, to)) then return end
  local gloss, stats = Accept(w.text, w.from, to)
  if not gloss then
    Remember(w.lineID, false)
    return
  end
  local mark = string.upper(string.sub((w.from ~= "en") and w.from or to, 1, 2))
  local line = CT.GlossHead(mark, w.who) .. gloss
  -- the frames that showed the line have their translation now; a later pass of the same line adds no second one
  Remember(w.lineID, { line = line, frames = w.frames })
  if stats.unknownList then CT.RememberUnknown(stats.unknownList) end
  if w.from ~= "en" and CT.Packs and CT.Packs.MarkUsed then CT.Packs.MarkUsed(w.from) end
  local r, g, b = LineColor(w.event, w.index)
  local shown = IconExpand(line)
  for chatFrame in pairs(w.frames) do
    if chatFrame and chatFrame.AddMessage then chatFrame:AddMessage(shown, r, g, b) end
  end
end

-- Core/Packs.lua, after a pack loaded: its waiting lines are translated (the oldest first).
function Incoming.OnPackLoaded(code)
  if #waiting == 0 then return end
  local nowT = GetTime and GetTime() or 0
  local keep, due = {}, {}
  for _, w in ipairs(waiting) do
    if w.pack ~= code then
      keep[#keep + 1] = w
    elseif nowT - w.t <= WAIT_AGE then
      due[#due + 1] = w
    end
  end
  waiting = keep
  for _, w in ipairs(due) do Late(w) end
end

-- Core/Packs.lua, after a pack failed to load: its waiting lines are dropped (the failure was reported once).
function Incoming.OnPackFailed(code)
  local keep = {}
  for _, w in ipairs(waiting) do
    if w.pack ~= code then keep[#keep + 1] = w end
  end
  waiting = keep
end

-- For tests and /ct dump: how many lines wait, and for which packs.
function Incoming.Waiting()
  local out = {}
  for _, w in ipairs(waiting) do out[#out + 1] = w.from end
  return #waiting, table.concat(out, ",")
end

-------------------------------------------------------------------------------
-- Own messages (SPEC 7.3.2): show what Chat-Translator sent on the user's behalf when the original did not fit.
-------------------------------------------------------------------------------

local function OwnMessage(chatFrame, text, lineID, ...)
  local Out = ChatTranslator.Outgoing
  local ls = Out and Out.lastSent
  if not ls or ls.appended then return end
  local now = GetTime and GetTime() or 0
  if (now - (ls.t or 0)) > 5 then return end
  local clean = (ChatTranslator.Utf8 and ChatTranslator.Utf8.StripCodes) and ChatTranslator.Utf8.StripCodes(text) or text
  -- lastSent.sent is the text as it left the box (it differs from .english only when Fit truncated it)
  if clean ~= ls.english and clean ~= ls.sent then return end
  Out.lastSent = nil
  -- the head names the language on the other side of English, as every translated line does (0.8.2)
  local mark = (type(ls.lang) == "string" and ls.lang ~= "" and ls.lang ~= "en") and string.upper(string.sub(ls.lang, 1, 2)) or nil
  local glossLine = ChatTranslator.GlossHead(mark) .. ls.original
  local entry = Remember(lineID, { line = glossLine, frames = {} })
  Incoming.NoteGlossForSave(lineID, curEvent, text, nil, glossLine)
  return Render(chatFrame, entry, text, ...)
end

-------------------------------------------------------------------------------
-- A chat tab that does not show the channel
-------------------------------------------------------------------------------

-- Every chat tab registered for CHAT_MSG_CHANNEL gets every channel line, and Blizzard runs the filters first
-- (ChatFrameOverrides.lua:313) and only then looks whether THIS tab lists the channel (lines 336-354: its
-- channelList / zoneChannelList; a tab that does not is left with "return true"). A line added from the filter
-- would land in a tab that never shows the chat line itself: the English line of a LookingForGroup message
-- stood alone in a Party tab. The same test as Blizzard's, on the same fields; a frame without a channelList
-- (not a Blizzard chat tab) is taken to show everything.
local function ShowsChannel(chatFrame, channelName, zoneChannelID, channelBaseName)
  local list = chatFrame and chatFrame.channelList
  if type(list) ~= "table" then return true end
  if type(channelName) ~= "string" or type(channelBaseName) ~= "string" then return true end
  local zones = type(chatFrame.zoneChannelList) == "table" and chatFrame.zoneChannelList or {}
  local zone = type(zoneChannelID) == "number" and zoneChannelID or 0
  local length, base = #channelName, string.upper(channelBaseName)
  for index, value in pairs(list) do
    if type(value) == "string" and length > #value
       and ((zone > 0 and zones[index] == zone) or string.upper(value) == base) then
      return true
    end
  end
  return false
end
Incoming.ShowsChannel = ShowsChannel

-------------------------------------------------------------------------------
-- The filter
-------------------------------------------------------------------------------

-- The payload is kept as a vararg so an "inline" replacement can hand every argument back
-- (ChatFrameOverrides.lua:313 forwards 17 fields; only the first 12 are named here).
function Incoming.Filter(chatFrame, event, ...)
  local text, playerName, languageName, channelName, playerName2, specialFlags, zoneChannelID,
        channelIndex, channelBaseName, languageID, lineID, guid = ...
  curEvent, curIndex = event, channelIndex
  -- ElvUI history replay: never translate / never cache (lineID collision with live chat).
  if Incoming.historyReplay then return end
  -- 1. the master switch (0.3) and the inbound switch
  if not ChatTranslatorDB or ChatTranslatorDB.enabled == false or not ChatTranslatorDB.inbound then return end
  -- 2. secret values: silent (SPEC 6.2)
  if ChatTranslator.IsSecret(text, playerName, guid, lineID) then return end
  if type(text) ~= "string" or text == "" then return end
  -- a censored line (ChatFrameOverrides.lua:669) carries Blizzard's placeholder, not the player's words
  if lineID and lineID ~= 0 and C_ChatInfo and type(C_ChatInfo.IsChatLineCensored) == "function"
     and C_ChatInfo.IsChatLineCensored(lineID) then
    return
  end
  -- 3. channel enabled?
  local key = CHANNEL_OF[event]
  if not key or not ChatTranslatorDB.channels[key] then return end
  -- a tab that does not list this channel drops the chat line after the filters: no line of ours there
  if key == "CHANNEL" and not ShowsChannel(chatFrame, channelName, zoneChannelID, channelBaseName) then return end
  -- a lineID of 0 (a client that does not number lines) must not collapse every line onto one key
  if lineID == 0 then lineID = nil end
  -- 5. cached? (before the own-message step so a second chat frame finds the same entry)
  local entry
  if lineID ~= nil then entry = cache[lineID] end     -- false = negative entry, nil = not seen
  if entry ~= nil then
    if entry then return Render(chatFrame, entry, ...) end
    return
  end
  -- 4. own message
  if event == "CHAT_MSG_WHISPER_INFORM" or (guid ~= nil and guid == ChatTranslator.playerGUID) then
    return OwnMessage(chatFrame, text, lineID, select(2, ...))
  end
  local Utf8, Script, Engine = ChatTranslator.Utf8, ChatTranslator.Script, ChatTranslator.Engine
  if not (Utf8 and Script and Engine and Engine.Translate) then return end
  local user = ChatTranslatorDB.lang
  -- 8. both-have-it, taken BEFORE detection: the addon message belongs to THIS line from that sender.
  --    With the original appended ("go (го)") the line detects as Mixed; if the entry were taken only
  --    after the direction step it would survive and attach to the sender's next line.
  local orig = ChatTranslator.Both and ChatTranslator.Both.TakePending and ChatTranslator.Both.TakePending(playerName)
  if orig and orig.lang == user and orig.original and orig.original ~= "" then
    -- an English reader who can read the line's language needs no English under it
    if user == "en" and ChatTranslator.Options and ChatTranslator.Options.Translates then
      local plain = (Utf8 and Utf8.StripCodes) and Utf8.StripCodes(text) or text
      local _, guess = Script.Detect(plain, user)
      local src = Script.PackLang(guess)
      if src and src ~= "en" and not ChatTranslator.Options.Translates(src) then
        Remember(lineID, false)
        return
      end
    end
    -- the sender's own Fit already appended the original ("go (го)"): nothing to add
    if string.find(text, orig.original, 1, true) then
      Remember(lineID, false)
      return
    end
    local glossLine = ChatTranslator.GlossHead() .. "[" .. orig.lang .. "] " .. Incoming.Plain(orig.original)
    entry = Remember(lineID, { line = glossLine, frames = {} })
    Incoming.NoteGlossForSave(lineID, event, text, playerName, glossLine)
    return Render(chatFrame, entry, ...)
  end
  -- the sender's name is known from now on, before this line is read (0.7.7)
  Incoming.NoteSender(playerName)       -- defined further down (Player names)
  -- 6. detect script on the visible text
  local clean = Utf8.StripCodes and Utf8.StripCodes(text) or text
  local script, lang = Script.Detect(clean, user)
  -- 7. direction (may load the sender's pack for an English user; never in combat, see Core/Packs.lua)
  local from, to, waitFor = Direction(clean, script, lang, user)
  if not from then
    if to == "wait" then
      -- its pack loads when the fight ends: the line waits for it, no negative entry (0.7.6)
      Wait(chatFrame, lineID, text, waitFor, (waitFor == "en") and user or waitFor, event, channelIndex, ShortName(playerName))
      return
    end
    Remember(lineID, false)
    return
  end
  -- 9. translate; too few hits, or English trade chat misread as a Latin-script language -> nothing
  local gloss, stats = Accept(text, from, to)
  if not gloss then
    Remember(lineID, false)
    return
  end
  -- 10. cache, remember unknowns, render. Every translated line starts with a language in the two letters the
  -- chat box indicator uses. A line from another language names that language ("RU: Guild ... looking for
  -- players"): which language a guild or a group speaks is part of what the line says. English chat shown in the
  -- reader's language names the reader's language ("PL: szukamy tanka"), so the line always says what it is in.
  local mark = string.upper(string.sub((from ~= "en") and from or to, 1, 2))
  local glossLine = ChatTranslator.GlossHead(mark) .. gloss
  entry = Remember(lineID, { line = glossLine, frames = {} })
  Incoming.NoteGlossForSave(lineID, event, text, playerName, glossLine)
  if stats.unknownList then ChatTranslator.RememberUnknown(stats.unknownList) end
  -- a language read for an English reader counts as in use: its pack comes back at the next login (0.7.6)
  if from ~= "en" and ChatTranslator.Packs and ChatTranslator.Packs.MarkUsed then ChatTranslator.Packs.MarkUsed(from) end
  return Render(chatFrame, entry, ...)
end

-------------------------------------------------------------------------------
-- Login
-------------------------------------------------------------------------------

Incoming.filterApi = nil   -- "ChatFrameUtil" | "ChatFrame_AddMessageEventFilter" (for /ct dump)
Incoming.lastError = nil   -- the last error the filter raised (for /ct dump)

-- ChatFrameFilters.lua:150 runs every filter through securecallfunction, which does not catch errors:
-- a filter that raised would take the chat line itself down with it. Any error here is kept for
-- /ct dump and the line passes untouched.
local function SafeResult(ok, ...)
  if ok then return ... end
  Incoming.lastError = tostring((...))
  return
end

function Incoming.SafeFilter(chatFrame, event, ...)
  return SafeResult(pcall(Incoming.Filter, chatFrame, event, ...))
end

-------------------------------------------------------------------------------
-- Player names (0.7.7): the words of the names the addon knows go to Engine.names (see Core/Engine.lua), so a
-- name typed with a capital is never translated. Known: the player, the group, the guild, and the last
-- NAMES_RECENT players who spoke in a chat Chat-Translator reads. A realm ("Name-Realm") is cut; a Forever name
-- of two words ("Sonn Gokü") gives both words.
-------------------------------------------------------------------------------

local recentNames, NAMES_RECENT = {}, 60
Incoming.NAMES_RECENT = NAMES_RECENT

local function AddName(set, name)
  if type(name) ~= "string" or name == "" then return end
  local Utf8 = ChatTranslator.Utf8
  name = string.gsub(name, "%-.*$", "")
  for part in string.gmatch(name, "[^%s]+") do
    if #part > 1 then set[Utf8.Lower(part)] = true end
  end
end

function Incoming.RefreshNames()
  local E = ChatTranslator.Engine
  if not (E and ChatTranslator.Utf8) then return end
  local set = {}
  if type(UnitName) == "function" then AddName(set, (UnitName("player"))) end
  local n = type(GetNumGroupMembers) == "function" and GetNumGroupMembers() or 0
  local raid = type(IsInRaid) == "function" and IsInRaid()
  for i = 1, math.min(n or 0, 40) do
    if type(UnitName) == "function" then AddName(set, (UnitName((raid and "raid" or "party") .. i))) end
  end
  if type(IsInGuild) == "function" and IsInGuild() and type(GetNumGuildMembers) == "function"
     and type(GetGuildRosterInfo) == "function" then
    for i = 1, math.min(GetNumGuildMembers() or 0, 1000) do AddName(set, (GetGuildRosterInfo(i))) end
  end
  for _, name in ipairs(recentNames) do AddName(set, name) end
  E.names = set
end

-- A player spoke: the name is known from now on (the newest NAMES_RECENT are kept).
local function NoteSender(name)
  if type(name) ~= "string" or name == "" then return end
  for _, n in ipairs(recentNames) do
    if n == name then return end
  end
  recentNames[#recentNames + 1] = name
  if #recentNames > NAMES_RECENT then
    table.remove(recentNames, 1)
    Incoming.RefreshNames()
  elseif ChatTranslator.Engine and ChatTranslator.Utf8 then
    AddName(ChatTranslator.Engine.names, name)
  end
end
Incoming.NoteSender = NoteSender

local namesFrame
local function WatchNames()
  if namesFrame or type(CreateFrame) ~= "function" then return end
  namesFrame = CreateFrame("Frame")
  for _, e in ipairs({ "GROUP_ROSTER_UPDATE", "GUILD_ROSTER_UPDATE", "PLAYER_GUILD_UPDATE" }) do
    pcall(namesFrame.RegisterEvent, namesFrame, e)
  end
  namesFrame:SetScript("OnEvent", function() Incoming.RefreshNames() end)
  -- the guild roster is only there after the client asked for it
  if C_GuildInfo and type(C_GuildInfo.GuildRoster) == "function" then pcall(C_GuildInfo.GuildRoster)
  elseif type(GuildRoster) == "function" then pcall(GuildRoster) end
end

function Incoming.OnLogin()
  WatchNames()
  Incoming.RefreshNames()
  local AddFilter
  if ChatFrameUtil and ChatFrameUtil.AddMessageEventFilter then
    AddFilter = ChatFrameUtil.AddMessageEventFilter
    Incoming.filterApi = "ChatFrameUtil"
  elseif ChatFrame_AddMessageEventFilter then
    -- Blizzard_DeprecatedChatInfo/Deprecated_ChatFrame.lua:51 aliases this to the same function.
    AddFilter = ChatFrame_AddMessageEventFilter
    Incoming.filterApi = "ChatFrame_AddMessageEventFilter"
  else
    Incoming.filterApi = "none"
    return
  end
  for _, event in ipairs(EVENTS) do
    AddFilter(event, Incoming.SafeFilter)
  end
end
