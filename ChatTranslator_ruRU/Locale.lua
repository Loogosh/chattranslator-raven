-- Chat-Translator - ChatTranslator_ruRU/Locale.lua: the Russian UI strings (docs/SPEC-0.1.md 6.6).
-- Keys are the English strings used in ChatTranslator/Core/*.lua; Tests/test_chat.py checks that every
-- key is here. Loaded with the pack, before the pack's Data files.
ChatTranslator.RegisterLocale("ru", {
  -- Outgoing / indicator
  ["Chat-Translator: sending in English is ON"] = "Chat-Translator: отправка на английском ВКЛ",
  ["Chat-Translator: sending in English is OFF"] = "Chat-Translator: отправка на английском ВЫКЛ",
  ["Chat-Translator does not translate Battle.net whispers yet."] = "Chat-Translator пока не переводит шёпот Battle.net.",
  ["Chat-Translator: your messages are sent in English. Click to turn off."] = "Chat-Translator: ваши сообщения отправляются на английском. Нажмите, чтобы выключить.",
  ["Chat-Translator: messages are sent as typed. Click to send in English."] = "Chat-Translator: сообщения отправляются как есть. Нажмите, чтобы отправлять на английском.",
  ["Chat-Translator: what you type in your language is sent in English. Click: the other way round. Shift-click: settings."] = "Chat-Translator: то, что вы пишете на своём языке, отправляется на английском. Щелчок: обратное направление. Shift+щелчок: настройки.",
  ["Chat-Translator: what you type in English is sent in %s. Click: both ways, by itself. Shift-click: settings."] = "Chat-Translator: то, что вы пишете по-английски, отправляется на языке %s. Щелчок: оба направления сами. Shift+щелчок: настройки.",
  ["Chat-Translator: AUTO, your language is sent in English and English in %s. Click: your language to English. Shift-click: settings."] = "Chat-Translator: AUTO, ваш язык отправляется на английском, а английский на языке %s. Щелчок: ваш язык на английский. Shift+щелчок: настройки.",
  ["Chat-Translator: Auto is on. Chat in other languages is translated for you. Click: send in another language. Shift-click: settings."] = "Chat-Translator: Авто включён. Чат на других языках переводится для вас. Щелчок: отправлять на другом языке. Shift+щелчок: настройки.",
  ["Chat-Translator: what you type in English is sent in %s. Click: the next language, then Auto. Shift-click: settings."] = "Chat-Translator: то, что вы пишете по-английски, отправляется на языке %s. Щелчок: следующий язык, затем Авто. Shift+щелчок: настройки.",
  ["Chat-Translator is paused: chat is not translated and messages are sent as typed. Click to turn it on again. Shift-click: settings."] = "Chat-Translator на паузе: чат не переводится, сообщения отправляются как есть. Нажмите, чтобы снова включить. Shift+щелчок: настройки.",
  ["Chat-Translator: Auto is on. Chat in other languages is translated for you. Click: pause Chat-Translator. Shift-click: settings."] = "Chat-Translator: Авто включён. Чат на других языках переводится для вас. Щелчок: поставить Chat-Translator на паузу. Shift+щелчок: настройки.",
  ["Chat-Translator: AUTO, your language is sent in English and English in %s. Click: pause Chat-Translator. Shift-click: settings."] = "Chat-Translator: AUTO, ваш язык отправляется на английском, а английский на языке %s. Щелчок: поставить Chat-Translator на паузу. Shift+щелчок: настройки.",
  ["Chat-Translator: send in English on/off"] = "Chat-Translator: отправка на английском вкл/выкл",

  -- Init
  ["Chat-Translator: your language is %s (%s). Change it with /ct lang <code>. Type /ct for help."]
    = "Chat-Translator: ваш язык - %s (%s). Изменить: /ct lang <код>. Справка: /ct",

  -- Packs
  ["Chat-Translator: the %s language pack (%s) could not be loaded: %s. Enable it in the AddOns list."]
    = "Chat-Translator: не удалось загрузить языковой пакет %s (%s): %s. Включите его в списке модификаций.",
  ["Chat-Translator: the %s language pack (%s) has no dictionary yet."]
    = "Chat-Translator: в языковом пакете %s (%s) пока нет словаря.",

  -- Options: general
  ["on"] = "вкл",
  ["off"] = "выкл",
  ["Chat-Translator: commands (%s)"] = "Chat-Translator: команды (%s)",
  ["Chat-Translator: your language is %s (%s), from the game client."] = "Chat-Translator: ваш язык - %s (%s), по языку клиента игры.",
  ["Chat-Translator: your language is %s (%s), set by hand. /ct lang auto follows the game client."]
    = "Chat-Translator: ваш язык - %s (%s), задан вручную. /ct lang auto - снова по языку клиента.",
  ["Chat-Translator: your language is now %s (%s)."] = "Chat-Translator: теперь ваш язык - %s (%s).",
  ["Chat-Translator: language packs loaded: %s; installed: %s"] = "Chat-Translator: языковые пакеты загружены: %s; установлены: %s",
  ["Chat-Translator: codes: %s"] = "Chat-Translator: коды: %s",
  ["Chat-Translator: unknown language code %s. Codes: %s"] = "Chat-Translator: неизвестный код языка %s. Коды: %s",
  ["Chat-Translator: lines under English chat are ON"] = "Chat-Translator: строки под английским чатом ВКЛ",
  ["Chat-Translator: lines under English chat are OFF"] = "Chat-Translator: строки под английским чатом ВЫКЛ",
  ["Chat-Translator: your original text is appended when it fits."] = "Chat-Translator: ваш исходный текст добавляется, когда помещается.",
  ["Chat-Translator: your original text is not appended."] = "Chat-Translator: ваш исходный текст не добавляется.",
  ["Chat-Translator: sharing the original with other Chat-Translator users is ON"] = "Chat-Translator: передача оригинала другим пользователям Chat-Translator ВКЛ",
  ["Chat-Translator: sharing the original with other Chat-Translator users is OFF"] = "Chat-Translator: передача оригинала другим пользователям Chat-Translator ВЫКЛ",
  ["Chat-Translator: chats with a line underneath:"] = "Chat-Translator: чаты со строкой перевода:",
  ["Chat-Translator: usage: /ct channels <say|yell|party|raid|instance|whisper|channel|guild|officer> on|off"]
    = "Chat-Translator: формат: /ct channels <say|yell|party|raid|instance|whisper|channel|guild|officer> on|off",
  ["Chat-Translator: %s lines are %s."] = "Chat-Translator: строки для %s - %s.",
  ["Chat-Translator: the indicator is shown."] = "Chat-Translator: индикатор показан.",
  ["Chat-Translator: the indicator is hidden."] = "Chat-Translator: индикатор скрыт.",
  ["Chat-Translator: extra lines are drawn as: %s"] = "Chat-Translator: способ вывода строки перевода: %s",
  ["Chat-Translator: defaults restored. Your language is still %s."] = "Chat-Translator: настройки сброшены. Ваш язык по-прежнему %s.",

  -- Options: /ct test
  ["Chat-Translator: usage: /ct test <text>"] = "Chat-Translator: формат: /ct test <текст>",
  ["Chat-Translator: nothing to translate in: %s"] = "Chat-Translator: нечего переводить: %s",
  ["Chat-Translator: no dictionary for %s -> %s."] = "Chat-Translator: нет словаря для %s -> %s.",
  ["Chat-Translator: %s -> %s: %s"] = "Chat-Translator: %s -> %s: %s",
  ["Chat-Translator: %d/%d words glossed."] = "Chat-Translator: переведено слов: %d/%d.",
  ["Chat-Translator: unknown: %s"] = "Chat-Translator: неизвестно: %s",

  -- Options: /ct dump
  ["Chat-Translator: dump written to SavedVariables (ChatTranslatorDB.dump)."] = "Chat-Translator: диагностика записана в SavedVariables (ChatTranslatorDB.dump).",

  -- Options: help rows
  ["Type in your language and press Enter: the chat gets the English."] = "Пишите на своём языке и нажмите Enter: в чат уйдёт английский текст.",
  ["/ct <text> - translate <text> and send it to the current chat"] = "/ct <текст> - перевести <текст> и отправить в текущий чат",
  ["/ct lang [code|auto] - show or set your language"] = "/ct lang [код|auto] - показать или задать ваш язык",
  ["/ct status - show your language, the settings and the loaded language packs"] = "/ct status - показать ваш язык, настройки и загруженные языковые пакеты",
  ["/ct out on|off|toggle - send what you type in English"] = "/ct out on|off|toggle - отправлять набранное на английском",
  ["/ct in on|off - add a line in your language under English chat"] = "/ct in on|off - строка на вашем языке под английским чатом",
  ["/ct original on|off - also append your original text when it fits"] = "/ct original on|off - добавлять ещё и ваш исходный текст, когда помещается",
  ["/ct both on|off - share the original with players who also run Chat-Translator"] = "/ct both on|off - передавать оригинал игрокам, у которых тоже есть Chat-Translator",
  ["/ct channels [name on|off] - which chats get a line underneath"] = "/ct channels [имя on|off] - в каких чатах показывать строку перевода",
  -- an English reader's languages
  ["/ct languages [code on|off] - which languages get a line in English underneath"] = "/ct languages [код on|off] - для каких языков показывать строку на английском",
  ["Chat-Translator: languages with a line in English underneath:"] = "Chat-Translator: языки со строкой на английском под сообщением:",
  ["Chat-Translator: usage: /ct languages <code> on|off, code one of: %s"] = "Chat-Translator: использование: /ct languages <code> on|off, code один из: %s",
  ["Languages with a line in English underneath"] = "Языки со строкой на английском под сообщением",
  ["/ct indicator on|off - the state indicator on the chat box"] = "/ct indicator on|off - индикатор состояния на строке ввода",
  ["/ct render line|inline - how the extra line is drawn"] = "/ct render line|inline - способ вывода строки перевода",
  ["/ct test <text> - translate without sending"] = "/ct test <текст> - перевести без отправки",
  ["/ct to <code> <text> - send English text in another language"] = "/ct to <code> <text> - отправить английский текст на другом языке",
  ["Chat-Translator: usage: /ct to <code> <text>, code one of: %s"] = "Chat-Translator: использование: /ct to <code> <text>, code один из: %s",
  ["/ct dump - write diagnostics to SavedVariables"] = "/ct dump - записать диагностику в SavedVariables",
  ["/ct reset - restore defaults (keeps your language)"] = "/ct reset - сбросить настройки (язык сохраняется)",

  -- Outgoing notices (the user's own words went out, or nothing did)
  ["Chat-Translator: the %s language pack is not loaded, so your message was sent as you typed it."]
    = "Chat-Translator: языковой пакет %s не загружен, поэтому сообщение отправлено как есть.",
  ["Chat-Translator: the %s language pack is not loaded, so nothing was sent."]
    = "Chat-Translator: языковой пакет %s не загружен, поэтому ничего не отправлено.",
  ["Chat-Translator: no word of your message is in the dictionary, so it was sent as you typed it."]
    = "Chat-Translator: ни одного слова из сообщения нет в словаре, поэтому оно отправлено как есть.",
  ["Chat-Translator: no word of your message is in the dictionary, so it was sent in Latin letters."]
    = "Chat-Translator: ни одного слова из сообщения нет в словаре, поэтому оно отправлено латиницей.",
  ["Chat-Translator: the translation failed, so your message was sent as you typed it."]
    = "Chat-Translator: перевод не удался, поэтому сообщение отправлено как есть.",

  -- Minimap button (0.2)
  ["Your language: %s"] = "Ваш язык: %s",
  ["Sending in English: ON"] = "Отправка на английском: ВКЛ",
  ["Sending in English: OFF"] = "Отправка на английском: ВЫКЛ",
  ["Drag to move, right-click to hide"] = "Перетащите, чтобы переместить; правый клик - скрыть",
  ["Chat-Translator: minimap button hidden. Type /ct minimap to bring it back."] = "Chat-Translator: кнопка у миникарты скрыта. Введите /ct minimap, чтобы вернуть её.",
  ["Chat-Translator: minimap button shown."] = "Chat-Translator: кнопка у миникарты показана.",
  ["/ct minimap - show or hide the minimap button"] = "/ct minimap - показать или скрыть кнопку у миникарты",
  ["/ct split on|off - put the rest of a long message back into the chat box"] = "/ct split on|off - возвращать остаток длинного сообщения в поле ввода чата",
  ["Chat-Translator: the rest of a long message goes back into the chat box."] = "Chat-Translator: остаток длинного сообщения возвращается в поле ввода чата.",
  ["Chat-Translator: long messages are cut to fit one chat line."] = "Chat-Translator: длинные сообщения обрезаются до одной строки чата.",


  -- Settings panel (0.3): the tiles, switches and rows; the native language names are not strings here
  ["Your language"] = "Ваш язык",
  ["Auto"] = "Авто",
  ["Send in English"] = "Отправлять на английском",
  ["Auto-translate chat"] = "Автоперевод чата",
  ["More"] = "Ещё",
  ["Share my original with other Chat-Translator users"] = "Делиться оригиналом с другими пользователями Chat-Translator",
  ["Chats with a line underneath"] = "Чаты со строкой под сообщением",
  ["Say"] = "Сказать",
  ["Yell"] = "Крикнуть",
  ["Party"] = "Группа",
  ["Raid"] = "Рейд",
  ["Instance"] = "Подземелье",
  ["Whisper"] = "Шёпот",
  ["Channels"] = "Каналы",
  ["Guild"] = "Гильдия",
  ["Officer"] = "Офицеры",
  ["Indicator on the chat box"] = "Индикатор на строке ввода",
  ["Minimap button"] = "Кнопка у миникарты",
  ["Chat-Translator is on"] = "Chat-Translator включён",
  ["Chat-Translator is off"] = "Chat-Translator выключен",
  ["Open the Chat-Translator panel"] = "Открыть панель Chat-Translator",
  ["Left-click: open the settings panel"] = "Левый клик: открыть панель настроек",
  ["Type in your language, the chat gets English. Every setting is in the Chat-Translator panel."] = "Пишите на своём языке - в чат уходит английский. Все настройки - в панели Chat-Translator.",
  ["/ct panel - open the settings panel"] = "/ct panel - открыть панель настроек",
  ["/ct on|off - turn Chat-Translator on or off"] = "/ct on|off - включить или выключить Chat-Translator",
  -- the power button in the panel header (0.3) and the line under the title while off
  ["Off"] = "Выключен",
  ["Chat-Translator is on - click to turn it off"] = "Chat-Translator включён - нажмите, чтобы выключить",
  ["Chat-Translator is off - click to turn it on"] = "Chat-Translator выключен - нажмите, чтобы включить",
})
