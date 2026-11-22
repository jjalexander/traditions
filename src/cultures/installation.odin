package cultures

import "core:fmt"
import "core:os"
import "core:path/filepath"

Installation_Error :: enum {
	None,
	Empty_Root,
	Not_A_Directory,
	Missing_Data_Directory,
	Missing_Archive,
	Out_Of_Memory,
}

Installation :: struct {
	root:          string,
	archive_paths: [3]string,
}

validate_installation :: proc(root: string, allocator := context.allocator) -> (Installation, Installation_Error) {
	installation := Installation{}
	if root == "" {
		return installation, .Empty_Root
	}
	cleaned, allocation_error := filepath.clean(root, allocator)
	if allocation_error != nil {
		return installation, .Out_Of_Memory
	}
	installation.root = cleaned
	if !os.is_directory(installation.root) {
		destroy_installation(&installation)
		return Installation{}, .Not_A_Directory
	}
	data_directory := fmt.tprintf("%s/data_l", installation.root)
	if !os.is_directory(data_directory) {
		destroy_installation(&installation)
		return Installation{}, .Missing_Data_Directory
	}
	for name, i in ARCHIVE_NAMES {
		installation.archive_paths[i] = fmt.aprintf("%s/%s", data_directory, name, allocator = allocator)
		if !os.is_file(installation.archive_paths[i]) {
			destroy_installation(&installation)
			return Installation{}, .Missing_Archive
		}
	}
	return installation, .None
}

installation_error_message :: proc(error: Installation_Error) -> string {
	switch error {
	case .None:
		return "no error"
	case .Empty_Root:
		return "No Cultures installation was specified. Use --game PATH."
	case .Not_A_Directory:
		return "The supplied Cultures path is not a directory."
	case .Missing_Data_Directory:
		return "The installation is missing its data_l directory."
	case .Missing_Archive:
		return "The installation must contain data.lib, data_m.lib, and data_v.lib in data_l."
	case .Out_Of_Memory:
		return "Could not allocate the installation description."
	}
	return "Unknown installation error."
}

destroy_installation :: proc(installation: ^Installation) {
	for path in installation.archive_paths {
		if path != "" {
			delete(path)
		}
	}
	if installation.root != "" {
		delete(installation.root)
	}
	installation^ = Installation{}
}
