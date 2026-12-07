-- Chat-Translator - ChatTranslator_ruRU/Morph.lua: the Russian SlangForm hook (Core/Engine.lua, SLANG FORM).
-- Russian declines its nouns, and chat declines the game words the same way: "на хардкоре", "без хилов",
-- "после Кел'Тузада", "в локации". The slang table holds the base form. D.declines (Data/Slang.lua, from the
-- kind column of Tools/lang/ru/slang.tsv) marks the slang keys that are nouns in their base form:
--   "s"   the gloss takes the English plural after an ending that is always plural (хилов -> healers)
--   "-"   the gloss never changes: a name, a mass noun, an abbreviation (Каражане -> Karazhan)
-- The engine calls the hook for a normalised word that no table knows. A case ending is cut off, the base
-- form is built back (nothing, а, я, ь, й, о or е), and the hook answers only when the result is a marked
-- key: { key, plural, proper }. proper is true for a key marked "-"; the engine gives a name-like word
-- (a capital inside a line) the gloss of such a key only, so "у Ники" and "из Читы" stay names. The spelling rules of Russian narrow the match: ы never follows г к х ж ш ч щ, the
-- plural of those stems is и, their genitive plural ей (after ж ш ч щ) and so on.
-- Left out on purpose: the genitive plural without an ending and the fleeting vowel (шмоток, бойца), which
-- cut letters out of the middle of the word; such forms stay rows of the slang table.
-- Pure Lua 5.1 string work; a Cyrillic letter is two bytes.
local D = ChatTranslator.Data.Register("ru")

local sub, byte = string.sub, string.byte

-- the class of the stem's last letter
local CLASS = {
  ["ж"] = "hush", ["ш"] = "hush", ["ч"] = "hush", ["щ"] = "hush",
  ["г"] = "velar", ["к"] = "velar", ["х"] = "velar",
  ["ц"] = "ts",
  ["и"] = "i",
  ["а"] = "vowel", ["е"] = "vowel", ["о"] = "vowel", ["у"] = "vowel", ["ы"] = "vowel", ["э"] = "vowel",
  ["ю"] = "vowel", ["я"] = "vowel",
  ["ь"] = "soft",
  ["й"] = false, ["ъ"] = false,
}

local function classOf(stem)
  local b = byte(stem, -2)
  if b ~= 208 and b ~= 209 then return nil end          -- the stem must end in a Cyrillic letter
  local c = CLASS[sub(stem, -2)]
  if c == nil then return "hard" end
  return c or nil
end

local function set(list)
  local t = {}
  for c in string.gmatch(list, "%a+") do t[c] = true end
  return t
end

local CONS = set("hard hush velar ts")       -- any consonant
local HARD = set("hard ts")                  -- takes ы and ов
local HUSHVEL = set("hush velar")            -- takes и where the others take ы
local HUSH = set("hush")
local HUSHTS = set("hush ts")
local SOFTENED = set("hard hush velar ts i vowel")   -- before я: неделя, локация, идея
local OPEN = set("i vowel")                  -- before й: музей, герой
local I = set("i")                           -- локаци-, прохождени-
local NEUTER = set("hard i soft")            -- before е: поле, прохождение, подземелье

-- ending -> rows of { what the stem takes back, classes of the stem's last letter, always plural }
local ENDS = {
  ["а"] = { { "", CONS }, { "о", CONS }, { "е", HUSHTS } },
  ["у"] = { { "", CONS }, { "а", CONS }, { "о", CONS }, { "е", HUSHTS } },
  ["ом"] = { { "", CONS }, { "о", CONS } },
  ["ем"] = { { "", HUSHTS }, { "ь", CONS }, { "й", OPEN }, { "е", NEUTER }, { "е", HUSHTS } },
  ["е"] = { { "", CONS }, { "а", CONS }, { "я", CONS }, { "ь", CONS }, { "й", OPEN }, { "о", CONS } },
  ["ы"] = { { "", HARD, true }, { "а", HARD } },
  ["и"] = { { "", HUSHVEL, true }, { "а", HUSHVEL }, { "я", SOFTENED }, { "ь", CONS }, { "й", OPEN, true },
            { "е", I } },
  ["ов"] = { { "", HARD, true }, { "", set("velar"), true } },
  ["ев"] = { { "", set("ts"), true }, { "й", OPEN, true } },
  ["ей"] = { { "", HUSH, true }, { "а", HUSHTS }, { "я", SOFTENED }, { "ь", CONS, true } },
  ["ой"] = { { "а", CONS } },
  ["ю"] = { { "я", SOFTENED }, { "ь", CONS }, { "й", OPEN }, { "е", NEUTER } },
  ["ью"] = { { "ь", CONS } },
  ["я"] = { { "ь", CONS }, { "й", OPEN }, { "е", NEUTER } },
  ["й"] = { { "я", I, true }, { "е", I, true } },
  ["ам"] = { { "", CONS, true }, { "а", CONS, true }, { "о", CONS, true }, { "е", HUSHTS, true } },
  ["ами"] = { { "", CONS, true }, { "а", CONS, true }, { "о", CONS, true }, { "е", HUSHTS, true } },
  ["ах"] = { { "", CONS, true }, { "а", CONS, true }, { "о", CONS, true }, { "е", HUSHTS, true } },
  ["ям"] = { { "я", SOFTENED, true }, { "ь", CONS, true }, { "й", OPEN, true }, { "е", NEUTER, true } },
  ["ями"] = { { "я", SOFTENED, true }, { "ь", CONS, true }, { "й", OPEN, true }, { "е", NEUTER, true } },
  ["ях"] = { { "я", SOFTENED, true }, { "ь", CONS, true }, { "й", OPEN, true }, { "е", NEUTER, true } },
}
D.caseEnds = ENDS   -- for the tests

-- the stem of "подземелье" ends in ь, which stays in every case form (подземелья, подземельям): it is part
-- of the stem here, and the base takes е back
D.SlangForm = function(w, data)
  local marks = data.declines
  if type(marks) ~= "table" then return nil end
  local n = #w
  for len = 6, 2, -2 do
    if n >= len + 4 then                                 -- a stem of two letters or more
      local rows = ENDS[sub(w, -len)]
      if rows then
        local stem = sub(w, 1, n - len)
        local class = classOf(stem)
        if class then
          for k = 1, #rows do
            local row = rows[k]
            if row[2][class] then
              local key = stem .. row[1]
              local mark = marks[key]
              if mark then return { key, row[3] and mark == "s" or false, mark == "-" } end
            end
          end
        end
      end
    end
  end
  return nil
end
