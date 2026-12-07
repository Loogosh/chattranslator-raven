-- Chat-Translator - ChatTranslator_ruRU/Data/Meta.lua
-- Built by Tools/lang/ru/build.py on 2026-10-04 from OpenRussian (https://en.openrussian.org,
-- https://github.com/Badestrand/russian-dictionary), Creative Commons Attribution-ShareAlike 4.0,
-- and from Chat-Translator's own Russian chat tables (Tools/lang/ru/*.tsv).
-- This file is a derivative work of OpenRussian.
-- This file is itself licensed CC BY-SA 4.0. See ChatTranslator_ruRU/LICENSES.md.
-- Do not edit by hand: edit Tools/lang/ru/*.tsv or Tools/lang/ru/build.py and rebuild.
local D = ChatTranslator.Data.Register("ru")
D.meta = {
  lang = "ru", name = "Russian", nativeName = "Русский",
  built = "2026-10-04",                -- date of the source files
  sources = "OpenRussian (CC BY-SA 4.0); Chat-Translator slang tables",
  counts = { slang = 4303, units = 51, phrases = 2808, enSlang = 1601, enPhrases = 3170, lemmas = 11465, forms = 100938, enRu = 5557, conj = 1878, declAdj = 1075, declNoun = 2944, enFunc = 63, enSlangCase = 1, enVerb = 1021, slangCase = 1 },
  bytes  = { Slang = 162902, Phrases = 329026, Lemmas = 411504, Forms = 4689767, EnRu = 193863, Grammar = 1727677 },   -- source file sizes
}
