package cultures

import "core:testing"

append_u16 :: proc(buffer: ^[dynamic]u8, value: u16) {
	append(buffer, u8(value), u8(value >> 8))
}

append_u32 :: proc(buffer: ^[dynamic]u8, value: u32) {
	append(buffer, u8(value), u8(value >> 8), u8(value >> 16), u8(value >> 24))
}

encrypt_cif_test_block :: proc(plain: []u8, allocator := context.allocator) -> []u8 {
	encrypted := make([]u8, len(plain), allocator)
	key: u8 = 71
	step: u8 = 126
	for value, i in plain {
		encrypted[i] = (value ~ key) + 1
		key += step
		step += 33
	}
	return encrypted
}

valid_cif_fixture :: proc() -> [dynamic]u8 {
	plain_text := []u8{1, 'M', 'a', 'i', 'n', 0, 2, 'N', 'a', 'm', 'e', 0}
	encrypted_text := encrypt_cif_test_block(plain_text, context.temp_allocator)
	plain_index := []u8{0, 0, 0, 0, 6, 0, 0, 0}
	encrypted_index := encrypt_cif_test_block(plain_index, context.temp_allocator)

	buffer: [dynamic]u8
	append_u16(&buffer, 65)
	append_u16(&buffer, 1)
	append_u32(&buffer, 2)
	append_u32(&buffer, 2)
	append_u32(&buffer, 10)
	append_u32(&buffer, 8)
	append(&buffer, ..encrypted_index)
	append_u16(&buffer, 1)
	append_u32(&buffer, 10)
	append_u32(&buffer, 12)
	append(&buffer, ..encrypted_text)
	return buffer
}

@(test)
cif_decryption_has_an_independent_known_vector :: proc(t: ^testing.T) {
	output: [2]u8
	decrypt_cif_block([]u8{7, 136}, output[:])
	testing.expect_value(t, string(output[:]), "AB")
}

@(test)
cif_reads_ordered_section_and_field_lines :: proc(t: ^testing.T) {
	data := valid_cif_fixture()
	defer delete(data)
	cif, error := parse_cif(data[:])
	defer destroy_cif(&cif)
	testing.expect_value(t, error, Cif_Error.None)
	testing.expect_value(t, len(cif.lines), 2)
	if len(cif.lines) == 2 {
		testing.expect_value(t, cif.lines[0].kind, u8(1))
		testing.expect_value(t, cif.lines[0].text, "Main")
		testing.expect_value(t, cif.lines[1].kind, u8(2))
		testing.expect_value(t, cif.lines[1].text, "Name")
	}
}

@(test)
cif_rejects_trailing_bytes_and_invalid_line_kinds :: proc(t: ^testing.T) {
	data := valid_cif_fixture()
	cif, error := parse_cif(data[:len(data) - 1])
	testing.expect_value(t, error, Cif_Error.Invalid_Text_Block)

	data[38] = 69 // encrypted kind 3 at the start of an independently seeded block
	cif, error = parse_cif(data[:])
	testing.expect_value(t, error, Cif_Error.Invalid_Line)
	delete(data)

	with_trailer := valid_cif_fixture()
	append(&with_trailer, u8(0))
	cif, error = parse_cif(with_trailer[:])
	delete(with_trailer)
	testing.expect_value(t, error, Cif_Error.Invalid_Text_Block)
}

@(test)
cif_rejects_duplicate_line_offsets :: proc(t: ^testing.T) {
	data := valid_cif_fixture()
	defer delete(data)
	plain_index := []u8{0, 0, 0, 0, 0, 0, 0, 0}
	encrypted_index := encrypt_cif_test_block(plain_index, context.temp_allocator)
	copy(data[20:28], encrypted_index)
	cif, error := parse_cif(data[:])
	testing.expect_value(t, error, Cif_Error.Invalid_Index)
}
