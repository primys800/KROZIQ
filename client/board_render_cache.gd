extends RefCounted
# Render-only cache. No game state or authority is stored here.
var identity: Variant=null
var signatures: Dictionary={}
var nodes: Dictionary={}

func prepare(grid: GridContainer, key: Variant, count: int) -> void:
	if identity==key and grid.get_child_count()==count and nodes.size()==count: return
	for child in grid.get_children():
		grid.remove_child(child); child.queue_free()
	identity=key
	signatures.clear(); nodes.clear()

func reuse(grid: GridContainer, index: int, signature: Variant) -> Control:
	if signatures.get(index)!=signature or not nodes.has(index): return null
	var node: Control=nodes[index]
	if not is_instance_valid(node) or node.get_parent()!=grid or node.get_index()!=index: return null
	return node

func put(grid: GridContainer,index: int,signature: Variant,node: Control) -> void:
	if nodes.has(index):
		var previous: Control=nodes[index]
		if is_instance_valid(previous) and previous.get_parent()==grid:
			grid.remove_child(previous); previous.queue_free()
	grid.add_child(node)
	grid.move_child(node,index)
	nodes[index]=node
	signatures[index]=signature
