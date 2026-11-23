package cultures

import "core:testing"

@(test)
corpus_extensions_group_unexamined_entries_case_insensitively :: proc(t: ^testing.T) {
	testing.expect_value(t, corpus_extension("data/sound/horn.MP3"), ".mp3")
	testing.expect_value(t, corpus_extension("data_m/c1_01.map"), ".map")
	testing.expect_value(t, corpus_extension("system/readme.txt"), ".txt")
	testing.expect_value(t, corpus_extension("data/gui/.hidden"), ".hidden")
	testing.expect_value(t, corpus_extension("no_extension"), "(no extension)")
	// A dot inside a directory name is not an extension.
	testing.expect_value(t, corpus_extension("dir.v1/file"), "(no extension)")
}
