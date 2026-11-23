package cultures

import "core:testing"

make_language_table_fixture :: proc(entries: []string) -> [dynamic]u8 {
	plain_text: [dynamic]u8
	plain_index: [dynamic]u8
	defer delete(plain_text)
	defer delete(plain_index)
	for entry in entries {
		append_u32(&plain_index, u32(len(plain_text)))
		for i in 0 ..< len(entry) { append(&plain_text, entry[i]) }
		append(&plain_text, 0)
	}
	encrypted_index := encrypt_cif_test_block(plain_index[:], context.temp_allocator)
	encrypted_text := encrypt_cif_test_block(plain_text[:], context.temp_allocator)

	buffer: [dynamic]u8
	append_u16(&buffer, 65)
	append_u16(&buffer, 1)
	append_u32(&buffer, u32(len(entries)))
	append_u32(&buffer, u32(len(entries)))
	append_u32(&buffer, 10)
	append_u32(&buffer, u32(len(plain_index)))
	append(&buffer, ..encrypted_index)
	append_u16(&buffer, 1)
	append_u32(&buffer, 10)
	append_u32(&buffer, u32(len(plain_text)))
	append(&buffer, ..encrypted_text)
	return buffer
}

@(test)
language_table_reads_exact_original_byte_strings :: proc(t: ^testing.T) {
	encoded := []u8{0xfc}
	entries := []string{"English", "Main menu", string(encoded)}
	data := make_language_table_fixture(entries)
	defer delete(data)
	table, error := parse_language_table(data[:])
	defer destroy_language_table(&table)
	testing.expect_value(t, error, Language_Table_Error.None)
	testing.expect_value(t, len(table.entries), 3)
	if len(table.entries) == 3 {
		testing.expect_value(t, table.entries[0], "English")
		testing.expect_value(t, table.entries[1], "Main menu")
		testing.expect_value(t, len(table.entries[2]), 1)
		testing.expect_value(t, table.text[len(table.text) - 2], u8(0xfc))
	}
	text, found := language_table_entry(&table, 1)
	testing.expect(t, found)
	testing.expect_value(t, text, "Main menu")
	_, found = language_table_entry(&table, 3)
	testing.expect(t, !found)
	_, found = language_table_entry(&table, -1)
	testing.expect(t, !found)
}

@(test)
language_table_rejects_gaps_trailing_bytes_and_missing_terminators :: proc(t: ^testing.T) {
	entries := []string{"One", "Two"}
	data := make_language_table_fixture(entries)
	defer delete(data)
	plain_index := []u8{0, 0, 0, 0, 5, 0, 0, 0}
	encrypted_index := encrypt_cif_test_block(plain_index, context.temp_allocator)
	copy(data[20:28], encrypted_index)
	table, error := parse_language_table(data[:])
	testing.expect_value(t, error, Language_Table_Error.Invalid_Index)
	destroy_language_table(&table)

	with_trailer := make_language_table_fixture(entries)
	append(&with_trailer, 0)
	table, error = parse_language_table(with_trailer[:])
	delete(with_trailer)
	testing.expect_value(t, error, Language_Table_Error.Invalid_Text_Block)
	destroy_language_table(&table)

	unterminated := make_language_table_fixture(entries)
	// The last text byte is independently encrypted; encode a nonzero value.
	replacement := encrypt_cif_test_block([]u8{'X'}, context.temp_allocator)
	unterminated[len(unterminated) - 1] = replacement[0]
	table, error = parse_language_table(unterminated[:])
	delete(unterminated)
	testing.expect_value(t, error, Language_Table_Error.Invalid_String)
	destroy_language_table(&table)
}
