extends SceneTree
const Schedule=preload("res://poll_schedule.gd")
func _initialize() -> void:
	if Schedule.next_task(14999,0,0,0,0,true)!="": fail("no early background requests"); return
	if Schedule.next_task(15000,0,0,0,0,true)!="discover": fail("discovery first on tie"); return
	if Schedule.next_task(17500,15000,0,0,0,true)!="account": fail("account on next tick"); return
	if Schedule.next_task(20000,15000,17500,0,0,true)!="other": fail("oldest eligible deadline"); return
	if Schedule.next_task(20000,15000,17500,0,0,false)!="notifications": fail("no unrelated field during selected match"); return
	if Schedule.next_task(22500,15000,17500,0,20000,true)!="notifications": fail("notification not starved"); return
	if Schedule.next_task(25000,15000,17500,22500,20000,true)!="": fail("no repeated work"); return
	print("PASS: background requests spaced and oldest due task selected")
	quit(0)
func fail(s: String) -> void:
	push_error(s)
	quit(1)
