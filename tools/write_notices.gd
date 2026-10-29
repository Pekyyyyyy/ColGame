extends SceneTree

func _initialize() -> void:
	var file := FileAccess.open("res://build/GODOT_COPYRIGHT.txt", FileAccess.WRITE)
	file.store_string(Engine.get_license_text() + "\n\n")
	file.store_string(JSON.stringify(Engine.get_copyright_info(), "\t") + "\n\n")
	var licenses := Engine.get_license_info()
	for title in licenses:
		file.store_string(title + "\n" + licenses[title] + "\n\n")
	file.close()
	quit()
