-- El actualizador de la version instalada ejecuta este archivo antes de que los
-- modulos de la version nueva esten en su ruta: sin el respaldo, no podria leer
-- la version y rechazaria la actualizacion.
local ok, translate = pcall(require, "ai_lookup_i18n")
local _ = ok and translate or function(text) return text end

return {
    fullname = "AI Lookup",
    description = _("Uses AI to explain the meaning and context of a selected word or phrase."),
    version = "0.7.1",
}
