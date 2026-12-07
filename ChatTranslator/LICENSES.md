# Chat-Translator - licences

Code (this folder, and the `Locale.lua` and hook files `Morph.lua` / `Segment.lua` of the language packs): All
Rights Reserved, see `LICENSE`.

The dictionaries are not in this folder. Each language ships as its own addon folder,
`ChatTranslator_<locale>`, loaded only when it is needed, and each of those folders carries a `LICENSES.md` for its
`Data/` files; every Data file also names its sources and licence in its header comment. Share-alike data stays
under its own licence wherever it is copied.

| pack | data sources | licence |
|---|---|---|
| `ChatTranslator_deDE` | Wiktionary (German entries) via kaikki.org; Chat-Translator's own German chat tables | CC BY-SA 4.0 |
| `ChatTranslator_esES` | Wiktionary (Spanish entries) via kaikki.org; Chat-Translator's own Spanish chat tables (Spain and Latin America) | CC BY-SA 4.0 |
| `ChatTranslator_frFR` | Wiktionary (French entries) via kaikki.org; Chat-Translator's own French chat tables | CC BY-SA 4.0 |
| `ChatTranslator_itIT` | Wiktionary (Italian entries) via kaikki.org; Chat-Translator's own Italian chat tables | CC BY-SA 4.0 |
| `ChatTranslator_plPL` | Wiktionary (Polish entries) via kaikki.org; Chat-Translator's own Polish chat tables | CC BY-SA 4.0 |
| `ChatTranslator_koKR` | Wiktionary (Korean entries) via kaikki.org and Chat-Translator's own Korean chat tables: CC BY-SA 4.0. `Data/Kengdic.lua` alone: kengdic (Joe Speigle and contributors), used under MPL 2.0 (kengdic is dual MPL 2.0 / LGPL 2.0+) | CC BY-SA 4.0 + MPL 2.0 (one file) |
| `ChatTranslator_ptBR` | Wiktionary (Portuguese entries) via kaikki.org; Chat-Translator's own Brazilian Portuguese chat tables | CC BY-SA 4.0 |
| `ChatTranslator_ruRU` | OpenRussian (https://en.openrussian.org); Chat-Translator's own Russian chat tables | CC BY-SA 4.0 |
| `ChatTranslator_zhCN` | CC-CEDICT (MDBG, building on CEDICT by Paul Andrew Denisowski); Chat-Translator's own Chinese chat tables | CC BY-SA 4.0 |
| `ChatTranslator_zhTW` | CC-CEDICT (MDBG, building on CEDICT by Paul Andrew Denisowski); Chat-Translator's own Chinese chat tables, converted to traditional characters, plus Taiwanese rows | CC BY-SA 4.0 |

Wiktionary text is licensed CC BY-SA 4.0 (older revisions CC BY-SA 3.0, which allows adaptation under a later
version) and the GFDL; the packs use it under CC BY-SA 4.0.

Two short lists in the core are derived from data, not code:

- `Core/Script.lua`, the simplified / traditional Chinese character lists (800 characters each way): the most
  frequent characters that occur only in CC-CEDICT's simplified headwords and their traditional partners
  (CC-CEDICT, MDBG, CC BY-SA 4.0), ranked with the FrequencyWords zh_cn list. Only the characters are used.
- `Core/Script.lua`, the stopword lists of the Latin-script vote: the top words of the FrequencyWords lists of
  each language plus chat words written for this project.

Accepted data licences for a pack: CC BY-SA (Wiktionary via kaikki.org, OpenRussian, CC-CEDICT), CC BY,
CC0 / public domain, MIT, MPL 2.0 (kengdic). Never GPL or LGPL-only data.

## Raven exception (local only)

`Data/EzWoW_ZH.lua` and `Data/EzWoW_TR_ru.lua` are derived from **EzWoW-ChatTranslator** v2.0.32
(GPLv3) and stay under GPLv3. They power the CN→EN→RU pivot (`Core/Pivot.lua`). Do not ship them
upstream to Chat-Translator.

Build-time inputs that are not shipped: the FrequencyWords lists by Hermit Dave
(https://github.com/hermitdave/FrequencyWords, OpenSubtitles 2018; MIT licence file, README states CC BY-SA 4.0
for the content) decide which dictionary entries are kept; no part of them is included in any pack.
