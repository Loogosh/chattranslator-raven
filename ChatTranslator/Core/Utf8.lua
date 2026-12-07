-- Chat-Translator - Core/Utf8.lua: byte-level UTF-8 helpers for Lua 5.1 (docs/SPEC-0.1.md section 3).
-- Lua 5.1's string library is ASCII-only and locale-dependent (string.lower, %a, %l, %u, %w, %p),
-- so everything here works on explicit byte ranges. Pure Lua: no WoW API, no globals besides ChatTranslator.
-- Tools/common.py mirrors Lower, Normalize and StripAccents byte for byte (Tests/test_tools.py proves it).

local Utf8 = {}
ChatTranslator.Utf8 = Utf8

local byte, char, sub, gsub, find, gmatch = string.byte, string.char, string.sub, string.gsub, string.find, string.gmatch
local floor = math.floor

-- One UTF-8 character: a lead byte (ASCII or C2-F4) followed by any continuation bytes.
local CHAR = "[%z\1-\127\194-\244][\128-\191]*"
Utf8.CHAR_PATTERN = CHAR

-- Iterator over the characters of s; each value is a 1-4 byte string.
function Utf8.Chars(s)
  return gmatch(s, CHAR)
end

-- Number of code points = number of non-continuation bytes.
function Utf8.Len(s)
  local _, n = gsub(s, "[^\128-\191]", "")
  return n
end

---------------------------------------------------------------------------------------------------
-- Case maps. Only these ranges are ever touched:
--   ASCII A-Z; Latin-1 À-Þ except ×; Latin Extended-A U+0100-017F (the case pairs Unicode defines,
--   except İ U+0130, whose lowercase is two characters); Ÿ -> ÿ; ẞ -> ß; Cyrillic А-Я, Ё and the four
--   Ukrainian capitals. Hangul and Han have no case.
---------------------------------------------------------------------------------------------------

local LOWER1, UPPER1 = {}, {}                     -- single ASCII byte -> its other case
for b = 65, 90 do
  LOWER1[char(b)] = char(b + 32)
  UPPER1[char(b + 32)] = char(b)
end

-- UTF-8 of a code point in U+0080-07FF (two bytes).
local function enc2(cp)
  return char(0xC0 + floor(cp / 64), 0x80 + cp % 64)
end

local LOWER2 = {}                                 -- two-byte sequence -> lowercase two-byte sequence
for b = 0x80, 0x9E do                             -- Latin-1 À-Þ (C3 80-9E) -> à-þ (C3 A0-BE)
  if b ~= 0x97 then LOWER2[char(0xC3, b)] = char(0xC3, b + 32) end   -- × (C3 97) is not a letter
end
for cp = 0x100, 0x137, 2 do                       -- Ā ā ... Ķ ķ: the even code point is the capital
  if cp ~= 0x130 then LOWER2[enc2(cp)] = enc2(cp + 1) end              -- İ: lowercase is two characters
end
for cp = 0x139, 0x147, 2 do LOWER2[enc2(cp)] = enc2(cp + 1) end      -- Ĺ ĺ ... Ň ň: odd = capital
for cp = 0x14A, 0x177, 2 do LOWER2[enc2(cp)] = enc2(cp + 1) end      -- Ŋ ŋ ... Ŷ ŷ (Œ œ, Š š): even = capital
LOWER2[enc2(0x178)] = enc2(0xFF)                  -- Ÿ -> ÿ
for cp = 0x179, 0x17D, 2 do LOWER2[enc2(cp)] = enc2(cp + 1) end      -- Ź ź Ż ż Ž ž
for b = 0x90, 0x9F do LOWER2[char(0xD0, b)] = char(0xD0, b + 32) end -- Cyrillic А-П (D0 90-9F) -> а-п (D0 B0-BF)
for b = 0xA0, 0xAF do LOWER2[char(0xD0, b)] = char(0xD1, b - 32) end -- Cyrillic Р-Я (D0 A0-AF) -> р-я (D1 80-8F)
LOWER2["\208\129"] = "\209\145"                   -- Ё -> ё
LOWER2["\208\132"] = "\209\148"                   -- Є -> є  (Ukrainian)
LOWER2["\208\134"] = "\209\150"                   -- І -> і
LOWER2["\208\135"] = "\209\151"                   -- Ї -> ї
LOWER2["\210\144"] = "\210\145"                   -- Ґ -> ґ

