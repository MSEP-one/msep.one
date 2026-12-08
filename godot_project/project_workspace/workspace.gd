class_name Workspace extends Resource

signal structure_added(struct: NanoStructure)
signal structure_about_to_remove(struct: NanoStructure)
signal structure_removed(struct: NanoStructure)
signal structure_reparented(struct: NanoStructure, new_parent: NanoStructure)
signal structure_renamed(struct: NanoStructure, new_name: String)
signal representation_settings_changed()
signal bond_settings_changed(representation_settings: RepresentationSettings)
signal provenance_changed()

const INVALID_STRUCTURE_ID := 0
const INVALID_OBJECT_INDEX = -1
const MAX_SIGNED_32_BIT_INT = 2147483647

enum FileFormatVersion {
	FORMAT_UNDEFINED = 0,
	FORMAT_1,
	FORMAT_2,
}

static var instance_counter: int = 0


@warning_ignore("unused_private_class_variable")
@export_storage var _file_format_version := FileFormatVersion.FORMAT_UNDEFINED
static func get_most_recent_file_format_version() -> FileFormatVersion:
	return FileFormatVersion.values().back()

@export_storage var provenance: Array[ProvenanceRecord] = []
@export_storage var _thumbnail: PackedByteArray = []
@export_storage var is_last_thumbnail_user_generated: bool = false

@export var _structures: Dictionary = {
	# ID<int> : NanoStructure
}

@export var active_structure_int_guid: int = -1:
	get:
		if active_structure_int_guid == -1:
			# active structure has never set, fallback to root
			return main_structure_int_guid
		return active_structure_int_guid

@export var main_structure_int_guid: int:
	get:
		if _main_structure_int_guid == INVALID_STRUCTURE_ID:
			assert(false, "Atempting to get the main structure before it was added to the workspace")
			return INVALID_STRUCTURE_ID
		return _main_structure_int_guid
	set(v):
		# main_structure_int_guid is read only. Usually this would be an assert,
		# but because this variable is an @export, the assert would be thrown
		# from `ResourceLoader.load("file.msep1")`
		return


## User defined description of the project
@export var description: String:
	set(v):
		description = v
		changed.emit()


## User defined list of authors
@export var authors: String:
	set(v):
		authors = v
		changed.emit()


## Timestaps when user saved the files, with the version used.
## Collected for logging reasons
@export var msep_version_history: Dictionary = {
#	save_timestamp<String> = build_date_and_commit_hash<String>
}


## User defined representation/rendering settings 
## like atom size settings, background color, etc... stored inside the project
@export var representation_settings := RepresentationSettings.new():
	set = _set_representation_settings


## User defined simulation settings
## like simulation duration, time step, relax before simulating, etc... stored inside the project
## These are updated in the moment the user starts a new simulation, not before
@export var simulation_parameters := SimulationParameters.new()

@export_group("Simulation Settings", "simulation_settings_")

## Forcefield file used to Minimize Energy (relax), do Simulated Annealing,
## and perform Molecular Mechanics simulations
@export var simulation_settings_forcefield: String = OpenMMUtils.DEFAULT_FORCEFIELD


## Hash of the last used forcefield, used to detect if the forcefield file has changed
## since the last time the workspace was saved
@export var simulation_settings_forcefield_md5: String = OpenMMUtils.hash_forcefield(OpenMMUtils.DEFAULT_FORCEFIELD)


## Show user defined forcefields in the dropdown UI of the Simulations docker
@export var simulation_settings_show_user_defined_forcefields: bool = false


## Include or not unverified aproximations to simulate elements not supported
## by default by OpenFF
@export var simulation_settings_forcefield_extension: String = OpenMMUtils.DEFAULT_FORCEFIELD_EXTENSION


## Hash of the last used msep extensions forcefield, used to detect if the file has changed
## since the last time the workspace was saved
@export var simulation_settings_msep_extensions_md5: String = OpenMMUtils.hash_forcefield_extension(OpenMMUtils.MSEP_EXTENSIONS_FORCEFIELD)


## Show user defined forcefields in the dropdown UI of the Simulations docker
@export var simulation_settings_show_user_defined_extensions: bool = false

