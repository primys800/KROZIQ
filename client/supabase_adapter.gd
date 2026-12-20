extends Node
var base_url: String = ""
var key: String = ""
var token: String = ""

func configure(url: String, public_key: String) -> void:
	base_url = url.strip_edges().trim_suffix("/")
	key = public_key.strip_edges()
	token = ""

func sign_in() -> Dictionary:
	var r := await post("/auth/v1/signup", {}, false)
	if r.ok and r.data is Dictionary:
		token = str(r.data.get("access_token", ""))
		if token.is_empty():
			return {"ok":false,"error":"Немає токена авторизації"}
	return r

func call_rpc(name: String, body: Dictionary) -> Dictionary:
	return await post("/rest/v1/rpc/" + name, body, true)

func post(path: String, body: Dictionary, authenticated: bool) -> Dictionary:
	if not base_url.begins_with("https://") or key.is_empty():
		return {"ok":false,"error":"Потрібні HTTPS URL та публічний ключ"}
	if authenticated and token.is_empty():
		return {"ok":false,"error":"Потрібна авторизація"}
	var req := HTTPRequest.new()
	add_child(req)
	req.timeout = 12
	var headers := PackedStringArray(["apikey: " + key,"Content-Type: application/json"])
	if authenticated:
		headers.append("Authorization: Bearer " + token)
	var err := req.request(base_url + path, headers, HTTPClient.METHOD_POST, JSON.stringify(body))
	if err != OK:
		req.queue_free()
		return {"ok":false,"error":"Помилка HTTP: " + str(err)}
	var res: Array = await req.request_completed
	req.queue_free()
	var raw := (res[3] as PackedByteArray).get_string_from_utf8()
	var parsed: Variant = JSON.parse_string(raw)
	if res[0] != HTTPRequest.RESULT_SUCCESS or res[1] < 200 or res[1] >= 300:
		return {"ok":false,"error":str(parsed.get("message",raw)) if parsed is Dictionary else raw,"status":res[1]}
	return {"ok":true,"data":parsed}
