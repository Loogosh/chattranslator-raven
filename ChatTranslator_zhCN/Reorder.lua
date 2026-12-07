-- Chat-Translator - ChatTranslator_zhCN/Reorder.lua: the Chinese Reorder hook (Core/Engine.lua, "Word order").
-- From English only. Chinese puts "again", "before / after X" and the place of an action in front of the verb, so word
-- by word "we wipe again" read "我们 团灭 又", "wait before the boss" read "等等 之前 首领" and "meet at the bank" read
-- "遇到 在 银行". This hook moves those words to the Chinese place, inside one clause:
--   1. 又 / 再 from "again" at the end of a clause go right after the subject pronoun, or to the front of the clause:
--      "我们 团灭 又" -> "我们 又 团灭", "拉怪 又" -> "又 拉怪";
--   2. 之前 / 之后 / 以后 from "before" / "after" go after the words they govern, up to the end of the clause:
--      "之前 首领" -> "首领 之前";
--   3. a verb with 在 + a place after it, at the end of its clause, takes the place in front: "遇到 在 银行" -> "在 银行
--      遇到" (not after a subject pronoun: "我 在 银行" stays).
-- The clause ends at punctuation, a link or a number; at most four words move.
local CT = ChatTranslator
local D = CT.Data.Register("zhCN")

local lower, find = string.lower, string.find

local function set(...) local t = {} for _, w in ipairs({ ... }) do t[w] = true end return t end

local SUBJECT = set("我", "我们", "我們", "你", "你们", "你們", "他", "她", "他们", "他們", "她们", "她們", "大家",
  "谁", "誰", "有人", "没人", "沒人", "我会", "我會", "我们会", "我們會", "它")
local AGAIN = set("又", "再", "再次")
local NEG = set("不", "没", "沒", "别", "別", "不要", "没有", "沒有")
-- the word before 在 came from an English verb: an -ing or -ed form, an irregular past, or one of these base verbs
local EN_PLACE_VERB = set("wait", "meet", "stay", "stand", "farm", "sell", "buy", "regroup", "gather", "level", "die",
  "wipe", "play", "sit", "rest", "eat", "sleep", "work", "live", "fish", "quest", "grind", "camp", "hide", "afk")
