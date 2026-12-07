-- Chat-Translator - ChatTranslator_ruRU/Reorder.lua: the Russian Reorder hook (Core/Engine.lua, "Word order").
-- Into English only. Russian says "не" in front of the verb and leaves the subject in the verb's ending, so word by
-- word "лут не ролльте" read "loot not roll", "он не пришел" read "he not arrived" and "найдем замену" read "find
-- substitution". This hook gives the English verb its English shape:
--   1. "не" + a verb: "not roll" -> "don't roll", "not arrived" -> "didn't arrive", "not works" -> "doesn't work",
--      "not I will" -> "I won't", "not was" -> "wasn't"; "не" in front of anything else stays "not";
--   2. никто / никогда / ничего + не: "nobody not knows" -> "nobody knows", "never not saw" -> "never saw",
--      "nothing I don't see" -> "I don't see anything";
--   3. a verb that starts its clause and whose ending says I, we or you (сплю, найдем, знаешь) gets the pronoun:
--      "find substitution" -> "we find substitution", "not know" -> "I don't know".
-- A verb is a word whose lemma is a Russian verb (D.forms / D.lemmas) or a chat row with a verb ending (видел,
-- ролльте). The English base form comes from the gloss itself: a short table of irregular verbs, otherwise the
-- -ed / -s form cut back only when D.enRu knows the result as an English word. Nothing else moves.
local CT = ChatTranslator
local D = CT.Data.Register("ru")

local sub, find, match, gsub, upper, lower = string.sub, string.find, string.match, string.gsub, string.upper, string.lower

-- English auxiliaries and modals -> their negative
local NEG_AUX = { ["can"] = "can't", ["will"] = "won't", ["was"] = "wasn't", ["were"] = "weren't",
  ["is"] = "isn't", ["are"] = "aren't", ["am"] = "am not", ["could"] = "couldn't", ["would"] = "wouldn't",
  ["should"] = "shouldn't", ["must"] = "mustn't", ["do"] = "don't", ["does"] = "doesn't", ["did"] = "didn't",
  ["has"] = "doesn't have", ["had"] = "didn't have", ["let's"] = "let's not" }
-- an English pronoun contraction takes "not" after it
local CONTRACTED = { ["i'm"] = true, ["you're"] = true, ["we're"] = true, ["they're"] = true, ["he's"] = true,
  ["she's"] = true, ["it's"] = true, ["that's"] = true }
local MODAL = { ["can"] = true, ["could"] = true, ["would"] = true, ["should"] = true, ["will"] = true,
  ["must"] = true, ["may"] = true, ["might"] = true }
local PRONOUN = { ["i"] = true, ["you"] = true, ["we"] = true, ["they"] = true, ["he"] = true, ["she"] = true,
  ["it"] = true }
-- a gloss that is already negative, or not a verb at all, is left alone
local NEGATIVE = { ["not"] = true, ["no"] = true, ["never"] = true, ["don't"] = true, ["doesn't"] = true,
  ["didn't"] = true, ["can't"] = true, ["won't"] = true, ["isn't"] = true, ["aren't"] = true,
  ["wasn't"] = true, ["nobody"] = true, ["nothing"] = true }
-- irregular English past -> base
local PAST = {}
for pair in string.gmatch([[saw=see went=go came=come got=get did=do made=make took=take gave=give said=say
found=find knew=know thought=think left=leave lost=lose won=win ran=run bought=buy sold=sell forgot=forget
understood=understand heard=hear sent=send paid=pay told=tell wrote=write ate=eat fell=fall kept=keep felt=feel
met=meet slept=sleep brought=bring caught=catch became=become began=begin broke=break chose=choose drank=drink
flew=fly drove=drive rode=ride spoke=speak stole=steal threw=throw woke=wake wore=wear stood=stand sat=sit
hid=hide built=build meant=mean held=hold fought=fight taught=teach sought=seek dealt=deal spent=spend
bit=bite led=lead fed=feed shot=shoot hung=hang dug=dig stuck=stick swung=swing won=win]], "%S+") do
  local past, base = match(pair, "^(%a+)=(%a+)$")
  if past then PAST[past] = base end
end
-- words that end a gloss's verb test: an -s or -ed form of these is not a verb form
local NOT_VERB = { ["is"] = true, ["was"] = true, ["has"] = true, ["does"] = true, ["less"] = true,
  ["yes"] = true, ["boss"] = true, ["miss"] = false }

-- Russian endings of a finite verb, checked when the lemma tables do not know the word (chat rows)
local PAST_VOWEL = { "ал", "ял", "ел", "ил", "ол", "ул", "ыл", "ёл" }
local VERB_END = { "ла", "ло", "ли", "лся", "лась", "лось", "лись", "ет", "ёт", "ит", "ют", "ут", "ят", "ешь",
  "ёшь", "ишь", "ется", "ётся", "ится", "ются", "утся", "ятся", "атся", "йте", "ите", "ьте", "йтесь",
  "итесь", "ем", "ём", "им", "емся", "имся" }
-- 1sg / 1pl / 2sg endings of a present (or perfective future) verb -> the English pronoun
local PERSON_END = { { "ешься", "you" }, { "ишься", "you" }, { "ёшься", "you" }, { "ешь", "you" },
  { "ашь", "you" },
  { "ишь", "you" }, { "ёшь", "you" }, { "емся", "we" }, { "имся", "we" }, { "ёмся", "we" }, { "ем", "we" },
  { "им", "we" }, { "ём", "we" }, { "юсь", "I" }, { "усь", "I" }, { "ю", "I" }, { "у", "I" } }
-- Russian words that may stand before a clause-opening verb without being its subject
local OPENER = {}
for w in string.gmatch([[и а но ну да нет не ладно ок окей короче потом тогда если когда что чтобы щас сейчас
тоже уже еще ещё просто может плиз плз пж пожалуйста ребят ребята сорян кстати вот так тут там здесь завтра
сегодня вчера скоро сначала зато же ведь вообще лучше сразу опять снова пока тогда]], "%S+") do
  OPENER[w] = true
end
local SUBJECT = { ["я"] = true, ["ты"] = true, ["мы"] = true, ["вы"] = true, ["он"] = true, ["она"] = true,
  ["оно"] = true, ["они"] = true, ["кто"] = true, ["все"] = true, ["всё"] = true, ["никто"] = true,
  ["давай"] = true, ["давайте"] = true }                          -- "давайте завтра продолжим" is already "let's"

