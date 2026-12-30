--!strict
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Shared = ReplicatedStorage:WaitForChild("Shared")
local LocaleRegistry = require(Shared:WaitForChild("Config"):WaitForChild("LocaleRegistry"))
local Localization = {}
export type LangCode = LocaleRegistry.LangCode
function Localization.getLang(): LangCode return LocaleRegistry.GetLanguage() end
function Localization.setLang(lang: LangCode) LocaleRegistry.SetLanguage(lang) end
function Localization.toggleLang(): LangCode return LocaleRegistry.ToggleLanguage() end
function Localization.onChanged(id: string, cb: (LangCode) -> ()): () -> () return LocaleRegistry.OnLanguageChanged(id, cb) end
function Localization.pick(ru: string?, en: string?, lang: LangCode?): string return LocaleRegistry.Pick(ru, en, lang) end
function Localization.t(key: string, params: { [string]: any }?, lang: LangCode?): string return LocaleRegistry.Format(key, params, lang) end
return Localization