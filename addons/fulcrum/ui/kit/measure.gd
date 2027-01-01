class_name FcMeasure
extends Container
## Holds one control, such as a text or picture, and limits its width. If the window is narrower,
## the control gets narrower too. A picture keeps its proportions.

var most := 0.0                     ## Greatest width of the control, in canvas units.
## Greatest width of the control, in pixels of the window, so that a picture is not enlarged too
## much.
var most_pixels := INF
var aspect := 0.0                   ## Width divided by height of a picture, or 0 for text.
var _child: Control


func _init(child: Control, widest: float) -> void:
	most = widest
	_child = child
	size_flags_horizontal = SIZE_EXPAND_FILL
	add_child(child)


func _ready() -> void:
	get_viewport().size_changed.connect(queue_sort)


func _notification(what: int) -> void:
	if what != NOTIFICATION_SORT_CHILDREN:
		return
	var wide := minf(minf(size.x, most), most_pixels / get_viewport().get_screen_transform().get_scale().x)
	_child.size.x = wide
	var tall := wide / aspect if aspect > 0.0 else _child.get_combined_minimum_size().y
	fit_child_in_rect(_child, Rect2(0, 0, wide, tall))
	if not is_equal_approx(custom_minimum_size.y, tall):
		custom_minimum_size.y = tall
