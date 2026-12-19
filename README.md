# Chat-Translator for Raven

Package: `ChatTranslator` + `ChatTranslator_ruRU` + `ChatTranslator_zhCN` · Interface **11402** · Version **0.8.10**

## About

Chat translation for **RavenCraft 1.14.2**. Type in your language, send in English; English chat can show a gloss line underneath in your language (`/ct`).

This Raven package includes:

- language packs **ruRU** and **zhCN** (LoadOnDemand);
- CN→EN→RU pivot data;
- EzWoW glossary overlays (`Data/EzWoW_*`);
- ElvUI chat-history coexistence (no lineID cache poison on history replay; gloss stored/restored under history lines).

## Requirements

- Client: WoW Classic Era / Raven **1.14.2** (`## Interface: 11402`)
- Enable **all three** addon folders listed above

## Commands

- `/ct` — options panel
- `/ct lang ru` / `/ct lang zh` — set gloss language (pack must be present)

## License

- Addon code: see `ChatTranslator/LICENSE` (All Rights Reserved)
- Dictionary data: CC BY-SA 4.0 / MPL 2.0 — see each folder’s `LICENSES.md`

## Status — not a final release

This is **not a finished, bug-free product**. Dictionary coverage and chat-edge cases (history, whispers, bubbles) may still surprise you.

## Bugs / feedback

If you find a problem, open an **Issue** in this repository:

- addon TOC version and client build;
- chat channel / whisper steps;
- expected vs actual text;
- Lua errors / screenshots if available.

## Install

1. Copy **all** folders from this package into `_classic_era_\Interface\AddOns`:
   - `ChatTranslator`
   - `ChatTranslator_ruRU`
   - `ChatTranslator_zhCN`
2. Restart the client or `/reload`
3. Open settings with `/ct`
