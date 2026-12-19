-- Chat-Translator - Core/Engine.lua: tokenizer and word-by-word lookup chain (docs/SPEC.md 5.4,
-- generalised in docs/SPEC-0.1.md section 5). Pure Lua 5.1: hash lookups plus the optional pack hooks
-- (Morph, Segment, elision, folded). No WoW API, no globals besides ChatTranslator.

local CT = ChatTranslator
local Engine = {}
CT.Engine = Engine

Engine.MIN_HIT_RATIO = 0.4        -- consumers decide with it; the engine only reports

local Utf8, Data = CT.Utf8, CT.Data
local classAt = Utf8.ClassAt
local byte, sub, find, gmatch, concat = string.byte, string.sub, string.find, string.gmatch, table.concat

-- Errors raised by a pack hook (Morph / Segment): code -> message. The hook is switched off for the
-- session after its first error so one broken pack never breaks chat; /ct dump shows the message.
Engine.hookErrors = {}

---------------------------------------------------------------------------------------------------
-- Data presence
---------------------------------------------------------------------------------------------------

-- True for (X, "en"), ("en", X), and Raven pivot (X, Y) via English when both packs are loaded.
-- Pure: this never loads a pack; callers ask ChatTranslator.Packs for that.
function Engine.CanTranslate(fromLang, toLang)
  if fromLang == toLang then return false end
  if toLang == "en" then return fromLang ~= "en" and Data.IsComplete(fromLang) end
  if fromLang == "en" then return Data.IsComplete(toLang) end
  -- pivot: source pack + user pack both complete (Translate runs two legs through English)
  return fromLang ~= "en" and Data.IsComplete(fromLang) and Data.IsComplete(toLang)
end

---------------------------------------------------------------------------------------------------
-- Tokenizer. Concatenating token.text of all tokens reproduces the input byte for byte.
-- kinds: link | code | icon | num | word | sep. A word is a maximal run of letters of ONE script group
-- (latin, cyr, hangul, han, kana); ' ’ - are allowed strictly between two letters of that group, except
-- between Han characters, which have no hyphenated words ("武荷聖-世界之樹" is two runs and a "-"). A script
-- change ends the word ("lfm坦克" -> "lfm", "坦克"). word tokens carry .script; a word right after a number
-- with no separator carries .glued = true.
---------------------------------------------------------------------------------------------------

local LETTER = {                   -- character class -> script group of a word
  latin = "latin", latin1 = "latin", cyr = "cyr",
  hangul = "hangul", jamo = "hangul", han = "han", kana = "kana",
}
Engine.LETTER = LETTER

-- Script group whose word tokens are the candidates of a source language.
local GROUP_OF_SCRIPT = { Latn = "latin", Cyrl = "cyr", Hang = "hangul", Hani = "han" }
local function groupOf(lang)
  local script = CT.LANG_SCRIPT and CT.LANG_SCRIPT[lang]
  return GROUP_OF_SCRIPT[script or ""] or "latin"
end
Engine.GroupOf = groupOf

-- Length of a word joiner at byte i: ' or - (1), ’ U+2019 (3), else 0.
local function joinerLen(s, i)
  local b = byte(s, i)
  if b == 39 or b == 45 then return 1 end
  if b == 0xE2 and byte(s, i + 1) == 0x80 and byte(s, i + 2) == 0x99 then return 3 end
  return 0
end

-- The end of the [ ... ] span that starts at byte i (nested pairs count: "[[22] Looking Further (248)]"),
-- or nil when it is not closed.
local function bracketEnd(text, i)
  local depth = 0
  for j = i, #text do
    local c = byte(text, j)
    if c == 91 then
      depth = depth + 1
    elseif c == 93 then
      depth = depth - 1
      if depth == 0 then return j end
    end
  end
  return nil
end

-- The end of a guild tag "<...>" that starts at byte i: closed within 40 bytes, no "<" or "|" inside, at least
-- one letter and only Latin letters ("<Sangre>", "<D E N T E D>"; not "<Безмятежность>", not a whole line
-- wrapped in < >). nil otherwise.
local function angleEnd(text, i)
  local e = find(text, ">", i + 1, true)
  if not e or e - i > 40 then return nil end
  local inner = sub(text, i + 1, e - 1)
  if find(inner, "[<|]") or not find(inner, "%a") or find(inner, "[\208-\255]") then return nil end
  return e
end

-- A web address starting at byte i ("discord.gg/abc12", "https://...", "www.x.com"): its end, or nil.
local function urlEnd(text, i)
  local _, e = find(text, "^https?://[^%s]+", i)
  if not e then _, e = find(text, "^www%.[^%s]+", i) end
  if not e then _, e = find(text, "^[%w%-]+%.%a%a+/[^%s]*", i) end
  return e
end

