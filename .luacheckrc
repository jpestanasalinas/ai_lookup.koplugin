std = "luajit"
-- Global que define KOReader.
read_globals = { "G_reader_settings" }

-- Los metodos se llaman con ":" aunque no usen self.
self = false
-- Hay textos traducibles que no conviene partir.
max_line_length = false
-- Un nombre que empieza por "_" marca un valor que no se usa.
ignore = { "21./_.*" }

-- Funciones que define spec/run.lua.
files["spec"] = { globals = { "describe", "it", "assert_equal" } }
