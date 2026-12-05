class_name CharModel
extends Node3D
## A Blender-built rigged character with its AnimationPlayer (Idle/Walk/Run/Talk/Sit/Type/Smoke/Crouch/Rant).

var anim: AnimationPlayer
var skeleton: Skeleton3D
var current := ""
var mats: Array = []


func setup(model_name: String) -> CharModel:
	var m := PS1.model(model_name)
	add_child(m)
	mats = PS1.make_unique(m)
	var players := m.find_children("*", "AnimationPlayer", true, false)
	if players.size() > 0:
		anim = players[0]
		for a in anim.get_animation_list():
			anim.get_animation(a).loop_mode = Animation.LOOP_LINEAR
	var sks := m.find_children("*", "Skeleton3D", true, false)
	if sks.size() > 0:
		skeleton = sks[0]
	return self


func set_anim_active(on: bool) -> void:
	if anim:
		anim.active = on


func play(anim_name: String, speed := 1.0, blend := 0.15) -> void:
	if anim == null:
		return
	if not anim.active:
		anim.active = true
	if not anim.has_animation(anim_name):
		# tolerate exporter prefixes like "Armature|Walk"
		for a in anim.get_animation_list():
			if a.ends_with(anim_name):
				anim_name = a
				break
	if current != anim_name:
		anim.play(anim_name, blend, speed)
		current = anim_name
	anim.speed_scale = speed


func face_dir(dir: Vector3, delta: float, rate := 10.0) -> void:
	if dir.length_squared() < 0.0001:
		return
	var target := atan2(dir.x, dir.z)
	rotation.y = lerp_angle(rotation.y, target, clampf(rate * delta, 0.0, 1.0))


func face_instant(dir: Vector3) -> void:
	if dir.length_squared() > 0.0001:
		rotation.y = atan2(dir.x, dir.z)


func set_flash(amount: float, color := Color(1, 1, 0.6)) -> void:
	PS1.set_param(mats, "flash", amount)
	PS1.set_param(mats, "flash_color", color)


## Attach a node to a bone (e.g. a cigarette in the right hand).
func attach(bone: String, node: Node3D) -> BoneAttachment3D:
	if skeleton == null:
		return null
	var ba := BoneAttachment3D.new()
	skeleton.add_child(ba)
	ba.bone_name = bone
	ba.add_child(node)
	return ba
