package main

import "core:fmt"
import "core:os"
import "traditions:cultures"

has_cif_extension :: proc(name: string) -> bool {
	if len(name) < 4 {
		return false
	}
	extension := name[len(name) - 4:]
	return (extension[0] == '.' &&
		(extension[1] == 'c' || extension[1] == 'C') &&
		(extension[2] == 'i' || extension[2] == 'I') &&
		(extension[3] == 'f' || extension[3] == 'F'))
}

main :: proc() {
	check := len(os.args) == 4 && os.args[3] == "--check"
	if (len(os.args) != 3 && !check) || os.args[1] != "--game" {
		fmt.eprintln("Cultures (2000) is required to run this engine.")
		fmt.eprintln("Usage: traditions --game PATH_TO_ORIGINAL_INSTALLATION [--check]")
		os.exit(2)
	}

	installation, installation_error := cultures.validate_installation(os.args[2])
	if installation_error != .None {
		fmt.eprintfln("%s", cultures.installation_error_message(installation_error))
		fmt.eprintfln("Supplied path: %s", os.args[2])
		os.exit(1)
	}
	defer cultures.destroy_installation(&installation)

	// Open every required archive now so missing/corrupt data is diagnosed before play.
	cif_files := 0
	cif_lines := 0
	for path in installation.archive_paths {
		archive, archive_error := cultures.load_archive(path)
		if archive_error != .None {
			fmt.eprintfln("Could not read a valid Cultures archive: %s (%v)", path, archive_error)
			os.exit(1)
		}
		fmt.printfln("Loaded %s: %d entries", path, len(archive.entries))
		if check {
			for entry in archive.entries {
				if !has_cif_extension(entry.name) {
					continue
				}
				contents, found := cultures.archive_read(&archive, entry.name)
				if !found {
					fmt.eprintfln("Archive lookup failed: %s", entry.name)
					os.exit(1)
				}
				cif, cif_error := cultures.parse_cif(contents)
				if cif_error != .None {
					fmt.eprintfln("Invalid CIF %s: %v", entry.name, cif_error)
					os.exit(1)
				}
				cif_files += 1
				cif_lines += len(cif.lines)
				cultures.destroy_cif(&cif)
			}
		}
		cultures.destroy_archive(&archive)
	}
	fmt.printfln("Validated Cultures installation: %s", installation.root)
	if check {
		fmt.printfln("CIF corpus check: %d files, %d lines", cif_files, cif_lines)
	}
}
