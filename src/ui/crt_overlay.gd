class_name CrtOverlay
extends CanvasLayer

## CrtOverlay: Опциональный мягкий CRT/виньетка-оверлей постобработки (Issue #61)

var _overlay_rect: ColorRect = null


func _ready() -> void:
	layer = 90
	process_mode = Node.PROCESS_MODE_PAUSABLE

	_overlay_rect = ColorRect.new()
	_overlay_rect.name = "CrtOverlayRect"
	_overlay_rect.set_anchors_preset(Control.PRESET_FULL_RECT)
	_overlay_rect.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_overlay_rect.material = ShaderLibrary.create_crt_material()
	add_child(_overlay_rect)

	if SaveManager.settings != null and not SaveManager.settings.changed.is_connected(sync_from_settings):
		SaveManager.settings.changed.connect(sync_from_settings)
	sync_from_settings()


func _exit_tree() -> void:
	if SaveManager.settings != null and SaveManager.settings.changed.is_connected(sync_from_settings):
		SaveManager.settings.changed.disconnect(sync_from_settings)


func sync_from_settings() -> void:
	visible = (SaveManager.settings != null and SaveManager.settings.crt_overlay_enabled)
