-- Chat-Translator - ChatTranslator_zhCN/Locale.lua: the simplified Chinese UI strings (docs/SPEC-0.1.md 6.4).
-- Keys are the English strings used in ChatTranslator/Core/*.lua; Tests/test_chat.py checks that every
-- key is here. Loaded with the pack, before the pack's Data files. Slash words, codes and channel names
-- stay English.
ChatTranslator.RegisterLocale("zhCN", {
  -- Outgoing / indicator
  ["Chat-Translator: sending in English is ON"] = "Chat-Translator：以英文发送 已开启",
  ["Chat-Translator: sending in English is OFF"] = "Chat-Translator：以英文发送 已关闭",
  ["Chat-Translator does not translate Battle.net whispers yet."] = "Chat-Translator 暂不翻译战网密语。",
  ["Chat-Translator: your messages are sent in English. Click to turn off."] = "Chat-Translator：你的消息以英文发送。点击关闭。",
  ["Chat-Translator: messages are sent as typed. Click to send in English."] = "Chat-Translator：消息按原文发送。点击改为英文发送。",
  ["Chat-Translator: what you type in your language is sent in English. Click: the other way round. Shift-click: settings."] = "Chat-Translator：你用自己的语言写的内容会以英文发送。点击：反方向。Shift+点击：设置。",
  ["Chat-Translator: what you type in English is sent in %s. Click: both ways, by itself. Shift-click: settings."] = "Chat-Translator：你用英文写的内容会以%s发送。点击：双向自动。Shift+点击：设置。",
  ["Chat-Translator: AUTO, your language is sent in English and English in %s. Click: your language to English. Shift-click: settings."] = "Chat-Translator：AUTO，你的语言以英文发送，英文以%s发送。点击：你的语言译成英文。Shift+点击：设置。",
  ["Chat-Translator: Auto is on. Chat in other languages is translated for you. Click: send in another language. Shift-click: settings."] = "Chat-Translator：自动已开启。其他语言的聊天会为你翻译。点击：用另一种语言发送。Shift+点击：设置。",
  ["Chat-Translator: what you type in English is sent in %s. Click: the next language, then Auto. Shift-click: settings."] = "Chat-Translator：你用英文写的内容会以%s发送。点击：下一种语言，然后自动。Shift+点击：设置。",
  ["Chat-Translator is paused: chat is not translated and messages are sent as typed. Click to turn it on again. Shift-click: settings."] = "Chat-Translator 已暂停：聊天不再翻译，消息按原文发送。点击重新开启。Shift+点击：设置。",
  ["Chat-Translator: Auto is on. Chat in other languages is translated for you. Click: pause Chat-Translator. Shift-click: settings."] = "Chat-Translator：自动已开启。其他语言的聊天会为你翻译。点击：暂停 Chat-Translator。Shift+点击：设置。",
  ["Chat-Translator: AUTO, your language is sent in English and English in %s. Click: pause Chat-Translator. Shift-click: settings."] = "Chat-Translator：AUTO，你的语言以英文发送，英文以%s发送。点击：暂停 Chat-Translator。Shift+点击：设置。",
  ["Chat-Translator: send in English on/off"] = "Chat-Translator：以英文发送 开/关",

  -- Init
  ["Chat-Translator: your language is %s (%s). Change it with /ct lang <code>. Type /ct for help."]
    = "Chat-Translator：你的语言是 %s（%s）。用 /ct lang <代码> 更改。输入 /ct 查看帮助。",

  -- Packs
  ["Chat-Translator: the %s language pack (%s) could not be loaded: %s. Enable it in the AddOns list."]
    = "Chat-Translator：无法加载%s语言包（%s）：%s。请在插件列表中启用它。",
  ["Chat-Translator: the %s language pack (%s) has no dictionary yet."]
    = "Chat-Translator：%s语言包（%s）还没有词典。",

  -- Options: general
  ["on"] = "开",
  ["off"] = "关",
  ["Chat-Translator: commands (%s)"] = "Chat-Translator：命令（%s）",
  ["Chat-Translator: your language is %s (%s), from the game client."] = "Chat-Translator：你的语言是 %s（%s），取自游戏客户端。",
  ["Chat-Translator: your language is %s (%s), set by hand. /ct lang auto follows the game client."]
    = "Chat-Translator：你的语言是 %s（%s），为手动设置。/ct lang auto 恢复跟随游戏客户端。",
  ["Chat-Translator: your language is now %s (%s)."] = "Chat-Translator：你的语言现在是 %s（%s）。",
  ["Chat-Translator: language packs loaded: %s; installed: %s"] = "Chat-Translator：已加载的语言包：%s；已安装：%s",
  ["Chat-Translator: codes: %s"] = "Chat-Translator：代码：%s",
  ["Chat-Translator: unknown language code %s. Codes: %s"] = "Chat-Translator：未知的语言代码 %s。可用代码：%s",
  ["Chat-Translator: lines under English chat are ON"] = "Chat-Translator：英文聊天下方的翻译行 已开启",
  ["Chat-Translator: lines under English chat are OFF"] = "Chat-Translator：英文聊天下方的翻译行 已关闭",
  ["Chat-Translator: your original text is appended when it fits."] = "Chat-Translator：放得下时会附上你的原文。",
  ["Chat-Translator: your original text is not appended."] = "Chat-Translator：不附上你的原文。",
  ["Chat-Translator: sharing the original with other Chat-Translator users is ON"] = "Chat-Translator：与其他 Chat-Translator 用户共享原文 已开启",
  ["Chat-Translator: sharing the original with other Chat-Translator users is OFF"] = "Chat-Translator：与其他 Chat-Translator 用户共享原文 已关闭",
  ["Chat-Translator: chats with a line underneath:"] = "Chat-Translator：显示翻译行的聊天：",
  ["Chat-Translator: usage: /ct channels <say|yell|party|raid|instance|whisper|channel|guild|officer> on|off"]
    = "Chat-Translator：用法：/ct channels <say|yell|party|raid|instance|whisper|channel|guild|officer> on|off",
  ["Chat-Translator: %s lines are %s."] = "Chat-Translator：%s 的翻译行：%s。",
  ["Chat-Translator: the indicator is shown."] = "Chat-Translator：指示器已显示。",
  ["Chat-Translator: the indicator is hidden."] = "Chat-Translator：指示器已隐藏。",
  ["Chat-Translator: extra lines are drawn as: %s"] = "Chat-Translator：翻译行的显示方式：%s",
  ["Chat-Translator: defaults restored. Your language is still %s."] = "Chat-Translator：已恢复默认设置。你的语言仍是 %s。",

  -- Options: /ct test
  ["Chat-Translator: usage: /ct test <text>"] = "Chat-Translator：用法：/ct test <文字>",
  ["Chat-Translator: nothing to translate in: %s"] = "Chat-Translator：没有可翻译的内容：%s",
  ["Chat-Translator: no dictionary for %s -> %s."] = "Chat-Translator：没有 %s -> %s 的词典。",
  ["Chat-Translator: %s -> %s: %s"] = "Chat-Translator：%s -> %s：%s",
  ["Chat-Translator: %d/%d words glossed."] = "Chat-Translator：已翻译 %d/%d 个词。",
  ["Chat-Translator: unknown: %s"] = "Chat-Translator：未识别：%s",

  -- Options: /ct dump
  ["Chat-Translator: dump written to SavedVariables (ChatTranslatorDB.dump)."] = "Chat-Translator：诊断信息已写入 SavedVariables（ChatTranslatorDB.dump）。",

  -- Options: help rows
  ["Type in your language and press Enter: the chat gets the English."] = "用你的语言输入并按回车：聊天频道收到的是英文。",
  ["/ct <text> - translate <text> and send it to the current chat"] = "/ct <文字> - 翻译<文字>并发送到当前聊天",
  ["/ct lang [code|auto] - show or set your language"] = "/ct lang [代码|auto] - 查看或设置你的语言",
  ["/ct status - show your language, the settings and the loaded language packs"] = "/ct status - 显示你的语言、设置和已加载的语言包",
  ["/ct out on|off|toggle - send what you type in English"] = "/ct out on|off|toggle - 把你输入的内容以英文发送",
  ["/ct in on|off - add a line in your language under English chat"] = "/ct in on|off - 在英文聊天下方加一行你的语言",
  ["/ct original on|off - also append your original text when it fits"] = "/ct original on|off - 放得下时也附上你的原文",
  ["/ct both on|off - share the original with players who also run Chat-Translator"] = "/ct both on|off - 与同样使用 Chat-Translator 的玩家共享原文",
  ["/ct channels [name on|off] - which chats get a line underneath"] = "/ct channels [名称 on|off] - 哪些聊天显示翻译行",
  -- an English reader's languages
  ["/ct languages [code on|off] - which languages get a line in English underneath"] = "/ct languages [代码 on|off] - 哪些语言下方显示英文翻译行",
  ["Chat-Translator: languages with a line in English underneath:"] = "Chat-Translator：下方显示英文翻译行的语言：",
  ["Chat-Translator: usage: /ct languages <code> on|off, code one of: %s"] = "Chat-Translator：用法：/ct languages <code> on|off，code 可选：%s",
  ["Languages with a line in English underneath"] = "下方显示英文译文的语言",
  ["/ct indicator on|off - the state indicator on the chat box"] = "/ct indicator on|off - 输入框上的状态指示器",
  ["/ct render line|inline - how the extra line is drawn"] = "/ct render line|inline - 翻译行的显示方式",
  ["/ct test <text> - translate without sending"] = "/ct test <文字> - 只翻译不发送",
  ["/ct to <code> <text> - send English text in another language"] = "/ct to <code> <text> - 把英文用另一种语言发送",
  ["Chat-Translator: usage: /ct to <code> <text>, code one of: %s"] = "Chat-Translator：用法：/ct to <code> <text>，code 可选：%s",
  ["/ct dump - write diagnostics to SavedVariables"] = "/ct dump - 把诊断信息写入 SavedVariables",
  ["/ct reset - restore defaults (keeps your language)"] = "/ct reset - 恢复默认设置（保留你的语言）",

  -- Outgoing notices (the user's own words went out, or nothing did)
  ["Chat-Translator: the %s language pack is not loaded, so your message was sent as you typed it."]
    = "Chat-Translator：%s语言包未加载，消息已按原文发送。",
  ["Chat-Translator: the %s language pack is not loaded, so nothing was sent."]
    = "Chat-Translator：%s语言包未加载，未发送任何内容。",
  ["Chat-Translator: no word of your message is in the dictionary, so it was sent as you typed it."]
    = "Chat-Translator：消息中没有一个词在词典里，已按原文发送。",
  ["Chat-Translator: no word of your message is in the dictionary, so it was sent in Latin letters."]
    = "Chat-Translator：消息中没有一个词在词典里，已转成拉丁字母发送。",
  ["Chat-Translator: the translation failed, so your message was sent as you typed it."]
    = "Chat-Translator：翻译失败，消息已按原文发送。",

  -- Minimap button (0.2)
  ["Your language: %s"] = "你的语言：%s",
  ["Sending in English: ON"] = "用英语发送：开",
  ["Sending in English: OFF"] = "用英语发送：关",
  ["Drag to move, right-click to hide"] = "拖动可移动，右键可隐藏",
  ["Chat-Translator: minimap button hidden. Type /ct minimap to bring it back."] = "Chat-Translator：小地图按钮已隐藏。输入 /ct minimap 可重新显示。",
  ["Chat-Translator: minimap button shown."] = "Chat-Translator：小地图按钮已显示。",
  ["/ct minimap - show or hide the minimap button"] = "/ct minimap - 显示或隐藏小地图按钮",
  ["/ct split on|off - put the rest of a long message back into the chat box"] = "/ct split on|off - 把长消息剩下的部分放回聊天输入框",
  ["Chat-Translator: the rest of a long message goes back into the chat box."] = "Chat-Translator：长消息剩下的部分会放回聊天输入框。",
  ["Chat-Translator: long messages are cut to fit one chat line."] = "Chat-Translator：长消息会被截断成一行聊天。",


  -- Settings panel (0.3): the tiles, switches and rows; the native language names are not strings here
  ["Your language"] = "你的语言",
  ["Auto"] = "自动",
  ["Send in English"] = "用英语发送",
  ["Auto-translate chat"] = "聊天自动翻译",
  ["More"] = "更多",
  ["Share my original with other Chat-Translator users"] = "与其他 Chat-Translator 用户共享我的原文",
  ["Chats with a line underneath"] = "显示译文行的频道",
  ["Say"] = "说",
  ["Yell"] = "大喊",
  ["Party"] = "小队",
  ["Raid"] = "团队",
  ["Instance"] = "副本",
  ["Whisper"] = "密语",
  ["Channels"] = "频道",
  ["Guild"] = "公会",
  ["Officer"] = "官员",
  ["Indicator on the chat box"] = "聊天框上的指示器",
  ["Minimap button"] = "小地图按钮",
  ["Chat-Translator is on"] = "Chat-Translator 已开启",
  ["Chat-Translator is off"] = "Chat-Translator 已关闭",
  ["Open the Chat-Translator panel"] = "打开 Chat-Translator 面板",
  ["Left-click: open the settings panel"] = "左键：打开设置面板",
  ["Type in your language, the chat gets English. Every setting is in the Chat-Translator panel."] = "用你的语言输入，聊天里发出的是英语。所有设置都在 Chat-Translator 面板中。",
  ["/ct panel - open the settings panel"] = "/ct panel - 打开设置面板",
  ["/ct on|off - turn Chat-Translator on or off"] = "/ct on|off - 开启或关闭 Chat-Translator",
  -- the power button in the panel header (0.3) and the line under the title while off
  ["Off"] = "已关闭",
  ["Chat-Translator is on - click to turn it off"] = "Chat-Translator 已开启 - 点击关闭",
  ["Chat-Translator is off - click to turn it on"] = "Chat-Translator 已关闭 - 点击开启",
})
