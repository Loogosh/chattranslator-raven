# Chat-Translator - Russian pack: licences of the shipped data

Everything under `Data/` in this folder is licensed **Creative Commons Attribution-ShareAlike 4.0 International
(CC BY-SA 4.0)**, https://creativecommons.org/licenses/by-sa/4.0/ . The files are written by
`Tools/lang/ru/build.py`; do not edit them by hand. `Locale.lua` (the Russian UI strings) is part of the code.

## Data/Lemmas.lua, Data/Forms.lua, Data/EnRu.lua

Derived from **OpenRussian** (https://en.openrussian.org, data repository
https://github.com/Badestrand/russian-dictionary), licensed CC BY-SA 4.0. Lemmas, their English glosses and their
inflected forms come from the OpenRussian tables; Chat-Translator trims the glosses to at most two senses, folds the
spelling (lowercase, ё -> е) and keeps only the words a chat player is likely to meet. `EnRu.lua` is the same
dictionary inverted (English sense -> Russian lemma). These three files are derivative works of OpenRussian and are
redistributed under the same licence.

## Data/Slang.lua, Data/Phrases.lua, Data/Meta.lua

Chat-Translator's own Russian chat tables (`Tools/lang/ru/slang.tsv`, `phrases.tsv`, `jargon_en.tsv`), written for
this project. They are released under CC BY-SA 4.0 as well, so the whole `Data/` folder carries one licence.
`Meta.lua` holds counts and sizes only.

## Build-time inputs that are not shipped

- **FrequencyWords** by Hermit Dave (https://github.com/hermitdave/FrequencyWords), word frequency lists built from
  the OpenSubtitles 2018 corpus. The repository's licence file is MIT; its README states the content is CC BY-SA
  4.0. The Russian and English lists are used only to decide which dictionary entries are kept. No part of the
  lists is included in the addon.

## Attribution

If you redistribute the files under `Data/`, keep this file and the header comment in each `.lua` file, which names
OpenRussian and the licence.
