extends RefCounted

const MODELS := {
	"male": "res://assets/penaud_player.glb",
	"female": "res://assets/womens_winger.glb",
}

var settings_path := "user://player_appearance.cfg"

func selected() -> String:
	var config := ConfigFile.new()
	if config.load(settings_path) == OK:
		var choice = config.get_value("player", "model", "male")
		if choice is String and MODELS.has(choice): return choice
	return "male"

func scene_path() -> String:
	return MODELS[selected()]

func save(choice: String) -> Error:
	if not MODELS.has(choice): return ERR_INVALID_PARAMETER
	var config := ConfigFile.new()
	config.set_value("player", "model", choice)
	return config.save(settings_path)