@export_group("Advanced Simulation Settings", "simulation_settings_advanced_") # end of "Simulation Settings" group

## When disabled, the rest of the advanced simulation settings will be ignored and default value will be used
@export var simulation_settings_advanced_enabled: bool = true

## Integrator used during simulation/relaxation
@export var simulation_settings_advanced_integrator: String = "verlet"

## If false, the simulation will use infinite periodic boxes
@export var simulation_settings_advanced_use_constrained_simulation_box: bool = true

## When [code]simulation_settings_advanced_use_constrained_simulation_box[/code] is enabled, this value will be used
## to calculate periodic box by growing the existing AABB by this percentage
@export_range(100.0, 200.0, 1.0, "or_greater") var simulation_settings_advanced_constrained_simulation_box_size_percentage: float = 125.0

@export_range(0.0, 4.0, 0.1, "or_greater") var simulation_settings_advanced_constrained_simulation_minimum_size: float = 1.0

@export_group("", "") # end of "Advanced Simulation Settings" group

## RandomNumberGenerator is used to create unique IDs, state and seed are stored
## to avoid generating the same known ids in subsequent excecutions
var _rng: RandomNumberGenerator = RandomNumberGenerator.new()
## RandomNumberGenerator state, stored for performance reasons
@export var random_state: int:
	get:
		return _rng.state
	set(v):
		_rng.state = v
		changed.emit()


## RandomNumberGenerator seed, stored for performance reasons
@export var random_seed: int:
	get:
		return _rng.seed
	set(v):
		_rng.seed = v
		changed.emit()


## Create workspace camera using this transform
@export var camera_transform: Transform3D = Transform3D():
	set(v):
		camera_transform = v
		changed.emit()

## Create workspace camera with this orthogonal size
@export var camera_orthogonal_size: float = 1.0:
	set(v):
		camera_orthogonal_size = v
		changed.emit()


## Used when duplicating an existing workspace from a .msep1 file
var suggested_path: String = ""


var _main_structure_int_guid: int = 0
var _id: int


var _thumbnail_cache: Texture2D = null


func _init() -> void:
	# prevent changed and representation_settings_changed signals from being emitted
	# when executing _set_representation_settings
	set_block_signals(true)
	_set_representation_settings(representation_settings)
	set_block_signals(false)
	_id = instance_counter
	instance_counter += 1


## called by WorkspaceFormatLoader right after loading the Workspace
## at this point all loaded @exported variables are available
func post_load() -> void:
	if _main_structure_int_guid != INVALID_STRUCTURE_ID:
		return
	# Rebuild the reserved id list
	# Main structure is the only one without a parent
	for structure_id: int in _structures:
		var structure: NanoStructure = _structures[structure_id]
		if structure.int_parent_guid == INVALID_STRUCTURE_ID:
			_main_structure_int_guid = structure_id
		if not structure.renamed.is_connected(_on_nano_structure_renamed):
			structure.renamed.connect(_on_nano_structure_renamed.bind(structure))


func get_provenance() -> Array[ProvenanceRecord]:
	return provenance


func is_top_level_provenance_equal(in_version_uuid: String) -> bool:
	for record: ProvenanceRecord in provenance:
		if record.version_uuid == in_version_uuid:
			return true
	return false


func add_provenance(in_record: ProvenanceRecord) -> void:
	provenance.push_back(in_record)
	provenance_changed.emit()


## Removes the record together with its descendants. Returns false when the record is not in the tree.
func remove_provenance(in_record: ProvenanceRecord) -> bool:
	var was_removed: bool = _remove_provenance_from(provenance, in_record)
	if was_removed:
		provenance_changed.emit()
	return was_removed


func _remove_provenance_from(out_records: Array[ProvenanceRecord], in_record: ProvenanceRecord) -> bool:
	var index: int = out_records.find(in_record)
	if index != -1:
		out_records.remove_at(index)
		return true
	for record: ProvenanceRecord in out_records:
		if _remove_provenance_from(record.children, in_record):
			return true
	return false


func has_thumbnail() -> bool:
	return not _thumbnail.is_empty()


func get_thumbnail_png() -> PackedByteArray:
	return _thumbnail


