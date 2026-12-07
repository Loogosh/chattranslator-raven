-- Chat-Translator - Core/Bubbles.lua: speech bubbles that hold Polish letters are drawn in the chat's own face.
--
-- The bubble's font (ChatBubbleFont, Blizzard_Fonts_Shared/Shared/GameFonts.xml:1338) draws Latin text with
-- Fonts\FRIZQT__.TTF, which has no glyphs for the Latin Extended-A letters (U+0100-U+017F: ą ć ę ł ń ś ź ż ...),
-- so "cześć" in a bubble shows "cze" and two boxes. The chat frame draws the same text with Fonts\ARIALN.TTF
-- (NumberFont_Shadow_Med, Blizzard_Fonts_Shared/Classic/Fonts.xml:265, behind ChatFontNormal), which has them.
-- While a pack whose language writes such letters is loaded (B.PACKS), a bubble whose text holds one of them is
-- drawn through a family of our own: ARIALN for Latin, the bubble's own files for every other alphabet. A bubble
-- frame is reused for the next line, so one that no longer holds such a letter gets ChatBubbleFont back; every
-- other bubble is never touched.
-- The bubbles come from C_ChatBubbles.GetAllChatBubbles(false) (ChatBubblesDocumentation.lua): forbidden
-- bubbles (inside instances) are not returned and stay as they are. Each bubble frame holds one child made from
-- ChatBubbleTemplate (Blizzard_UIParent/ChatBubbleTemplates.xml), whose font string is .String.
local CT = ChatTranslator

local B = {}
CT.Bubbles = B

B.PACKS = { pl = true }
B.FAMILY_NAME = "ChatTranslatorBubbleFont"

-- the bubble events (a say, yell or party line and the creatures' lines get a bubble)
B.EVENTS = {
  "CHAT_MSG_SAY", "CHAT_MSG_YELL", "CHAT_MSG_PARTY", "CHAT_MSG_PARTY_LEADER",
  "CHAT_MSG_MONSTER_SAY", "CHAT_MSG_MONSTER_YELL", "CHAT_MSG_MONSTER_PARTY",
}

-- ChatBubbleFont's members (GameFonts.xml:1338-1354) with ARIALN for Latin; heights follow the bubble's own
-- Latin height (13 in the XML) by the same offsets.
local MEMBERS = {
  { alphabet = "roman",              file = "Fonts\\ARIALN.TTF",       offset = 0 },
  { alphabet = "korean",             file = "Fonts\\2002.TTF",         offset = 2 },
  { alphabet = "simplifiedchinese",  file = "Fonts\\ARKai_T.ttf",      offset = 2 },
  { alphabet = "traditionalchinese", file = "Fonts\\blei00d.TTF",      offset = 2 },
  { alphabet = "russian",            file = "Fonts\\FRIZQT___CYR.TTF", offset = 1 },
}

-- True when the text holds a letter of U+0100-U+017F (UTF-8 lead byte 0xC4 or 0xC5).
function B.NeedsChatFace(text)
  if type(text) ~= "string" then return false end
  if issecretvalue and issecretvalue(text) then return false end
  return string.find(text, "[\196\197][\128-\191]") ~= nil
end

function B.Active()
  if not (CT.Data and CT.Data.IsComplete) then return false end
  for code in pairs(B.PACKS) do
    if CT.Data.IsComplete(code) then return true end
  end
  return false
end

local family   -- our family object, false when none could be made, nil before the first try
function B.Font()
  if family ~= nil then return family or nil end
  family = false
  if type(CreateFontFamily) ~= "function" then return nil end
  local existing = _G[B.FAMILY_NAME]
  if type(existing) == "table" and type(existing.GetFont) == "function" then
    family = existing
    return family
  end
  local height, flags = 13, ""
  local base = _G.ChatBubbleFont
  if type(base) == "table" and type(base.GetFont) == "function" then
    local ok, _, h, fl = pcall(base.GetFont, base)
    if ok and type(h) == "number" and h > 0 then height, flags = math.floor(h + 0.5), fl or "" end
  end
  local members = {}
  for i, m in ipairs(MEMBERS) do
    members[i] = { alphabet = m.alphabet, file = m.file, height = height + m.offset, flags = flags }
  end
  local ok, obj = pcall(CreateFontFamily, B.FAMILY_NAME, members)
  if ok and type(obj) == "table" then family = obj end
  return family or nil
end

local function bubbleString(bubble)
  if type(bubble) ~= "table" then return nil end
  if type(bubble.String) == "table" then return bubble.String end
  if bubble.GetChildren then
    local ok, child = pcall(bubble.GetChildren, bubble)
    if ok and type(child) == "table" and type(child.String) == "table" then return child.String end
  end
  return nil
end

-- the font strings we switched (weak keys: nothing is written into Blizzard's own objects)
local switched = setmetatable({}, { __mode = "k" })

-- Look at every bubble now; returns how many were switched to our family.
function B.Scan()
  if not B.Active() then return 0 end
  local api = C_ChatBubbles
  if not (api and api.GetAllChatBubbles) then return 0 end
  local ok, list = pcall(api.GetAllChatBubbles, false)
  if not ok or type(list) ~= "table" then return 0 end
  local n = 0
  for _, bubble in ipairs(list) do
    local fs = bubbleString(bubble)
    if fs and fs.GetText and fs.SetFontObject then
      if B.NeedsChatFace(fs:GetText()) then
        local f = B.Font()
        if f and not switched[fs] then
          fs:SetFontObject(f)
          switched[fs] = true
          n = n + 1
        end
      elseif switched[fs] then
        if _G.ChatBubbleFont then fs:SetFontObject(_G.ChatBubbleFont) end
        switched[fs] = nil
      end
    end
  end
  return n
end

-- A bubble gets its text after the chat event, so look on the next frame and once more a little later.
local function later()
  if not B.Active() then return end
  if C_Timer and C_Timer.After then
    C_Timer.After(0, B.Scan)
    C_Timer.After(0.2, B.Scan)
  else
    B.Scan()
  end
end
B.OnChat = later

if CreateFrame then
  local frame = CreateFrame("Frame")
  for _, e in ipairs(B.EVENTS) do pcall(frame.RegisterEvent, frame, e) end
  frame:SetScript("OnEvent", later)
end
