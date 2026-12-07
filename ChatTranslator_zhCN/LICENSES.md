# Chat-Translator - simplified Chinese pack: licences of the shipped data

Everything under `Data/` in this folder is licensed **Creative Commons Attribution-ShareAlike 4.0 International
(CC BY-SA 4.0)**, https://creativecommons.org/licenses/by-sa/4.0/ . The files are written by
`Tools/lang/zhCN/build.py` (the code lives in `Tools/lang/zhCN/build.py`); do not edit them by hand. `Locale.lua`
(the simplified Chinese UI strings) is part of the code.

## Data/Lemmas.lua, Data/EnRu.lua

Derived from **CC-CEDICT**, the community-maintained Chinese-English dictionary published by **MDBG**
(https://www.mdbg.net/chinese/dictionary?page=cc-cedict, https://cc-cedict.org/wiki/), licensed CC BY-SA 4.0
(release of 2026-10-04). CC-CEDICT itself builds on CEDICT by Paul Andrew Denisowski (1997, 1998). Chat-Translator
keeps the simplified headwords of up to six characters that are frequent in chat, cuts each English gloss to one short
sense (the gaming sense first where CC-CEDICT marks one) and rewrites a few glosses by hand. `EnRu.lua` is the same
dictionary inverted (English sense -> Chinese headword). Both files are derivative works of CC-CEDICT and are
redistributed under the same licence.

## Data/Slang.lua, Data/Phrases.lua, Data/Meta.lua

Chat-Translator's own Chinese chat tables (`Tools/lang/zhCN/slang.tsv`, `phrases.tsv`, `jargon_en.tsv`), written for this project. They are released under CC BY-SA 4.0
as well, so the whole `Data/` folder carries one licence. `Meta.lua` holds counts and sizes only.

## Build-time inputs that are not shipped

- **FrequencyWords** by Hermit Dave (https://github.com/hermitdave/FrequencyWords): word frequency lists built from
  the OpenSubtitles 2018 corpus (zh_cn, zh_tw and en lists). The repository's licence file is MIT; its README states
  the content is CC BY-SA 4.0. Used only to decide which dictionary entries are kept.
- **jieba** `dict.txt` by Sun Junyi (https://github.com/fxsjy/jieba), MIT licence: word frequencies, used only to
  rank the dictionary entries. No part of either list is included in the addon.

## Attribution

If you redistribute the files under `Data/`, keep this file and the header comment in each `.lua` file, which names
CC-CEDICT, MDBG and the licence.