local function endsWith(s, e) return #s > #e and sub(s, -#e) == e end

local function isVerbLemma(l)
  return l and (endsWith(l, "ть") or endsWith(l, "ться") or endsWith(l, "ти") or endsWith(l, "тись")
    or endsWith(l, "чь") or endsWith(l, "чься")) or false
end

local function lemmaOf(norm)
  if not norm then return nil end
  local f = D.forms and D.forms[norm]
  if f then return f end
  if D.lemmas and D.lemmas[norm] then return norm end
end

local function isVerb(norm)
  if not norm or find(norm, "%s") then return false end
  if isVerbLemma(lemmaOf(norm)) then return true end
  if D.slang and D.slang[norm] then
    for _, e in ipairs(VERB_END) do
      if endsWith(norm, e) and #norm >= #e + 4 then return true end
    end
    for _, e in ipairs(PAST_VOWEL) do                                  -- видел, сказал (not пулл, скилл)
      if endsWith(norm, e) and #norm >= #e + 4 then return true end
    end
  end
  return false
end

local function known(w) return D.enRu and D.enRu[w] ~= nil end

-- the English base of a past or third-person gloss word, or nil
local function baseOfPast(w)
  if PAST[w] then return PAST[w] end
  if #w > 4 and sub(w, -3) == "ied" then return sub(w, 1, -4) .. "y" end
  if #w > 3 and sub(w, -2) == "ed" then
    local b1, b2 = sub(w, 1, -3), sub(w, 1, -2)
    local d = sub(b1, -1)
    if #b1 > 2 and sub(b1, -2, -2) == d and find(d, "[bdgmnpt]") and known(sub(b1, 1, -2)) then
      return sub(b1, 1, -2)
    end
    if known(b1) then return b1 end
    if known(b2) then return b2 end
  end
end

local function baseOf3sg(w)
  if NOT_VERB[w] then return nil end
  if #w > 4 and sub(w, -3) == "ies" and known(sub(w, 1, -4) .. "y") then return sub(w, 1, -4) .. "y" end
  if #w > 3 and sub(w, -2) == "es" and known(sub(w, 1, -3)) then return sub(w, 1, -3) end
  if #w > 2 and sub(w, -1) == "s" and sub(w, -2) ~= "ss" and known(sub(w, 1, -2)) then return sub(w, 1, -2) end
end

local function capFirst(s) return upper(sub(s, 1, 1)) .. sub(s, 2) end

-- the tense the Russian ending gives: "past", "3sg", "inf" (an infinitive) or nil
local PAST_END = { "ал", "ял", "ел", "ил", "ол", "ул", "ыл", "ёл", "ла", "ло", "ли", "лся", "лась", "лось", "лись" }
local THIRD_END = { "ет", "ёт", "ит", "ется", "ётся", "ится" }
local INF_END = { "ть", "ться", "ти", "тись", "чь", "чься" }
local function tenseOf(norm)
  if not norm then return nil end
  for _, e in ipairs(INF_END) do if endsWith(norm, e) then return "inf" end end
  for _, e in ipairs(PAST_END) do if endsWith(norm, e) then return "past" end end
  for _, e in ipairs(THIRD_END) do if endsWith(norm, e) then return "3sg" end end
end

-- English third person singular of a base form: know -> knows, go -> goes, try -> tries
local function third(w)
  if find(w, "[^aeiou]y$") then return sub(w, 1, -2) .. "ies" end
  if find(w, "[sxz]$") or find(w, "[cs]h$") or find(w, "o$") then return w .. "es" end
  return w .. "s"
end

-- negate an English verb gloss; verb = the Russian word is a verb, tense = tenseOf of it. Returns the new text
-- or nil.
local function negate(text, verb, tense)
  local first, rest = match(text, "^(%S+)(.*)$")
  if not first then return nil end
  local low = lower(first)
  if NEGATIVE[low] then return nil end
  if PRONOUN[low] then                                    -- "I will" -> "I won't"
    local inner = negate(sub(rest, 2), true, tense)
    if inner and sub(rest, 1, 1) == " " then return first .. " " .. inner end
    return nil
  end
  if CONTRACTED[low] then return first .. " not" .. rest end
  if NEG_AUX[low] then return NEG_AUX[low] .. rest end
  if not verb or tense == "inf" then return nil end
  if find(low, "[^%a']") or sub(low, -2) == "ly" or sub(low, -3) == "ing" then return nil end
  local b = baseOfPast(low)
  if b then return "didn't " .. b .. rest end
  b = baseOf3sg(low)
  if b then return "doesn't " .. b .. rest end
  if sub(low, -2) == "ed" then return nil end
  if tense == "past" then return "didn't " .. low .. rest end
  if tense == "3sg" then return "doesn't " .. low .. rest end
  return "don't " .. low .. rest
end

local function isWord(it) return it and it.k == "w" end
local function isSpace(it) return it and it.k == "s" and it.text == " " end
local function live(it) return it and it.text ~= "" end

-- the next / previous word that is still there, with exactly one space between (dropped items are skipped)
local function nextWord(items, k)
  local j, spaces = k + 1, 0
  while items[j] do
    local it = items[j]
    if not live(it) then j = j + 1
    elseif isSpace(it) then spaces = spaces + 1; if spaces > 1 then return nil end; j = j + 1
    elseif isWord(it) then return spaces == 1 and j or nil
    else return nil end
  end
end
-- what stands before item k: "word" (and its index), "unknown" (a word no table knows, a name), or "edge"
-- (the start of the line, punctuation, a number, a link)
local function before(items, k)
  local j, spaces = k - 1, 0
  while items[j] do
    local it = items[j]
    if not live(it) then j = j - 1
    elseif isSpace(it) then spaces = spaces + 1; if spaces > 1 then return "edge" end; j = j - 1
    elseif isWord(it) then return spaces == 1 and "word" or "edge", j
    elseif it.k == "u" then return spaces == 1 and "unknown" or "edge"
    else return "edge" end
  end
  return "edge"
end

-- drop item k and the single space after it (or before it, at the end)
local function drop(items, k)
  items[k].text = ""
  if isSpace(items[k + 1]) then items[k + 1].text = ""
  elseif isSpace(items[k - 1]) then items[k - 1].text = "" end
end

local function single(it) return (it.n or 1) == 1 end
local function isNe(it) return isWord(it) and it.norm == "не" and single(it) and lower(it.text or "") == "not" end

