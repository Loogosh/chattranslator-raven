-- Chat-Translator - Core/Both.lua: when sender and receiver both run Chat-Translator, the sender attaches the original
-- text and its language code as an addon message (docs/SPEC.md 7.6). The receiver who speaks that
-- language sees the original instead of a gloss. Nothing here is sent except from Transform(), which
-- itself runs only from the user's Enter key or slash command (house rule 9). The original never goes
-- into the chat line itself (docs/SPEC-0.1.md 7.1); this addon message is how it travels.
local _, ns = ...

ChatTranslator.Both = {}
local Both = ChatTranslator.Both

Both.PREFIX = "ChatTranslator"
local VERSION_TAG = "v1"
local MAX_PAYLOAD = 255
local FRESH_SECONDS = 5       -- TakePending returns only entries younger than this
local SWEEP_SECONDS = 30      -- older entries are dropped whenever the table is touched

local pending = {}            -- senderKey -> { lang, original, t }

-- Chat type -> addon message channel (SPEC 7.6). SAY/YELL/CHANNEL/EMOTE have no addon channel.
local ADDON_CHANNEL = {
  PARTY = "PARTY", RAID = "RAID", INSTANCE_CHAT = "INSTANCE_CHAT", GUILD = "GUILD",
  OFFICER = "OFFICER", WHISPER = "WHISPER",
}

-------------------------------------------------------------------------------
-- Helpers
-------------------------------------------------------------------------------

-- "Name-Realm" -> "Name". Whether CHAT_MSG_ADDON's sender and CHAT_MSG_PARTY's playerName spell
-- the same way on Forever is measured in game (SPEC 11.7).
function Both.SenderKey(name)
  if type(name) ~= "string" then return nil end
  return (string.gsub(name, "%-[^%-]*$", ""))
end

local function Now()
  return GetTime and GetTime() or 0
end

local function Sweep()
  local now = Now()
  for key, entry in pairs(pending) do
    if (now - (entry.t or 0)) > SWEEP_SECONDS then pending[key] = nil end
  end
end

local function Lockdown()
  if C_ChatInfo and C_ChatInfo.InChatMessagingLockdown then
    local ok, v = pcall(C_ChatInfo.InChatMessagingLockdown)
    return ok and v and true or false
  end
  return false
end

-------------------------------------------------------------------------------
-- Send
-------------------------------------------------------------------------------

function Both.Payload(lang, original)
  local head = VERSION_TAG .. "\t" .. lang .. "\t"
  local room = MAX_PAYLOAD - #head
  if room <= 0 then return nil end
  local body = original
  if #body > room then
    if ChatTranslator.Utf8 and ChatTranslator.Utf8.Truncate then
      body = ChatTranslator.Utf8.Truncate(body, room, "")
    else
      body = string.sub(body, 1, room)
    end
  end
  return head .. body
end

function Both.Announce(lang, original, chatType, target)
  local channel = ADDON_CHANNEL[chatType or ""]
  if not channel then return false end
  if channel == "WHISPER" and (type(target) ~= "string" or target == "") then return false end
  if Lockdown() then return false end
  local send = (C_ChatInfo and C_ChatInfo.SendAddonMessage) or SendAddonMessage
  if not send then return false end
  local payload = Both.Payload(lang, original)
  if not payload then return false end
  if channel == "WHISPER" then
    pcall(send, Both.PREFIX, payload, channel, target)
  else
    pcall(send, Both.PREFIX, payload, channel)
  end
  return true
end

-------------------------------------------------------------------------------
-- Receive
-------------------------------------------------------------------------------

function Both.OnAddonMessage(prefix, text, channel, sender)
  -- the master switch (0.3): off means nothing is kept and no pack is loaded for a sender's language
  if ChatTranslatorDB and ChatTranslatorDB.enabled == false then return end
  if ChatTranslator.IsSecret(prefix, text, sender) then return end
  if prefix ~= Both.PREFIX or type(text) ~= "string" then return end
  local split = strsplit or function(sep, s, n) return string.match(s, "^([^\t]*)\t([^\t]*)\t(.*)$") end
  local version, lang, original = split("\t", text, 3)
  if version ~= VERSION_TAG or not lang or lang == "" or not original then return end
  local key = Both.SenderKey(sender)
  if not key then return end
  Sweep()
  pending[key] = { lang = lang, original = original, t = Now() }
  -- An English user will meet this sender's language in chat (words the sender's dictionary did not
  -- know stay as typed): load that pack now, once per session, out of combat (Core/Packs.lua).
  local CT = ChatTranslator
  -- (not for a language the reader switched off: the reader can read it)
  if ChatTranslatorDB and ChatTranslatorDB.lang == "en" and CT.LANGS[lang] and CT.Packs
     and not CT.Data.IsComplete(lang) and not (CT.Options and CT.Options.Translates and not CT.Options.Translates(lang)) then
    CT.Packs.Want(lang, "both")
  end
end

-- -> { lang, original } or nil; removes the entry. Only entries younger than 5 seconds count.
function Both.TakePending(playerName)
  local key = Both.SenderKey(playerName)
  if not key then return nil end
  Sweep()
  local entry = pending[key]
  if not entry then return nil end
  pending[key] = nil
  if (Now() - (entry.t or 0)) > FRESH_SECONDS then return nil end
  return entry
end

function Both.PendingCount()
  local n = 0
  for _ in pairs(pending) do n = n + 1 end
  return n
end

function Both.ClearPending()
  pending = {}
end

-------------------------------------------------------------------------------
-- Login
-------------------------------------------------------------------------------

local frame

function Both.OnLogin()
  if C_ChatInfo and C_ChatInfo.RegisterAddonMessagePrefix then
    pcall(C_ChatInfo.RegisterAddonMessagePrefix, Both.PREFIX)
  elseif RegisterAddonMessagePrefix then
    pcall(RegisterAddonMessagePrefix, Both.PREFIX)
  end
  if not frame then
    frame = CreateFrame("Frame")
    frame:SetScript("OnEvent", function(_, event, ...)
      if event == "CHAT_MSG_ADDON" then Both.OnAddonMessage(...) end
    end)
  end
  frame:RegisterEvent("CHAT_MSG_ADDON")
end
