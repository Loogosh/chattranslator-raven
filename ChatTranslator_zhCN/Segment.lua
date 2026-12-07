-- Chat-Translator - ChatTranslator_zhCN/Segment.lua: the Chinese Segment hook (docs/SPEC-0.1.md 5.3, 6.3).
-- The engine's own MaxMatch with one change in how a tie is broken. Forward and backward maximum matching over the
-- pack's keys (slang, phrases, lemmas; at most D.segMax characters per word) are both run; the split with fewer
-- pieces wins as in MaxMatch. When both have the same number of pieces, the split that covers MORE characters with
-- the hand-written tables (slang, phrases) wins, then the one with fewer unknown single characters, then forward.
-- Measured on both Chinese corpora (809 Han runs): the rule changes 13 splits against MaxMatch, 9 for the
-- better ("不|容易" not "不容|易", "没|收到" not "没收|到", "本|地图" not "本地|图"),
-- 4 for the worse ("美好|的" became "美|好的").
-- Pure Lua 5.1 string work; no WoW API, no globals besides ChatTranslator. C_Intl is not used (Era and retail
-- have none, and on Forever its word breaks are unmeasured).
local CT = ChatTranslator
local D = CT.Data.Register("zhCN")

local concat, gmatch = table.concat, string.gmatch

local function handLen(D, w)
  return (D.slang[w] or D.phrases[w]) and 1 or 0
end

local function known(D, w)
  return D.slang[w] or D.phrases[w] or D.lemmas[w] or D.forms[w]
end

local function forward(chars, n, maxChars, D)
  local out, i = {}, 1
  while i <= n do
    local took = 1
    for L = (maxChars < n - i + 1) and maxChars or (n - i + 1), 2, -1 do
      if known(D, concat(chars, "", i, i + L - 1)) then took = L; break end
    end
    out[#out + 1] = concat(chars, "", i, i + took - 1)
    i = i + took
  end
  return out
end

local function backward(chars, n, maxChars, D)
  local rev, j = {}, n
  while j >= 1 do
    local took = 1
    for L = (maxChars < j) and maxChars or j, 2, -1 do
      if known(D, concat(chars, "", j - L + 1, j)) then took = L; break end
    end
    rev[#rev + 1] = concat(chars, "", j - took + 1, j)
    j = j - took
  end
  local out = {}
  for k = #rev, 1, -1 do out[#out + 1] = rev[k] end
  return out
end

-- characters covered by hand-table keys (a Han character is 3 bytes; the byte count orders the same way)
local function handBytes(pieces, D)
  local c = 0
  for k = 1, #pieces do
    local p = pieces[k]
    if handLen(D, p) == 1 then c = c + #p end
  end
  return c
end

local function unknownSingles(pieces, D)
  local c = 0
  for k = 1, #pieces do
    local p = pieces[k]
    if not known(D, p) and #p <= 4 then c = c + 1 end
  end
  return c
end

function D.Segment(run, D)
  local maxChars = D.segMax or 4
  local chars, n = {}, 0
  for ch in gmatch(run, CT.Utf8.CHAR_PATTERN) do n = n + 1; chars[n] = ch end
  local f = forward(chars, n, maxChars, D)
  if #f <= 1 then return f end
  local b = backward(chars, n, maxChars, D)
  if #b ~= #f then return (#b < #f) and b or f end
  local hf, hb = handBytes(f, D), handBytes(b, D)
  if hb ~= hf then return (hb > hf) and b or f end
  if unknownSingles(b, D) < unknownSingles(f, D) then return b end
  return f
end
