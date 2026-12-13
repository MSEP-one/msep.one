extends NanoAcceptDialog


var _owner_option_button: OptionButton
var _name_line_edit: LineEdit
var _formated_name_label: Label
var _description_text_edit: TextEdit
var _tags_list_container: HFlowContainer
var _new_tag_line_edit: LineEdit
var _add_tag_button: Button
var _collaborators_list_container: HFlowContainer
var _collaborator_name_line_edit: LineEdit
var _collaborator_email_line_edit: LineEdit
var _add_collaborator_button: Button
var _project_versions_option_button: OptionButton
var _retract_version_button: Button
var _retracted_info_label: InfoLabel
var _version_description_text_edit: TextEdit
var _thumbnail_texture_rect: TextureRect

var _tag_labels: Dictionary[String, TagLabel]
var _collaborator_labels: Dictionary[String, CollaboratorLabel]
var _tags_changed: bool = false
var _collaborators_changed: bool = false




func _notification(what: int) -> void:
	if what == NOTIFICATION_SCENE_INSTANTIATED:
		_owner_option_button = %OwnerOptionButton as OptionButton
		_name_line_edit = %NameLineEdit as LineEdit
		_formated_name_label = %FormatedNameLabel as Label
		_description_text_edit = %DescriptionTextEdit as TextEdit
		_tags_list_container = %TagsListContainer as HFlowContainer
		_new_tag_line_edit = %NewTagLineEdit as LineEdit
		_add_tag_button = %AddTagButton as Button
		_collaborators_list_container = %CollaboratorsListContainer as HFlowContainer
		_collaborator_name_line_edit = %CollaboratorNameLineEdit as LineEdit
		_collaborator_email_line_edit = %CollaboratorEmailLineEdit as LineEdit
		_add_collaborator_button = %AddCollaboratorButton as Button
		_project_versions_option_button = %ProjectVersionsOptionButton as OptionButton
		_retract_version_button = %RetractVersionButton as Button
		_retracted_info_label = %RetractedInfoLabel as InfoLabel
		_version_description_text_edit = %VersionDescriptionTextEdit as TextEdit
		_thumbnail_texture_rect = %ThumbnailTextureRect as TextureRect


func _ready() -> void:
	super._ready()
	about_to_popup.connect(_on_about_to_popup)
	
	_name_line_edit.text_changed.connect(_on_name_changed)
	_new_tag_line_edit.text_submitted.connect(_on_add_tag_button_pressed.unbind(1))
	_add_tag_button.pressed.connect(_on_add_tag_button_pressed)
	_collaborator_name_line_edit.text_submitted.connect(_collaborator_email_line_edit.grab_focus.unbind(1))
	_collaborator_email_line_edit.text_submitted.connect(_on_add_collaborator_button_pressed.unbind(1))
	_add_collaborator_button.pressed.connect(_on_add_collaborator_button_pressed)


func _on_about_to_popup() -> void:
	_update_owners_list()


# OVERRIDABLE
func _update_owners_list() -> void:
	_owner_option_button.clear()
	_owner_option_button.text = MolecularEditorContext.msep_online.get_username()
	# TODO fill with list of namespaces with edit permisions


func _on_name_changed(new_name: String) -> void:
	var formated_name: String = "-".join(new_name.to_lower().split(" ", false))
	formated_name = formated_name.replace("_", "-")
	_formated_name_label.text = formated_name


func _on_add_tag_button_pressed() -> void:
	var tag_name: String = _new_tag_line_edit.text
	_new_tag_line_edit.text = String()
	if tag_name.is_empty() or _tag_labels.has(tag_name):
		return
	_tag_labels[tag_name] = TagLabel.create_tag(tag_name)
	_tag_labels[tag_name].erase_requested.connect(_on_erase_tag.bind(tag_name))
	_tags_list_container.add_child(_tag_labels[tag_name])
	_tags_changed = true
	_new_tag_line_edit.grab_focus.call_deferred()


func _on_erase_tag(in_tag_name: String) -> void:
	_tag_labels[in_tag_name].queue_free()
	_tag_labels.erase(in_tag_name)
	_tags_changed = true


func _set_tag_input_enabled(in_enabled: bool) -> void:
	_new_tag_line_edit.editable = in_enabled
	_add_tag_button.disabled = not in_enabled


func _on_add_collaborator_button_pressed() -> void:
	_add_pending_collaborator()


## Adds the collaborator typed into the name and email fields and clears them.
## Returns false and keeps the fields when the typed name or email is invalid.
func _add_pending_collaborator() -> bool:
	var collaborator_name: String = _collaborator_name_line_edit.text.strip_edges()
	var collaborator_email: String = _collaborator_email_line_edit.text.strip_edges()
	var is_name_missing: bool = collaborator_name.is_empty()
	var is_email_missing: bool = collaborator_email.is_empty()
	if is_name_missing and is_email_missing:
		return true
	if is_name_missing:
		_collaborator_name_line_edit.grab_focus()
		DisplayServer.dialog_show("Invalid", "Collaborator name is missing", ["OK"], Callable())
		return false
	if not is_email_missing and not _is_valid_email(collaborator_email):
		_collaborator_email_line_edit.grab_focus()
		DisplayServer.dialog_show("Invalid", "Not a valid email address", ["OK"], Callable())
		return false
	_collaborator_name_line_edit.text = String()
	_collaborator_email_line_edit.text = String()
	var formatted: String = collaborator_name
	if not is_email_missing:
		formatted += " <%s>" % collaborator_email
	if _collaborator_labels.has(formatted):
		return true

	_collaborator_labels[formatted] = CollaboratorLabel.create_collaborator(collaborator_name, collaborator_email)
	_collaborator_labels[formatted].erase_requested.connect(_on_erase_collaborator.bind(formatted))
	_collaborators_list_container.add_child(_collaborator_labels[formatted])
	_collaborator_name_line_edit.grab_focus.call_deferred()
	_collaborators_changed = true
	return true


func _is_valid_email(in_email: String) -> bool:
	var email_regex := RegEx.new()
	email_regex.compile("^[a-zA-Z0-9._%+-]+@[a-zA-Z0-9.-]+\\.[a-zA-Z]{2,}$")
	var whole_email_match: RegExMatch = email_regex.search(in_email)
	return whole_email_match != null


func _on_erase_collaborator(in_collab_name: String) -> void:
	_collaborator_labels[in_collab_name].queue_free()
	_collaborator_labels.erase(in_collab_name)
	_collaborators_changed = true


func _set_collaborator_input_enabled(in_enabled: bool) -> void:
	_collaborator_name_line_edit.editable = in_enabled
	_collaborator_email_line_edit.editable = in_enabled
	_add_collaborator_button.disabled = not in_enabled

