std = "luajit"
unused_args = false
self = false
max_line_length = 120

read_globals = { "G_reader_settings", "G_defaults" }
ignore = { "4../__" }
exclude_files = { "spec/.tmp/", ".dev-home/" }

files["spec/"] = {
    std = "+busted",
    globals = { "G_reader_settings", "G_defaults", "io", "os" },
}
