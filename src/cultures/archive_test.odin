package cultures

import "core:fmt"
import "core:os"
import "core:testing"

valid_archive_fixture :: proc() -> [26]u8 {
	return [26]u8{
		1, 0, 0, 0, // version
		1, 0, 0, 0, // entry count
		5, 0, 'a', '.', 't', 'x', 't',
		23, 0, 0, 0, // payload immediately follows the directory
		3, 0, 0, 0,
		'a', 'b', 'c',
	}
}

@(test)
archive_reads_entry_and_normalizes_lookup :: proc(t: ^testing.T) {
	data := valid_archive_fixture()
	archive, error := parse_archive(data[:])
	defer delete(archive.entries)
	testing.expect_value(t, error, Archive_Error.None)
	testing.expect_value(t, len(archive.entries), 1)
	contents, found := archive_read(&archive, "A.TXT")
	testing.expect(t, found)
	testing.expect_value(t, string(contents), "abc")
	contents, found = archive_read(&archive, "a.txt")
	testing.expect(t, found)
	testing.expect_value(t, string(contents), "abc")
	_, found = archive_read(&archive, "missing.txt")
	testing.expect(t, !found)
}

@(test)
archive_rejects_bad_version_truncation_and_payload_overlap :: proc(t: ^testing.T) {
	data := valid_archive_fixture()
	bad_version := valid_archive_fixture()
	bad_version[0] = 2
	archive, error := parse_archive(bad_version[:])
	testing.expect_value(t, error, Archive_Error.Unsupported_Version)

	archive, error = parse_archive(data[:7])
	testing.expect_value(t, error, Archive_Error.Truncated)

	overlapping := valid_archive_fixture()
	overlapping[15] = 22
	archive, error = parse_archive(overlapping[:])
	delete(archive.entries)
	testing.expect_value(t, error, Archive_Error.Entry_Out_Of_Bounds)

	truncated_payload := valid_archive_fixture()
	archive, error = parse_archive(truncated_payload[:][:25])
	delete(archive.entries)
	testing.expect_value(t, error, Archive_Error.Entry_Out_Of_Bounds)
}

@(test)
archive_directory_cannot_run_into_payload :: proc(t: ^testing.T) {
	data := valid_archive_fixture()
	archive, error := parse_archive(data[:12])
	testing.expect_value(t, error, Archive_Error.Invalid_Directory)
}

@(test)
installation_requires_an_explicit_real_directory :: proc(t: ^testing.T) {
	installation, error := validate_installation("")
	testing.expect_value(t, error, Installation_Error.Empty_Root)

	installation, error = validate_installation("path/that/does/not/exist/cultures")
	testing.expect_value(t, error, Installation_Error.Not_A_Directory)
}

@(test)
installation_validates_all_archives_without_original_files :: proc(t: ^testing.T) {
	root := "test-tmp/cultures-installation"
	os.remove_all(root)
	defer os.remove_all(root)
	data_directory := fmt.tprintf("%s/data_l", root)
	testing.expect(t, os.make_directory_all(data_directory) == nil)
	data := valid_archive_fixture()
	for name in ARCHIVE_NAMES {
		path := fmt.tprintf("%s/%s", data_directory, name)
		testing.expect(t, os.write_entire_file(path, data[:]) == nil)
	}
	installation, error := validate_installation(root)
	defer destroy_installation(&installation)
	testing.expect_value(t, error, Installation_Error.None)
	for path in installation.archive_paths {
		testing.expect(t, os.is_file(path))
	}

	os.remove(fmt.tprintf("%s/data_v.lib", data_directory))
	missing, missing_error := validate_installation(root)
	defer destroy_installation(&missing)
	testing.expect_value(t, missing_error, Installation_Error.Missing_Archive)
}
