extends SceneTree


func _initialize() -> void:
	for type in ClassDB.get_class_list():
		if "StateManager" in type or "RapierPhysicsServer2D" == type:
			print("PHYSICS_CLASS ", type)
			if type == "StateManager2D":
				print("PROPERTIES ", JSON.stringify(ClassDB.class_get_property_list(type, true)))
			for method in ClassDB.class_get_method_list(type, true):
				if "state" in method.name or "binary" in method.name or "space_" in method.name or "cache" in method.name:
					print(JSON.stringify(method))
	quit()