func get_thumbnail() -> Texture2D:
	if not has_thumbnail():
		return null
	if _thumbnail_cache == null:
		var img := Image.new()
		img.load_png_from_buffer(_thumbnail)
		_thumbnail_cache = ImageTexture.create_from_image(img)
	return _thumbnail_cache


func set_thumbnail(in_image: Image, in_is_user_generated: bool = false) -> void:
	assert(is_last_thumbnail_user_generated == false or in_is_user_generated == true,
		"Once a user generates a thumbnail it should never be replaced by an automatic thumbnail")
	if in_image == null:
		_thumbnail = []
		_thumbnail_cache = null
		return
	_thumbnail = in_image.save_png_to_buffer()
	is_last_thumbnail_user_generated = in_is_user_generated
	_thumbnail_cache = ImageTexture.create_from_image(in_image)


func get_nmb_of_structures() -> int:
	return _structures.size()


func get_structures() -> Array[NanoStructure]:
	var structures: Array[NanoStructure] = []
	structures.assign(_structures.values())
	return structures


func get_main_structure() -> NanoStructure:
	return get_structure_by_int_guid(main_structure_int_guid)


func get_main_structure_guid() -> int:
	return main_structure_int_guid


## This function is meant to be used for debug purposes
func print_structure_tree() -> void:
	print("===  ", get_user_friendly_name(), "  ===")
	for structure: NanoStructure in get_root_child_structures():
		_print_structure(structure, 0)
	print("=== /", get_user_friendly_name(), "/ ===")


func _print_structure(in_structure: NanoStructure, in_depth: int) -> void:
	var indent: String = "--".repeat(in_depth)
	print(indent," (", in_structure.get_type(), ") ", in_structure.get_structure_name())
	for child: NanoStructure in get_child_structures(in_structure):
		_print_structure(child, in_depth + 1)


func get_user_friendly_name() -> String:
	var user_friendly_name: String = resource_path.get_basename()
	if user_friendly_name.is_empty():
		if suggested_path.is_empty():
			user_friendly_name = "Unsaved Workspace"
		else:
			user_friendly_name = suggested_path.get_basename()
	return user_friendly_name


func change_bond_visibility(new_bond_visibility: bool) -> void:
	representation_settings.set_bond_visibility_and_notify(new_bond_visibility)


func get_string_id() -> String:
	return str(_id)


## Return a structure with matching int_guid or null if not found
func get_structure_by_int_guid(in_int_guid: int) -> NanoStructure:
	if in_int_guid <= 0:
		push_error("Invalid unique ID")
		return null
	return _structures.get(in_int_guid, null)


## Returns true if workspace has a structure with the same int_guid, and is the same instance
func has_structure(in_nano_structure: NanoStructure) -> bool:
	assert(is_instance_valid(in_nano_structure), "Invalid guid")
	var int_guid: int = in_nano_structure.int_guid
	return _structures.has(int_guid) and _structures[int_guid] == in_nano_structure


## Returns true if the workspace contains a structure with matching int_guid
func has_structure_with_int_guid(int_guid: int) -> bool:
	assert(int_guid == INVALID_OBJECT_INDEX or int_guid > INVALID_STRUCTURE_ID, "Invalid unique ID")
	return _structures.has(int_guid)


## Adds a structure to the workspace. If in_parent is not null it sets the
## parenthood relationship
func add_structure(in_structure: NanoStructure, in_parent: NanoStructure = null) -> void:
	_internal_add_structure(in_structure, in_parent)
	structure_added.emit(in_structure)