local UPPER2 = {}                                 -- the inverse map, for re-casing a gloss
for upper, lower in pairs(LOWER2) do UPPER2[lower] = upper end

local SHARP_S_CAPITAL, SHARP_S = "\225\186\158", "\195\159"   -- ẞ (U+1E9E, E1 BA 9E) -> ß (C3 9F)

-- Lowercase the ranges above; every other byte is returned unchanged.
function Utf8.Lower(s)
  if find(s, "[A-Z\195-\197\208\210\225]") then
    s = gsub(s, "[A-Z]", LOWER1)
    s = gsub(s, "[\195-\197\208\210][\128-\191]", LOWER2)
    if find(s, SHARP_S_CAPITAL, 1, true) then s = gsub(s, SHARP_S_CAPITAL, SHARP_S) end
  end
  return s
end

-- Russian fold: ё (D1 91) -> е (D0 B5).
function Utf8.FoldYo(s)
  if find(s, "\209\145", 1, true) then s = gsub(s, "\209\145", "\208\181") end
  return s
end

-- The dictionary-key normalisation: Lower, typographic apostrophe U+2019 -> ', then the language
-- folds (ru: ё -> е; no other language has one). Tools/common.py normalize() applies the same steps.
function Utf8.Normalize(s, lang)
  s = Utf8.Lower(s)
  if find(s, "\226\128\153", 1, true) then s = gsub(s, "\226\128\153", "'") end   -- U+2019 -> '
  if lang == "ru" then s = Utf8.FoldYo(s) end
  return s
end

-- Lowercase Latin letter with a diacritic -> plain ASCII letters (é -> e, ß -> ss, œ -> oe, ł -> l).
-- The input is expected to be normalised (lowercase). Used by the engine's "fold" tier for players
-- who type without accents ("nao" for "não"). Tools/common.py strip_accents() mirrors this table,
-- which was derived from Unicode decomposition (NFD) plus the letters that have none (æ œ ß ø đ ł ...).
local FOLD = {
  ["\195\159"] = "ss", ["\195\160"] = "a", ["\195\161"] = "a", ["\195\162"] = "a",
  ["\195\163"] = "a", ["\195\164"] = "a", ["\195\165"] = "a", ["\195\166"] = "ae",
  ["\195\167"] = "c", ["\195\168"] = "e", ["\195\169"] = "e", ["\195\170"] = "e", ["\195\171"] = "e",
  ["\195\172"] = "i", ["\195\173"] = "i", ["\195\174"] = "i", ["\195\175"] = "i", ["\195\176"] = "d",
  ["\195\177"] = "n", ["\195\178"] = "o", ["\195\179"] = "o", ["\195\180"] = "o", ["\195\181"] = "o",
  ["\195\182"] = "o", ["\195\184"] = "o", ["\195\185"] = "u", ["\195\186"] = "u", ["\195\187"] = "u",
  ["\195\188"] = "u", ["\195\189"] = "y", ["\195\190"] = "th", ["\195\191"] = "y",
  ["\196\129"] = "a", ["\196\131"] = "a", ["\196\133"] = "a", ["\196\135"] = "c", ["\196\137"] = "c",
  ["\196\139"] = "c", ["\196\141"] = "c", ["\196\143"] = "d", ["\196\145"] = "d", ["\196\147"] = "e",
  ["\196\149"] = "e", ["\196\151"] = "e", ["\196\153"] = "e", ["\196\155"] = "e", ["\196\157"] = "g",
  ["\196\159"] = "g", ["\196\161"] = "g", ["\196\163"] = "g", ["\196\165"] = "h", ["\196\167"] = "h",
  ["\196\169"] = "i", ["\196\171"] = "i", ["\196\173"] = "i", ["\196\175"] = "i", ["\196\177"] = "i",
  ["\196\179"] = "ij", ["\196\181"] = "j", ["\196\183"] = "k", ["\196\184"] = "k",
  ["\196\186"] = "l", ["\196\188"] = "l", ["\196\190"] = "l", ["\197\128"] = "l", ["\197\130"] = "l",
  ["\197\132"] = "n", ["\197\134"] = "n", ["\197\136"] = "n", ["\197\137"] = "n", ["\197\141"] = "o",
  ["\197\143"] = "o", ["\197\145"] = "o", ["\197\147"] = "oe", ["\197\149"] = "r",
  ["\197\151"] = "r", ["\197\153"] = "r", ["\197\155"] = "s", ["\197\157"] = "s", ["\197\159"] = "s",
  ["\197\161"] = "s", ["\197\163"] = "t", ["\197\165"] = "t", ["\197\167"] = "t", ["\197\169"] = "u",
  ["\197\171"] = "u", ["\197\173"] = "u", ["\197\175"] = "u", ["\197\177"] = "u", ["\197\179"] = "u",
  ["\197\181"] = "w", ["\197\183"] = "y", ["\197\186"] = "z", ["\197\188"] = "z", ["\197\190"] = "z",
  ["\197\191"] = "s",
}