-- k starts its clause: only opener words stand between it and the start of the line or a punctuation mark
local function clauseStart(items, k)
  local j = k
  while true do
    local what, p = before(items, j)
    if what == "edge" then return true end
    if what == "unknown" then return false end
    local nrm = items[p].norm
    if not single(items[p]) or SUBJECT[nrm] or not OPENER[nrm] then return false end
    j = p
  end
end

-- a subject pronoun (я, мы, ты ...) stands earlier in k's clause
local function subjectBefore(items, k)
  local j = k
  while true do
    local what, p = before(items, j)
    if what ~= "word" then return false end
    if SUBJECT[items[p].norm] then return true end
    j = p
  end
end

local function personOf(norm)
  local l = lemmaOf(norm)
  if not isVerbLemma(l) or l == norm then return nil end
  for _, pe in ipairs(PERSON_END) do
    if endsWith(norm, pe[1]) then return pe[2] end
  end
end

local function firstLow(t) return lower(match(t or "", "^(%S+)") or "") end

-- "I" + "don't know", "we" + "Find" (a line start) -> "We find"
local BE = { ["I"] = "I'm", ["we"] = "we're", ["you"] = "you're" }
local function withPronoun(pr, t, cap)
  local body = t
  local low = lower(body)
  if sub(low, 1, 3) == "be " or low == "be" then                       -- "be late" -> "we're late"
    body = BE[pr] .. sub(body, 3)
    return cap and capFirst(body) or body
  end
  if not find(body, "^I[ ']") then body = lower(sub(body, 1, 1)) .. sub(body, 2) end
  if cap and pr ~= "I" then return capFirst(pr) .. " " .. body end
  return pr .. " " .. body
end

local fromEnglish   -- below: English shown in Russian

local function toEnglish(items)
  local n = #items
  -- никто / никогда + не: the English word already says "not" ("nobody not knows" -> "nobody knows")
  for k = 1, n do
    local it = items[k]
    if isWord(it) and single(it) and (it.norm == "никто" or it.norm == "никогда") then
      local v = nextWord(items, k)
      if v and not isNe(items[v]) and it.norm == "никогда" then v = nextWord(items, v) end   -- никогда такого не
      local w = v and isNe(items[v]) and nextWord(items, v)
      local wt = w and items[w]
      local f1 = wt and firstLow(wt.text)
      if wt and single(wt) and (isVerb(wt.norm) or NEG_AUX[f1] or PAST[f1]) then   -- not "никто не виноват"
        drop(items, v)
        -- "nobody come" (the gloss of a base form) -> "nobody comes"
        if wt and it.norm == "никто" and single(wt) and isVerb(wt.norm) and tenseOf(wt.norm) == "3sg" then
          local f, r = match(wt.text or "", "^(%a+)(.*)$")
          if f and not baseOf3sg(lower(f)) and not NEG_AUX[lower(f)] and sub(lower(f), -2) ~= "ed" then
            wt.text = third(f) .. r
          end
        end
      end
    end
  end
  -- не + verb
  for k = 1, n do
    local it = items[k]
    if isNe(it) and live(it) then
      local v = nextWord(items, k)
      local vt = v and items[v]
      local what, p = before(items, k)
      local prevLast = what == "word" and lower(match(items[p].text or "", "(%S+)$") or "") or ""
      local what2, p2
      if what == "word" then what2, p2 = before(items, p) end
      local prev2 = what2 == "word" and lower(match(items[p2].text or "", "(%S+)$") or "") or ""
      if MODAL[prev2] then prevLast = prev2 end                    -- "would exactly not managed" stays
      local verb = vt and single(vt) and isVerb(vt.norm)
      local new = vt and not MODAL[prevLast] and negate(vt.text or "", verb, verb and tenseOf(vt.norm))
      if new and PRONOUN[prevLast] and firstLow(new) == prevLast then    -- "they" + "they can't"
        new = match(new, "^%S+ (.+)$") or new
      end
      if new then
        local cap = find(it.text, "^%u")
        local hasSubject = subjectBefore(items, k)
        drop(items, k)
        if cap then new = capFirst(new) end
        -- a negated verb whose ending says I, we or you gets its pronoun wherever it stands, or "не пойду" reads
        -- as an order ("don't go"); "don't be late" (не опаздываем) is left as the call it usually is
        local pr = single(vt) and not hasSubject and personOf(vt.norm)
        if pr and not PRONOUN[firstLow(new)] and not find(lower(new), "^don't be ") then
          new = withPronoun(pr, new, cap)
        end
        vt.text, vt.negated = new, true
      end
    end
  end
  -- ничего + a negated verb: "nothing I don't see" -> "I don't see anything"
  for k = 1, n do
    local it = items[k]
    if isWord(it) and single(it) and it.norm == "ничего" and live(it) then
      local v = nextWord(items, k)
      local t = v and lower(items[v].text or "")
      if t and not find(t, "[,.!?]") and (find(t, "^%a+ don't ") or find(t, "^%a+ didn't ") or find(t, "^%a+ can't ")
        or find(t, "^%a+ won't ") or find(t, "^don't ") or find(t, "^didn't ") or find(t, "^doesn't ")
        or find(t, "^can't ") or find(t, "^won't ")) then
        local cap = find(it.text, "^%u")
        items[v].text = items[v].text .. " anything"
        if cap then items[v].text = capFirst(items[v].text) end
        drop(items, k)
      end
    end
  end
  -- the pronoun of a clause-opening verb that has none ("find substitution" -> "we find substitution")
  for k = 1, n do
    local it = items[k]
    if isWord(it) and single(it) and live(it) and not it.negated then
      local pr = personOf(it.norm)
      local first = firstLow(it.text)
      if pr and not PRONOUN[first] and not CONTRACTED[first] and not NEGATIVE[first] and find(first, "^%a+$")
        and sub(first, -2) ~= "ed" and sub(first, -3) ~= "ing" and not NEG_AUX[first] and clauseStart(items, k) then
        it.text = withPronoun(pr, it.text, find(it.text, "^%u"))
      end
    end
  end
end

