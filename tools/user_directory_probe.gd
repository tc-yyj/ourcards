extends SceneTree

func _initialize() -> void:
	var path := OS.get_user_data_dir()
	var expected := str(ProjectSettings.get_setting("application/config/custom_user_dir_name", ""))
	var isolated := bool(ProjectSettings.get_setting("application/config/use_custom_user_dir", false)) and expected.begins_with("OurCards_") and not expected == "OurCards" and path.replace("\\", "/").ends_with("/" + expected)
	print(JSON.stringify({"user_data_dir":path,"expected_namespace":expected,"isolated":isolated}))
	quit(0 if isolated else 1)
