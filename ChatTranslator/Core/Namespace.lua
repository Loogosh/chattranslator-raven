-- Chat-Translator - Core/Namespace.lua: the one global, the language table and the data registry.
-- Loaded first. Language packs (ChatTranslator_<locale>, LoadOnDemand) register into
-- ChatTranslator.Data through Register(); nothing else writes ChatTranslator.Data.langs.
local ADDON, ns = ...
ChatTranslator = ChatTranslator or {}
local CT = ChatTranslator
CT.ns = ns
CT.ADDON = ADDON
CT.VERSION = (C_AddOns and C_AddOns.GetAddOnMetadata and C_AddOns.GetAddOnMetadata(ADDON, "Version"))
  or (GetAddOnMetadata and GetAddOnMetadata(ADDON, "Version")) or "dev"

---------------------------------------------------------------------------------------------------
-- Languages (docs/SPEC-0.1.md section 2). code -> pack folder suffix, names, script.
-- "en" has no pack: it is the language everything is translated to and from.
---------------------------------------------------------------------------------------------------

CT.LANGS = {
  de   = { locale = "deDE", name = "German",              nativeName = "Deutsch",    script = "Latn" },
  es   = { locale = "esES", name = "Spanish",             nativeName = "Español",    script = "Latn" },
  fr   = { locale = "frFR", name = "French",              nativeName = "Français",   script = "Latn" },
  it   = { locale = "itIT", name = "Italian",             nativeName = "Italiano",   script = "Latn" },
  ko   = { locale = "koKR", name = "Korean",              nativeName = "한국어",       script = "Hang" },
  pl   = { locale = "plPL", name = "Polish",              nativeName = "Polski",     script = "Latn" },
  pt   = { locale = "ptBR", name = "Portuguese",          nativeName = "Português",  script = "Latn" },
  ru   = { locale = "ruRU", name = "Russian",             nativeName = "Русский",    script = "Cyrl" },
  zhCN = { locale = "zhCN", name = "Chinese (simplified)", nativeName = "简体中文",   script = "Hani" },
  zhTW = { locale = "zhTW", name = "Chinese (traditional)", nativeName = "繁體中文",  script = "Hani" },
}
CT.LANG_ORDER = { "de", "es", "fr", "it", "ko", "pl", "pt", "ru", "zhCN", "zhTW" }

-- GetLocale() -> language code. esMX shares the es pack; enUS/enGB (and anything unknown) -> "en".
-- There is no Polish client: a Polish reader picks Polski in the panel or with /ct lang pl.
CT.LOCALE_LANG = {
  deDE = "de", frFR = "fr", esES = "es", esMX = "es", itIT = "it", ptBR = "pt", ruRU = "ru",
  koKR = "ko", zhCN = "zhCN", zhTW = "zhTW", enUS = "en", enGB = "en",
}

-- Which script a language is typed in ("en" included for the outgoing script check).
CT.LANG_SCRIPT = { en = "Latn" }
for code, info in pairs(CT.LANGS) do CT.LANG_SCRIPT[code] = info.script end

function CT.LocaleToLang(locale)
  return CT.LOCALE_LANG[locale or ""] or "en"
end

-- "ChatTranslator_ruRU" for "ru"; nil for "en" and unknown codes.
function CT.PackName(code)
  local info = CT.LANGS[code or ""]
  return info and ("ChatTranslator_" .. info.locale) or nil
end

-- Case-insensitive code lookup for slash commands: "zhcn" -> "zhCN", "RU" -> "ru", "en" -> "en".
-- Locale spellings are accepted too ("deDE" -> "de", "esMX" -> "es"). nil when unknown.
function CT.CanonicalCode(s)
  if type(s) ~= "string" then return nil end
  local low = string.lower(s)
  if low == "en" then return "en" end
  for code, info in pairs(CT.LANGS) do
    if string.lower(code) == low or string.lower(info.locale) == low then return code end
  end
  for locale, code in pairs(CT.LOCALE_LANG) do
    if string.lower(locale) == low then return code end
  end
  return nil
end

---------------------------------------------------------------------------------------------------
-- Data registry
---------------------------------------------------------------------------------------------------

CT.Data = { langs = {} }

-- Called by every pack Data file. Returns the table for that language, creating it on first call.
function CT.Data.Register(lang)
  local t = CT.Data.langs[lang]
  if not t then t = { lang = lang }; CT.Data.langs[lang] = t end
  return t
end

-- Read access for the engine and the UI. nil when the language has no data (pack not loaded).
function CT.Data.Get(lang) return CT.Data.langs[lang] end

-- The tables of docs/SPEC.md 4.5 that every pack must define (possibly empty), so the engine never
-- nil-checks a table. Optional pack tables and hooks (folded, elision, Morph, Segment) are listed in
-- docs/SPEC-0.1.md section 6.
local REQUIRED = { "slang", "units", "phrases", "enSlang", "enPhrases", "lemmas", "forms", "enRu" }
CT.Data.REQUIRED = REQUIRED

-- True when the language has every required table.
function CT.Data.IsComplete(lang)
  local t = CT.Data.langs[lang]
  if not t then return false end
  for i = 1, #REQUIRED do
    if type(t[REQUIRED[i]]) ~= "table" then return false end
  end
  return true
end

-- Make the language's data available: true when it is (now) complete. Loads the pack through
-- ChatTranslator.Packs (Core/Packs.lua) when that module is present and the pack is not loaded yet.
function CT.Data.Ensure(lang)
  if CT.Data.IsComplete(lang) then return true end
  if CT.Packs and CT.Packs.Load then return CT.Packs.Load(lang) and CT.Data.IsComplete(lang) end
  return false
end

-- Sorted list of language codes whose data is loaded.
function CT.Data.Languages()
  local out = {}
  for code in pairs(CT.Data.langs) do out[#out + 1] = code end
  table.sort(out)
  return out
end
