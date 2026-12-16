class_name HttpProvider extends AIProvider
## Qualquer servidor compatível com /v1/chat/completions:
## llama.cpp (llama-server), Ollama, LM Studio, Player2 ou uma API externa.
var url: String
var model: String
var headers: PackedStringArray = ["Content-Type: application/json"]
var timeout := 30.0

func _init(endpoint: String, model_name := "", extra_headers: PackedStringArray = []) -> void:
	url = endpoint
	model = model_name
	headers.append_array(extra_headers)

func complete(host: Node, messages: Array) -> String:
	var http := HTTPRequest.new()
	http.timeout = timeout
	host.add_child(http)
	var payload: Dictionary = {"messages": messages, "max_tokens": 160}
	if model != "":
		payload["model"] = model
	var text := ""
	if http.request(url, headers, HTTPClient.METHOD_POST, JSON.stringify(payload)) == OK:
		var r: Array = await http.request_completed
		if r[0] == HTTPRequest.RESULT_SUCCESS and r[1] == 200:
			text = parse_reply((r[3] as PackedByteArray).get_string_from_utf8())
	http.queue_free()
	return text

static func parse_reply(body: String) -> String:
	var json := JSON.new()  # parse() não polui o console com respostas inválidas
	var data: Variant = json.data if json.parse(body) == OK else null
	if data is Dictionary and data.get("choices") is Array and not data.choices.is_empty():
		var first: Variant = data.choices[0]
		if first is Dictionary and first.get("message") is Dictionary:
			var content: Variant = first.message.get("content")
			if content is String:
				return content
	return ""
