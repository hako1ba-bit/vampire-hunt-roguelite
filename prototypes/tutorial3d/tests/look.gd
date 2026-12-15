extends SceneTree
## 配置確認用：玉座の間を何か所かから撮る。 xvfb-run godot -s tests/look.gd -- out_dir
var w: Node3D
var cam: Camera3D
var frames := 0
var shots := [
	[Vector3(0, 1.6, 0), Vector3(0, 2.5, -24), "view_player"],
	[Vector3(0, 1.6, 0), Vector3(0, 5.5, -24), "view_master"],
	[Vector3(9, 7, 4), Vector3(0, 1, -14), "overview"],
	[Vector3(0, 4.5, -19.5), Vector3(0, 4.5, -24.5), "closeup_master"],
	[Vector3(-1.5, 1.6, -9), Vector3(-3.6, 1.5, -13), "closeup_wolf"],
	[Vector3(0, 1.6, -6), Vector3(0, 1.6, 8), "view_back"],
]
var idx := 0
var out := "/tmp/look"

func _initialize() -> void:
	var args := OS.get_cmdline_user_args()
	if args.size() > 0: out = args[0]
	DirAccess.make_dir_recursive_absolute(out)
	w = load("res://scripts/world.gd").new()
	root.add_child(w)
	w.build()
	w.master.play("Sit_Chair_Idle")
	cam = Camera3D.new()
	cam.fov = 70
	root.add_child(cam)
	cam.current = true

func _process(_d: float) -> bool:
	frames += 1
	if frames % 8 == 1:
		if idx > 0:
			var img := root.get_viewport().get_texture().get_image()
			img.save_png("%s/%s.png" % [out, shots[idx - 1][2]])
		if idx >= shots.size():
			return true
		cam.position = shots[idx][0]
		cam.look_at(shots[idx][1])
		idx += 1
	return false
