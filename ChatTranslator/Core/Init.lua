-- Chat-Translator - Core/Init.lua: the only file that registers ADDON_LOADED / PLAYER_LOGIN and the only
-- one that calls the modules' OnLogin() functions (docs/SPEC.md 7.7, docs/SPEC-0.1.md 7.4).
local ADDON, ns = ...
local L = ns.L
local CT = ChatTranslator

-- Key binding names (Bindings.xml). Set at file load so the Key Bindings UI can read them; refreshed
-- on login once the user's language (and its pack's strings) is known.
local function SetBindingNames()
  BINDING_HEADER_CHATTRANSLATOR = "Chat-Translator"
  BINDING_NAME_CHATTRANSLATOR_TOGGLE_OUT = L["Chat-Translator: send in English on/off"]
  BINDING_NAME_CHATTRANSLATOR_PANEL = L["Open the Chat-Translator panel"]
end
SetBindingNames()

-- Every login while the language comes from the client (Forever's beta forgets SavedVariables, so a
-- "first run only" flag would not survive anyway): one line, in the user's language when its pack
-- has loaded.
local function LoginMessage()
  local db = ChatTranslatorDB
  if db.langSet then return end
  local lang = db.lang
  local name = CT.LangName and CT.LangName(lang) or lang
  CT.Print(string.format(
    L["Chat-Translator: your language is %s (%s). Change it with /ct lang <code>. Type /ct for help."], lang, name))
end

local function OnLogin()
  CT.playerGUID = UnitGUID and UnitGUID("player") or nil
  CT.Options.OnLogin()
  CT.Packs.OnLogin()                -- the user's own pack (LoadOnDemand), before anything prints
  ns.SetUILanguage(ChatTranslatorDB.lang)
  SetBindingNames()
  CT.Incoming.OnLogin()
  CT.Outgoing.OnLogin()
  CT.Indicator.OnLogin()
  pcall(CT.Minimap.OnLogin)       -- a broken minimap button must never take the addon down
  pcall(CT.Panel.OnLogin)         -- the Settings > AddOns entry; the panel itself is built on first use
  CT.Both.OnLogin()
  if CT.History and CT.History.OnLogin then CT.History.OnLogin() end
  LoginMessage()
  CT.loggedIn = true
end

local frame = CreateFrame("Frame", "ChatTranslatorInitFrame")
frame:RegisterEvent("ADDON_LOADED")
frame:RegisterEvent("PLAYER_LOGIN")
frame:SetScript("OnEvent", function(self, event, arg1)
  if event == "ADDON_LOADED" then
    if arg1 == ADDON then
      CT.Options.ApplyDefaults()
      -- Hook ElvUI history ASAP (before PLAYER_LOGIN DisplayChatHistory if possible).
      if CT.History and CT.History.OnAddonLoaded then CT.History.OnAddonLoaded(arg1) end
    elseif arg1 == "ElvUI" then
      if CT.History and CT.History.OnAddonLoaded then CT.History.OnAddonLoaded(arg1) end
    end
  elseif event == "PLAYER_LOGIN" then
    if type(ChatTranslatorDB) ~= "table" then CT.Options.ApplyDefaults() end
    OnLogin()
  end
end)
CT.initFrame = frame
