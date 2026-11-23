// gui_report prints the parsed GUI declaration: screens and their controls,
// style palette/remap records, layouts, fonts, and the language table path.
package main

import "core:fmt"
import "core:os"
import "core:strings"
import p "../probe"
import traditions "traditions:cultures"

main :: proc() {
	args := p.parse_args("gui_report.odin", "[screen-filter]")
	archive, ok := p.open_archive(args.game, "data.lib")
	if !ok { os.exit(1) }
	defer traditions.destroy_archive(&archive)
	gui_bytes, gui_found := traditions.archive_read(&archive, "data/gui/gui.cif")
	layout_bytes, layout_found := traditions.archive_read(&archive, "data/gui/layout.cif")
	if !gui_found || !layout_found { fmt.eprintln("missing gui.cif or layout.cif"); os.exit(1) }
	gui, error := traditions.parse_gui(gui_bytes, layout_bytes)
	if error != .None { fmt.eprintln("parse:", error); os.exit(1) }
	defer traditions.destroy_gui(&gui)

	filter := ""
	if len(args.rest) > 0 { filter = strings.to_lower(args.rest[0], context.temp_allocator) }

	for &section in gui.definition.sections {
		switch section.kind {
		case "TEXTMANAGER", "BOBMANAGER", "SOUNDSET":
			name, _ := traditions.section_name(&section)
			fmt.printfln("%s %q", section.kind, name)
			for &field in section.fields {
				fmt.printfln("   %s %v", field.key, field.args)
			}
		case "REMAPTABLESET", "PALETTESET":
			name, _ := traditions.section_name(&section)
			fmt.printfln("%s %q", section.kind, name)
			for &field in section.fields {
				if field.key == "REMAPTABLE" || field.key == "PALETTE" {
					fmt.printfln("   %s %s", field.key, field.args)
				}
			}
		case "GUI_SCREEN":
			screen_name, _ := traditions.section_name(&section)
			if filter != "" && !strings.contains(strings.to_lower(screen_name, context.temp_allocator), filter) { continue }
			fmt.printfln("SCREEN %q", screen_name)
			for &field in section.fields {
				fmt.printf("   %s", field.key)
				if text_id, has_text := traditions.gui_display_text_id(&field); has_text {
					fmt.printf(" text=%d", text_id)
				}
				if field.key == "GUI_BITMAPBUTTON" || field.key == "GUI_BITMAPBUTTON_O" {
					fmt.printf(" sprites=[")
					for i in 10 ..< min(15, len(field.args)) {
						fmt.printf("%s ", field.args[i])
					}
					fmt.printf("]")
				}
				if field.key == "GUI_PALETTEBUTTON" || field.key == "GUI_LISTBOX" {
					fmt.printf(" args=%v", field.args)
				}
				if len(field.args) > 5 {
					x, x_ok := traditions.definition_integer(field.args[2])
					y, y_ok := traditions.definition_integer(field.args[3])
					w, w_ok := traditions.definition_integer(field.args[4])
					h, h_ok := traditions.definition_integer(field.args[5])
					if x_ok && y_ok && w_ok && h_ok {
						fmt.printf(" rect=%d,%d,%d,%d", x, y, w, h)
					}
				}
				fmt.println()
			}
		}
	}
	fmt.printfln("LAYOUTS %d", len(gui.layouts))
	for &layout in gui.layouts {
		fmt.printfln("   %q font=%q parts=%v", layout.name, layout.font, gui_layout_part_summary(&layout))
	}
}

gui_layout_part_summary :: proc(layout: ^traditions.Gui_Layout) -> string {
	builder := strings.builder_make()
	defer strings.builder_destroy(&builder)
	for part, index in layout.parts {
		if part.has_sprite {
			fmt.sbprintf(&builder, "%d:%s/%d(%dx%d) ", index, part.library, part.sprite, part.width, part.height)
		}
	}
	return strings.to_string(builder)
}
