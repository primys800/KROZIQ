extends SceneTree
const Cache=preload("res://board_render_cache.gd")
func _initialize() -> void:
	var grid:=GridContainer.new()
	var cache=Cache.new()
	cache.prepare(grid,"match1",3)
	for i in range(3): cache.put(grid,i,["cell",i],Button.new())
	var first: Control=grid.get_child(0)
	var last: Control=grid.get_child(2)
	cache.prepare(grid,"match1",3)
	if cache.reuse(grid,0,["cell",0])!=first: fail(grid,"Unchanged node replaced"); return
	if cache.reuse(grid,1,["changed"])!=null: fail(grid,"Changed cell reused"); return
	var replacement:=Button.new()
	cache.put(grid,1,["changed"],replacement)
	if grid.get_child_count()!=3 or grid.get_child(0)!=first or grid.get_child(1)!=replacement or grid.get_child(2)!=last: fail(grid,"Cell order changed"); return
	cache.prepare(grid,"match2",3)
	if grid.get_child_count()!=0 or cache.reuse(grid,0,["cell",0])!=null: fail(grid,"Previous match cache leaked"); return
	grid.free()
	print("PASS: board render cache reuses unchanged cells and preserves cell order")
	quit(0)
func fail(grid: Node,reason: String) -> void:
	grid.free(); push_error(reason); quit(1)
