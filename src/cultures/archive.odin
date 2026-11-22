package cultures

import "core:os"

ARCHIVE_NAMES :: [3]string{"data.lib", "data_m.lib", "data_v.lib"}

Archive_Error :: enum {
	None,
	Truncated,
	Unsupported_Version,
	Invalid_Directory,
	Entry_Out_Of_Bounds,
	Unreadable_File,
}

Entry :: struct {
	name:   string,
	offset: u32,
	size:   u32,
}

Archive :: struct {
	data:    []u8,
	entries: [dynamic]Entry,
}

entry_name_equal :: proc(a, b: string) -> bool {
	if len(a) != len(b) {
		return false
	}
	for i in 0 ..< len(a) {
		ca, cb := a[i], b[i]
		if ca == '\\' {
			ca = '/'
		}
		if cb == '\\' {
			cb = '/'
		}
		if ca >= 'A' && ca <= 'Z' {
			ca += 'a' - 'A'
		}
		if cb >= 'A' && cb <= 'Z' {
			cb += 'a' - 'A'
		}
		if ca != cb {
			return false
		}
	}
	return true
}

parse_archive :: proc(data: []u8, allocator := context.allocator) -> (Archive, Archive_Error) {
	archive := Archive{data = data}
	if len(data) < 8 {
		return archive, .Truncated
	}
	if read_u32(data, 0) != 1 {
		return archive, .Unsupported_Version
	}
	count := read_u32(data, 4)
	archive.entries = make([dynamic]Entry, 0, int(count), allocator)
	at: u64 = 8
	for _ in 0 ..< count {
		if at + 2 > u64(len(data)) {
			delete(archive.entries)
			return Archive{data = data}, .Invalid_Directory
		}
		name_size := int(read_u16(data, int(at)))
		entry_size := u64(2 + name_size + 8)
		if at + entry_size > u64(len(data)) {
			delete(archive.entries)
			return Archive{data = data}, .Invalid_Directory
		}
		name_at := int(at) + 2
		if name_size == 0 {
			delete(archive.entries)
			return Archive{data = data}, .Invalid_Directory
		}
		offset_at := name_at + name_size
		append(&archive.entries, Entry{
			name = string(data[name_at:offset_at]),
			offset = read_u32(data, offset_at),
			size = read_u32(data, offset_at + 4),
		})
		at += entry_size
	}
	for entry in archive.entries {
		end := u64(entry.offset) + u64(entry.size)
		if u64(entry.offset) < at || end > u64(len(data)) {
			delete(archive.entries)
			return Archive{data = data}, .Entry_Out_Of_Bounds
		}
	}
	return archive, .None
}

load_archive :: proc(path: string, allocator := context.allocator) -> (Archive, Archive_Error) {
	data, error := os.read_entire_file(path, allocator)
	if error != nil {
		return Archive{}, .Unreadable_File
	}
	archive, format_error := parse_archive(data, allocator)
	if format_error != .None {
		delete(data)
	}
	return archive, format_error
}

archive_read :: proc(archive: ^Archive, name: string) -> ([]u8, bool) {
	for entry in archive.entries {
		if entry_name_equal(entry.name, name) {
			start := int(entry.offset)
			return archive.data[start:start + int(entry.size)], true
		}
	}
	return nil, false
}

destroy_archive :: proc(archive: ^Archive) {
	delete(archive.entries)
	delete(archive.data)
	archive^ = Archive{}
}
