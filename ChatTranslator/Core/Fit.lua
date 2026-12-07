-- Chat-Translator - Core/Fit.lua: fits the outgoing line into the chat limit (docs/SPEC.md 5.5,
-- docs/SPEC-0.1.md 7.1: the original is NOT appended unless the caller asks for it).
-- Pure Lua 5.1: no WoW API, no globals besides ChatTranslator.

local Fit = {}
ChatTranslator.Fit = Fit

Fit.LIMIT = 255

local Utf8, Engine = ChatTranslator.Utf8, ChatTranslator.Engine
local VisibleLen = Utf8.VisibleLen
local concat, gsub = table.concat, string.gsub

local EMPTY = {}

-- Cut t to at most `keep` bytes at a character boundary, never inside a link, code or icon token
-- (a token that does not fit whole is dropped), trim trailing spaces and append "...".
local function cutToFit(t, keep)
  local tokens = Engine.Tokenize(t)
  local parts, np, used = {}, 0, 0
  for i = 1, #tokens do
    local tok = tokens[i]
    local s = tok.text
    if used + #s <= keep then
      np = np + 1; parts[np] = s; used = used + #s
    else
      if tok.kind == "word" or tok.kind == "sep" then
        local piece = Utf8.Truncate(s, keep - used, "")
        if piece ~= "" then np = np + 1; parts[np] = piece end
      end
      break
    end
  end
  local out = concat(parts, "", 1, np)
  out = gsub(out, "[ \t\n\r]+$", "")
  return out .. "..."
end

---------------------------------------------------------------------------------------------------
-- Split(text, limit) -> { part1, part2, ... }: a line longer than `limit` visible bytes (default Fit.LIMIT)
-- as parts that each fit, instead of a cut with "..." (fix/RECOMMENDATION.md rank 5). A text that fits is
-- returned as { text }.
--   * As few parts as possible: the greedy cut at the furthest boundary gives the minimum count, so a
--     376-byte line (the longest full-box translation measured) is always 2 parts.
--   * Within that count, the best boundary wins: a sentence end (. ! ? before a space) over a clause
--     (, ; : ) ] -) over any other space; then the furthest one. Without a space it cuts between two
--     tokens, and inside a word only when one word alone is longer than the limit.
--   * Never inside an item link |H...|h[...]|h, a colour/texture code, a {rtN} icon or a UTF-8 character.
--   * The spaces at a cut are dropped; every other byte of `text` is in exactly one part, in order.
---------------------------------------------------------------------------------------------------

local find = string.find

-- Atoms: the pieces a cut may fall between. A link, code or icon token is one atom; a separator is one
-- atom per character (so a cut can fall inside ". "); a word or number is one atom, or one atom per
-- character when it is longer than the limit on its own.
local function atomsOf(text, limit)
  local atoms, n = {}, 0
  local tokens = Engine.Tokenize(text)
  for t = 1, #tokens do
    local tok = tokens[t]
    local s, kind = tok.text, tok.kind
    if kind == "sep" or ((kind == "word" or kind == "num") and #s > limit) then
      for ch in string.gmatch(s, Utf8.CHAR_PATTERN) do
        n = n + 1
        atoms[n] = { text = ch, vis = #ch, space = (kind == "sep" and find(ch, "^%s$") ~= nil), tok = t }
      end
    else
      n = n + 1
      atoms[n] = { text = s, vis = (kind == "link" or kind == "code") and VisibleLen(s) or #s, space = false, tok = t }
    end
  end
  return atoms, n
end

-- Rank of a cut after atom j (j is not a space): 3 sentence, 2 clause, 1 space, 0 between two tokens,
-- -1 inside a word.
local function rankAfter(atoms, j, n)
  local nx = atoms[j + 1]
  if not nx then return 3 end
  -- a part must not start with "/": back in the chat box it would run as a slash command ("/w me")
  local k = j + 1
  while k <= n and atoms[k].space do k = k + 1 end
  if atoms[k] and atoms[k].text == "/" then return -2 end
  if nx.space then
    local c = atoms[j].text
    if find(c, "^[%.!%?]$") then return 3 end
    if find(c, "^[,;:%)%]%-]$") then return 2 end
    return 1
  end
  if nx.tok ~= atoms[j].tok then return 0 end
  return -1
end

function Fit.Split(text, limit)
  limit = limit or Fit.LIMIT
  text = text or ""
  if VisibleLen(text) <= limit then return { text } end
  local atoms, n = atomsOf(text, limit)

  local function skipSpace(k)                      -- first non-space atom at or after k
    while k <= n and atoms[k].space do k = k + 1 end
    return k
  end
  -- cuts reachable from start s: every j with s <= j, atom j not a space, visible(s..j) <= limit
  local function eachCut(s, fn)
    local vis = 0
    for j = s, n do
      vis = vis + atoms[j].vis
      if vis > limit then break end
      if not atoms[j].space then fn(j) end
    end
  end
  local function tailFits(s)                       -- visible(s..n) without the trailing spaces <= limit
    local vis, last = 0, 0
    for j = s, n do
      vis = vis + atoms[j].vis
      if not atoms[j].space then last = vis end
      if last > limit then return false end
    end
    return true
  end
  local function greedyCount(s)                    -- the minimum number of parts from atom s on
    local count = 0
    while true do
      s = skipSpace(s)
      if s > n then return count end
      count = count + 1
      if tailFits(s) then return count end
      local far
      eachCut(s, function(j) far = j end)
      if not far then far = s end                   -- one atom wider than the limit (cannot happen for text)
      s = far + 1
    end
  end

  local parts = {}
  local s = skipSpace(1)
  local total = greedyCount(s)
  while s <= n do
    if tailFits(s) then
      local e = n
      while e > s and atoms[e].space do e = e - 1 end
      local p = {}
      for k = s, e do p[#p + 1] = atoms[k].text end
      parts[#parts + 1] = concat(p)
      break
    end
    local left = total - #parts - 1                -- parts allowed after this one
    local best, bestRank
    eachCut(s, function(j)
      local r = rankAfter(atoms, j, n)
      if (not bestRank or r >= bestRank) and greedyCount(j + 1) <= left then best, bestRank = j, r end
    end)
    if not best then eachCut(s, function(j) best = j end) end
    best = best or s
    local p = {}
    for k = s, best do p[#p + 1] = atoms[k].text end
    parts[#parts + 1] = concat(p)
    s = skipSpace(best + 1)
  end
  return parts
end

-- Compose(translated, original, opts) -> text, appended
--   opts.appendOriginal (default FALSE: the chat line carries the English only), opts.limit (default Fit.LIMIT)
--   1. translated longer than the limit -> truncated with "...", appended = false
--   2. opts.appendOriginal and the original fits after it as " (original)" -> appended = true
--   3. otherwise the translation alone, appended = false
function Fit.Compose(translated, original, opts)
  opts = opts or EMPTY
  local limit = opts.limit or Fit.LIMIT
  local appendOriginal = opts.appendOriginal == true
  local t = translated or ""
  if VisibleLen(t) > limit then
    return cutToFit(t, limit - 3), false
  end
  if appendOriginal and original and original ~= t
     and VisibleLen(t) + 3 + VisibleLen(original) <= limit then
    return t .. " (" .. original .. ")", true
  end
  return t, false
end