---------------------------------------------------------------------------------------------------
-- From English. The word tables give a Russian noun and adjective in the nominative and a verb in the infinitive,
-- so "lf enchanter with crusader" read "ищу чантер с Крестоносец" and "we skipped one boss" read "мы пропустить один
-- босс". This part puts the words into the forms Russian wants:
--   1. a noun phrase (adjectives, then a noun) after a preposition takes its case: для / без / из / от / до / после
--      / у + genitive, к / по + dative, с + instrumental (with) or genitive (from), в / на + prepositional, or the
--      accusative after a verb of motion (go, port, summon) and за + accusative for "for" (a price);
--   2. after a verb that takes an object (ищу, куплю, продаю ...) the accusative: "ищу гильдию", and the animate
--      accusative = genitive: "ищу хила и танка";
--   3. a number before a noun: 2-4 the genitive singular, 5-20 the genitive plural ("5 стаков", "2 уровня");
--   4. every adjective agrees with its noun in gender, number and case ("мои маты", "без твоего разрешения");
--   5. a verb after its subject pronoun takes that person, and the past for an English past ("мы пропустили",
--      "мы играем"); after a modal (может, хочу, надо) a noun gloss of an English verb becomes that verb's infinitive
--      ("может помочь").
-- The forms come from D.declNoun / D.declAdj / D.conj / D.enVerb (Tools/lang/ru/grammar.tsv, OpenRussian); a game
-- word of the pack's own tables that the dictionary lacks (хил, танк, чантер) is declined by its ending when the
-- ending is regular. A word of Latin letters or digits, a capitalised name inside the line, or a piece the tables
-- do not know stops a noun phrase and leaves it as it was.
---------------------------------------------------------------------------------------------------
local CASE = { nom = 1, gen = 2, dat = 3, acc = 4, ins = 5, prep = 6 }
local GENDER_IX = { m = 0, f = 6, n = 12, pl = 18 }
local function splitBar(s)
  local t = {}
  for f in string.gmatch(s, "[^|]+") do t[#t + 1] = f end
  return t
end
local nounCache, adjCache, verbCache = {}, {}, {}
local function cached(cache, tbl, key)
  local r = cache[key]
  if r == nil then
    local s = tbl and tbl[key]
    r = s and splitBar(s) or false
    cache[key] = r
  end
  return r or nil
end

local function last2(w) return sub(w, -2) end            -- the last Cyrillic letter (two bytes)
local function stem(w, letters) return sub(w, 1, -1 - 2 * letters) end
local HUSH = { ["ж"] = true, ["ш"] = true, ["ч"] = true, ["щ"] = true, ["ц"] = true }
local VELAR = { ["г"] = true, ["к"] = true, ["х"] = true }
local VOWEL = { ["а"] = true, ["е"] = true, ["ё"] = true, ["и"] = true, ["о"] = true, ["у"] = true, ["ы"] = true,
  ["э"] = true, ["ю"] = true, ["я"] = true }
local UPPER = {}
do
  local lo = "абвгдеёжзийклмнопрстуфхцчшщъыьэюя"
  local up = "АБВГДЕЁЖЗИЙКЛМНОПРСТУФХЦЧШЩЪЫЬЭЮЯ"
  for i = 1, #lo, 2 do UPPER[sub(lo, i, i + 1)] = sub(up, i, i + 1) end
end
local LOWER = {}
for l, u in pairs(UPPER) do LOWER[u] = l end
local function lowerRu(w) return (gsub(w, "[\208\209][\128-\191]", function(c) return LOWER[c] or c end)) end
local function isCapRu(w) return LOWER[sub(w, 1, 2)] ~= nil end
local function capRu(w) return (UPPER[sub(w, 1, 2)] or sub(w, 1, 2)) .. sub(w, 3) end

-- English words that name a person: their noun is animate (the accusative is the genitive)
local ANIMATE_EN = {}
for w in string.gmatch([[tank tanks heal heals healer healers dps mage mages lock locks warlock warlocks priest priests
rogue rogues warrior warriors war hunter hunters hunt druid druids shaman shamans sham pala paladin paladins enchanter
enchanters ench tailor tailors alchemist alchemists blacksmith smith player players guy guys people member members
officer officers leader friend friends noob noobs]], "%S+") do ANIMATE_EN[w] = true end

-- a regular game word the dictionary lacks: a row in the declNoun layout (gender, animate, 12 forms), or nil
local function guessNoun(w, animate)
  if not w or #w < 6 or find(w, "[%z\1-\127]") then return nil end
  local hasVowel = false
  for c in pairs(VOWEL) do if find(w, c, 1, true) then hasVowel = true; break end end
  if not hasVowel then return nil end                                       -- дд, лфг, кд: abbreviations
  for _, e in ipairs({ "ец", "ок", "ёк", "ек" }) do                        -- a fleeting vowel (бойца, замка)
    if sub(w, -4) == e then return nil end
  end
  local l = last2(w)
  local s1 = stem(w, 1)
  local p = last2(s1)
  local a = animate and "1" or "0"
  if l == "а" or l == "я" then
    if animate then return nil end                  -- рога (rogue) is a man: chat keeps it as it is
    if sub(w, -4) == "ия" then
      local s = stem(w, 2)
      return { "f", a, w, s .. "ии", s .. "ии", s .. "ию", s .. "ией", s .. "ии",
        s .. "ии", s .. "ий", s .. "иям", s .. "ии", s .. "иями", s .. "иях" }
    end
    local soft = l == "я"
    local y = (soft or VELAR[p] or HUSH[p]) and "и" or "ы"
    return { "f", a, w, s1 .. y, s1 .. "е", s1 .. (soft and "ю" or "у"), s1 .. (soft and "ей" or "ой"), s1 .. "е",
      s1 .. y, "-", s1 .. (soft and "ям" or "ам"), s1 .. y, s1 .. (soft and "ями" or "ами"), s1 .. (soft and "ях" or "ах") }
  end
  if VOWEL[l] or l == "й" or l == "ь" or l == "ъ" then return nil end   -- пати, кд: keep only hard consonants
  local y = (VELAR[l] or HUSH[l]) and "и" or "ы"
  local ov = (HUSH[l] and l ~= "ц") and "ей" or "ов"
  local om = HUSH[l] and "ем" or "ом"
  return { "m", a, w, w .. "а", w .. "у", animate and (w .. "а") or w, w .. om, w .. "е",
    w .. y, w .. ov, w .. "ам", animate and (w .. ov) or (w .. y), w .. "ами", w .. "ах" }
end

-- a regular adjective the dictionary lacks (затонувший, расслабленный): its 24 forms, or nil
local function guessAdj(w)
  if not w or #w < 8 then return nil end
  local e = sub(w, -4)
  local s = stem(w, 2)
  local p = last2(s)
  local hard = e == "ый" or e == "ой" or (e == "ий" and VELAR[p])
  local hush = e == "ий" and HUSH[p]
  if not hard and not hush then return nil end
  local o = (hard and not (e == "ий" and false)) and "о" or "е"     -- большого / затонувшего
  if hush then o = "е" end
  local y = (hard and not VELAR[p]) and "ы" or "и"
  return { w, s .. o .. "го", s .. o .. "му", w, s .. y .. "м", s .. o .. "м",
    s .. "ая", s .. o .. "й", s .. o .. "й", s .. "ую", s .. o .. "й", s .. o .. "й",
    s .. o .. "е", s .. o .. "го", s .. o .. "му", s .. o .. "е", s .. y .. "м", s .. o .. "м",
    s .. y .. "е", s .. y .. "х", s .. y .. "м", s .. y .. "е", s .. y .. "ми", s .. y .. "х" }
end

local NOT_PLURAL_EN = { ["news"] = true, ["thanks"] = true, ["plus"] = true, ["yes"] = true, ["this"] = true,
  ["his"] = true, ["its"] = true, ["was"] = true, ["has"] = true, ["is"] = true, ["us"] = true, ["boss"] = true,
  ["class"] = true, ["less"] = true, ["miss"] = true, ["status"] = true, ["bonus"] = true, ["always"] = true,
  ["dps"] = true, ["pls"] = true, ["plz"] = true, ["ss"] = true, ["guys"] = false }
local function englishPlural(en)
  en = lower(en or "")
  if find(en, "[%s']") or #en < 4 or NOT_PLURAL_EN[en] then return false end
  return find(en, "[^su]s$") ~= nil
end

-- Russian function words: never the noun or an adjective of a phrase ("для" and "меня" are dictionary nouns too)
local FUNC_RU = {}
for w in string.gmatch([[для без из от до после у около кроме вместо против возле среди вокруг к по о об при про
через под над перед между за с в на во со и или но а не ни это что как кто мне меня тебе тебя ты я мы вы он она
оно они его её ее их им ему ей нам нас вам вас там тут здесь так же уже ещё еще тоже есть нет да бы ли чем то
вот всё все сам себя себе чтобы если когда где куда зачем почему потом сейчас щас очень сегодня завтра вчера
утром вечером ночью днём здесь туда сюда оттуда отсюда домой дома скоро давно]], "%S+") do FUNC_RU[w] = true end

-- chat words of the pack's tables that are no nouns: never declined
local NOT_NOUN_EN = {}
for w in string.gmatch([[lol lmao rofl omg wtf gg ty thx tyvm pls plz ok okay brb afk inv np gz grats kk yes yeah
no nah hi hey hello bye cya sry sorry wb welcome idk imo btw ffs ugh pst whisper asap lfm lfg lf wtb wts wtt]], "%S+") do
  NOT_NOUN_EN[w] = true
end
local plNom, oblique   -- nominative plural -> lemma; every other case form -> true; built on first use
local function nounRow(w, en)
  if FUNC_RU[w] then return nil end
  local r = w ~= "" and cached(nounCache, D.declNoun, w)
  if r then return r, w, false end
  if not plNom then
    plNom, oblique = {}, {}
    for k, v in pairs(D.declNoun) do
      local f = splitBar(v)
      if f[9] and f[9] ~= "-" and f[9] ~= k and not D.declNoun[f[9]] then plNom[f[9]] = k end
      for i = 4, 14 do if i ~= 9 and f[i] and f[i] ~= "-" and f[i] ~= f[3] then oblique[f[i]] = true end end
    end
  end
  if oblique[w] and not plNom[w] then return nil end
  local l = plNom[w]
  if l then return cached(nounCache, D.declNoun, l), l, true end
  if en and D.enSlang and D.enSlang[en] and lowerRu(D.enSlang[en]) == w and not (D.forms and D.forms[w])
    and not NOT_NOUN_EN[en] and not (englishPlural(en) and not find(w, "[ыи]$"))
    and (ANIMATE_EN[en] or not (D.enVerb and D.enVerb[en])) then
    local g = guessNoun(w, ANIMATE_EN[en])
    if g then return g, w, false end
    local one = englishPlural(en) and D.enSlang[sub(en, 1, -2)]            -- "стаки" = the plural of "стак"
    g = one and guessNoun(lowerRu(one), ANIMATE_EN[en])
    if g and g[9] == w then return g, lowerRu(one), true end
  end
end

local adjNom   -- feminine, neuter and plural nominative -> the masculine lemma, built on first use
local function adjRow(w)
  if FUNC_RU[w] then return nil end
  if not plNom then nounRow("", nil) end
  if plNom[w] or oblique[w] then return nil end
  local r = cached(adjCache, D.declAdj, w)
  if r then return r end
  if D.declNoun[w] or D.conj[w] then return nil end
  if not adjNom then
    adjNom = {}
    for k, v in pairs(D.declAdj) do
      local f = splitBar(v)
      for _, i in ipairs({ 7, 13, 19 }) do
        if f[i] and f[i] ~= "-" and not D.declAdj[f[i]] then adjNom[f[i]] = adjNom[f[i]] or k end
      end
    end
  end
  if adjNom[w] then return cached(adjCache, D.declAdj, adjNom[w]) end
  local e = sub(w, -4)
  if e == "ая" or e == "ое" or e == "ые" or e == "яя" then               -- пиратская -> пиратский
    local st = stem(w, 2)
    local p = last2(st)
    local m = st .. ((VELAR[p] or HUSH[p] or e == "яя") and "ий" or "ый")
    local g = guessAdj(m)
    if g and (g[7] == w or g[13] == w or g[19] == w) then return g end
    return nil
  end
  local key = "?" .. w
  local g = adjCache[key]
  if g == nil then g = guessAdj(w) or false; adjCache[key] = g end
  return g or nil
end

local function englishPluralKnown(en)
  en = lower(en or "")
  if not englishPlural(en) then return false end
  local one = sub(en, 1, -2)
  local two = sub(en, -3) == "ies" and (sub(en, 1, -4) .. "y") or (sub(en, -2) == "es" and sub(en, 1, -3) or nil)
  local function knownWord(w) return w and ((D.enRu and D.enRu[w]) or (D.enSlang and D.enSlang[w])) end
  return (knownWord(one) or knownWord(two)) and true or false
end

local function nounForm(row, case, plural)
  local c = case
  if c == "acc" and row[2] == "1" and (plural or row[1] == "m") then c = "gen" end   -- animate: хила, игроков
  local f = row[2 + (plural and 6 or 0) + CASE[c]]
  if f and f ~= "-" then return f end
end

local function adjForm(row, case, gender, plural, animate)
  local g = plural and "pl" or gender
  local c = case
  if c == "acc" and (g == "m" or g == "pl") then c = animate and "gen" or "nom" end
  local f = row[GENDER_IX[g] + CASE[c]]
  if f and f ~= "-" then return f end
end

-- the live word items from k on, past single spaces and the empty places of left-out words
local function wordsFrom(items, k)
  local out, j = {}, k
  while items[j] do
    local it = items[j]
    if it.k == "w" and it.text ~= "" then out[#out + 1] = j
    elseif it.k == "s" and (it.text == " " or it.text == "") then -- nothing
    else break end
    j = j + 1
  end
  return out
end

-- put item x's word number n to `new`, keeping a capital
local function putWord(items, ix, n, new)
  local it = items[ix]
  local i, parts = 0, {}
  for w in string.gmatch(it.text, "%S+") do
    i = i + 1
    if i == n then parts[#parts + 1] = isCapRu(w) and capRu(new) or new else parts[#parts + 1] = w end
  end
  it.text = table.concat(parts, " ")
end

-- decline the noun phrase that starts at item k into case (a number: its own rule); returns changed, head item
local QUANTITY_EN = {}
for w in string.gmatch([[stack stacks bag bags lot lots ton tons piece pieces bunch pile set sets pair pairs box boxes
bottle bottles cup glass chunk handful pack packs list rest half part parts bars bar]], "%S+") do QUANTITY_EN[w] = true end
local declinePhrase
declinePhrase = function(items, k, case, number)
  local ws = {}
  for _, ix in ipairs(wordsFrom(items, k)) do
    local it = items[ix]
    if find(it.text, "[A-Za-z0-9]") then break end
    local n = 0
    for w in string.gmatch(it.text, "%S+") do n = n + 1; ws[#ws + 1] = { ix = ix, n = n, w = w } end
    if #ws >= 4 then break end
  end
  local adjs, head = {}, nil
  for _, x in ipairs(ws) do
    local it = items[x.ix]
    local multi = (it.n or 1) > 1
    if isCapRu(x.w) and not multi and x.ix ~= k then break end          -- a name inside the phrase
    local low = lowerRu(x.w)
    local en = (not multi) and lower(it.src or "") or nil
    local row, _, pl = nounRow(low, en)
    if row and pl and en and not englishPlural(en) then return false end   -- "рога" for rogue: not the horns
    if row then
      local plural = pl
      if not plural and en then
        if D.enSlang and D.enSlang[en] then plural = false else plural = englishPluralKnown(en) end
      end
      head = { x = x, row = row, pl = plural }
      break
    end
    local a = adjRow(low)
    if not a then return false end
    adjs[#adjs + 1] = { x = x, row = a }
  end
  if not head then return false end
  local row, pl = head.row, head.pl
  if row[1] == "pl" then pl = true end
  -- a noun right after the head (рейд канал, Штормград ворота) makes a compound: leave it. With a left-out
  -- English word between them ("stacks of linen": the empty place of "of") the second noun is a genitive instead.
  local ofNext
  local after = nextWord(items, head.x.ix)
  if after and head.x.n == select(2, string.gsub(items[head.x.ix].text, "%S+", "")) then
    local at = items[after]
    local atEn = (at.n or 1) == 1 and lower(at.src or "") or nil
    if not find(at.text, "[A-Za-z0-9]") and nounRow(lowerRu(match(at.text, "^(%S+)") or ""), atEn) then
      local gap = false
      for j = head.x.ix + 1, after - 1 do
        if items[j].k == "s" and items[j].text == "" then gap = true end
      end
      if not gap then return false end
      local hen = (items[head.x.ix].n or 1) == 1 and lower(items[head.x.ix].src or "") or ""
      if QUANTITY_EN[hen] then ofNext = after end                    -- "stacks of linen" = стаков льна
    end
  end
  if number then
    local num = tonumber(number)
    local hen = (items[head.x.ix].n or 1) == 1 and lower(items[head.x.ix].src or "") or ""
    if num >= 2 and not englishPluralKnown(hen) then return false end
    local d1, d2 = num % 10, num % 100
    if d2 >= 11 and d2 <= 14 then case, pl = "gen", true
    elseif d1 == 1 then case, pl = "nom", false
    elseif d1 >= 2 and d1 <= 4 then case, pl = "gen", false
    else case, pl = "gen", true end
  end
  local gender = row[1] == "pl" and "m" or row[1]
  local headEn = (items[head.x.ix].n or 1) == 1 and lower(items[head.x.ix].src or "") or ""
  local animate = row[2] == "1" or ANIMATE_EN[headEn] or false            -- танк is a vehicle in the dictionary
  if animate and row[2] ~= "1" then
    local r2 = {}
    for i, v in ipairs(row) do r2[i] = v end
    r2[2] = "1"
    row = r2
  end
  local changed = false
  for _, a in ipairs(adjs) do
    local f
    if number and case == "gen" then f = adjForm(a.row, "gen", gender, true, animate)   -- "20 льняных тканей"
    else f = adjForm(a.row, case, gender, pl, animate) end
    if f and f ~= lowerRu(a.x.w) then putWord(items, a.x.ix, a.x.n, f); changed = true end
  end
  local f = nounForm(row, case, pl)
  if f and f ~= lowerRu(head.x.w) then putWord(items, head.x.ix, head.x.n, f); changed = true end
  if ofNext then declinePhrase(items, ofNext, "gen") end                 -- "5 стаков льна"
  return changed or true, head.x.ix
end

local PREP_CASE = { ["для"] = "gen", ["без"] = "gen", ["из"] = "gen", ["от"] = "gen", ["до"] = "gen",
  ["после"] = "gen", ["у"] = "gen", ["около"] = "gen", ["кроме"] = "gen", ["вместо"] = "gen", ["против"] = "gen",
  ["возле"] = "gen", ["среди"] = "gen", ["вокруг"] = "gen", ["к"] = "dat", ["по"] = "dat", ["о"] = "prep",
  ["об"] = "prep", ["при"] = "prep", ["про"] = "acc", ["через"] = "acc", ["под"] = "ins", ["над"] = "ins",
  ["перед"] = "ins", ["между"] = "ins", ["за"] = "ins", ["с"] = "ins", ["в"] = "prep", ["на"] = "prep",
  ["во"] = "prep", ["со"] = "ins" }
local FROM_EN = { ["from"] = true, ["off"] = true, ["since"] = true }
local PREP_EN = {}
for w in string.gmatch([[with from for in at on to into onto without after before about near under over behind
between until till since by per off except against through during around inside outside across along beside
besides beyond among toward towards upon via w/ w/o]], "%S+") do PREP_EN[w] = true end
-- the gear slots: "+7 agi on gloves" = на перчатки (the accusative of an enchant on its slot)
local SLOT_EN = {}
for w in string.gmatch([[gloves glove boots boot bracers bracer wrist wrists chest cloak cape weapon wep weap shield
2h 1h helm head shoulders legs belt ring rings neck staff dagger mace sword axe bow gun wand offhand]], "%S+") do
  SLOT_EN[w] = true
end
-- English words before в / на that make it a direction (the accusative)
local MOTION = {}
for w in string.gmatch([[go goes going went come comes coming came run running ran port porting portal ports summon
summons summoning summ sum tp tps teleport invite inv head heading fly flying flew walk walking travel move moving
send sending roll rolling bid waste wasting spend spent spending wait waiting waited cd price prices cost costs
aggro threat need greed dibs time put putting enchant ench apply right]], "%S+") do
  MOTION[w] = true
end
-- Russian verbs whose object takes the accusative (every form of them counts)
local ACC_LEMMA = {}
for w in string.gmatch([[искать купить покупать продать продавать взять брать убить убивать видеть знать любить
хотеть дать давать иметь получить получать делать сделать найти находить пропустить пропускать кинуть кидать
сварить варить починить чинить открыть открывать пройти проходить принести нести отдать отдавать показать
позвать звать пригласить приглашать поставить ставить носить надеть использовать фармить качать прокачать
собрать собирать продавать заказать заказывать]], "%S+") do ACC_LEMMA[w] = true end
local accForm
local function takesAcc(word)
  if not accForm then
    accForm = {}
    for l in pairs(ACC_LEMMA) do
      accForm[l] = true
      local r = cached(verbCache, D.conj, l)
      if r then for i = 2, #r do if r[i] ~= "-" then accForm[r[i]] = true end end end
    end
  end
  return accForm[lowerRu(word or "")] or false
end

local PRON_PERSON = { ["я"] = 1, ["ты"] = 2, ["он"] = 3, ["она"] = 3, ["оно"] = 3, ["мы"] = 4, ["вы"] = 5, ["они"] = 6 }
local PAST_IX = { 1, 1, 1, 4, 4, 4 }                    -- past m for я ты он, pl for мы вы они (она: f)
local MODAL_RU = {}
for w in string.gmatch([[может могу можем можешь можете могут хочу хочешь хочет хотим хотите хотят надо нужно
можно буду будем будешь будет будут должен должна должны попробую пора]], "%S+") do MODAL_RU[w] = true end
local SKIP_RU = { ["не"] = true, ["тоже"] = true, ["уже"] = true, ["только"] = true, ["просто"] = true,
  ["ещё"] = true, ["еще"] = true, ["же"] = true }

-- the English base form of a word and whether it was a past
local function englishBase(en)
  en = lower(en or "")
  if PAST[en] then return PAST[en], true end
  local b = baseOfPast(en)
  if b then return b, true end
  if #en > 5 and sub(en, -3) == "ing" then
    local s = sub(en, 1, -4)
    if D.enVerb[s] then return s, false end
    if D.enVerb[s .. "e"] then return s .. "e", false end
    if #s > 2 and sub(s, -1) == sub(s, -2, -2) and D.enVerb[sub(s, 1, -2)] then return sub(s, 1, -2), false end
  end
  if D.enVerb[en] then return en, false end
  local t = baseOf3sg(en)
  if t then return t, false end
  return en, false
end

-- the verb lemma of an item: its own text when that is an infinitive in D.conj, else the verb of its English word
local function verbLemma(it)
  if (it.n or 1) ~= 1 then return nil end
  local t = lowerRu(it.text or "")
  if not find(t, "%s") and D.conj[t] then return t end
end

fromEnglish = function(items)
  if not D.declNoun or not D.conj or not D.enVerb then return end
  local n = #items
  for k = 1, n do
    local it = items[k]
    if it.k == "w" and it.text ~= "" then
      local whole = lowerRu(it.text)
      local t = (it.n or 1) == 1 and whole or (match(whole, "(%S+)$") or whole)
      local en = lower(match(it.src or "", "(%S+)$") or "")
      local nx = nextWord(items, k)
      local pc = (it.n or 1) == 1 and PREP_EN[en] and PREP_CASE[t]
      if pc and nx then
        -- 1. a preposition
        if t == "с" and FROM_EN[en] then pc = "gen" end
        if t == "в" or t == "на" or t == "во" then
          local what, p = before(items, k)
          local pe = what == "word" and lower(match(items[p].src or "", "(%S+)$") or "") or ""
          local pe2 = ""
          if what == "word" then
            local w2, p2 = before(items, p)
            pe2 = w2 == "word" and lower(match(items[p2].src or "", "(%S+)$") or "") or ""
          end
          if MOTION[pe] or MOTION[pe2] or en == "into" or en == "to" then pc = "acc" end   -- wasting my time on
        end
        if t == "за" and (en == "for" or en == "per") then pc = "acc" end
        if t == "на" and en == "on" then                                 -- "+7 agi on gloves", "fiery on my sword"
          local j = nx
          for _ = 1, 3 do
            if not j then break end
            if SLOT_EN[lower(match(items[j].src or "", "(%S+)$") or "")] then pc = "acc"; break end
            j = nextWord(items, j)
          end
        end
        declinePhrase(items, nx, pc)
        local nw = lowerRu(match(items[nx].text or "", "^(%S+)") or "")
        local c1, c2 = sub(nw, 1, 2), sub(nw, 3, 4)
        local vo = t == "в" and (sub(nw, 1, 4) == "вс" or sub(nw, 1, 4) == "вт" or sub(nw, 1, 4) == "вв"
          or sub(nw, 1, 4) == "вх" or sub(nw, 1, 10) == "франц")
        if c2 ~= "" and not VOWEL[c2] and (vo
          or (t == "с" and (c1 == "с" or c1 == "з" or c1 == "ш" or c1 == "ж"))) then
          it.text = (isCapRu(it.text) and capRu(t) or t) .. "о"                -- во французском, со своим
        end
      elseif nx and takesAcc(t) then
        -- 2. the object of a verb that takes the accusative ("ищу гильдию", "ищу хила и танка")
        local ok, headIx = declinePhrase(items, nx, "acc")
        while ok and headIx do
          local a = nextWord(items, headIx)
          if not (a and lowerRu(items[a].text or "") == "и") then break end
          local b = nextWord(items, a)
          if not b then break end
          ok, headIx = declinePhrase(items, b, "acc")
        end
      elseif PRON_PERSON[t] and (it.n or 1) == 1 and nx then
        -- 5. a verb after its subject pronoun
        local person = PRON_PERSON[t]
        local v = nx
        while v and SKIP_RU[lowerRu(items[v].text or "")] do v = nextWord(items, v) end
        local vt = v and items[v]
        local lemma = vt and not MODAL_RU[lowerRu(vt.text or "")] and verbLemma(vt)
        local row = lemma and cached(verbCache, D.conj, lemma)
        -- the English form decides: a past (killed, saw) is a past, -s and -ing a present; a bare base form is a
        -- present only after I, you, we, they with nothing left out around them ("what did he say", "can we take",
        -- "did we win" keep the infinitive). A "не" of didn't / didnt makes it a past ("i didnt catch that").
        local neSrc = ""
        for j = nx, (v or nx) - 1 do
          if items[j].k == "w" and lowerRu(items[j].text or "") == "не" then neSrc = lower(items[j].src or "") end
        end
        local function leftOut(a, b)
          for j = a, b do if items[j] and items[j].k == "s" and items[j].text == "" then return true end end
          return false
        end
        local src = lower(vt and vt.src or "")
        local base, wasPast = englishBase(src)
        local shows = wasPast or (#src > 3 and (sub(src, -3) == "ing" or (sub(src, -1) == "s" and base ~= src)))
        local whatB, pB = before(items, k)
        local inverted = whatB == "word" and (MODAL_RU[lowerRu(items[pB].text or "")]
          or ({ can = 1, could = 1, should = 1, would = 1, will = 1, shall = 1, may = 1, might = 1, must = 1, ["do"] = 1,
                does = 1, did = 1 })[lower(items[pB].src or "")])
        if neSrc == "didnt" or neSrc == "didn't" then wasPast, shows = true, true end
        if not shows and (person == 3 or inverted or leftOut(k - 2, (v or k) - 1)) then row = nil end
        if inverted and not wasPast then row = nil end
        if row then
          local past = wasPast
          local f
          if past then f = row[4 + (t == "она" and 2 or PAST_IX[person])]
          else
            -- a perfective verb's present form is a future: for an English present take the imperfective partner
            -- ("i get" = я получаю, not получу), unless the English says will ("i'll send" = я пошлю)
            local future = find(lower(it.src or ""), "'?ll$") ~= nil
            if row[1] == "p" and not future then
              local pr = row[2] ~= "-" and cached(verbCache, D.conj, row[2])
              row = pr and pr[1] == "i" and pr or nil
            end
            f = row and row[8 + person]
          end
          if f and f ~= "-" and f ~= "есть" then vt.text = isCapRu(vt.text) and capRu(f) or f end
        end
      end
      -- 5b. after a modal: the noun gloss of an English verb becomes its infinitive ("может помощь" -> "может помочь")
      if MODAL_RU[t] and (it.n or 1) == 1 and nx then
        local vt = items[nx]
        local l = (vt.n or 1) == 1 and D.enVerb[(englishBase(vt.src))]
        local tv = lowerRu(vt.text or "")
        if l and tv ~= l and D.declNoun[tv] and not D.conj[tv] and not find(tv, "%s") then vt.text = l end
      end
    elseif it.k == "o" and match(it.text or "", "^%d+$")
      and (k == 1 or (items[k - 1].k == "s" and (items[k - 1].text == " " or items[k - 1].text == ""))) then
      -- 3. a number before a noun ("+7 agi" and "<3" are not counts: only a number after a space or at the start)
      local nx = nextWord(items, k)
      if nx and (lowerRu(items[nx].text or "") == "ещё" or lowerRu(items[nx].text or "") == "еще") then
        nx = nextWord(items, nx)
      end
      if nx then declinePhrase(items, nx, "nom", it.text) end
    end
  end
  -- 4. the adjectives right before a noun agree with it in the nominative ("твой новый работа" -> "твоя новая
  -- работа"): only where the noun is still in its nominative (no rule above changed it), with dictionary rows only
  local function isAdjItem(it)
    local e = lower(it.src or "")
    if lowerRu(it.text or "") == "скорый" then return nil end          -- скорая помощь = an ambulance
    if it.k ~= "w" or it.text == "" or (it.n or 1) ~= 1 or find(it.text, "%s") or isCapRu(it.text) then return nil end
    if e == "it" or e == "its" or e == "it's" or e == "thats" or e == "that's" then return nil end
    return adjRow(lowerRu(it.text))
  end
  for k = 1, n do
    local nt = items[k]
    if nt.k == "w" and nt.text ~= "" and not find(nt.text, "%s") then
      local low = lowerRu(nt.text)
      local row, _, pl = nounRow(low, nil)
      local what, p = before(items, k)
      if row and what == "word" and (low == row[3] or (pl and low == row[9])) then
        local gender = row[1] == "pl" and "m" or row[1]
        local plural = pl or row[1] == "pl"
        while what == "word" do
          local a = isAdjItem(items[p])
          if not a then break end
          local f = adjForm(a, "nom", gender, plural, false)
          if f and f ~= lowerRu(items[p].text) then items[p].text = f end
          what, p = before(items, p)
        end
      end
    end
  end
end

-- A rule that fails on one line leaves that line as the tables gave it, and the hook stays on for the next line
-- (the engine switches a raising hook off for the whole session).
function D.Reorder(items, D_, toEn)
  local saved = {}
  for k, it in ipairs(items) do saved[k] = it.text end
  local ok, err = pcall(toEn and toEnglish or fromEnglish, items)
  if not ok then
    for k, it in ipairs(items) do it.text = saved[k] end
    D.reorderFailed = (D.reorderFailed or 0) + 1                  -- read by the tests
    D.reorderError = tostring(err)
  end
end