## Add the structures from in_workspace to this workspace.
## Incoming structures are duplicated and their IDs are regenerated to avoid
## conflicts if the same workspace is added multiple times.
func append_workspace(in_workspace: Workspace, in_xform: Transform3D = Transform3D()) -> Array[NanoStructure]:
	# Add structures copies to the workspace
	var new_structures: Array[NanoStructure] = []
	var structures_map: Dictionary = {} # old_int_guid<int> : new_structure<NanoStructure>
	var main_structure: NanoStructure
	for structure: NanoStructure in in_workspace.get_structures():
		var copy: NanoStructure = structure.safe_duplicate()
		new_structures.push_back(copy)
		structures_map[structure.int_guid] = copy
		copy.int_guid = INVALID_STRUCTURE_ID
		if not in_workspace.get_parent_structure(structure):
			# Structure is the imported main structure, add it under the current active group.
			copy.int_parent_guid = active_structure_int_guid
			main_structure = copy
		_internal_add_structure(copy, null) # Don't override the old parent yet
	
	# Update references to other structures with their new GUIDs
	for structure: NanoStructure in new_structures:
		if structure != main_structure:
			var parent: NanoStructure = structures_map.get(structure.int_parent_guid)
			if parent:
				structure.int_parent_guid = parent.int_guid
		structure.init_remap_structure_ids(structures_map)
	
	# Notify MSEP about the new structures.
	# Parent structures MUST be emitted before their children.
	#
	# array.sort_custom() does not work here because of Godot internal optimisations, so the
	# structures are manually sorted so the parents are first and leaf groups are last.
	var structures_by_depth: Dictionary[int, Array] = {} #  depth_level : Array[NanoStructures]
	for structure: NanoStructure in new_structures:
		var depth: int = 0
		var parent: NanoStructure = get_parent_structure(structure)
		while parent != null:
			depth += 1
			parent = get_parent_structure(parent)
		if not depth in structures_by_depth:
			structures_by_depth[depth] = []
		structures_by_depth[depth].push_back(structure)
	
	new_structures.clear()
	var keys: Array = structures_by_depth.keys()
	keys.sort()
	for depth_level: int in keys:
		new_structures.append_array(structures_by_depth[depth_level])
	
	for structure: NanoStructure in new_structures:
		structure_added.emit(structure)
	
	# Move the structures to their new location
	# Start with the anchors or the springs will be drawn in the wrong place
	new_structures.sort_custom(
		func(a: NanoStructure, _b: NanoStructure) -> bool:
			return a is NanoVirtualAnchor
	)
	for structure: NanoStructure in new_structures:
		if structure is NanoVirtualAnchor:
			structure.set_position(in_xform * structure.get_position())
		elif structure.has_transform():
			structure.set_transform(in_xform * structure.get_transform())
		elif structure is DnaStructure or structure is CarbonNanotubeStructure:
			structure.start_edit()
			for point_idx: int in structure.get_control_point_count():
				var point_position: Vector3 = structure.get_control_point_position(point_idx)
				structure.set_control_point_position(point_idx, in_xform * point_position)
			structure.end_edit()
		elif structure is AtomicStructure:
			structure.start_edit()
			for atom_id: int in structure.get_valid_atoms():
				var position: Vector3 = structure.atom_get_position(atom_id)
				structure.atom_set_position(atom_id, in_xform * position)
			structure.end_edit()
	
	return new_structures


func _internal_add_structure(in_structure: NanoStructure, in_parent: NanoStructure = null) -> void:
	if in_structure == null:
		push_error("Cannot add null structure")
		return
	if in_structure.get_type() == StringName():
		push_error("Invalid in_structure type")
		return
	if in_structure.int_guid <= 0:
		# initialize in_structure identifier
		in_structure.int_guid = _create_int_guid()
		if _main_structure_int_guid == 0:
			_main_structure_int_guid = in_structure.int_guid
	_structures[in_structure.int_guid] = in_structure
	if in_parent != null:
		assert(_structures.has(in_parent.int_guid), "Parent structure is not part of the workspace")
		assert(in_parent.can_contain_child_structure(), "Object of type %s cannot contain children" % in_parent.get_type())
		in_structure.int_parent_guid = in_parent.int_guid
	in_structure.set_representation_settings(representation_settings)
	if not in_structure.renamed.is_connected(_on_nano_structure_renamed):
		in_structure.renamed.connect(_on_nano_structure_renamed.bind(in_structure))


func reparent_structure(in_structure: NanoStructure, in_parent: NanoStructure = null) -> void:
	assert(_structures.has(in_structure.int_guid), "structure is not part of the workspace")
	assert(in_parent == null or _structures.has(in_parent.int_guid), "parent structure is not part of the workspace")
	var parent_guid: int = 0 if in_parent == null else in_parent.int_guid
	if in_structure.int_parent_guid == parent_guid:
		# Nothing to do here
		return
	in_structure.int_parent_guid = parent_guid
	structure_reparented.emit(in_structure, in_parent)


