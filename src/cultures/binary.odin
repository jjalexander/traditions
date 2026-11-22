package cultures

// All integers in the inspected Cultures containers are little-endian.
read_u16 :: proc(data: []u8, at: int) -> u16 {
	return u16(data[at]) | u16(data[at + 1]) << 8
}

read_u32 :: proc(data: []u8, at: int) -> u32 {
	return u32(data[at]) |
		u32(data[at + 1]) << 8 |
		u32(data[at + 2]) << 16 |
		u32(data[at + 3]) << 24
}
