class_name LocalProjectItem
extends Button


@onready var _title_label: Label = %TitleLabel
@onready var _description_label: Label = %DescriptionLabel


func set_project_data(data: Dictionary) -> void:
	if not is_node_ready():
		await ready
	_title_label.text = data.name
	_description_label.text = data.description
