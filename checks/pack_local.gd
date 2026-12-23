extends SceneTree
# Mount only imported model data. Godot does not need the user's original
# archives, Blender files or Python tools at runtime.
func _init():
	var root_dir=ProjectSettings.globalize_path("res://../")
	var pack=PCKPacker.new()
	var settings=ConfigFile.new()
	var models=0
	var imports=0
	if pack.pck_start(root_dir.path_join("本机角色.pck"))!=OK:
		quit(1)
		return
	for filename in DirAccess.get_files_at("res://avatars"):
		if filename.begins_with("girl") or not (filename.ends_with(".glb.import") or filename.ends_with(".png.import") or filename.ends_with(".jpg.import") or filename.ends_with(".webp.import")):continue
		var meta="res://avatars/"+filename
		if settings.load(meta)!=OK:
			quit(2)
			return
		var paths=settings.get_value("deps","dest_files",[])
		if filename.ends_with(".glb.import"):
			models+=1
			print("PACK ",filename)
		for p in Array(paths)+[meta]:
			if pack.add_file(p,ProjectSettings.globalize_path(p))!=OK:
				printerr("Could not pack ",p)
				quit(3)
				return
			imports+=1
	if pack.flush()!=OK:
		quit(4)
		return
	print("LOCAL_PACK ",models," models / ",imports," resources")
	quit(0 if models==10 else 5)