func remove_structure(struct: NanoStructure) -> void:
	if struct == null:
		push_error("Cannot add null structure")
		return
	if struct.get_type() == StringName():
		push_error("Invalid struct type")
		return
	if !_structures.has(struct.get_int_guid()):
		push_error("Can't remove unregistered structure")
		return
	if struct.renamed.is_connected(_on_nano_structure_renamed):
		struct.renamed.disconnect(_on_nano_structure_renamed)
	structure_about_to_remove.emit(struct)
	_structures.erase(struct.get_int_guid())
	structure_removed.emit(struct)


func get_child_structures(in_parent: NanoStructure) -> Array[NanoStructure]:
	assert(in_parent != null and _structures.has(in_parent.int_guid), "parent structure is not part of the workspace")
	var out_child_structures: Array[NanoStructure] = []
	for structure_id: int in _structures:
		var structure: NanoStructure = _structures[structure_id]
		if structure.int_parent_guid == in_parent.int_guid:
			out_child_structures.append(structure)
	return out_child_structures


func get_descendant_structures(in_parent: NanoStructure) -> Array[NanoStructure]:
	assert(in_parent != null and _structures.has(in_parent.get_int_guid()), "parent structure is not part of the workspace")
	var out_descendant_structures: Array[NanoStructure] = []
	for structure_id: int in _structures:
		var structure: NanoStructure = _structures[structure_id]
		if is_a_ancestor_of_b(in_parent, structure):
			out_descendant_structures.append(structure)
	return out_descendant_structures


func get_root_child_structures() -> Array[NanoStructure]:
	var out_root_children: Array[NanoStructure] = []
	for structure_id: int in _structures:
		var structure: NanoStructure = _structures[structure_id]
		if structure.int_parent_guid == 0:
			out_root_children.append(structure)
	return out_root_children


func get_parent_structure(in_child: NanoStructure) -> NanoStructure:
	assert(_structures.has(in_child.int_guid), "child is not part of the workspace")
	if in_child.int_parent_guid == 0:
		return null
	return get_structure_by_int_guid(in_child.int_parent_guid)


func is_a_ancestor_of_b(in_parent_candidate: NanoStructure, in_child_candidate: NanoStructure) -> bool:
	assert(has_structure_with_int_guid(in_parent_candidate.int_guid), "in_parent_candidate is not part of the workspace")
	assert(has_structure_with_int_guid(in_child_candidate.int_guid), "in_child_candidate is not part of the workspace")
	if in_parent_candidate == in_child_candidate:
		return false
	var structure: NanoStructure = get_parent_structure(in_child_candidate) as NanoStructure
	while structure != null:
		if structure == in_parent_candidate:
			return true
		structure = get_parent_structure(structure)
	return false


func _create_int_guid() -> int:
	var is_valid: bool = false
	var int_id: int = 0
	while !is_valid:
		# int_id must be in 32 bit range since we are using PackedInt32Array across the project
		int_id = _rng.randi_range(0, MAX_SIGNED_32_BIT_INT)
		
		if int_id <= 0 || _structures.has(int_id):
			continue
		is_valid = true
	return int_id


func _set_representation_settings(out_representation_settings: RepresentationSettings) -> void:
	if representation_settings != null and representation_settings.changed.is_connected(_on_representation_settings_changed_internal):
		representation_settings.changed.disconnect(_on_representation_settings_changed_internal)
		representation_settings.bond_visibility_changed.disconnect(_on_bond_visibility_settings_changed)
	representation_settings = out_representation_settings
	if representation_settings != null:
		representation_settings.changed.connect(_on_representation_settings_changed_internal)
		representation_settings.bond_visibility_changed.connect(_on_bond_visibility_settings_changed)
		for structure_id: int in _structures:
			var structure: NanoStructure = _structures[structure_id]
			structure.set_representation_settings(representation_settings)
		changed.emit()
		representation_settings_changed.emit()


func _on_representation_settings_changed_internal() -> void:
	# Forward the signal
	representation_settings_changed.emit()


func _on_bond_visibility_settings_changed(_visible: bool) -> void:
	bond_settings_changed.emit(representation_settings)


