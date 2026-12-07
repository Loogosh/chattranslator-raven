-- Raven: CN->EN->RU (and other X->en->user) pivot helpers + EzWoW glossary overlays.
-- Overlays: Data/EzWoW_ZH.lua, Data/EzWoW_TR_ru.lua (GPLv3, from EzWoW-ChatTranslator).
local CT = ChatTranslator
local Pivot = {}
CT.Pivot = Pivot

local function word_count(s)
  local n = 0
  for _ in string.gmatch(s, "%S+") do n = n + 1 end
  return n
end

-- Merge EzWoW Chinese->English into the zhCN pack (slang / phrases). Overwrites CT keys:
-- GlossaryZH is chat/WoW-oriented.
function Pivot.ApplyZh(D)
  local map = CT.EzWoW and CT.EzWoW.zhToEn
  if type(D) ~= "table" or type(map) ~= "table" then return 0 end
  if type(D.slang) ~= "table" then D.slang = {} end
  if type(D.phrases) ~= "table" then D.phrases = {} end
  local n, pmax = 0, D.phraseMax or 1
  for term, en in pairs(map) do
    if type(term) == "string" and term ~= "" and type(en) == "string" and en ~= "" then
      -- Han / mixed chat tokens: short keys live in slang; multi-word English target stays a gloss value.
      D.slang[term] = en
      n = n + 1
      -- Latin slang tokens from GlossaryZH (dz, fs, gkd) also belong in slang.
    end
  end
  if (D.phraseMax or 1) < pmax then D.phraseMax = pmax end
  return n
end

-- Merge EzWoW English->Russian into the ru pack (enSlang / enPhrases).
function Pivot.ApplyRu(D)
  local map = CT.EzWoW and CT.EzWoW.enToRu
  if type(D) ~= "table" or type(map) ~= "table" then return 0 end
  if type(D.enSlang) ~= "table" then D.enSlang = {} end
  if type(D.enPhrases) ~= "table" then D.enPhrases = {} end
  local n, pmax = 0, D.enPhraseMax or 1
  for en, ru in pairs(map) do
    if type(en) == "string" and en ~= "" and type(ru) == "string" and ru ~= "" then
      local wc = word_count(en)
      if wc >= 2 then
        D.enPhrases[en] = ru
        if wc > pmax then pmax = wc end
      else
        D.enSlang[en] = ru
      end
      n = n + 1
    end
  end
  D.enPhraseMax = pmax
  return n
end

function Pivot.OnPackLoaded(code)
  local D = CT.Data and CT.Data.Get and CT.Data.Get(code)
  if not D then return end
  if code == "zhCN" then
    Pivot.ApplyZh(D)
  elseif code == "ru" then
    Pivot.ApplyRu(D)
  end
end
