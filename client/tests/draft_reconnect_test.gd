extends SceneTree
const Drafts=preload("res://drafts.gd")
func _initialize() -> void:
	var p: Dictionary={"match":"m","scope":"u","turn":3,"tiles":["А","Б"],"draft":{0:"1:2"},"baseline":{}}
	var s: Dictionary={"status":"playing","turn_no":3,"you":"u","turn_player":"u","deadline":"future","tiles":["А","Б"],"saved_drafts":[]}
	if Drafts.reconcile_pending(p,s,"m","u")!="retry": fail("Lost local draft"); return
	s.saved_drafts=[{"tile":0,"cell":"1:2"}]
	if Drafts.reconcile_pending(p,s,"m","u")!="confirmed": fail("Uncertain write not reconciled"); return
	s.saved_drafts=[{"tile":1,"cell":"2:2"}]
	if Drafts.reconcile_pending(p,s,"m","u")!="discard": fail("Remote draft overwritten"); return
	s.saved_drafts=[]
	if Drafts.reconcile_pending(p,s,"m","v")!="discard" or Drafts.reconcile_pending(p,s,"other","u")!="discard": fail("Wrong account or match"); return
	s.turn_no=4
	if Drafts.reconcile_pending(p,s,"m","u")!="discard": fail("Stale turn"); return
	s.turn_no=3; s.tiles=["В","Г"]
	if Drafts.reconcile_pending(p,s,"m","u")!="discard": fail("Changed hand"); return
	if not Drafts.retryable({}) or not Drafts.retryable({"status":503}) or not Drafts.retryable({"status":429}) or Drafts.retryable({"status":400}): fail("Retry classification"); return
	print("PASS: reconnect draft reconciliation and retry classification")
	quit(0)
func fail(reason: String) -> void:
	push_error(reason); quit(1)
