-- Chat-Translator - Locales/Locale.lua: the UI string table (docs/SPEC-0.1.md section 8).
-- Keys are the English strings as they appear in Core/*.lua, including "%s" and punctuation; a missing
-- translation falls back to the key itself, so English never breaks.
-- Each language pack carries the full UI translation for its language in its own Locale.lua and hands
-- it over with ChatTranslator.RegisterLocale(code, strings) when the pack loads. The few strings that
-- must work while a pack is missing (the pack-loading messages) are translated here, in the core.
local _, ns = ...

ns.locales = {}         -- code -> strings, from the packs
ns.uiLang = "en"

-- The pack-loading messages in every language (%s = language name, %s = pack folder, %s = reason),
-- and the two Outgoing notices about a pack that is not loaded (%s = language name).
ns.coreLocales = {
  de = {
    ["Chat-Translator: the %s language pack (%s) could not be loaded: %s. Enable it in the AddOns list."]
      = "Chat-Translator: Das Sprachpaket %s (%s) konnte nicht geladen werden: %s. Aktiviere es in der AddOn-Liste.",
    ["Chat-Translator: the %s language pack (%s) has no dictionary yet."]
      = "Chat-Translator: Das Sprachpaket %s (%s) enthält noch kein Wörterbuch.",
    ["Chat-Translator: the %s language pack is not loaded, so your message was sent as you typed it."]
      = "Chat-Translator: Das Sprachpaket %s ist nicht geladen, deine Nachricht wurde so gesendet, wie du sie geschrieben hast.",
    ["Chat-Translator: the %s language pack is not loaded, so nothing was sent."]
      = "Chat-Translator: Das Sprachpaket %s ist nicht geladen, es wurde nichts gesendet.",
  },
  es = {
    ["Chat-Translator: the %s language pack (%s) could not be loaded: %s. Enable it in the AddOns list."]
      = "Chat-Translator: no se pudo cargar el paquete de idioma %s (%s): %s. Actívalo en la lista de accesorios.",
    ["Chat-Translator: the %s language pack (%s) has no dictionary yet."]
      = "Chat-Translator: el paquete de idioma %s (%s) todavía no tiene diccionario.",
    ["Chat-Translator: the %s language pack is not loaded, so your message was sent as you typed it."]
      = "Chat-Translator: el paquete de idioma %s no está cargado, así que tu mensaje se envió tal como lo escribiste.",
    ["Chat-Translator: the %s language pack is not loaded, so nothing was sent."]
      = "Chat-Translator: el paquete de idioma %s no está cargado, así que no se envió nada.",
  },
  fr = {
    ["Chat-Translator: the %s language pack (%s) could not be loaded: %s. Enable it in the AddOns list."]
      = "Chat-Translator : le pack de langue %s (%s) n'a pas pu être chargé : %s. Activez-le dans la liste des AddOns.",
    ["Chat-Translator: the %s language pack (%s) has no dictionary yet."]
      = "Chat-Translator : le pack de langue %s (%s) n'a pas encore de dictionnaire.",
    ["Chat-Translator: the %s language pack is not loaded, so your message was sent as you typed it."]
      = "Chat-Translator : le pack de langue %s n'est pas chargé, votre message est donc parti tel que vous l'avez écrit.",
    ["Chat-Translator: the %s language pack is not loaded, so nothing was sent."]
      = "Chat-Translator : le pack de langue %s n'est pas chargé, rien n'a été envoyé.",
  },
  it = {
    ["Chat-Translator: the %s language pack (%s) could not be loaded: %s. Enable it in the AddOns list."]
      = "Chat-Translator: impossibile caricare il pacchetto lingua %s (%s): %s. Attivalo nell'elenco degli AddOn.",
    ["Chat-Translator: the %s language pack (%s) has no dictionary yet."]
      = "Chat-Translator: il pacchetto lingua %s (%s) non ha ancora un dizionario.",
    ["Chat-Translator: the %s language pack is not loaded, so your message was sent as you typed it."]
      = "Chat-Translator: il pacchetto lingua %s non è caricato, quindi il messaggio è stato inviato come l'hai scritto.",
    ["Chat-Translator: the %s language pack is not loaded, so nothing was sent."]
      = "Chat-Translator: il pacchetto lingua %s non è caricato, quindi non è stato inviato nulla.",
  },
  ko = {
    ["Chat-Translator: the %s language pack (%s) could not be loaded: %s. Enable it in the AddOns list."]
      = "Chat-Translator: %s 언어 팩(%s)을 불러올 수 없습니다: %s. 애드온 목록에서 활성화하세요.",
    ["Chat-Translator: the %s language pack (%s) has no dictionary yet."]
      = "Chat-Translator: %s 언어 팩(%s)에는 아직 사전이 없습니다.",
    ["Chat-Translator: the %s language pack is not loaded, so your message was sent as you typed it."]
      = "Chat-Translator: %s 언어 팩이 로드되지 않아 메시지를 입력한 그대로 보냈습니다.",
    ["Chat-Translator: the %s language pack is not loaded, so nothing was sent."]
      = "Chat-Translator: %s 언어 팩이 로드되지 않아 아무것도 보내지 않았습니다.",
  },
  pt = {
    ["Chat-Translator: the %s language pack (%s) could not be loaded: %s. Enable it in the AddOns list."]
      = "Chat-Translator: não foi possível carregar o pacote de idioma %s (%s): %s. Ative-o na lista de AddOns.",
    ["Chat-Translator: the %s language pack (%s) has no dictionary yet."]
      = "Chat-Translator: o pacote de idioma %s (%s) ainda não tem dicionário.",
    ["Chat-Translator: the %s language pack is not loaded, so your message was sent as you typed it."]
      = "Chat-Translator: o pacote de idioma %s não está carregado, então sua mensagem foi enviada como você digitou.",
    ["Chat-Translator: the %s language pack is not loaded, so nothing was sent."]
      = "Chat-Translator: o pacote de idioma %s não está carregado, então nada foi enviado.",
  },
  ru = {
    ["Chat-Translator: the %s language pack (%s) could not be loaded: %s. Enable it in the AddOns list."]
      = "Chat-Translator: не удалось загрузить языковой пакет %s (%s): %s. Включите его в списке модификаций.",
    ["Chat-Translator: the %s language pack (%s) has no dictionary yet."]
      = "Chat-Translator: в языковом пакете %s (%s) пока нет словаря.",
    ["Chat-Translator: the %s language pack is not loaded, so your message was sent as you typed it."]
      = "Chat-Translator: языковой пакет %s не загружен, поэтому сообщение отправлено как есть.",
    ["Chat-Translator: the %s language pack is not loaded, so nothing was sent."]
      = "Chat-Translator: языковой пакет %s не загружен, поэтому ничего не отправлено.",
  },
  zhCN = {
    ["Chat-Translator: the %s language pack (%s) could not be loaded: %s. Enable it in the AddOns list."]
      = "Chat-Translator：无法加载%s语言包（%s）：%s。请在插件列表中启用它。",
    ["Chat-Translator: the %s language pack (%s) has no dictionary yet."]
      = "Chat-Translator：%s语言包（%s）还没有词典。",
    ["Chat-Translator: the %s language pack is not loaded, so your message was sent as you typed it."]
      = "Chat-Translator：%s语言包未加载，消息已按原文发送。",
    ["Chat-Translator: the %s language pack is not loaded, so nothing was sent."]
      = "Chat-Translator：%s语言包未加载，未发送任何内容。",
  },
  zhTW = {
    ["Chat-Translator: the %s language pack (%s) could not be loaded: %s. Enable it in the AddOns list."]
      = "Chat-Translator：無法載入%s語言包（%s）：%s。請在插件列表中啟用它。",
    ["Chat-Translator: the %s language pack (%s) has no dictionary yet."]
      = "Chat-Translator：%s語言包（%s）還沒有詞典。",
    ["Chat-Translator: the %s language pack is not loaded, so your message was sent as you typed it."]
      = "Chat-Translator：%s語言包未載入，訊息已依原文發送。",
    ["Chat-Translator: the %s language pack is not loaded, so nothing was sent."]
      = "Chat-Translator：%s語言包未載入，未發送任何內容。",
  },
}

ns.L = setmetatable({}, {
  __index = function(_, key)
    local ui = ns.uiLang
    local t = ns.locales[ui]
    local v = t and t[key]
    if v then return v end
    t = ns.coreLocales[ui]
    return (t and t[key]) or key
  end,
})

-- The UI follows the user's language when that language has strings (its pack's Locale.lua or the
-- core table above), else English. Called by Core/Options.lua whenever the language is applied or
-- changed and by Core/Packs.lua after a pack registered its strings.
function ns.SetUILanguage(code)
  if code and (ns.locales[code] or ns.coreLocales[code]) then
    ns.uiLang = code
  else
    ns.uiLang = "en"
  end
  return ns.uiLang
end

-- Called by a language pack's Locale.lua: ChatTranslator.RegisterLocale("ru", { [english] = "..." }).
function ChatTranslator.RegisterLocale(code, strings)
  if type(code) ~= "string" or type(strings) ~= "table" then return end
  ns.locales[code] = strings
end
