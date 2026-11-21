class_name HeadHider
extends SkeletonModifier3D
## First-person view: shrinks the Head bone (head, hair, hat, face) so the camera
## at the eyes isn't blocked. A pose modifier only - the character mesh is untouched.

var _bone: int = -2


func _process_modification_with_delta(_delta: float) -> void:
	var sk := get_skeleton()
	if sk == null:
		return
	if _bone == -2:
		_bone = sk.find_bone("Head")
	if _bone >= 0:
		sk.set_bone_pose_scale(_bone, Vector3.ONE * 0.01)


func restore() -> void:
	var sk := get_skeleton()
	if sk and _bone >= 0:
		sk.set_bone_pose_scale(_bone, Vector3.ONE)