function Utf8.StripAccents(s)
  if find(s, "[\195-\197]") then s = gsub(s, "[\195-\197][\128-\191]", FOLD) end
  return s
end

-- Cut s so that #result <= maxBytes, never inside a character. The ellipsis ("..." when nil;
-- "" or false for none) is part of the budget and is appended only when the text was cut.
function Utf8.Truncate(s, maxBytes, ellipsis)
  if ellipsis == nil then ellipsis = "..." elseif ellipsis == false then ellipsis = "" end
  if maxBytes < 0 then maxBytes = 0 end
  if #s <= maxBytes then return s end
  local budget = maxBytes - #ellipsis
  if budget < 0 then budget, ellipsis = maxBytes, "" end
  local cut = budget
  while cut > 0 do
    local b = byte(s, cut + 1)
    if not b or b < 0x80 or b >= 0xC0 then break end   -- byte cut+1 starts a character: safe to cut here
    cut = cut - 1
  end
  return sub(s, 1, cut) .. ellipsis
end

---------------------------------------------------------------------------------------------------
-- Character classes (byte ranges from translator_research/data-and-algorithms.md 3.1).
---------------------------------------------------------------------------------------------------

-- Class of the character starting at byte i of s, and that character's length in bytes.
-- Classes: "latin" | "latin1" | "cyr" | "hangul" | "jamo" | "han" | "kana" | "digit" | "space" | "punct" | "other".
local function classAt(s, i)
  local b = byte(s, i)
  if not b then return nil, 0 end
  if b < 0x80 then
    if (b >= 97 and b <= 122) or (b >= 65 and b <= 90) then return "latin", 1 end
    if b >= 48 and b <= 57 then return "digit", 1 end
    if b == 32 or b == 9 or b == 10 or b == 13 then return "space", 1 end
    return "punct", 1
  elseif b < 0xC0 then
    return "other", 1                              -- stray continuation byte
  elseif b < 0xE0 then
    local b2 = byte(s, i + 1) or 0
    if b == 0xC3 then
      if b2 == 0x97 or b2 == 0xB7 then return "punct", 2 end   -- × ÷
      return "latin1", 2                           -- À-ÿ
    elseif b == 0xC4 or b == 0xC5 then
      return "latin1", 2                           -- Latin Extended-A (ł ś ż ą ę œ ...)
    elseif b >= 0xD0 and b <= 0xD3 then
      return "cyr", 2                              -- Cyrillic block U+0400-04FF
    elseif b == 0xC2 then
      if b2 == 0xA0 then return "space", 2 end     -- no-break space
      return "punct", 2                            -- « » ¿ ¡ and friends
    end
    return "other", 2
  elseif b < 0xF0 then
    local b2 = byte(s, i + 1) or 0
    if b == 0xE3 then
      if b2 >= 0x81 and b2 <= 0x83 then return "kana", 3 end    -- Hiragana / Katakana
      if b2 >= 0x84 and b2 <= 0x86 then return "jamo", 3 end    -- Hangul compatibility jamo
      if b2 == 0x80 then return "punct", 3 end                   -- CJK punctuation U+3000-303F
      if b2 >= 0x90 then return "han", 3 end                     -- CJK Extension A from U+3400
      return "other", 3
    elseif b >= 0xE4 and b <= 0xE9 then
      return "han", 3                              -- CJK Unified Ideographs (and the rest of Ext A)
    elseif b >= 0xEA and b <= 0xED then
      if (b == 0xEA and b2 < 0xB0) or (b == 0xED and b2 > 0x9E) then return "other", 3 end
      return "hangul", 3                           -- Hangul syllables U+AC00-D7A3
    elseif b == 0xE1 then
      if b2 == 0xBA and byte(s, i + 2) == 0x9E then return "latin1", 3 end   -- ẞ
      return "other", 3
    elseif b == 0xEF then
      if b2 >= 0xBC then return "punct", 3 end     -- fullwidth forms U+FF00-FFEF
      return "other", 3
    end
    return "other", 3
  end
  return "other", 4                                -- emoji and other 4-byte characters