local PAST_EN = set("stuck", "got", "went", "came", "sat", "stood", "lost", "won", "died", "met", "left", "fell", "ran")
local function englishVerbForm(src)
  local e = lower(src or "")
  if e == "" or find(e, "[^a-z']") then return false end
  if EN_PLACE_VERB[e] or PAST_EN[e] then return true end
  return (#e > 4 and (e:sub(-3) == "ing" or e:sub(-2) == "ed"))
end
local BEFORE = { ["before"] = true, ["after"] = true }
local BEFORE_ZH = set("之前", "之后", "之後", "以后", "以後", "以前")
local CLAUSE_WORD = set("和", "但是", "但", "然后", "然後", "所以", "因为", "因為", "如果", "或者", "还是", "還是",
  "不过", "不過", "可是", "lol", "哈哈", "吧", "吗", "嗎", "呢", "啊")

local function word(it) return it and (it.k == "w" or it.k == "u" or it.k == "h") and it.text ~= "" end

-- the word items of the clause around k: from the clause start to its end (punctuation, a link, a number, a word that
-- joins clauses); returns the list of indices, or nil when the clause does not end cleanly
local function clauseOf(items, k)
  local first, last = k, k
  local j = k - 1
  while items[j] do
    local it = items[j]
    if it.k == "s" and (it.text == " " or it.text == "") then j = j - 1
    elseif word(it) and not CLAUSE_WORD[it.text] then first = j; j = j - 1
    elseif it.k == "w" and it.text == "" then j = j - 1
    elseif it.k == "s" or (word(it) and CLAUSE_WORD[it.text]) then break
    else return nil end                                                 -- a number or a link: "3am"
  end
  j = k + 1
  local clean = true
  while items[j] do
    local it = items[j]
    if it.k == "s" and (it.text == " " or it.text == "") then j = j + 1
    elseif word(it) and not CLAUSE_WORD[it.text] then last = j; j = j + 1
    elseif it.k == "w" and it.text == "" then j = j + 1
    elseif it.k == "s" then break
    else clean = false break end
  end
  if not clean then return nil end
  local ws = {}
  for i = first, last do if word(items[i]) then ws[#ws + 1] = i end end
  return ws
end

-- move the texts of positions in `from` (a list of indices into ws) to just before position `to` of ws
local function rotate(items, ws, a, b, to)
  -- the words ws[a..b] go to sit before ws[to] (to < a) or after ws[to] (to > b)
  local texts, srcs = {}, {}
  for i, idx in ipairs(ws) do texts[i], srcs[i] = items[idx].text, items[idx].src end
  local order = {}
  if to < a then
    for i = 1, to - 1 do order[#order + 1] = i end
    for i = a, b do order[#order + 1] = i end
    for i = to, a - 1 do order[#order + 1] = i end
    for i = b + 1, #ws do order[#order + 1] = i end
  else
    for i = 1, a - 1 do order[#order + 1] = i end
    for i = b + 1, to do order[#order + 1] = i end
    for i = a, b do order[#order + 1] = i end
    for i = to + 1, #ws do order[#order + 1] = i end
  end
  for i, idx in ipairs(ws) do items[idx].text, items[idx].src = texts[order[i]], srcs[order[i]] end
end

local function posOf(ws, k) for i, idx in ipairs(ws) do if idx == k then return i end end end

function D.Reorder(items, D_, toEn)
  if toEn then return end
  local n = #items
  -- 1. 又 / 再 (again) at the end of a clause
  for k = 1, n do
    local it = items[k]
    if word(it) and AGAIN[it.text] and lower(it.src or "") == "again" then
      local ws = clauseOf(items, k)
      local p = ws and posOf(ws, k)
      local neg = false
      if ws then for _, i in ipairs(ws) do if NEG[items[i].text] or find(items[i].text, "^不") or find(items[i].text, "^没")
          or find(items[i].text, "^沒") then neg = true end end end
      if p and p == #ws and #ws >= 2 and #ws <= 5 and not neg then
        local w1 = items[ws[1]].text
        local wh = find(w1, "谁") or find(w1, "誰") or find(w1, "有人")
        -- a two-word clause only with a short verb ("团灭 又", not "服务器挂了 又"), not a suggestion ("走吧 又")
        local short = #w1 <= 9 and not find(w1, "吧$")
        local to = (SUBJECT[w1] and #ws >= 3 and 2) or (#ws == 2 and not wh and short and 1) or nil
        if to and to < p then rotate(items, ws, p, p, to) end
      end
    end
  end
  -- 2. 之前 / 之后 (before / after X): after the words they govern
  for k = 1, n do
    local it = items[k]
    if word(it) and BEFORE_ZH[it.text] and BEFORE[lower(it.src or "")] and not it.moved then
      local ws = clauseOf(items, k)
      local p = ws and posOf(ws, k)
      if p and p < #ws and #ws - p <= 4 then
        rotate(items, ws, p, p, #ws)
        items[ws[#ws]].moved = true
      end
    end
  end
  -- 3. verb + 在 + place at the end of the clause -> 在 + place + verb
  for k = 1, n do
    local it = items[k]
    if word(it) and it.text == "在" and (lower(it.src or "") == "at" or lower(it.src or "") == "in") then
      local ws = clauseOf(items, k)
      local p = ws and posOf(ws, k)
      if p and p >= 2 and #ws - p >= 1 and #ws - p <= 2 then
        local v = p - 1
        local vt = items[ws[v]].text
        local opens = v == 1 or (v == 2 and SUBJECT[items[ws[1]].text])   -- "遇到 在 银行", "我 等 在 门口"
        if opens and not SUBJECT[vt] and not AGAIN[vt] and not BEFORE_ZH[vt] and englishVerbForm(items[ws[v]].src) then
          rotate(items, ws, v, v, #ws)
        end
      end
    end
  end
end
