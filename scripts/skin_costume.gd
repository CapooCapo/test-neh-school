extends RefCounted
# Costumes over a Rocketbox look, from the part after ":" in a look ("Male_Adult_14:santa").
# Shared by humanoid_model.gd (lobby, matches, wardrobe, store pictures) and town_person.gd (the
# rider on Peter's scooter in town).
#   santa · the body texture dyed red (assets/skins/santa_body.jpg, tools/make_santa_texture.py),
#           white hair and brows, a red hat with a white brim and pompom, a full white beard.

static func dress_of(look: String) -> String:
	return look.get_slice(":", 1)

static func model_of(look: String) -> String:
	return look.get_slice(":", 0)

# The texture of a surface ("body" / "head") for the costume, or null to keep the model's own.
static func body_texture(dress: String) -> Texture2D:
	return load("res://assets/skins/santa_body.jpg") if dress == "santa" else null

const WHITE_HAIR := """shader_type spatial;
uniform sampler2D skin : source_color, filter_linear_mipmap;
void fragment() {
	vec3 c = texture(skin, UV).rgb;
	float l = dot(c, vec3(0.299, 0.587, 0.114));
	float hair = 1.0 - smoothstep(0.2, 0.36, l);
	ALBEDO = mix(c, vec3(0.93, 0.92, 0.9), hair * 0.95);
	ROUGHNESS = 0.85;
}"""
static var white_hair_shader: Shader

# The head's material for the costume, or null to keep the plain one.
static func head_material(dress: String, texture: Texture2D) -> Material:
	if dress != "santa":
		return null
	if white_hair_shader == null:
		white_hair_shader = Shader.new()
		white_hair_shader.code = WHITE_HAIR
	var mat := ShaderMaterial.new()
	mat.shader = white_hair_shader
	mat.set_shader_parameter("skin", texture)
	return mat

const SANTA_HAT := Vector3(0, 0.15, -0.005)
const SANTA_BEARD := Vector3(0, -0.035, 0.065)

# Hat and beard on the head bone. `owner` is the person's root node (+Y up, +Z the way they face);
# call once the person is in the tree. Returns the node holding them, or null if no costume.
static func add_gear(dress: String, skeleton: Skeleton3D, owner: Node3D) -> Node3D:
	if dress != "santa":
		return null
	var head := _head_frame(skeleton, owner)
	var red := StandardMaterial3D.new()
	red.albedo_color = Color(0.72, 0.06, 0.06)
	red.roughness = 0.9
	var fur := StandardMaterial3D.new()
	fur.albedo_color = Color(0.95, 0.94, 0.92)
	fur.roughness = 1.0
	var hat := Node3D.new()
	hat.position = SANTA_HAT
	hat.rotation_degrees = Vector3(-14, 0, 12)
	head.add_child(hat)
	var cone := CylinderMesh.new()
	cone.top_radius = 0.012
	cone.bottom_radius = 0.105
	cone.height = 0.24
	hat.add_child(_piece(cone, red, Vector3(0, 0.12, 0)))
	var brim := TorusMesh.new()
	brim.inner_radius = 0.085
	brim.outer_radius = 0.13
	hat.add_child(_piece(brim, fur, Vector3(0, 0.005, 0), Vector3(1, 1.3, 1)))
	var ball := SphereMesh.new()
	ball.radius = 0.034
	ball.height = 0.068
	hat.add_child(_piece(ball, fur, Vector3(0.0, 0.245, 0)))
	var beard := SphereMesh.new()
	beard.radius = 0.1
	beard.height = 0.2
	head.add_child(_piece(beard, fur, SANTA_BEARD, Vector3(0.95, 1.15, 0.55)))
	var moustache := CapsuleMesh.new()
	moustache.radius = 0.018
	moustache.height = 0.1
	head.add_child(_piece(moustache, fur, SANTA_BEARD + Vector3(0, 0.07, 0.05), Vector3.ONE, Vector3(0, 0, 90)))
	return head

# A frame on the head bone in metres of the person's own axes (FBX units and axes compensated).
static func _head_frame(skeleton: Skeleton3D, owner: Node3D) -> Node3D:
	var bone_name := "%s Head" % skeleton.get_bone_name(0)
	var index := skeleton.find_bone(bone_name)
	var bind := BoneAttachment3D.new()
	bind.name = "CostumeBone"
	bind.bone_name = bone_name
	skeleton.add_child(bind)
	bind.transform = skeleton.get_bone_global_rest(index)
	var frame := Node3D.new()
	frame.name = "Costume"
	frame.basis = (skeleton.global_basis * skeleton.get_bone_global_rest(index).basis).inverse() * owner.global_basis
	bind.add_child(frame)
	return frame

static func _piece(mesh: Mesh, mat: Material, at: Vector3, stretch := Vector3.ONE, turn := Vector3.ZERO) -> MeshInstance3D:
	var piece := MeshInstance3D.new()
	piece.mesh = mesh
	piece.material_override = mat
	piece.position = at
	piece.scale = stretch
	piece.rotation_degrees = turn
	return piece
