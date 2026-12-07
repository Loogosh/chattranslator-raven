-- Chat-Translator - ChatTranslator_zhCN/Data/Meta.lua
-- Built by Tools/lang/zhCN/build.py on 2026-10-07 from CC-CEDICT (MDBG, https://www.mdbg.net/chinese/dictionary?page=cc-cedict,
-- https://cc-cedict.org/wiki/), Creative Commons Attribution-ShareAlike 4.0 (CC BY-SA 4.0),
-- and from Chat-Translator's own Chinese (simplified) chat tables (Tools/lang/zhCN/*.tsv).
-- Headwords and English senses: CC-CEDICT; this file is a derivative work of CC-CEDICT.
-- This file is itself licensed CC BY-SA 4.0. See ChatTranslator_zhCN/LICENSES.md.
-- Do not edit by hand: edit Tools/lang/zhCN/*.tsv or Tools/lang/zhCN/build.py and rebuild.
local D = ChatTranslator.Data.Register("zhCN")
D.meta = {
  lang = "zhCN", name = "Chinese (simplified)", nativeName = "简体中文",
  built = "2026-10-07",                -- date of the source files
  sources = "CC-CEDICT by MDBG (CC BY-SA 4.0); Chat-Translator slang tables",
  counts = { slang = 849, units = 0, phrases = 2474, enSlang = 1658, enPhrases = 3536, lemmas = 30278, forms = 0, enRu = 3147, enFunc = 56, enSlangCase = 1 },
  bytes  = { Slang = 23715, Phrases = 251808, Lemmas = 880767, EnRu = 79051 },   -- source file sizes
}