-- keepBrackets: a closed [ ... ] span is one "link" token and stays as typed (Translate sets it on the way
-- from English, where it is a quest or item name pasted as text: "[[70+] Hotter than Hell (10764)]").
-- keepAngles: a guild tag in < > (angleEnd) stays as typed in both directions ("<Sangre>", "<Ironforge Veterans>":
-- a translated guild name cannot be found in the game; the rare advert text in < > pays for that). A web
-- address (urlEnd) always stays as typed.
function Engine.Tokenize(text, keepBrackets, keepAngles)
  local tokens, n = {}, 0
  local len = #text
  local i = 1
  local glueNext = false

  local function push(kind, s, script)
    n = n + 1
    local t = { kind = kind, text = s, script = script }
    tokens[n] = t
    return t
  end

  while i <= len do
    local b = byte(text, i)
    if b == 124 then                                   -- "|" escape codes and links
      local b2 = byte(text, i + 1)
      if b2 == 124 then                                -- "||" escaped pipe
        push("code", "||"); i = i + 2
      elseif b2 == 99 then                             -- |cXXXXXXXX or |cnNAME:
        local _, e = find(text, "^|c%x%x%x%x%x%x%x%x", i)
        if not e then _, e = find(text, "^|cn[^:|]*:", i) end
        if e then
          local _, le = find(text, "^|H.-|h.-|h", e + 1)
          if le then                                   -- colour + link (+ |r) is one link token
            if sub(text, le + 1, le + 2) == "|r" then le = le + 2 end
            push("link", sub(text, i, le)); i = le + 1
          else
            push("code", sub(text, i, e)); i = e + 1
          end
        else
          push("sep", "|"); i = i + 1
        end
      elseif b2 == 72 then                             -- |H...|h[...]|h
        local _, le = find(text, "^|H.-|h.-|h", i)
        if le then push("link", sub(text, i, le)); i = le + 1 else push("sep", "|"); i = i + 1 end
      elseif b2 == 114 then                            -- |r
        push("code", "|r"); i = i + 2
      elseif b2 == 84 then                             -- |T...|t texture
        local _, e = find(text, "^|T.-|t", i)
        if e then push("code", sub(text, i, e)); i = e + 1 else push("sep", "|"); i = i + 1 end
      elseif b2 == 65 then                             -- |A...|a atlas
        local _, e = find(text, "^|A.-|a", i)
        if e then push("code", sub(text, i, e)); i = e + 1 else push("sep", "|"); i = i + 1 end
      elseif b2 == 110 then                            -- |n newline
        push("code", "|n"); i = i + 2
      else
        push("sep", "|"); i = i + 1
      end
      glueNext = false
    elseif b == 123 then                               -- {rt1} {skull} ... raid icons
      local _, e = find(text, "^{[A-Za-z0-9_]+}", i)
      if e then push("icon", sub(text, i, e)); i = e + 1 else push("sep", "{"); i = i + 1 end
      glueNext = false
    elseif b == 91 and keepBrackets then               -- [ ... ] as typed
      local e = bracketEnd(text, i)
      if e then push("link", sub(text, i, e)); i = e + 1 else push("sep", "["); i = i + 1 end
      glueNext = false
    elseif b == 60 and keepAngles and angleEnd(text, i) then   -- <Guild Name> as typed
      local e = angleEnd(text, i)
      push("link", sub(text, i, e)); i = e + 1
      glueNext = false
    elseif b < 128 and urlEnd(text, i) and not (n > 0 and tokens[n].kind == "word") then   -- discord.gg/abc as typed
      local e = urlEnd(text, i)
      push("link", sub(text, i, e)); i = e + 1
      glueNext = false
    else
      local cls, clen = classAt(text, i)
      if cls == "digit" then
        local _, e = find(text, "^[0-9]+", i)
        push("num", sub(text, i, e)); i = e + 1
        glueNext = true
      elseif LETTER[cls] then
        local start, script = i, LETTER[cls]
        local j = i + clen
        while j <= len do
          local c2, l2 = classAt(text, j)
          local g2 = LETTER[c2]
          if g2 then
            if g2 ~= script then break end             -- a script change ends the word
            j = j + l2
          else
            local jl = (script ~= "han") and joinerLen(text, j) or 0
            if jl == 0 then break end
            local c3 = classAt(text, j + jl)
            if LETTER[c3] ~= script then break end      -- a joiner must sit between two letters of this script
            j = j + jl
          end
        end
        local t = push("word", sub(text, start, j - 1), script)
        if glueNext then t.glued = true end
        glueNext = false
        i = j
      else
        -- separator run: spaces, punctuation, other; stops before | { digits and letters
        local start = i
        local j = i + clen
        while j <= len do
          local bj = byte(text, j)
          if bj == 124 or bj == 123 or (bj == 91 and keepBrackets) or (bj == 60 and keepAngles and angleEnd(text, j)) then break end
          local c2, l2 = classAt(text, j)
          if c2 == "digit" or LETTER[c2] then break end
          j = j + l2
        end
        push("sep", sub(text, start, j - 1)); i = j
        glueNext = false
      end
    end
  end
  return tokens
end

---------------------------------------------------------------------------------------------------
-- Pack hooks (docs/SPEC-0.1.md 6.4). Called through pcall; a hook that raises is switched off.
---------------------------------------------------------------------------------------------------

local function callHook(D, name, a)
  local fn = D[name]
  if type(fn) ~= "function" then return nil end
  local ok, res = pcall(fn, a, D)
  if not ok then
    D[name] = nil
    Engine.hookErrors[(D.lang or "?") .. "." .. name] = tostring(res)
    return nil
  end
  if type(res) ~= "table" then return nil end
  return res
end

-- Maximum matching over the pack's own keys (slang, phrases, lemmas, forms), at most D.segMax characters
-- per word (default 4). Forward and backward matching are both run; the split with fewer pieces wins,
-- then the one with fewer unknown single characters, then the forward one. A character that starts no
-- known word is a piece of its own. This is the default segmentation of a Han run when the pack has no
-- Segment hook, and a Segment hook may call it too. Returns an array of strings whose concatenation is
-- `run`. (translator_research/data-and-algorithms.md 2.3: forward matching alone splits 去死|亡 in
-- 有人要去死亡矿井吗; the backward pass finds 去|死亡矿井.)
local function knownKey(D, w)
  return D.slang[w] or D.phrases[w] or D.lemmas[w] or D.forms[w]
end

local function matchForward(chars, n, maxChars, D)
  local out, i = {}, 1
  while i <= n do
    local took = 1
    for L = (maxChars < n - i + 1) and maxChars or (n - i + 1), 2, -1 do
      if knownKey(D, concat(chars, "", i, i + L - 1)) then took = L; break end
    end
    out[#out + 1] = concat(chars, "", i, i + took - 1)
    i = i + took
  end
  return out
end

local function matchBackward(chars, n, maxChars, D)
  local rev, j = {}, n
  while j >= 1 do
    local took = 1
    for L = (maxChars < j) and maxChars or j, 2, -1 do
      if knownKey(D, concat(chars, "", j - L + 1, j)) then took = L; break end
    end
    rev[#rev + 1] = concat(chars, "", j - took + 1, j)
    j = j - took
  end
  local out = {}
  for k = #rev, 1, -1 do out[#out + 1] = rev[k] end
  return out
end

local function unknownSingles(pieces, D)
  local c = 0
  for k = 1, #pieces do
    local p = pieces[k]
    if not knownKey(D, p) and #p <= 4 then c = c + 1 end
  end
  return c
end

function Engine.MaxMatch(run, D, maxChars)
  maxChars = maxChars or D.segMax or 4
  local chars, n = {}, 0
  for ch in gmatch(run, Utf8.CHAR_PATTERN) do n = n + 1; chars[n] = ch end
  local f = matchForward(chars, n, maxChars, D)
  if #f <= 1 then return f end
  local b = matchBackward(chars, n, maxChars, D)
  if #b < #f then return b end
  if #b == #f and unknownSingles(b, D) < unknownSingles(f, D) then return b end
  return f
end

---------------------------------------------------------------------------------------------------
-- Lookup chains
---------------------------------------------------------------------------------------------------

-- slang, then lemma, then form -> lemma. One normalised key of the pack's language.
local function resolveKey(D, k)
  local g = D.slang[k]
  if g then return g end
  g = D.lemmas[k]
  if g then return g end
  local l = D.forms[k]
  if l then return D.lemmas[l] end
  return nil
end

-- A Morph candidate: one key, or several keys separated by single spaces that must ALL resolve
-- (a compound split "gruppensuche" -> "gruppe suche", a stem plus particle "던전 에서").
local function resolveCandidate(D, cand)
  if type(cand) ~= "string" or cand == "" then return nil end
  if not find(cand, " ", 1, true) then return resolveKey(D, cand) end
  local out
  for part in gmatch(cand, "[^ ]+") do
    local g = resolveKey(D, part)
    if not g then return nil end
    out = out and (out .. " " .. g) or g
  end
  return out
end

-- STRETCH: a letter held for emphasis ("neeein", "schööön", "спасибооо", "graaazie"). Every run of three or
-- more of the same character is cut to two, then to one, and the word looked up again (slang, lemma, form,
-- then typed without accents). One pattern per UTF-8 length, so a Cyrillic or Hangul letter counts as one
-- character. A word either of whose shorter forms a Latin-script pack knows as an English head stays as
-- typed, even when the pack has a form too: "hiii guys", "sooo good" and "LAST SPOTTT" are English ("spott"
-- is German for taunt). The cost: de "suuuper" and "gutttt" stay as typed as well.
-- Only the runs of three or more are cut: "tschüüüss" -> "tschüüss", "tschüss" (the ss stays).
-- A word that is one letter held ("ууу", "ооо", "mmm", "III") is a sound or an abbreviation: it is cut to two
-- ("ггг" -> "гг"), never to the single letter, which is a word of its own (ru "у" = at, "и" = and).
local RUNS = { "([%z\1-\127])%1%1", "([\192-\223][\128-\191])%1%1", "([\224-\239][\128-\191][\128-\191])%1%1" }
local ONE_CHAR = "^[%z\1-\127\192-\255][\128-\191]*$"
local function cutRuns(w, keep)
  local out, n, prev, run = {}, 0, nil, 0
  for ch in gmatch(w .. " ", Utf8.CHAR_PATTERN) do   -- the space flushes the last run
    if ch == prev then
      run = run + 1
    else
      if prev then
        local times = run >= 3 and keep or run
        for _ = 1, times do n = n + 1; out[n] = prev end
      end
      prev, run = ch, 1
    end
  end
  return concat(out, "", 1, n)
end

local function stretchedToEnglish(D, w)
  local hasRun = false
  for r = 1, 3 do
    if find(w, RUNS[r]) then hasRun = true; break end
  end
  if not hasRun then return nil end
  local c2, c1 = cutRuns(w, 2), cutRuns(w, 1)
  if CT.LANG_SCRIPT[D.meta and D.meta.lang or ""] == "Latn" then
    local enSlang, enRu = D.enSlang, D.enRu
    if enSlang[c2] or enRu[c2] or enSlang[c1] or enRu[c1] then return nil end
  end
  for keep = 2, find(c1, ONE_CHAR) and 2 or 1, -1 do
    local c = keep == 2 and c2 or c1
    local g = resolveKey(D, c)
    if not g and D.folded then
      local f = D.folded[Utf8.StripAccents(c)]
      if f then g = resolveKey(D, f) end
    end
    if g then return g, "morph" end
  end
  return nil
end

-- The English plural of a gloss, for a word typed in the plural whose row is the singular (SLANG FORM below):
-- "healer" -> "healers", "shadow priest" -> "shadow priests", "ability" -> "abilities", "boss" -> "bosses".
-- Only a gloss of lowercase words is touched: a capital, a digit, a slash or an apostrophe marks a name, an
-- abbreviation or two senses. A last word that has no plural in chat ("gear", "loot", "gold"), that ends in a
-- way whose plural is not plain ("hero", "elf" outside the short list), or that already ends in s stays as it
-- is: the singular is the row the reader had before.
local PLURAL_IRREGULAR, PLURAL_NONE = {}, {}
for one, many in gmatch([[
man:men woman:women child:children person:people foot:feet tooth:teeth mouse:mice wolf:wolves elf:elves
dwarf:dwarves thief:thieves knife:knives staff:staves shelf:shelves leaf:leaves life:lives half:halves
]], "(%a+):(%a+)") do
  PLURAL_IRREGULAR[one] = many
end
for word in gmatch([[
gear loot gold silver copper mana stuff info damage healing armor cloth leather mail plate food water money
aggro threat honor reputation rep exp experience luck help fun content progress
]], "%a+") do
  PLURAL_NONE[word] = true
end

function Engine.Plural(g)
  if type(g) ~= "string" or find(g, "[^%l ]") then return g end
  local head, last = string.match(g, "^(.-)(%l+)$")
  if not last or #last < 3 or PLURAL_NONE[last] then return g end
  if head ~= "" and sub(head, -1) ~= " " then return g end
  local irregular = PLURAL_IRREGULAR[last]
  if irregular then return head .. irregular end
  local e1, e2 = sub(last, -1), sub(last, -2)
  if e2 == "ss" or e2 == "ch" or e2 == "sh" or e1 == "x" then return g .. "es" end
  if e1 == "s" or e1 == "z" or e1 == "f" or e1 == "o" or e2 == "fe" then return g end
  if e1 == "y" then
    if find(sub(last, -2, -2), "[aeiou]") then return g .. "s" end
    return sub(g, 1, -2) .. "ies"
  end
  return g .. "s"
end

-- SLANG FORM (X -> en): a language that declines its nouns declines the game words too (ru "на хардкоре",
-- "Кел'Тузада", "без хилов"), and the tables hold the base form. D.SlangForm (optional pack hook, in the
-- pack's Morph.lua) reads a word no table knows as a case form of a slang key the pack has marked as a noun
-- and returns { key, plural, proper }: the word takes that key's gloss, in the English plural when plural is
-- true. Only the hand-written slang table answers, so a name-like word may ask too ("на Хардкоре"), but it
-- takes the gloss only of a key the pack calls proper (a name, a mode, a place): a capital inside a line on
-- the case form of a common noun is far more often a person or a town ("у Ники", "из Читы").
local function slangForm(D, w, nameLike)
  if type(D.SlangForm) ~= "function" then return nil end
  local res = callHook(D, "SlangForm", w)
  if not res or (nameLike and not res[3]) then return nil end
  local key = res[1]
  local g = type(key) == "string" and D.slang[key]
  if type(g) ~= "string" or g == "" then return nil end
  if res[2] then g = Engine.Plural(g) end
  return g, "morph"
end

-- X -> en, one normalised word. Returns gloss, tier or nil.
-- slangOnly: the word looks like a name (title case right after another word, see afterWord below),
-- so only the hand-written tables may gloss it; the general dictionary would turn "Вера" into "faith".
-- noSplit: set for the parts of an elision/split so they do not recurse.
local function lookupToEnglish(D, w, glued, slangOnly, noSplit)
  if glued then
    local u = D.units[w]
    if u then return u, "unit" end
  end
  local g = D.slang[w]
  if g then return g, "slang" end
  -- D.dropWords (optional, pl): a word English has no word for ("się"); the empty gloss leaves it out
  if D.dropWords and D.dropWords[w] then return "", "slang" end
  if slangOnly then return slangForm(D, w, true) end
  g = D.lemmas[w]
  if g then return g, "exact" end
  local lemma = D.forms[w]
  if lemma then
    g = D.lemmas[lemma]
    if g then return g, "form" end
  end
  if noSplit then return nil end
  -- A word a Latin-script pack knows only as an English head is English typed inside the line: the guessing
  -- tiers below must not turn it into a look-alike (the Italian Morph read "more" as "mora", mulberry, and
  -- "/w for more info" went out as "/whisper for mulberry info").
  if (D.enSlang[w] or D.enRu[w]) and CT.LANG_SCRIPT[D.meta and D.meta.lang or ""] == "Latn" then return nil end
  if find(w, "-", 1, true) then                         -- SPLIT: every part must resolve
    local out
    for part in gmatch(w, "[^-]+") do
      local pg = resolveKey(D, part)
      if not pg then out = nil; break end
      out = out and (out .. " " .. pg) or pg
    end
    if out then return out, "split" end
  end
  local elision = D.elision                             -- ELISION (fr/it): l'eau -> l' + eau
  if elision and find(w, "'", 1, true) then
    local pre = string.match(w, "^[^']+'")
    local pg = pre and elision[pre]
    if pg then
      local rest = sub(w, #pre + 1)
      local rg = rest ~= "" and lookupToEnglish(D, rest, false, false, true)
      if not rg and rest ~= "" and D.folded then          -- l'equipe: the rest typed without accents
        local c = D.folded[Utf8.StripAccents(rest)]
        if c and c ~= rest then rg = resolveKey(D, c) end
      end
      if rg then
        if pg ~= "" then return pg .. " " .. rg, "elision" end
        return rg, "elision"
      end
    end
  end
  local folded = D.folded                               -- FOLD: typed without accents ("nao" -> "não")
  if folded then
    local c = folded[Utf8.StripAccents(w)]
    if c and c ~= w then
      g = resolveKey(D, c)
      if g then return g, "fold" end
    end
  end
  do                                                    -- SLANG FORM: a case form of a marked slang noun
    local sg, st = slangForm(D, w)
    if sg then return sg, st end
  end
  if D.Morph then                                       -- MORPH: the pack's candidates, in its order
    local cands = callHook(D, "Morph", w)
    if cands then
      for k = 1, #cands do
        g = resolveCandidate(D, cands[k])
        if g then return g, "morph" end
      end
    end
  end
  return stretchedToEnglish(D, w)
end

-- en -> X light suffix rules, tried in this order.
local SUFFIX = {
  { "'s", "" }, { "s", "" }, { "es", "" }, { "ed", "" }, { "d", "" },
  { "ing", "" }, { "ing", "e" }, { "ies", "y" },
}

-- English irregular pasts and participles -> base form, shared by every pack (en -> X only, and only for a
-- word no pack table knows). Left out on purpose: forms that are common words of their own in chat, where
-- the base would be the wrong reading ("left" the side, "stuck", "drunk", "lay", "ground", "wound", "bound",
-- "rose", "lit", "dove", "bore", "fed" up, "led", "bit"), "did" / "done", which are "did you pull?" and
-- "I'm done" far more often than the verb do, "gone", which is "it's gone" (the base reads "it's go", es
-- "es vamos"), "sat", which is Saturday in chat ("raid on sat"), and "ran", whose base "run" the tables read
-- as a dungeon run ("ran out of mana"). "felt" the cloth is rare enough to stay in.
local EN_IRREGULAR = {}
for form, base in gmatch([[
went:go got:get gotten:get forgot:forget forgotten:forget took:take taken:take came:come
saw:see seen:see made:make said:say told:tell found:find thought:think knew:know known:know gave:give
given:give bought:buy sold:sell sent:send heard:hear kept:keep met:meet paid:pay fell:fall fallen:fall
felt:feel brought:bring broke:break broken:break ate:eat eaten:eat drank:drink slept:sleep woke:wake
woken:wake wrote:write written:write stood:stand understood:understand meant:mean spent:spend held:hold
won:win lost:lose began:begin begun:begin became:become built:build caught:catch
taught:teach fought:fight chose:choose chosen:choose drove:drive driven:drive flew:fly flown:fly
threw:throw thrown:throw grew:grow grown:grow spoke:speak spoken:speak stole:steal stolen:steal
froze:freeze frozen:freeze hid:hide hidden:hide rode:ride ridden:ride swam:swim sang:sing
blew:blow blown:blow dealt:deal dug:dig fled:flee hung:hang lent:lend slid:slide spun:spin swore:swear
wore:wear worn:wear tore:tear torn:tear forgave:forgive forgiven:forgive shot:shoot
bitten:bite shook:shake shaken:shake mistook:mistake mistaken:mistake
]], "(%a+):(%a+)") do
  EN_IRREGULAR[form] = base
end
Engine.EN_IRREGULAR = EN_IRREGULAR

-- Stems of two letters that the suffix rules may reach (going, doing, goes).
local SHORT_STEM = { go = true, ["do"] = true }
local VOWEL = { a = true, e = true, i = true, o = true, u = true, y = true }
-- Words whose stem the tables read as another word: "kidding" is joking, "kid" a child; "running" (out of
-- mana, late, to the entrance) is the verb, "run" in the tables is a dungeon run or a boost (zh 车); "logged"
-- in or off, "log" a piece of wood (fr "bûche", es "tronco"); "setting" up, "set" a gear set; "wedding",
-- "wed" Wednesday.
local NO_STEM = { kidding = true, running = true, logged = true, logging = true, setting = true, wedding = true }

-- en -> X, one lowercased word. Returns gloss, tier or nil.
-- slangOnly: see lookupToEnglish ("Bob" must not become the verb "to bob").
-- inflect: also try EN_IRREGULAR and the wider suffix rules (a doubled consonant: grabbing -> grab, stopped
-- -> stop; "ied" -> "y": tried -> try; the stems go and do). Translate sets it; EnglishWords does not, so
-- which lines count as English stays as it was.
-- D.enFunc (optional, hand-written): English function words -> gloss, "" = leave the word out. It comes
-- before enSlang and the inverted dictionary, which turned "the" into "тем" (fix/RECOMMENDATION.md rank 4).
local function lookupFromEnglish(D, w, slangOnly, inflect)
  local f = D.enFunc
  local g = f and f[w]
  if g then return g, "func" end
  g = D.enSlang[w]
  if g then return g, "slang" end
  if slangOnly then return nil end
  g = D.enRu[w]
  if g then return g, "exact" end
  local lw = #w
  if lw >= 4 then
    for k = 1, #SUFFIX do
      local suf, add = SUFFIX[k][1], SUFFIX[k][2]
      local ls = #suf
      if lw > ls and sub(w, -ls) == suf then
        local c = sub(w, 1, lw - ls) .. add
        if #c >= 3 then
          g = D.enSlang[c] or D.enRu[c]
          if g then return g, "suffix" end
        end
      end
    end
  end
  if not inflect then return nil end
  -- the wider rules run only after every rule above missed, so no word they knew reads differently. They
  -- ask the dictionary before the hand rows: a hand row holds the game's sense of the base ("run" is a
  -- boost, zh 车), while "running" and "ran" are the verb.
  local base = EN_IRREGULAR[w]
  if base then
    g = D.enRu[base] or D.enSlang[base]
    if g then return g, "suffix" end
  end
  if lw >= 4 and not NO_STEM[w] then
    for k = 1, #SUFFIX do
      local suf, add = SUFFIX[k][1], SUFFIX[k][2]
      local ls = #suf
      if lw > ls and sub(w, -ls) == suf then
        local c = sub(w, 1, lw - ls) .. add
        local lc = #c
        if lc == 2 and SHORT_STEM[c] then
          g = D.enRu[c] or D.enSlang[c]
          if g then return g, "suffix" end
        elseif add == "" and lc >= 4 and (suf == "ed" or suf == "ing") then
          local last = sub(c, -1)
          if last == sub(c, -2, -2) and not VOWEL[last] then
            c = sub(c, 1, lc - 1)
            g = D.enRu[c] or D.enSlang[c]
            if g then return g, "suffix" end
          end
        end
      end
    end
    if sub(w, -3) == "ied" then
      local c = sub(w, 1, lw - 3) .. "y"
      g = D.enRu[c] or D.enSlang[c]
      if g then return g, "suffix" end
    end
  end
  return nil
end

-- Normalised form of a word token, cached on the token.
local function norm(tok, lang)
  local w = tok.norm
  if not w then
    w = Utf8.Normalize(tok.text, lang)
    tok.norm = w
  end
  return w
end

-- Phrase keys typed without their accents ("ca marche" for "ça marche"): accent-less key -> the pack's key,
-- built once per pack table on first use. A key that is already a phrase of its own (es and pt ship such
-- copies) is left out, and so is one two keys strip to (which one would win depends on table order).
-- false = the pack has no accented phrase key (ru, ko, zh), so the lookup costs nothing there.
local phraseFolds = setmetatable({}, { __mode = "k" })
local function foldedPhrases(D)
  local idx = phraseFolds[D]
  if idx == nil then
    idx = false
    local phrases = D.phrases
    for pk in pairs(phrases) do
      if type(pk) == "string" and find(pk, " ", 1, true) then
        local s = Utf8.StripAccents(pk)
        if s ~= pk and phrases[s] == nil then
          idx = idx or {}
          local had = idx[s]
          if had == nil then idx[s] = pk elseif had ~= pk then idx[s] = false end
        end
      end
    end
    phraseFolds[D] = idx
  end
  return idx
end

-- Senses of the small words a line is built from. A typed word with one of these senses is that word far
-- more often than another word typed without its accent: fr "sur" (on) / "sûr", "a" (has) / "à",
-- "la" (the) / "là", "ou" (or) / "où", de "schon" (already) / "schön", it "e" (and) / "è".
local SMALL_SENSE = {}
for g in gmatch("has have or on the already and there here if of from to at in it he she you your my me we us "
  .. "they them this that is are but not a an some with for by as yes no so more now", "[a-z]+") do
  SMALL_SENSE[g] = true
end

-- True when the typed word is such a small word of its own and the phrase's word means something else.
local function smallWord(D, typed, real)
  if typed == real then return false end
  local g = resolveKey(D, typed)
  return g ~= nil and SMALL_SENSE[g] == true and g ~= resolveKey(D, real)
end

-- True when the token two places from j (across one single space) is a word.
local function wordAcrossSpace(tokens, j, step)
  local sp, w = tokens[j + step], tokens[j + 2 * step]
  return sp ~= nil and w ~= nil and sp.kind == "sep" and sp.text == " " and w.kind == "word"
end

-- The gloss of the phrase whose key strips to the typed key of k words at token i, else nil. In a
-- Latin-script pack a phrase whose every word the pack knows as an English head is English typed inside the
-- line (the rule lookupToEnglish keeps for one word): "a part of" must not become French "à part".
-- A small word at the open end of the phrase keeps its own sense when the line goes on there: "je suis pas
-- sur discord" is "on Discord" and "qui a la pierre" is "has the stone", while "je suis pas sur" at the end
-- of a line, or before a comma, is "pas sûr". The last word is checked in a phrase of any length, the first
-- word in a phrase of up to three words (a longer phrase carries its own context: "a la recherche d'un").
local function foldedPhraseGloss(D, fold, key, tokens, i, k, lang)
  local pk = fold[Utf8.StripAccents(key)]
  if not pk then return nil end
  if CT.LANG_SCRIPT[D.meta and D.meta.lang or ""] == "Latn" then
    local enSlang, enRu = D.enSlang, D.enRu
    local english = true
    for m = 0, k - 1 do
      local x = norm(tokens[i + 2 * m], lang)
      if not (enSlang[x] or enRu[x]) then english = false; break end
    end
    if english then return nil end
  end
  local iLast = i + 2 * (k - 1)
  if wordAcrossSpace(tokens, iLast, 1)
     and smallWord(D, norm(tokens[iLast], lang), sub(pk, (find(pk, "[^ ]+$")))) then
    return nil
  end
  if k <= 3 and wordAcrossSpace(tokens, i, -1)
     and smallWord(D, norm(tokens[i], lang), sub(pk, 1, (find(pk, " ", 1, true)) - 1)) then
    return nil
  end
  return D.phrases[pk]
end

-- True when s starts with an opening bracket or quote mark: ( [ { < and « “ ‘ 《 「 『 【 （.
local OPENERS = { "(", "[", "{", "<", "\194\171", "\226\128\156", "\226\128\152", "\227\128\138", "\227\128\140",
                  "\227\128\142", "\227\128\144", "\239\188\136" }
local function opensBracket(s)
  for n = 1, #OPENERS do
    local o = OPENERS[n]
    if sub(s, 1, #o) == o then return true end
  end
  return false
end

local buf = {}                     -- reusable output buffer (no per-call allocation)
local rec = {}                     -- what each output slot came from, kept only for a pack's Reorder hook
local OTHER, SEP = { k = "o" }, { k = "s" }

-- True when the token at i follows another word with nothing but spaces between ("thx Bob",
-- "gg Alice", "Край Света"). A title-case word in that position is most likely a name, so only the
-- hand-written tables may gloss it. Punctuation, a number, a code, a link or an icon before it
-- resets this ("need tank. Bob", "(Среда, Четверг)" and "23.00 Суббота" are looked up in full).
local function afterWord(tokens, i)
  local j = i - 1
  while j >= 1 do
    local p = tokens[j]
    if p.kind == "sep" then
      if find(p.text, "[^ \t]") then return false end
    else
      return p.kind == "word"
    end
    j = j - 1
  end
  return false
end

-- True when the word before token i (spaces only between) has no capital letter.
local function prevWordLower(tokens, i)
  local j = i - 1
  while j >= 1 and tokens[j].kind == "sep" do j = j - 1 end
  local p = tokens[j]
  return p ~= nil and p.kind == "word" and not find(p.text, "%u")
end

-- Words kept exactly as typed in both directions ("WoW" is the game, not "wow" or "Donnerwetter").
local KEEP_AS_TYPED = { WoW = true }

-- Player names (0.7.7). Engine.names holds, lowercased, the words of the names of the players the addon knows:
-- the player, the group, the guild and the players who spoke lately (Core/Incoming.lua fills it). Such a word
-- typed with a capital letter is a name and stays as typed, in both directions and anywhere in the line, also at
-- its start and in German, where every noun has a capital ("Noël tu viens ?" is not "Christmas gift are you
-- coming?", "danke Sturm" is not "thanks storm"). Empty, it changes nothing.
Engine.names = {}

-- Length of the apostrophe (' or ’) a separator token starts with, else 0.
local function aposLen(tok)
  if not tok or tok.kind ~= "sep" or byte(tok.text, 1) == 45 then return 0 end
  return joinerLen(tok.text, 1)
end

local function isWordish(tok)
  return tok and (tok.kind == "word" or tok.kind == "num")
end

local function newStats(fromLang, toLang)
  return {
    from = fromLang, to = toLang,
    words = 0, hit = 0, unknown = 0,
    tiers = { phrase = 0, glue = 0, unit = 0, slang = 0, exact = 0, form = 0, split = 0,
              elision = 0, fold = 0, morph = 0, suffix = 0, func = 0, translit = 0 },
    unknownList = {},
    changed = false,
  }
end

local function addUnknown(stats, text)
  stats.unknown = stats.unknown + 1
  local list = stats.unknownList
  if #list < 20 then list[#list + 1] = text end
end

-- Fullwidth and CJK punctuation -> ASCII on the way to English: the fullwidth forms U+FF01-FF5E, the
-- ideographic space and 、。〈〉《》「」『』【】〜. An English client's chat font has no glyph for them.
local WIDE_PUNCT = {}
for k = 1, 0x5E do                                   -- U+FF01..FF5E -> ASCII 0x21..0x7E
  local cp = 0xFF00 + k
  WIDE_PUNCT[string.char(0xEF, 0x80 + math.floor(cp / 64) % 64, 0x80 + cp % 64)] = string.char(0x20 + k)
end
WIDE_PUNCT["\239\189\156"] = "||"                    -- ｜ (U+FF5C): an escaped pipe, never an escape code
for b3, ascii in pairs({ [0x80] = " ", [0x81] = ",", [0x82] = ".", [0x88] = "\"", [0x89] = "\"", [0x8A] = "\"",
                         [0x8B] = "\"", [0x8C] = "\"", [0x8D] = "\"", [0x8E] = "\"", [0x8F] = "\"", [0x90] = "[",
                         [0x91] = "]", [0x9C] = "~" }) do
  WIDE_PUNCT[string.char(0xE3, 0x80, b3)] = ascii
end

-- A separator on its way to English with its wide punctuation made ASCII; a space is added after a
-- closing , . ! ? : ; ) ] when a word or number follows directly ("tank，速来" -> "tank, 速来"), and before
-- an opening ( [ that follows a word ("求组（10人）" -> "LFG (10 people)").
local function asciiPunct(s, prevTok, nextTok)
  if not find(s, "[\227\239]") then return s end
  s = string.gsub(s, "[\227\239][\128-\191][\128-\191]", WIDE_PUNCT)
  if isWordish(nextTok) and find(s, "[,%.!%?:;%)%]]$") then s = s .. " " end
  if isWordish(prevTok) and find(s, "^[%(%[]") then s = " " .. s end
  return s
end

-- A raid-target name in the client's language between braces ("{звезда}", "{Totenschädel}", "{骷髅}") is
-- drawn as an icon only by clients of that language; on the way to English it becomes "{rtN}", which every
-- client draws (word by word it became "{Dead skull/head}"). CT.RAID_ICONS (lowercased name -> 1..8) is
-- filled at login from Blizzard's ICON_TAG_LIST (Core/Options.lua); without it nothing changes here.
local function iconIndex(tokens, i)
  local icons = CT.RAID_ICONS
  if not icons then return nil end
  local p, nx = tokens[i - 1], tokens[i + 1]
  if not (p and nx and p.kind == "sep" and nx.kind == "sep") then return nil end
  if byte(p.text, #p.text) ~= 123 or byte(nx.text, 1) ~= 125 then return nil end
  return icons[Utf8.Lower(tokens[i].text)]
end

---------------------------------------------------------------------------------------------------
-- Output tidy-up (fix/RECOMMENDATION.md rank 2 and 2.7). Word by word, two neighbouring glosses can
-- repeat a word ("looking for" + "for"), a pronoun can meet its own contraction ("Yo estoy" -> "I" +
-- "I'm"), a unit after a number can be read as a word ("+30k" -> "+30ok" in Italian) and a German noun
-- keeps its capital in the middle of an English sentence. No a -> an rule: it made "An only" out of
-- "Un solo" in the engine audit.
---------------------------------------------------------------------------------------------------

-- English units and multipliers that stay as typed after a number, glued ("30k", "5g", "2x") or after
-- one space ("300 g", "5 min"): the dictionaries know them as words ("k" -> "ok", "g" -> a letter).
local EN_UNITS = {}
for u in gmatch("k kk m g s c h x min mins sec secs hr hrs ms am pm man v", "%S+") do EN_UNITS[u] = true end
Engine.EN_UNITS = EN_UNITS

-- The pack's units read backwards, English unit -> the pack's own spelling (ru г -> g gives g -> г, so
-- "5g" reads "5г"). Several keys for one unit: the key spelled like the English unit wins, else the
-- shortest, else the first in byte order. Built once per pack table, on first use.
local unitsBack = setmetatable({}, { __mode = "k" })
local function enUnit(D, w)
  local back = unitsBack[D]
  if not back then
    back = {}
    for k, v in pairs(D.units) do
      if type(k) == "string" and type(v) == "string" then
        local cur = back[v]
        if not cur or (cur ~= v and (k == v or #k < #cur or (#k == #cur and k < cur))) then back[v] = k end
      end
    end
    unitsBack[D] = back
  end
  return back[w]
end

-- "mins", "secs", "hrs" take the pack's unit of the singular ("10-12 mins" -> Korean "10-12 분").
local UNIT_PLURAL = { mins = "min", secs = "sec", hrs = "hr" }
local function enUnitOf(D, w)
  return enUnit(D, w) or (UNIT_PLURAL[w] and enUnit(D, UNIT_PLURAL[w])) or nil
end

-- Units that are whole words: without a unit in the pack they go through the dictionaries like any other
-- word, which know them ("10 sec" -> Russian "10 сек"); only the letters and "hr" stay as typed. After a
-- number the plural's gloss comes first: "sec" alone is "wait a sec" in the tables, "10 sec" is seconds.
local UNIT_WORDS = { min = "mins", mins = "mins", sec = "secs", secs = "secs" }

-- True when a word next to the token at i, across one "/", "-", "," or space, glosses as a day of the week
-- (D.slangCase: "СР/ПН" is Wednesday/Monday, "на СР" is soft reserve).
local DAYS = {}
for d in gmatch("mon tue wed thu fri sat sun monday tuesday wednesday thursday friday saturday sunday", "%S+") do
  DAYS[d] = true
end
local function nextToDay(D, tokens, i, lang)
  for _, step in ipairs({ -1, 1 }) do
    local sep, nb = tokens[i + step], tokens[i + 2 * step]
    if sep and nb and sep.kind == "sep" and nb.kind == "word" and find(sep.text, "^[/%-, ]$") then
      local w = Utf8.Normalize(nb.text, lang)
      local g = (D.slangCase and D.slangCase[nb.text]) or D.slang[w] or D.lemmas[w] or (D.forms[w] and D.lemmas[D.forms[w]])
      if type(g) == "string" and DAYS[string.lower(g)] then return true end
    end
  end
  return false
end

-- True when the token at i follows a number and spaces only ("300 g").
local function afterNumSpace(tokens, i)
  local p, q = tokens[i - 1], tokens[i - 2]
  return p and q and p.kind == "sep" and q.kind == "num" and find(p.text, "^ +$") ~= nil
end

-- True when nothing but sentence ends precede output slot out+1 (the start of the line, or after . ! ? :).
local function atSentenceStart(out)
  for k = out, 1, -1 do
    local s = buf[k]
    if find(s, "[^ \t]") then return find(s, "[%.!%?:]%s*$") ~= nil end
  end
  return true
end

-- Two glosses that meet across one space: returns the new previous gloss and the new gloss.
--   "looking for" + "for group" -> "looking for", "group"      (a doubled word is said once)
--   "I" + "I'm"                 -> "", "I'm"                   (a pronoun before its own contraction)
-- The caller only asks when the two glosses come from two different source words, so a word the user
-- repeated ("bitte bitte" -> "please please") stays repeated.
local function mergeGlosses(prev, g)
  local a = string.match(prev, "([%a']+)$")
  local b = string.match(g, "^([%a']+)")
  if not a or not b then return prev, g end
  local la, lb = string.lower(a), string.lower(b)
  if la == lb then
    return prev, (string.gsub(sub(g, #b + 1), "^ +", ""))
  end
  if sub(lb, 1, #la + 1) == la .. "'" and #lb > #la + 1 then
    return (string.gsub(sub(prev, 1, #prev - #a), " +$", "")), g
  end
  return prev, g
end
Engine.MergeGlosses = mergeGlosses

-- The same for a gloss in the pack's language: a whole word (between spaces, any script) said twice is
-- said once (de "ich habe" + "habe" -> "ich habe"). Bytes, not %a: "são" + "o" is no repeat.
local function dedupeWord(prev, g)
  local a = string.match(prev, "([^ ]+)$")     -- a plain space, not %S: a locale may take the byte A0 of "à" for one
  local b = string.match(g, "^([^ ]+)")
  if a and b and Utf8.Lower(a) == Utf8.Lower(b) then
    return prev, (string.gsub(sub(g, #b + 1), "^ +", ""))
  end
  return prev, g
end

-- No space before , ! ? or a single . on the way to English ("raid ?" -> "raid?", "hi !" -> "hi!"), when a
-- space or the end follows. "...", ":)" and ";)" are left alone, and so is the text of a link.
local function tidyPunct(s)
  if not find(s, " [,!%?%.]") then return s end
  local function fix(seg)
    seg = string.gsub(seg, "(%S) +([,!%?]+)%f[%s%z]", "%1%2")
    seg = string.gsub(seg, "([^%s%.]) +%.%f[%s%z]", "%1.")
    return seg
  end
  if not find(s, "|", 1, true) then return fix(s) end
  local out, pos = {}, 1
  while true do
    local ls, le = find(s, "|H.-|h.-|h", pos)
    if not ls then break end
    out[#out + 1] = fix(sub(s, pos, ls - 1))
    out[#out + 1] = sub(s, ls, le)
    pos = le + 1
  end
  out[#out + 1] = fix(sub(s, pos))
  return concat(out)
end
Engine.TidyPunct = tidyPunct

---------------------------------------------------------------------------------------------------
-- Transliterate(s) -> s in plain Latin letters, or nil. The game's own ICU transliterator (C_Intl, only
-- in WoW: Forever; measured in the beta 6 Oct 2026: "привет" -> "privet", "안녕하세요" -> "annyeonghaseyo",
-- "本周" -> "ben zhou"). Translate uses it for words of a Cyrillic, Hangul or Han line that no table
-- knows, so an English reader sees letters they can read. nil without C_Intl, on an error, or when the
-- result is not plain ASCII.
---------------------------------------------------------------------------------------------------
local TRANSLIT_ID = "Any-Latin; Latin-ASCII"
function Engine.Transliterate(s)
  local intl = rawget(_G, "C_Intl")
  local fn = intl and intl.Transliterate
  if type(fn) ~= "function" or type(s) ~= "string" or s == "" then return nil end
  local ok, out = pcall(fn, s, TRANSLIT_ID)
  if not ok or type(out) ~= "string" or out == "" or out == s or find(out, "[\128-\255]") then return nil end
  return out
end

---------------------------------------------------------------------------------------------------
-- Word order (0.5). D.Reorder(items, D, toEn) is an optional pack hook. It runs once per Translate, after every
-- word is glossed and before the pieces are joined, so a rule can move English words into English order.
-- items[k] = { text = the output piece, k = "w" (a glossed word or phrase), "u" (an unknown word), "h" (a Han
-- run), "s" (a separator) or "o" (anything else), src = the source text, norm = the normalised source word,
-- tier = the gloss tier, n = source words consumed }. The hook changes, moves or drops items in place, or
-- returns a new list. Under pcall like the other hooks: one that raises is switched off for the session.
-- Engine.Runs and Engine.Permute below are the helpers every pack uses, so no rule moves a word across
-- punctuation, a link or a number.
---------------------------------------------------------------------------------------------------
local function applyReorder(D, toEn, out)
  local items = {}
  for k = 1, out do
    local r = rec[k] or OTHER
    items[k] = { text = buf[k], k = r.k, src = r.src, norm = r.norm, tier = r.tier, n = r.n }
  end
  local ok, res = pcall(D.Reorder, items, D, toEn)
  if not ok then
    D.Reorder = nil
    Engine.hookErrors[(D.lang or "?") .. ".Reorder"] = tostring(res)
    return out
  end
  if type(res) == "table" then items = res end
  local n = #items
  for k = 1, n do
    local t = items[k] and items[k].text
    buf[k] = type(t) == "string" and t or ""
  end
  for k = n + 1, out do buf[k] = nil end
  return n
end

-- Runs(items) -> { run, ... }: each run is the list of item indices of two or more words ("w" or "u") joined by
-- separators that are exactly one space. Punctuation, links, icons, numbers and Han runs end a run.
function Engine.Runs(items)
  local runs, cur = {}, nil
  local k, n = 1, #items
  local function word(it) return it and (it.k == "w" or it.k == "u") end
  while k <= n do
    if word(items[k]) then
      cur = cur or {}
      cur[#cur + 1] = k
      local sp = items[k + 1]
      if sp and sp.k == "s" and sp.text == " " and word(items[k + 2]) then
        k = k + 2
      else
        if #cur > 1 then runs[#runs + 1] = cur end
        cur, k = nil, k + 1
      end
    else
      k = k + 1
    end
  end
  return runs
end

-- Permute(items, run, order): the words of `run` in a new order; order[j] is the position in run of the word that
-- goes to position j ({ 2, 1 } swaps two words). The separators between them stay where they are.
function Engine.Permute(items, run, order)
  local moved = {}
  for j = 1, #run do moved[j] = items[run[order[j]]] end
  for j = 1, #run do items[run[j]] = moved[j] end
end

---------------------------------------------------------------------------------------------------
-- English contractions and reductions (en -> X, shared by every pack). A word token that is a key of
-- EN_EXPAND and that the pack does not know itself becomes the words of its expansion, so the phrase and
-- word chain reads "you are kidding" instead of the unknown "you're". The pack knows a word when its
-- enFunc, enSlang or enRu has it, enSlangCase has the exact text, or an enPhrases key that starts with it
-- matches at that place: a pack's own row always wins. The auxiliaries in AUX are left out of an expansion unless the pack has a
-- hand row (enFunc or enSlang) for them: the dictionary reads "will" as a noun and "are" as a unit of
-- area. do / does / did only carry the "not" of a contraction and are always left out ("doesn't" ->
-- "not", never "fait pas"). Apostrophe-less spellings are keys only when they are not words of their
-- own ("its", "were", "well", "ill", "id", "wed", "hell", "shell" are). Left out as well: "cos", which in
-- chat is Culling of Stratholme or Cloak of Shadows ("LFM CoS"). "kinda" and "sorta" are expanded only
-- for a pack with the phrase "kind of" / "sort of" (IDIOM): word by word the dictionaries read "kind" and
-- "sort" as the adjective and the verb (fr "gentil de", es "clasificar de"). "tryna" is "try to":
-- "trying" alone is an adjective in the dictionaries.
-- A title-case key without an apostrophe right after a lowercase word is a name, as in Translate ("thx
-- Cuz", "inv Wanna"), and stays as typed; the keys that start with I are not ("sorry Im late").
---------------------------------------------------------------------------------------------------
local EN_EXPAND = {}
for row in gmatch([[
i'm=i am|you're=you are|we're=we are|they're=they are|he's=he is|she's=she is|it's=it is|that's=that is
what's=what is|who's=who is|where's=where is|there's=there is|here's=here is|how's=how is
i've=i have|you've=you have|we've=we have|they've=they have
i'd=i would|you'd=you would|he'd=he would|she'd=she would|we'd=we would|they'd=they would
i'll=i will|you'll=you will|he'll=he will|she'll=she will|we'll=we will|they'll=they will|it'll=it will
that'll=that will
don't=do not|doesn't=does not|didn't=did not|can't=can not|cannot=can not|won't=will not
wouldn't=would not|couldn't=could not|shouldn't=should not|isn't=is not|aren't=are not|wasn't=was not
weren't=were not|haven't=have not|hasn't=has not|hadn't=had not|ain't=is not
gonna=going to|wanna=want to|gotta=have to|lemme=let me|gimme=give me|dunno=idk|kinda=kind of
sorta=sort of|outta=out of|tryna=try to|cuz=because|coz=because|y'all=you all|yall=you all
im=i am|ive=i have|youre=you are|theyre=they are|thats=that is|whats=what is|hes=he is|shes=she is
dont=do not|doesnt=does not|didnt=did not|cant=can not|wont=will not|wouldnt=would not
couldnt=could not|shouldnt=should not|isnt=is not|arent=are not|wasnt=was not|werent=were not
havent=have not|hasnt=has not|hadnt=had not
]], "([^|\n]+)") do
  local key, words = string.match(row, "^([%a']+)=([%a ]+)$")
  local list = {}
  for word in gmatch(words, "%a+") do list[#list + 1] = word end
  EN_EXPAND[key] = list
end
Engine.EN_EXPAND = EN_EXPAND

-- Keys whose expansion only means something as a whole: the phrase the pack must have.
local IDIOM = { kinda = "kind of", sorta = "sort of" }

local AUX = {}
for a in gmatch("will would am is are has have had do does did", "%S+") do AUX[a] = true end
local DO_SUPPORT = { ["do"] = true, does = true, did = true }

-- The first words of the pack's enPhrases keys, built once per pack table on first use.
local phraseHeads = setmetatable({}, { __mode = "k" })
local function enPhraseHead(D, w)
  local heads = phraseHeads[D]
  if not heads then
    heads = {}
    for k in pairs(D.enPhrases or {}) do
      if type(k) == "string" then heads[string.match(k, "^(%S+)") or k] = true end
    end
    phraseHeads[D] = heads
  end
  return heads[w]
end

-- True when a word next to token i (one space between) is typed in capitals, two letters or more: a shouted
-- line, where the capitals of D.enSlangCase say nothing ("PST IF INTERESTED").
local function capsNeighbour(tokens, i)
  for _, d in ipairs({ -1, 1 }) do
    local sp, t = tokens[i + d], tokens[i + 2 * d]
    if sp and t and sp.kind == "sep" and (sp.text == " " or sp.text == "") and t.kind == "word" and #t.text >= 2
        and not find(t.text, "%l") and find(t.text, "%u") then
      return true
    end
  end
  return false
end

-- The gloss of the longest enPhrases key that matches at token i (the one the PHRASE step of Translate
-- takes), else nil; and how many words it has.
local function enPhraseAt(D, tokens, i, w)
  local phrases = D.enPhrases
  local best, bestN = phrases[w], 1
  local key, j = w, i
  for m = 2, D.enPhraseMax or 1 do
    local sp, nx = tokens[j + 1], tokens[j + 2]
    if not (sp and nx and sp.kind == "sep" and sp.text == " " and nx.kind == "word") then break end
    key = key .. " " .. norm(nx, "en")
    if phrases[key] then best, bestN = phrases[key], m end
    j = j + 2
  end
  return best, bestN
end

-- True when gloss g starts with the word s, whole ("je reviens" after "je") or elided ("j'arrive" after "je").
local function startsWithWord(g, s)
  if type(g) ~= "string" or type(s) ~= "string" or s == "" or find(s, " ", 1, true) then return false end
  if sub(g, 1, #s + 1) == s .. " " then return true end
  return #s >= 2 and find(sub(s, -1), "[aeiou]") ~= nil and sub(g, 1, #s) == sub(s, 1, #s - 1) .. "'"
end

-- The pack's own rows win: a hand row or dictionary entry for the word, an exact-case row, or a phrase of
-- the pack that starts with the word and matches here ("you're welcome" stays the pack's phrase, "you're
-- kidding" is expanded).
local function packKnowsEnglish(D, tokens, i, w, text)
  return (D.enFunc and D.enFunc[w]) or D.enSlang[w] or D.enRu[w]
    or (D.enSlangCase and D.enSlangCase[text]) or (enPhraseHead(D, w) and enPhraseAt(D, tokens, i, w))
end

-- True when a pack phrase that starts at an earlier word reaches the word at token i ("anyone wanna" is
-- the pack's phrase: the "wanna" inside it is not expanded).
local function insidePhrase(D, tokens, i)
  if not D.enPhrases then return false end
  local j = i
  for back = 1, (D.enPhraseMax or 1) - 1 do
    local sp, pv = tokens[j - 1], tokens[j - 2]
    if not (sp and pv and sp.kind == "sep" and sp.text == " " and pv.kind == "word") then return false end
    j = j - 2
    local w = norm(pv, "en")
    if enPhraseHead(D, w) then
      local g, n = enPhraseAt(D, tokens, j, w)
      if g and n > back then return true end
    end
  end
  return false
end

-- True when the words after the contraction at token i form a pack phrase whose gloss already carries
-- the contraction's subject: fr "i'll be right back" -> "je reviens", not "je va je reviens".
local function subjectInPhrase(D, tokens, i, list)
  local sp, nx = tokens[i + 1], tokens[i + 2]
  if not (#list >= 2 and sp and nx and sp.kind == "sep" and sp.text == " " and nx.kind == "word") then return false end
  local w = norm(nx, "en")
  if not enPhraseHead(D, w) then return false end
  local head = list[1]
  local s = (D.enFunc and D.enFunc[head]) or D.enSlang[head] or D.enRu[head]
  return startsWithWord(enPhraseAt(D, tokens, i + 2, w), s)
end

-- The word after token i when one space separates them (normalised), else nil.
local function nextWordNorm(tokens, i)
  local sp, nx = tokens[i + 1], tokens[i + 2]
  if sp and nx and sp.kind == "sep" and sp.text == " " and nx.kind == "word" then return norm(nx, "en") end
  return nil
end

-- True when a pack phrase of two or more words, `head` followed by the words after the contraction at
-- token i, matches (es "not ready" -> "no estoy listo": "wasn't ready" is that phrase alone).
local function phraseAfter(D, tokens, i, head)
  local w = nextWordNorm(tokens, i)
  if not w or not enPhraseHead(D, head) then return false end
  local phrases, key, j = D.enPhrases, head, i
  for _ = 2, D.enPhraseMax or 1 do
    w = nextWordNorm(tokens, j)
    if not w then return false end
    key = key .. " " .. w
    if phrases[key] then return true end
    j = j + 2
  end
  return false
end

-- True when the pack's language puts the negation before the verb, read off the pack's own rows for
-- "can't", "isn't" and "won't" (ru "не могу", es "no puedo", zh "不能": first; de "kann nicht", fr "peux
-- pas": after). Then "couldn't" expands to "not could" (ru "не мог", not "мог не", which means "could
-- leave out"). Worked out once per pack table.
local negFirstOf = setmetatable({}, { __mode = "k" })
local function hand(D, w)
  return (D.enFunc and D.enFunc[w]) or D.enSlang[w]
end
local function negFirst(D)
  local v = negFirstOf[D]
  if v == nil then
    v = false
    local ng = hand(D, "not") or D.enRu["not"]
    if type(ng) == "string" and ng ~= "" then
      for _, key in ipairs({ "can't", "isn't", "won't" }) do
        local g = hand(D, key)
        if type(g) == "string" and #g > #ng then
          if sub(g, 1, #ng) == ng then v = true break end
          if sub(g, -#ng) == ng then break end
        end
      end
    end
    negFirstOf[D] = v
  end
  return v
end

-- -ing words that are not a progressive verb after "is" ("it's nothing", "it's morning").
local ING_NOT_VERB = { morning = true, evening = true, during = true, ceiling = true, pudding = true }
local BE = { am = true, is = true, are = true }
local PERFECT = { have = true, has = true, had = true }
local PARTICIPLE = { been = true, done = true, had = true, gone = true }   -- besides EN_IRREGULAR and -ed
-- after "he's" / "who's" these are the perfect ("he has got", "she has been"), so the "is" is left out
local HAS_PARTICIPLE = { got = true, gotten = true, been = true }

-- Whether expansion word `word` of the contraction at token i stays. An auxiliary stays only with a hand
-- row of the pack; do / does / did never (they only carry the "not"); am / is / are not before an -ing verb
-- (a progressive: "she's healing" is "she healing" word by word, never "elle est guérison"); no auxiliary
-- before "not" when "not ..." is a phrase of the pack.
local function keepWord(D, tokens, i, word, last, notPhrase)
  if word == "not" then return true end
  local aux = AUX[word]
  if aux and (DO_SUPPORT[word] or not ((D.enFunc and D.enFunc[word]) or D.enSlang[word])) then return false end
  if notPhrase and (aux or word == "was" or word == "were") then return false end
  if last and PERFECT[word] then
    -- "we've done": the perfect's "have" is possession word by word (ru "у нас есть готово", es "tenemos
    -- hecho"); the participle carries the meaning
    local nx = nextWordNorm(tokens, i)
    if nx and (EN_IRREGULAR[nx] or PARTICIPLE[nx] or (#nx >= 4 and sub(nx, -2) == "ed")) then return false end
  end
  if last and word == "will" then
    -- "i'll be right back": a pack phrase "be ..." is the whole clause (es "ahora vuelvo")
    local nx = nextWordNorm(tokens, i)
    if nx == "be" and enPhraseHead(D, nx) and not phraseAfter(D, tokens, i, "will") then
      local g, m = enPhraseAt(D, tokens, i + 2, nx)
      if g and m >= 2 then return false end
    end
  end
  if last and BE[word] then
    local nx = nextWordNorm(tokens, i)
    if nx and HAS_PARTICIPLE[nx] then return false end   -- "who's got the key": no "quién es tiene"
    if nx and #nx >= 5 and sub(nx, -3) == "ing" and sub(nx, -5) ~= "thing" and not ING_NOT_VERB[nx] then
      return false
    end
  end
  return true
end

-- tokens with every expandable word replaced by its expansion; the same table when there is none.
local function expandEnglish(D, tokens)
  local res
  local skip = 0
  for i = 1, #tokens do
    local tok = tokens[i]
    local list = skip < i and tok.kind == "word" and tok.script == "latin" and EN_EXPAND[norm(tok, "en")]
    if list and (packKnowsEnglish(D, tokens, i, tok.norm, tok.text) or insidePhrase(D, tokens, i)) then list = nil end
    if list and IDIOM[tok.norm] and not (D.enPhrases and D.enPhrases[IDIOM[tok.norm]]) then list = nil end
    -- a name ("thx Cuz"): the rule Translate has for a title-case word right after a lowercase word
    if list and list[1] ~= "i" and Utf8.IsTitleCase(tok.text) and not find(tok.norm, "'", 1, true)
       and afterWord(tokens, i) and prevWordLower(tokens, i) then
      list = nil
    end
    if list and subjectInPhrase(D, tokens, i, list) then
      -- the contraction and the space after it go; the phrase's first word takes a capital it had
      if not res then
        res = {}
        for k = 1, i - 1 do res[k] = tokens[k] end
      end
      if Utf8.IsTitleCase(tok.text) then tokens[i + 2].text = Utf8.UpperFirstAscii(tokens[i + 2].text) end
      skip = i + 1
    elseif skip >= i then
      -- the space after a dropped contraction
    elseif list then
      if not res then
        res = {}
        for k = 1, i - 1 do res[k] = tokens[k] end
      end
      local first = true
      local upper = Utf8.IsTitleCase(tok.text)
      local nl = #list
      local negated = list[nl] == "not" and nl >= 2
      local notPhrase = negated and phraseAfter(D, tokens, i, "not")
      local order = list
      if negated and negFirst(D) then              -- "could not" -> "not could"
        order = { "not" }
        for k = 1, nl - 1 do order[k + 1] = list[k] end
      end
      for k = 1, nl do
        local word = order[k]
        if keepWord(D, tokens, i, word, word ~= "not" and k == nl, notPhrase) then
          if not first then res[#res + 1] = { kind = "sep", text = " " } end
          local t = { kind = "word", text = (first and upper) and Utf8.UpperFirstAscii(word) or word,
                      script = "latin", norm = word, exp = true }
          if first and tok.glued then t.glued = true end
          res[#res + 1] = t
          first = false
        end
      end
    elseif res then
      res[#res + 1] = tok
    end
  end
  return res or tokens
end

---------------------------------------------------------------------------------------------------
-- do / does / did that only build a question (en -> X). "do we need a tank", "where did he go", "does this
-- stack?": the word carries no meaning of its own, and word by word a pack reads it as the verb (de "tun wir
-- brauchen", es "hacer nosotros", it "fatto lui"). It is left out, as the "do" of "don't" is, when it stands
-- where only the auxiliary can stand. As a verb it stays ("do it", "do the dailies", "who did that", "we did
-- it again", "i'll do you one better"). The pack's own rows win: a phrase that starts with the word or reaches
-- it ("do you need", "what did"), and a function-word row for it (D.enFunc: ru, ko and zh leave the three
-- words out everywhere), so the rule only sees a word the phrase step left to the one-word lookup.
-- D.enAux (optional, a set) names the words whose gloss in the pack is itself the language's way to ask:
-- German "tun wir ...?" keeps the verb first, which is what marks the question there, so do and does stay.
--   1. before i, you, we, they, he, she (and "anyone", "any of ...") when the line goes on: "do they need",
--      "did he leave", "does anyone know". Not right after a subject, "to" or a modal ("you do you", "i'll do
--      you one better").
--   2. does / did before it, this, that or a determiner when the line goes on with something that can be a
--      verb, and either a question word stands right before ("what does it do", "where did the tank go",
--      "what time does the raid start"; not "who" and "which", the subject of "who did the pull"), or the
--      word opens its clause ("does it stack", "so does the tank know the fight"), for "did" only when the
--      clause ends in "?" ("did it drop?"; "did it again" and "did the dailies already" are the verb with
--      its subject left out). "do" before these is the verb far too often ("do this first", "how do this
--      boss"). Not after "how": "how does this work" and "how much does the repair cost" read well with
--      the verb in the Romance packs (it "come fa", "quanto fa") and lose their only verb without it.
-- Never "did" right after "when": the past is what the question is about ("when did they change that").
---------------------------------------------------------------------------------------------------
local function wordSet(list)
  local t = {}
  for word in gmatch(list, "%S+") do t[word] = true end
  return t
end

local Q_SUBJECT = wordSet("i you u ya we they he she")
local Q_SOMEONE = wordSet("anyone anybody someone somebody everyone everybody nobody")
local Q_ANY_OF = wordSet("any either none")                  -- "do any of you", "did either of them"
local Q_IT = wordSet("it this that")
local Q_DET = wordSet("the my your ur our his her their these those")
local Q_WORD = wordSet("what where when why")
local Q_OPENER = wordSet("so and but or ok hey wait btw lol guys also well then omg")
-- right after one of these the word is the verb: a subject, "to", a modal, an adverb of the verb
local Q_VERB_AFTER = wordSet("i you u ya we they he she it this that to will would can could should must might may "
  .. "shall not never always ever just me us gonna wanna gotta let lets")
-- words that cannot be the verb the auxiliary would belong to ("did it again", "did that for the mount")
local Q_NOT_VERB = wordSet("again already yesterday today tonight tomorrow before earlier later too yet once twice "
  .. "first last now then here there all every each for with on in at to by from of and but or so because cuz as "
  .. "lol lmao haha pls please ty thx thanks btw tho though ok man bro dude guys most best least worst")

-- The normalised word `count` words after (count > 0) or before (count < 0) token i, every step across one
-- single space; nil when a step meets anything else.
local function wordAt(tokens, i, count)
  local step = count > 0 and 1 or -1
  local j = i
  for _ = 1, count * step do
    local sp, word = tokens[j + step], tokens[j + 2 * step]
    if not (sp and word and sp.kind == "sep" and sp.text == " " and word.kind == "word" and word.script == "latin") then
      return nil
    end
    j = j + 2 * step
  end
  return norm(tokens[j], "en")
end

-- In a shouted line the capitals still mean the name after a place word ("SUMMONS FROM IF", "ENCHANTER IN IF"),
-- unless a subject or a condition word follows ("COME IN IF YOU CAN", "IN IF NEEDED").
local CASE_PLACE_BEFORE = { ["in"] = true, ["at"] = true, ["to"] = true, ["from"] = true, ["on"] = true,
  ["near"] = true, ["into"] = true, ["inside"] = true, ["outside"] = true, ["than"] = true, ["the"] = true, ["off"] = true }
local CASE_NOT_AFTER = { you = true, u = true, i = true, we = true, they = true, he = true, she = true, it = true,
  anyone = true, someone = true, anybody = true, somebody = true, ur = true, your = true, ["not"] = true, so = true,
  needed = true, possible = true, interested = true, there = true, thats = true, that = true, this = true }
-- A subject or a condition word right after the word: "if" is the word whatever its capitals ("IF you kill").
local function caseBeforeSubject(tokens, i)
  local after = wordAt(tokens, i, 1)
  return after ~= nil and CASE_NOT_AFTER[after] == true
end
local function caseAfterPlaceWord(tokens, i)
  -- the word typed before, read from the token itself (an earlier step may have emptied the space: Korean)
  local sp, t = tokens[i - 1], tokens[i - 2]
  local before = sp and t and sp.kind == "sep" and (sp.text == " " or sp.text == "") and t.kind == "word"
    and string.lower(t.text) or nil
  if not (before and CASE_PLACE_BEFORE[before]) then return false end
  local after = wordAt(tokens, i, 1)
  return not (after and CASE_NOT_AFTER[after])
end

-- True when the word at token i opens its clause: nothing before it, punctuation before it, or one opener
-- word that itself opens the clause ("so does it stack", "lol, and did that work?").
local function opensClause(tokens, i)
  local p = tokens[i - 1]
  if not p then return true end
  if p.kind ~= "sep" then return false end
  if find(p.text, "[,%.!%?;:]") then return true end
  if p.text ~= " " then return false end
  local word = tokens[i - 2]
  if not word then return true end
  if word.kind ~= "word" or not Q_OPENER[norm(word, "en")] then return false end
  local pp = tokens[i - 3]
  return pp == nil or (pp.kind == "sep" and find(pp.text, "[,%.!%?;:]") ~= nil)
end

-- True when a question word stands right before token i ("what", "where", "what time").
local function afterQuestionWord(tokens, i)
  local w1 = wordAt(tokens, i, -1)
  if not w1 then return false end
  if Q_WORD[w1] then return true end
  return w1 == "time" and wordAt(tokens, i, -2) == "what"
end

-- True when the first punctuation after token i holds a "?".
local function clauseAsks(tokens, i)
  for j = i + 1, #tokens do
    local t = tokens[j]
    if t.kind == "sep" and find(t.text, "[,%.!%?;:]") then return find(t.text, "?", 1, true) ~= nil end
  end
  return false
end

-- True when the do / does / did at token i (normalised w) only builds a question.
local function questionDo(D, tokens, i, w)
  if (D.enFunc and D.enFunc[w] ~= nil) or (D.enAux and D.enAux[w]) then return false end
  local s = wordAt(tokens, i, 1)
  if not s then return false end
  local before = wordAt(tokens, i, -1)
  if before and (Q_VERB_AFTER[before] or (before == "when" and w == "did")) then return false end
  if Q_SUBJECT[s] or s == "anyone" or s == "anybody" or (w ~= "do" and Q_SOMEONE[s]) then
    return wordAt(tokens, i, 2) ~= nil
  end
  if Q_ANY_OF[s] and wordAt(tokens, i, 2) == "of" then return wordAt(tokens, i, 4) ~= nil end
  if w == "do" then return false end
  local verb                                    -- the word where the verb of the question would stand
  if Q_IT[s] then
    verb = wordAt(tokens, i, 2)
  elseif Q_DET[s] then
    if Q_NOT_VERB[wordAt(tokens, i, 2) or ""] then return false end   -- "what does the most damage"
    verb = wordAt(tokens, i, 3)
  end
  if not verb or Q_NOT_VERB[verb] then return false end
  if afterQuestionWord(tokens, i) then return true end
  if not opensClause(tokens, i) then return false end
  return w == "does" or clauseAsks(tokens, i)
end

---------------------------------------------------------------------------------------------------
-- The third person after a noun subject (en -> X). A pack's bare rows are written for the one who speaks
-- ("just woke up" = fr "je viens de me réveiller", "left" = "gauche"), so right after a noun they say the
-- wrong person or the wrong word: "the tank just woke up" read "le tank je viens de me réveiller", "our healer
-- left" read "notre soigneur gauche". The pack holds the right form under the pronoun: "he just woke up" = "il
-- vient de se réveiller", "he left" = "il est parti". When the word at token i follows a noun subject, the
-- row keyed "he <words>" is tried first ("she" after a few nouns that are women, "they" after a plural noun)
-- and used without the pronoun's own gloss: "le tank vient de se réveiller". A row whose gloss has no pronoun
-- (es "se fue", it "è andato") is used whole.
--   - a noun subject is a determiner (the, my, our, your, his, her, their, this, that) and one or two words
--     right before token i, the last of them no function word, adjective of place or possessive.
--   - not when a be-verb, "and" or "or" stands before the determiner: "is the boss left or right" has a
--     predicate there, "the tank and the healer left" a second subject (the plain rows stay).
--   - the row must cover at least as many words as the plain phrase at that place, so a longer row of the
--     pack still wins ("the tank left the group").
--   - never a row of one auxiliary ("he is", "he was", "he will"): the word rows say those already, and such
--     a row can be the pronoun alone (zh "he is" = 他).
--   - "left" stays the side or what remains before "or / side / hand / corner / of" and after a noun that is
--     counted ("the time left"); "... right" is no "was right" before a word of place ("was right there").
--   - a plural noun without a "they" row, and a gloss that starts with a pronoun inside another word
--     (ko "그분 말로는"), leave the line as it was.
---------------------------------------------------------------------------------------------------
local N_DET = wordSet("the my our your ur his her their this that")
local N_FEMININE = wordSet("wife mom mum mother sister girlfriend gf daughter grandma aunt")
local N_NOT_NOUN = wordSet("i you u ya we they he she it us me one is was are were be been am of to in on at for with "
  .. "and or but not no so if when who what that this the a an my your ur our his her their do does did will would "
  .. "can could should have has had just only also still even never always all some any more most very too really "
  .. "top bottom upper lower middle far front back last first next other same left right whole new old good bad "
  .. "best two three four five dps")
local N_AUX = wordSet("is was are were am be been will would can could should has had have does did do might must may")
local N_BEFORE = wordSet("is are was were be and or")
local N_LEFT_NOT_VERB = wordSet("or side hand corner of")
local N_COUNTED = wordSet("time mana hp health spot spots charge charges boss bosses key keys loot gold try tries "
  .. "attempt attempts minute minutes min mins second seconds people players")
local N_PLACE = wordSet("there here behind next after before in on at above below now away back")
local N_PRONOUNS = { "they", "she", "he" }      -- the longest gloss first where one starts with another (zh 他们, 他)

-- "he", "she" or "they" when a noun subject stands right before token i, else nil.
local function nounSubject(tokens, i)
  local noun = wordAt(tokens, i, -1)
  if not noun or N_NOT_NOUN[noun] or find(noun, "'", 1, true) then return nil end
  local back = 2
  local det = wordAt(tokens, i, -2)
  if not (det and N_DET[det]) then
    local mid = det
    det, back = wordAt(tokens, i, -3), 3
    if not (det and N_DET[det] and mid and not N_NOT_NOUN[mid]) then return nil end
  end
  local before = wordAt(tokens, i, -(back + 1))
  if before and N_BEFORE[before] then return nil end
  if N_FEMININE[noun] then return "she", noun end
  local last2 = sub(noun, -2)
  if sub(noun, -1) == "s" and last2 ~= "ss" and last2 ~= "us" and last2 ~= "is" then return "they", noun end
  return "he", noun
end

-- The gloss of the pack's row "<pronoun> <words at token i ...>" without the pronoun, and how many words of
-- the line it covers; nil when the rule does not apply.
local function thirdPersonRow(D, tokens, i, w)
  local phrases = D.enPhrases
  if not phrases then return nil end
  local pron, noun = nounSubject(tokens, i)
  if not pron then return nil end
  local plain, plainN = enPhraseAt(D, tokens, i, w)
  if not plain then plainN = 0 end
  local best, bestN, bestPron
  for _, p in ipairs(pron == "she" and { "she", "he" } or { pron }) do
    local key, j = p .. " " .. w, i
    if phrases[key] then best, bestN = phrases[key], 1 end
    for m = 2, (D.enPhraseMax or 1) - 1 do
      local nx = wordAt(tokens, j, 1)
      if not nx then break end
      key = key .. " " .. nx
      if phrases[key] then best, bestN = phrases[key], m end
      j = j + 2
    end
    if best then bestPron = p break end
  end
  if not best or bestN < plainN or type(best) ~= "string" then return nil end
  if bestN == 1 then
    if N_AUX[w] then return nil end
    if w == "left" and (N_LEFT_NOT_VERB[wordAt(tokens, i, 1) or ""] or N_COUNTED[noun]) then return nil end
  end
  if wordAt(tokens, i, bestN - 1) == "right" and N_PLACE[wordAt(tokens, i, bestN) or ""] then return nil end
  local pg = (D.enFunc and D.enFunc[bestPron]) or D.enSlang[bestPron] or D.enRu[bestPron]
  if type(pg) == "string" and pg ~= "" and sub(best, 1, #pg + 1) == pg .. " " then
    best = sub(best, #pg + 2)
  else
    -- a script without spaces between words, or with the pronoun inside another word: a gloss that starts
    -- with any of the three pronouns loses it in Han text (他走了 -> 走了) and is left alone elsewhere (ko
    -- "그분 말로는" under "she said" starts with 그, he)
    local script = CT.LANG_SCRIPT[D.meta and D.meta.lang or ""]
    if script ~= "Latn" then
      for _, p in ipairs(N_PRONOUNS) do
        local g = (D.enFunc and D.enFunc[p]) or D.enSlang[p] or D.enRu[p]
        if type(g) == "string" and g ~= "" and sub(best, 1, #g) == g then
          if script ~= "Hani" or #best == #g then return nil end
          best = sub(best, #g + 1)
          break
        end
      end
    end
  end
  if best == "" then return nil end
  return best, bestN
end

---------------------------------------------------------------------------------------------------
-- Output joins (en -> X). D.outJoin (optional, in the pack's Morph.lua) holds the spelling joins a reader
-- of the language expects where two glosses meet: { vowels = "aeiou...", elide = { je = "j'" },
-- pairs = { ["de le"] = "du" }, keep = { et = true } }. Only two words of word slots (a gloss, or a word
-- kept as typed) separated by exactly one space are joined; with a multi-word gloss the last word on the
-- left meets the first word on the right. Elisions run first ("de le ami" -> "de l'ami", not "du ami"),
-- then the pairs. keep lists right-hand words that never take an elision ("le et" stays). A capital on
-- the left word is kept ("Le objet" -> "L'objet"). The left word is always a gloss: a word kept as typed
-- that only looks like one of the pack's ("De Other Side", "que onda") is never changed.
---------------------------------------------------------------------------------------------------
local wordSlot = {}                -- output slot k holds a word: true = a gloss, 1 = a word kept as typed
                                   -- (filled only for a pack with D.outJoin)
local joinInfo = setmetatable({}, { __mode = "k" })

-- built once per pack: the set of vowel characters and the set of left words of the pairs, so a word
-- that starts no join costs one lookup
local function joinSets(J)
  local info = joinInfo[J]
  if info == nil then
    local vowels, lefts = {}, {}
    if type(J.vowels) == "string" then
      for ch in gmatch(J.vowels, "[%z\1-\127\192-\255][\128-\191]*") do vowels[ch] = true end
    end
    if type(J.pairs) == "table" then
      for k in pairs(J.pairs) do
        local l = string.match(k, "^([^ ]+) ")
        if l then lefts[l] = true end
      end
    end
    info = { vowels = vowels, lefts = lefts }
    joinInfo[J] = info
  end
  return info
end

-- the replacement with the left word's capital ("Je" -> "J'", "De" -> "Du")
local function caseLike(word, rep)
  if Utf8.IsUpperFirst(word) then return Utf8.UpperFirst(rep) end
  return rep
end

-- the slot after the one space that follows word slot a, and that space's slot; nil when the next
-- non-empty piece is not exactly " " followed by a non-empty word slot
local function joinNeighbour(a, out)
  local s = a + 1
  while s <= out and buf[s] == "" do s = s + 1 end
  if s > out or buf[s] ~= " " or wordSlot[s] then return nil end
  local c = s + 1
  while c <= out and buf[c] == "" do c = c + 1 end
  if c > out or not wordSlot[c] then return nil end
  return c, s
end

local function applyJoins(J, out)
  local elide, pairs_, keep = J.elide, J.pairs, J.keep
  local info = joinSets(J)
  for pass = 1, 2 do
    local tbl = (pass == 1) and elide or pairs_
    if type(tbl) == "table" then
      local starts = (pass == 1) and tbl or info.lefts
      for a = 1, out - 2 do
        local left = buf[a]
        -- words end at a plain space: %S is locale-dependent and may take the byte A0 of "à" for one
        local lw = wordSlot[a] == true and string.match(left, "([^ ]+)$")
        local ll = lw and Utf8.Lower(lw)
        local c, s
        if ll and starts[ll] then c, s = joinNeighbour(a, out) end
        local rw = c and string.match(buf[c], "^([^ ]+)")
        if rw then
          local head = sub(left, 1, #left - #lw)
          local lr = Utf8.Lower(rw)
          if pass == 1 then
            local first = string.match(lr, "^[%z\1-\127\192-\255][\128-\191]*")
            if info.vowels[first] and not (keep and keep[lr]) then
              buf[a] = head .. caseLike(lw, tbl[ll])
              buf[s] = ""
            end
          else
            local m = tbl[ll .. " " .. lr]
            if m then
              buf[a] = head .. caseLike(lw, m)
              local rest = string.gsub(sub(buf[c], #rw + 1), "^ +", "")
              buf[c] = rest
              if rest == "" then buf[s] = "" end
            end
          end
        end
      end
    end
  end
end

---------------------------------------------------------------------------------------------------
-- Translate(text, fromLang, toLang) -> translated, stats
---------------------------------------------------------------------------------------------------
function Engine.Translate(text, fromLang, toLang)
  local stats = newStats(fromLang, toLang)
  if type(text) ~= "string" then text = "" end
  -- an acute accent or a diaeresis typed for the apostrophe between two letters ("i´m", "can¨t") reads as one
  if fromLang == "en" and string.find(text, "\194", 1, true) then
    text = string.gsub(text, "(%a)\194\180(%a)", "%1'%2")
    text = string.gsub(text, "(%a)\194\168(%a)", "%1'%2")
  end
  if text == "" or not Engine.CanTranslate(fromLang, toLang) then
    return text, stats
  end

  -- Raven pivot: X -> English -> Y (CN->RU etc.) when neither side is English
  if fromLang ~= "en" and toLang ~= "en" then
    local mid, s1 = Engine.Translate(text, fromLang, "en")
    local out, s2 = Engine.Translate(mid or text, "en", toLang)
    stats.changed = (s1 and s1.changed) or (s2 and s2.changed) or false
    stats.words = (s1 and s1.words) or 0
    stats.hit = (s1 and s1.hit) or 0
    stats.unknownList = (s1 and s1.unknownList) or stats.unknownList
    if s2 and s2.changed then stats.changed = true end
    return out or mid or text, stats
  end

  local toEn = (toLang == "en")
  local D = Data.Get(toEn and fromLang or toLang)
  local phrases = toEn and D.phrases or D.enPhrases
  local slang = toEn and D.slang or D.enSlang
  local phraseMax = (toEn and D.phraseMax or D.enPhraseMax) or 1
  local wantScript = toEn and groupOf(fromLang) or "latin"
  local tiers = stats.tiers

  local tokens = Engine.Tokenize(text, not toEn, true)
  if not toEn then tokens = expandEnglish(D, tokens) end
  local n = #tokens
  local out = 0
  local wantRec = type(D.Reorder) == "function"     -- records cost a table per word: only for a Reorder hook
  local join = not toEn and type(D.outJoin) == "table" and D.outJoin   -- spelling joins: word slots marked
  local i = 1
  local lastGloss, lastSrc = nil, nil   -- output slot and source word of the last gloss (tidy-up)
  local lastExp = nil                   -- the last gloss came from a word of a contraction's expansion
  while i <= n do
    local tok = tokens[i]
    local icon = toEn and tok.kind == "word" and iconIndex(tokens, i)
    if icon then
      out = out + 1; buf[out] = "rt" .. icon
      if wantRec then rec[out] = OTHER end
      i = i + 1
    elseif tok.kind == "word" and tok.script == wantScript and toEn and wantScript == "han" then
      -- SEGMENT: a Han run is split into words (the pack's Segment hook, else MaxMatch) and every
      -- piece goes through the chain. Glossed pieces are separated by spaces; unknown neighbours
      -- stay glued as typed.
      local run = tok.text
      local pieces = callHook(D, "Segment", run) or Engine.MaxMatch(run, D)
      local parts, np, lastKnown, any, lastPiece = {}, 0, nil, false, nil
      for k = 1, #pieces do
        local p = pieces[k]
        stats.words = stats.words + 1
        local g, tier = phrases[p], "phrase"
        if not g then g, tier = lookupToEnglish(D, p, false, false) end
        if g then
          stats.hit = stats.hit + 1
          tiers[tier] = tiers[tier] + 1
          any = true
          if lastKnown and np > 0 and lastPiece ~= p then   -- tidy-up: "looking for" + "for" -> "looking for"
            parts[np], g = mergeGlosses(parts[np], g)
            if parts[np] == "" then
              np = np - 1
              if np > 0 and parts[np] == " " then np = np - 1 end
            end
          end
          if g ~= "" then                               -- an empty gloss leaves the piece out
            if np > 0 then np = np + 1; parts[np] = " " end
            np = np + 1; parts[np] = g
            lastKnown, lastPiece = true, p
          end
        else
          addUnknown(stats, p)
          local lat = Engine.Transliterate(p)
          if lat then                                   -- in Latin letters, spaced like a gloss
            tiers.translit = tiers.translit + 1
            any = true
            if np > 0 then np = np + 1; parts[np] = " " end
            np = np + 1; parts[np] = lat
            lastKnown, lastPiece = true, nil
          else
            if np > 0 and lastKnown then np = np + 1; parts[np] = " " end
            np = np + 1; parts[np] = p
            lastKnown = false
          end
        end
      end
      local piece = concat(parts, "", 1, np)
      if any then
        if isWordish(tokens[i - 1]) then piece = " " .. piece end
        if isWordish(tokens[i + 1]) then piece = piece .. " " end
      end
      out = out + 1; buf[out] = piece
      if wantRec then rec[out] = { k = "h", src = tok.text } end
      i = i + 1
    elseif tok.kind == "word" and tok.script == wantScript then
      local w = norm(tok, fromLang)
      local gloss, tier, consumed = nil, nil, 1
      local nextI = i + 1
      local titled = Utf8.IsTitleCase(tok.text)
      -- a title-case word of two or more letters right after another word is treated as a name;
      -- a one-letter word ("I", "Я") is not. A pack whose language capitalises every noun sets
      -- D.nounCase = true (German): its title-case words go through the whole chain.
      local nameLike = titled and #tok.text > 1 and not (toEn and D.nounCase) and afterWord(tokens, i)
      -- English typed in advert style ("WTS Full Clear Carry Run") capitalises every word: on the way from
      -- English a title-case word is a name only right after a lowercase word ("thx Bob")
      if nameLike and not toEn and not prevWordLower(tokens, i) then nameLike = false end
      if Utf8.IsUpperFirst(tok.text) and Engine.names[Utf8.Lower(tok.text)] then gloss, tier = tok.text, "slang" end
      -- SMILEY: one letter glued to ":", ";" or "=" (":D", ";P", ":s") stays as typed. CENSORED: a word cut by
      -- "*" ("sh*tty") stays as typed on both sides of the star.
      if not gloss then
        local ps, ns = tokens[i - 1], tokens[i + 1]
        local pt, nt = ps and ps.kind == "sep" and ps.text or "", ns and ns.kind == "sep" and ns.text or ""
        if #tok.text == 1 and string.find(pt, "[:;=]$") then
          gloss, tier = tok.text, "slang"
        elseif nt == "*" and tokens[i + 2] and tokens[i + 2].kind == "word" then
          gloss, tier = tok.text, "slang"
        elseif pt == "*" and tokens[i - 2] and tokens[i - 2].kind == "word" then
          gloss, tier = tok.text, "slang"
        end
      end

      -- UNIT (en -> X): a unit glued to a number ("+30k", "5g", "2x", "3rd") or one of EN_UNITS after a
      -- number and a space ("300 g") is the pack's own unit when its units table has one (ru "5g" -> "5г"),
      -- else it stays as typed (min and sec go on to the dictionaries); the dictionaries read "k" as "ok"
      -- (RECOMMENDATION 2.7: "+30k" -> "+30ok").
      -- "m" stays as typed: after a number it is "more" or "man" as often as a unit ("lf 2m tank").
      -- Between two numbers ("5x5", "2v2") it is a format, not a unit, and stays as typed (ko "5번5").
      if not gloss and not toEn and (tok.glued or (EN_UNITS[w] and afterNumSpace(tokens, i))) then
        local nx = tokens[i + 1]
        local between = tok.glued and nx and nx.kind == "num"
        local u = EN_UNITS[w] and w ~= "m" and not between and enUnitOf(D, w)
        if u then
          gloss, tier = u, "unit"
        elseif UNIT_WORDS[w] then
          -- no unit in the pack: the plural's gloss ("secs" -> Chinese 秒), else the dictionaries below
          local g = D.enSlang[UNIT_WORDS[w]]
          if type(g) == "string" and g ~= "" then gloss, tier = g, "unit" end
        elseif EN_UNITS[w] or #w <= 2 then
          gloss, tier = tok.text, "unit"
        end
      end

      -- CASE (X -> en): D.slangCase (optional) holds words whose meaning depends on how they are typed, keyed
      -- EXACTLY as typed ("СР" = SR, soft reserve; "ср" stays Wednesday in slang). Next to a day name
      -- ("СР/ПН", "ПН-СР") the capitals are a day again, so the table is skipped there. A unit glued to a
      -- number comes first ("1СР" -> "1SR", units tier, no space).
      if toEn and not gloss and D.slangCase and not (tok.glued and D.units[w]) then
        local g = D.slangCase[tok.text]
        if g and not nextToDay(D, tokens, i, fromLang) then gloss, tier = g, "slang" end
      end
      -- CASE (en -> X): D.enSlangCase (optional) the same for English, keyed exactly as typed ("IF" = Ironforge,
      -- "HC" = heroic, while "if" stays the word)
      -- The capitals say nothing when the line shouts (a word in capitals next to it: "PST IF INTERESTED",
      -- "AH OK"), and a phrase that starts here wins ("IF you want", "AH prices"): both read as typed in lowercase.
      if not toEn and not gloss and D.enSlangCase then
        local g = D.enSlangCase[tok.text]
        if g and not caseBeforeSubject(tokens, i) and (not capsNeighbour(tokens, i) or caseAfterPlaceWord(tokens, i)) then
          local pg, pn = enPhraseAt(D, tokens, i, w)
          if not (pg and pn >= 2) then gloss, tier = g, "slang" end
        end
      end
      if not gloss and KEEP_AS_TYPED[tok.text] then gloss, tier = tok.text, "slang" end

      -- APOSTROPHE: a vowel typed with an apostrophe instead of an accent ("e'", "piu'", "perche'").
      -- The tokenizer keeps ' only between two letters, so the apostrophe starts the separator after the
      -- word; a slang key ending in ' takes it (aposAfter below removes it from the separator).
      if toEn and aposLen(tokens[i + 1]) > 0 then
        local g = slang[w .. "'"]
        if g then gloss, tier = g, "slang" end
      end

      -- GLUE: a word directly followed by digits, and maybe a glued word after them ("lf2m", "ак40").
      -- The tokenizer splits letters from digits, so a slang key that contains digits is reachable
      -- only here. The number is part of the key; the gloss replaces word + number (+ word).
      local nxt = tokens[i + 1]
      if not gloss and nxt and nxt.kind == "num" then
        local third = tokens[i + 2]
        if third and third.kind == "word" and third.glued then
          local g = slang[w .. nxt.text .. norm(third, fromLang)]
          if g then gloss, tier, nextI = g, "glue", i + 3 end
        end
        if not gloss then
          local g = slang[w .. nxt.text]
          if g then gloss, tier, nextI = g, "glue", i + 2 end
        end
      end

      -- THIRD PERSON (en -> X): right after a noun subject the pack's "he ..." row, without its pronoun
      if not toEn and not gloss and not tok.glued then
        local g, k = thirdPersonRow(D, tokens, i, w)
        if g then gloss, tier, consumed, nextI = g, "phrase", k, i + 2 * k - 1 end
      end

      -- PHRASE: up to phraseMax words separated by exactly one single-space separator
      if not gloss and phraseMax >= 2 then
        local maxN, j = 1, i
        -- the second half of a pair typed with a slash ("Ele/Resto Shammy") belongs to the first half: on the
        -- way from English no phrase starts there, so the pair keeps its order
        local ps, pw = tokens[i - 1], tokens[i - 2]
        if not toEn and ps and pw and ps.kind == "sep" and ps.text == "/" and pw.kind == "word" then maxN = 0 end
        while maxN > 0 and maxN < phraseMax do
          local sp, nx = tokens[j + 1], tokens[j + 2]
          if sp and nx and sp.kind == "sep" and sp.text == " " and nx.kind == "word" then
            maxN = maxN + 1; j = j + 2
          else
            break
          end
        end
        local fold = toEn and foldedPhrases(D)
        for k = maxN, 2, -1 do
          local key = w
          for m = 1, k - 1 do key = key .. " " .. norm(tokens[i + 2 * m], fromLang) end
          local g = phrases[key]
          if not g and fold then g = foldedPhraseGloss(D, fold, key, tokens, i, k, fromLang) end
          if g then gloss, tier, consumed, nextI = g, "phrase", k, i + 2 * k - 1; break end
        end
      end
      if not gloss then                                 -- one-word phrase keys (кто-нибудь)
        local g = phrases[w]
        if g then gloss, tier = g, "phrase" end
      end
      -- CONTEXT (X -> en): three slang key forms reachable only here. ",w" glosses w right after a comma
      -- (ru "думаю, что" -> "think that"; что alone is "what"). "w #" glosses w before a number across one
      -- space (ru "в 19:00" -> "at 19:00"; в alone is "in"). "0 w" glosses w right after a number, across one
      -- space or "+ " (ru "нужно 2 чел", "100+ чел" -> "people"; чел alone is "dude"); the 0 stands for any
      -- number, because a "#" cannot open a row of the hand tables, where it starts a comment. Not after the
      -- number 1, where the word is one of them ("нужен 1 чел" stays "need 1 dude"). A phrase still wins
      -- (", что за" -> "what the").
      if toEn and not gloss then
        local prev = tokens[i - 1]
        if prev and prev.kind == "sep" and find(prev.text, ",%s*$") then
          local g = slang["," .. w]
          if g then gloss, tier = g, "slang" end
        end
        if not gloss then
          local sp, nx = tokens[i + 1], tokens[i + 2]
          if sp and nx and sp.kind == "sep" and sp.text == " " and nx.kind == "num" then
            local g = slang[w .. " #"]
            if g then gloss, tier = g, "slang" end
          end
        end
        if not gloss then
          local nb = tokens[i - 2]
          if prev and nb and prev.kind == "sep" and nb.kind == "num" and nb.text ~= "1"
             and (prev.text == " " or prev.text == "+ ") then
            local g = slang["0 " .. w]
            if g then gloss, tier = g, "slang" end
          end
        end
      end
      -- QUESTION (en -> X): do / does / did that only build a question are left out (questionDo above); the
      -- next word takes a capital the word had ("Do we need a tank" -> de "Wir brauchen ...")
      if not toEn and not gloss and DO_SUPPORT[w] and not tok.glued and questionDo(D, tokens, i, w) then
        gloss, tier = "", "func"
        if titled then tokens[i + 2].text = Utf8.UpperFirstAscii(tokens[i + 2].text) end
      end
      if not gloss then
        if toEn then
          gloss, tier = lookupToEnglish(D, w, tok.glued, nameLike)
        else
          gloss, tier = lookupFromEnglish(D, w, nameLike, true)
        end
      end

      stats.words = stats.words + consumed
      if gloss and toEn then
        -- the last word the gloss consumed may own the apostrophe after it ("un po'" -> phrase "un po")
        local after = tokens[nextI]
        local alen = aposLen(after)
        if alen > 0 then
          local lastTok = tokens[nextI - 1]
          if lastTok and lastTok.kind == "word" and slang[norm(lastTok, fromLang) .. "'"] then
            after.text = sub(after.text, alen + 1)
          end
        end
      end
      if gloss == "" then
        -- an empty gloss (D.enFunc "the" = "") leaves the word out, and one of the spaces around it
        stats.hit = stats.hit + consumed
        tiers[tier] = tiers[tier] + consumed
        -- the last non-empty output slot: a run of left-out words ("go to the raid", "is the boss")
        -- empties the separators between them, and those empty slots must not hide the space before
        local after, k = tokens[nextI], out
        while k > 0 and buf[k] == "" do k = k - 1 end
        if after and after.kind == "sep" then
          if k == 0 or find(buf[k], "%s$") then
            after.text = string.gsub(after.text, "^%s+", "")
            -- "need the, tank" -> "need, tank"; before an opening bracket the space stays ("is (still) here")
            if k > 0 and after.text ~= "" and not opensBracket(after.text) then
              buf[k] = string.gsub(buf[k], "%s+$", "")
            end
          end
        elseif not after and k > 0 and find(buf[k], "^%s+$") then
          buf[k] = ""
        end
        i = nextI
      elseif gloss then
        stats.hit = stats.hit + consumed
        tiers[tier] = tiers[tier] + consumed
        if titled then
          -- German capitalises every noun; in English only the start of a sentence, and a word whose
          -- gloss is itself ("Raid", a name) keeps it ("Wir suchen Spieler" -> "We're looking for player")
          if toEn and D.nounCase and not atSentenceStart(out) and Utf8.Lower(gloss) ~= w then
            -- the gloss stays as the dictionary writes it
          elseif toEn then
            gloss = Utf8.UpperFirstAscii(gloss)
          else
            gloss = Utf8.UpperFirst(gloss)
          end
        end
        -- a glossed word typed right after a word of another script or a number gets a space
        -- ("WASD길드에서" -> "WASD at guild"); a unit keeps its number ("5g")
        if toEn and tier ~= "unit" and tier ~= "glue" and isWordish(tokens[i - 1]) and tokens[i - 1].script ~= tok.script then
          gloss = " " .. gloss
        end
        -- tidy-up across one space with the previous gloss of a different source word; from English only
        -- after a word of a contraction's expansion (de "i've got" -> "ich habe" + "habe" -> "ich habe")
        if (toEn or lastExp) and lastGloss == out - 1 and buf[out] == " " and lastSrc ~= Utf8.StripAccents(w) then
          local prev
          if toEn then
            prev, gloss = mergeGlosses(buf[out - 1], gloss)
          else
            prev, gloss = dedupeWord(buf[out - 1], gloss)
          end
          if prev == "" or gloss == "" then buf[out] = "" end
          buf[out - 1] = prev
        end
        if gloss ~= "" then
          out = out + 1; buf[out] = gloss
          if join and tier ~= "unit" and tier ~= "glue" then wordSlot[out] = true end
          lastGloss, lastSrc = out, Utf8.StripAccents(w)   -- "entrée entree" is the same word typed twice
          lastExp = tok.exp
          if wantRec then
            local src = tok.text
            for m = i + 1, nextI - 1 do src = src .. tokens[m].text end
            rec[out] = { k = "w", src = src, norm = w, tier = tier, n = consumed }
          end
        end
        i = nextI
      else
        addUnknown(stats, tok.text)
        local lat = toEn and wantScript ~= "latin" and Engine.Transliterate(tok.text)
        if lat then
          tiers.translit = tiers.translit + 1
          if isWordish(tokens[i - 1]) and tokens[i - 1].script ~= tok.script then lat = " " .. lat end
        end
        out = out + 1; buf[out] = lat or tok.text
        if join then wordSlot[out] = 1 end
        if wantRec then rec[out] = { k = "u", src = tok.text, norm = w } end
        i = i + 1
      end
    elseif toEn and wantScript == "han" and tok.kind == "word" and tok.script == "latin" and not tok.glued then
      -- A Latin abbreviation inside a Chinese line ("ZS", "M我"): the hand table only, and it does not count
      -- as a word of the line (coverage measures the Han pieces). After a number it stays as typed ("5m").
      local g = slang[Utf8.Normalize(tok.text, fromLang)]
      out = out + 1; buf[out] = g or tok.text
      if wantRec then rec[out] = { k = "o", src = tok.text } end
      i = i + 1
    elseif tok.kind == "sep" then
      -- Fold fullwidth/CJK punct on EVERY direction. CN players type English with ，；
      -- asciiPunct used to run only for toEn, so en→ru left U+FF0C and ElvUI fonts drew □.
      local s = asciiPunct(tok.text, tokens[i - 1], tokens[i + 1])
      -- a gloss that is itself a question ("실화냐" -> "for real?") and the "?" the player typed after it:
      -- one "?" ("실화냐?" -> "for real?", not "for real??"); the same for "!". A word token never holds a
      -- "?" itself, so one at the end of the output slot right after a word came from its gloss.
      local prev = tokens[i - 1]
      if prev and prev.kind == "word" and out > 0 then
        local last = sub(buf[out], -1)
        if (last == "?" or last == "!") and sub(s, 1, 1) == last then s = sub(s, 2) end
      end
      out = out + 1; buf[out] = s
      if wantRec then rec[out] = SEP end
      i = i + 1
    else
      out = out + 1; buf[out] = tok.text
      if wantRec then rec[out] = (tok.kind == "sep") and SEP or OTHER end
      i = i + 1
    end
  end

  if join then
    applyJoins(join, out)
    for k = 1, out do wordSlot[k] = nil end
  end
  if wantRec then
    local filled = out
    out = applyReorder(D, toEn, out)
    for k = 1, filled do rec[k] = nil end
  end
  local translated = concat(buf, "", 1, out)
  for k = 1, out do buf[k] = nil end
  -- Final fold: catch fullwidth that sat inside non-sep tokens or pack glosses.
  if find(translated, "[\227\239]") then
    translated = string.gsub(translated, "[\227\239][\128-\191][\128-\191]", WIDE_PUNCT)
  end
  if toEn then translated = tidyPunct(translated) end
  stats.changed = translated ~= text
  return translated, stats
end

---------------------------------------------------------------------------------------------------
-- EnglishWords(text, lang) -> known, words: how many Latin word tokens of `text` are English words the
-- pack of `lang` knows (enSlang, enRu, and their light-suffix forms). Outgoing uses it to tell a
-- Latin-script language from English typed by the same user ("need tank" from a German player is
-- sent as typed). 0, 0 when the pack is not loaded.
-- The light suffix rules alone do not make a word English when the pack knows it as one of its own
-- words: "alles" is not "all" + "es", "attends" is not "attend" + "s" (measured: "alles gut" from a
-- German player went out untranslated).
---------------------------------------------------------------------------------------------------
function Engine.EnglishWords(text, lang)
  local D = Data.Get(lang)
  if type(text) ~= "string" or not D or not D.enSlang then return 0, 0 end
  local known, words = 0, 0
  local tokens = Engine.Tokenize(text)
  for i = 1, #tokens do
    local tok = tokens[i]
    if tok.kind == "word" and tok.script == "latin" then
      words = words + 1
      local w = Utf8.Normalize(tok.text, "en")
      if D.enSlang[w] or D.enRu[w] or EN_EXPAND[w] then    -- a contraction is English with or without a pack row
        known = known + 1
      elseif lookupFromEnglish(D, w, false) then
        local own = Utf8.Normalize(tok.text, lang)
        if not (D.slang[own] or D.phrases[own] or D.lemmas[own] or D.forms[own]) then known = known + 1 end
      end
    end
  end
  return known, words
end

-- How many letters of the language's own script `text` holds (Cyrillic for ru, Hangul for ko, Han for
-- zhCN/zhTW); nil for a Latin-script language.
local SCRIPT_COUNT = { Cyrl = "cyr", Hang = "hangul", Hani = "han" }
function Engine.OwnScriptLetters(text, lang)
  local key = SCRIPT_COUNT[CT.LANG_SCRIPT[lang] or ""]
  if not key or not CT.Script or type(text) ~= "string" then return nil end
  local _, _, counts = CT.Script.Detect(text, lang)
  return counts[key] or 0
end

---------------------------------------------------------------------------------------------------
-- LooksLike(text, lang) -> bool: is `text` written in the user's language `lang` (not English)?
-- Script first: a line that holds even ONE letter of a Cyrillic, Hangul or Han user's script is theirs
-- ("я", "ok и", "need tank heal нужен хил", "我の"): those letters must not reach an English chat
-- untranslated, and Translate only touches the words of that script, so the English around them stays.
-- Latin text belongs to a Latin-script user when the stopword vote names that language, or when the
-- user's pack glosses more of its words than the pack's English tables know ("brauche heiler" from a
-- German player: yes; "need tank pls" from the same player: no, it goes out as typed).
---------------------------------------------------------------------------------------------------
function Engine.LooksLike(text, lang)
  if type(text) ~= "string" or text == "" or lang == "en" then return false end
  local Script = CT.Script
  local want = CT.LANG_SCRIPT[lang]
  if not want or not Script then return false end
  if want ~= "Latn" then return (Engine.OwnScriptLetters(text, lang) or 0) >= 1 end
  local script, guess = Script.Detect(text, lang)
  local guessLang = Script.PackLang(guess)
  local guessScript = guessLang and CT.LANG_SCRIPT[guessLang]
  if script ~= want and not (script == "Mixed" and guessScript == want) then return false end
  if guess == lang then return true end
  if not Engine.CanTranslate(lang, "en") then return false end
  local _, stats = Engine.Translate(text, lang, "en")
  local english = Engine.EnglishWords(text, lang)
  return stats.hit > english
end