func _on_nano_structure_renamed(in_new_name: String, in_nano_structure: NanoStructure) -> void:
	structure_renamed.emit(in_nano_structure, in_new_name)


# # # # # # #
# # Snapshots
func create_state_snapshot() -> Dictionary:
	var structures_snapshot: Dictionary = {}
	for structure_id: int in _structures:
		var structure: NanoStructure = _structures[structure_id]
		var structure_snapshot: Dictionary = structure.create_state_snapshot()
		structures_snapshot[structure_id] = structure_snapshot
	
	var snapshot: Dictionary = {
		"provenance" : _duplicate_provenance(provenance),
		"_thumbnail" : _thumbnail.duplicate(),
		"is_last_thumbnail_user_generated" : is_last_thumbnail_user_generated,
		"_thumbnail_cache" : _thumbnail_cache,
		"structures_snapshot" : structures_snapshot,
		"representation_settings" : representation_settings.create_state_snapshot(),
		"simulation_parameters" : simulation_parameters.create_state_snapshot(),
		"msep_version_history" : msep_version_history.duplicate(),
		"main_structure_int_guid" : main_structure_int_guid,
		"description" : description,
		"authors" : authors,
		"camera_transform" : camera_transform,
		"suggested_path" : suggested_path,
		"_main_structure_int_guid" : _main_structure_int_guid,
		"_id" : _id
	}
	return snapshot


func _duplicate_provenance(in_records: Array[ProvenanceRecord]) -> Array[ProvenanceRecord]:
	var copies: Array[ProvenanceRecord] = []
	for record: ProvenanceRecord in in_records:
		copies.push_back(record.duplicate_tree())
	return copies


func apply_state_snapshot(in_snapshot: Dictionary) -> void:
	var workspace_context: WorkspaceContext = MolecularEditorContext.get_workspace_context(self)
	var structure_state: Dictionary = in_snapshot["structures_snapshot"]
	
	var structure_ids: Array = structure_state.keys()
	structure_ids.sort_custom(func(_id1: int, id2:int) -> bool:
		# Sort the IDs to have particle emitters last to update
		if structure_state[id2]["script.resource_path"] == NanoParticleEmitter.resource_path:
			return true
		return false
	)
	for snapshot_structure_id: int in structure_ids:
		var structure_snapshot: Dictionary = structure_state[snapshot_structure_id]
		
		if not _structures.has(snapshot_structure_id):
			# need to create from snapshot
			var nano_struct_path: String = structure_snapshot["script.resource_path"]
			var nano_structure: NanoStructure = load(nano_struct_path).new()
			nano_structure.set_representation_settings(representation_settings)
			_structures[snapshot_structure_id] = nano_structure
			nano_structure.apply_state_snapshot(structure_snapshot)
			nano_structure.notify_added_to_workspace(workspace_context)
			continue
		
		if _structures.has(snapshot_structure_id):
			_structures[snapshot_structure_id].apply_state_snapshot(structure_snapshot)
	
	for structure_id: int in _structures.keys():
		if structure_state.has(structure_id):
			continue
		
		var structure: NanoStructure = _structures[structure_id]
		structure_about_to_remove.emit(structure)
		MolecularEditorContext.get_workspace_context(self).get_rendering().remove(structure)
		_structures.erase(structure_id)
	
	provenance = _duplicate_provenance(in_snapshot["provenance"])
	provenance_changed.emit()
	_thumbnail = in_snapshot["_thumbnail"] 
	is_last_thumbnail_user_generated = in_snapshot["is_last_thumbnail_user_generated"]
	_thumbnail_cache = in_snapshot["_thumbnail_cache"]
	representation_settings.apply_state_snapshot(in_snapshot["representation_settings"])
	simulation_parameters.apply_state_snapshot(in_snapshot["simulation_parameters"])
	msep_version_history = in_snapshot["msep_version_history"].duplicate()
	main_structure_int_guid = in_snapshot["main_structure_int_guid"]
	description = in_snapshot["description"]
	authors = in_snapshot["authors"]
	camera_transform = in_snapshot["camera_transform"]
	suggested_path = in_snapshot["suggested_path"]
	_main_structure_int_guid = in_snapshot["_main_structure_int_guid"]
	_id = in_snapshot["_id"]
