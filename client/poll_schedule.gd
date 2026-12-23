extends RefCounted
const DISCOVERY_MS: int=15000
const ACCOUNT_MS: int=15000
const NOTIFICATIONS_MS: int=20000
const OTHER_FIELD_MS: int=15000

static func next_task(now: int, discovery: int, account: int, notifications: int, other: int, allow_other: bool) -> String:
	var tasks: Array=[["discover",discovery+DISCOVERY_MS],["account",account+ACCOUNT_MS],["notifications",notifications+NOTIFICATIONS_MS]]
	if allow_other: tasks.append(["other",other+OTHER_FIELD_MS])
	var selected: String=""
	var earliest: int=now+1
	for task in tasks:
		var due: int=int(task[1])
		if due<=now and due<earliest:
			earliest=due
			selected=str(task[0])
	return selected
