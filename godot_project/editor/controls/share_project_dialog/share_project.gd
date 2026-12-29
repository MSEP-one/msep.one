class_name ShareProject
extends Node

## Root scene of the sharing interface

@onready var _share_project_dialog: ShareProjectDialog = $ShareProjectDialog
@onready var _select_project_dialog: SelectProjectDialog = $SelectProjectDialog


func _ready() -> void:
	_share_project_dialog.hide()
	_select_project_dialog.hide()
	_select_project_dialog.selected.connect(_on_project_selected)
	_share_project_dialog.canceled.connect(_on_share_project_cancelled)


func open() -> void:
	_select_project_dialog.popup_centered_ratio(0.5)


func _on_project_selected(project: Dictionary) -> void:
	_select_project_dialog.hide()
	_share_project_dialog.open_project(project)


func _on_share_project_cancelled() -> void:
	_share_project_dialog.hide()
	open()