end
Utf8.ClassAt = classAt

-- Class of a single character given as a string.
function Utf8.ByteClass(ch)
  local cls = classAt(ch, 1)
  return cls or "other"
end

-- True when the first character is a capital we know how to lowercase.
function Utf8.IsUpperFirst(s)
  return LOWER1[sub(s, 1, 1)] ~= nil or LOWER2[sub(s, 1, 2)] ~= nil
end

-- True for "Привет", "Hello" and "Élan", false for "РТ", "WTS", "привет" and "". Used by the engine
-- so that a capitalised word re-cases its gloss while an all-caps abbreviation does not.
function Utf8.IsTitleCase(s)
  if not Utf8.IsUpperFirst(s) then return false end
  local _, l1 = classAt(s, 1)
  if l1 >= #s then return true end
  return LOWER1[sub(s, l1 + 1, l1 + 1)] == nil and LOWER2[sub(s, l1 + 1, l1 + 2)] == nil
end

-- Uppercase the first byte when it is a-z.
function Utf8.UpperFirstAscii(s)
  local u = UPPER1[sub(s, 1, 1)]
  if u then return u .. sub(s, 2) end
  return s
end

-- Uppercase the first character when it is a-z or a lowercase letter of the two-byte map above (the
-- reverse of the lowercase arithmetic). Used to re-case a gloss: "hello" -> "Привет", "élan" -> "Élan".
function Utf8.UpperFirst(s)
  local u = UPPER1[sub(s, 1, 1)]
  if u then return u .. sub(s, 2) end
  u = UPPER2[sub(s, 1, 2)]
  if u then return u .. sub(s, 3) end
  return s
end

---------------------------------------------------------------------------------------------------
-- WoW escape codes.
---------------------------------------------------------------------------------------------------

-- Removes |cXXXXXXXX / |cnNAME:, |r, |T...|t, |A...|a; turns |H...|h[text]|h into [text]; "||" -> "|".
function Utf8.StripCodes(s)
  if not find(s, "|", 1, true) then return s end
  s = gsub(s, "||", "\1")                          -- protect escaped pipes first
  s = gsub(s, "|H.-|h(.-)|h", "%1")
  s = gsub(s, "|c%x%x%x%x%x%x%x%x", "")
  s = gsub(s, "|cn[^:|]*:", "")
  s = gsub(s, "|r", "")
  s = gsub(s, "|T.-|t", "")
  s = gsub(s, "|A.-|a", "")
  s = gsub(s, "\1", "|")
  return s
end

-- What the edit box counts against the 255-byte limit.
function Utf8.VisibleLen(s)
  return #Utf8.StripCodes(s)
end
