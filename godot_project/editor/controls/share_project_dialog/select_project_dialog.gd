class_name SelectProjectDialog
extends NanoAcceptDialog


const LOCAL_PROJECT_ITEM: PackedScene = preload("./controls/local_project_item.tscn")

signal selected(project_data: Dictionary)


var _last_selected_project: String
var _last_selected_namespace: String
var _projects_data: Dictionary[String, Dictionary] = {
	# project_name = data,
}

@onready var _create_button: Button = %CreateButton
@onready var _loading_label: InfoLabel = %LoadingLabel
@onready var _error_label: InfoLabel = %ErrorLabel
@onready var _no_projects_label: Label = %NoProjectsLabel
@onready var _projects_container: VBoxContainer = %ProjectsContainer
@onready var _create_project_dialog: CreateProjectDialog = $CreateProjectDialog


func _ready() -> void:
	about_to_popup.connect(_on_about_to_popup)
	_create_button.pressed.connect(_on_create_button_pressed)
	get_ok_button().hide()


func clear() -> void:
	for child in _projects_container.get_children():
		child.queue_free()
	
	_no_projects_label.hide()
	_projects_container.hide()
	_error_label.hide()
	_loading_label.show()


func _create_project_item(project: Dictionary) -> void:
	var item: LocalProjectItem = LOCAL_PROJECT_ITEM.instantiate()
	item.set_project_data(project)
	_projects_container.add_child(item)
	item.pressed.connect(_on_project_selected.bind(project))


## Refresh the projects list
func _on_about_to_popup() -> void:
	clear()
	var msep_online: MsepOnline = MolecularEditorContext.msep_online
	if not msep_online.is_authenticated():
		return
	
	# Populate the list
	var username: String = msep_online.get_username()
	var projects_promise: Promise = msep_online.get_me_editable()
	await projects_promise.wait_for_fulfill()
	if projects_promise.has_error():
		_error_label.show()
		return
	
	var data: Dictionary = projects_promise.get_result().body
	_projects_data.clear()

	for project: Dictionary in data.projects:
		var project_name: String = project.name
		if project.namespace != username:
			project_name += " (%s)" % project.namespace
		_projects_data[project_name] = project
		#_tags_promises[project_name] = msep_online.get_namespace_project_tags(project.namespace, project.name)
		#_collaborators_promises[project_name] = msep_online.get_namespace_project_collaborators(
				#project.namespace,
				#project.name)
		_create_project_item(project)
		#var index: int = item_count - 1
		#var is_preferred: bool = project.namespace == _preferred_namespace and project.name == _preferred_project_name
		#if is_preferred:
			#preferred_index = index
		#if previous_selection == project_name:
			#previous_index = index
	#_preferred_namespace = ""
	#_preferred_project_name = ""
	var has_projects: bool = _projects_container.get_child_count() > 0
	_loading_label.hide()
	_no_projects_label.visible = not has_projects
	_projects_container.visible = has_projects


func _on_create_button_pressed() -> void:
	hide()
	_create_project_dialog.popup_centered()
	var created_project: Array = await _create_project_dialog.finished
	var was_created: bool = not str(created_project[1]).is_empty()
	if was_created:
		_last_selected_namespace = created_project[0]
		_last_selected_project = created_project[1]
		# TODO: grab project data and emit
		#selected.emit(_last_selected_namespace, _last_selected_project)
	else:
		popup_centered_ratio()


func _on_project_selected(project: Dictionary) -> void:
	selected.emit(project)
