extends Node3D
## KayKit のキャラクターを読み込み、色を変え、不要な装備を隠して、アニメを流すための入れ物。

var model: Node3D
var anim: AnimationPlayer
var skel: Skeleton3D
var _head: BoneAttachment3D


func setup(file: String, tint: Color, keep: Array = [], scale_by := 1.0) -> void:
	setup_file("res://assets/chars/%s.glb" % file, tint, scale_by, keep)


func setup_file(path: String, tint: Color, scale_by := 1.0, keep: Array = []) -> void:
	model = load(path).instantiate()
	add_child(model)
	model.scale = Vector3.ONE * scale_by
	anim = model.find_child("AnimationPlayer", true, false)
	skel = model.find_child("Skeleton3D", true, false)
	for ba in skel.find_children("*", "BoneAttachment3D", false, false):
		ba.visible = ba.name in keep
	for mi in model.find_children("*", "MeshInstance3D", true, false):
		var m := mi as MeshInstance3D
		for i in m.mesh.get_surface_count():
			var src := m.mesh.surface_get_material(i)
			if src is StandardMaterial3D:
				var mat := (src as StandardMaterial3D).duplicate() as StandardMaterial3D
				mat.albedo_color = mat.albedo_color * tint
				m.set_surface_override_material(i, mat)


func play(name: String, blend := 0.25, speed := 1.0) -> void:
	if anim == null or not anim.has_animation(name):
		return
	anim.play(name, blend, speed)


func set_loop(name: String, on: bool) -> void:
	if anim and anim.has_animation(name):
		anim.get_animation(name).loop_mode = Animation.LOOP_LINEAR if on else Animation.LOOP_NONE


## 頭の骨に付く入れ物（目や耳を付ける）
func head() -> BoneAttachment3D:
	if _head == null:
		_head = BoneAttachment3D.new()
		_head.bone_name = "head"
		skel.add_child(_head)
	return _head


func head_global() -> Vector3:
	var i := skel.find_bone("head")
	return skel.global_transform * skel.get_bone_global_pose(i).origin


func bone_global(bone: String) -> Vector3:
	var i := skel.find_bone(bone)
	return skel.global_transform * skel.get_bone_global_pose(i).origin
