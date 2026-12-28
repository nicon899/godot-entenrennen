extends Node

## Serverless WebRTC Multiplayer Manager using public WebTorrent WebSocket trackers
## for signaling (no custom backend server required) + Godot WebRTCMultiplayerPeer.
## Works natively in Web/HTML5 exports and on Android/iOS/Desktop with Godot's webrtc-native GDExtension.

signal room_created(room_code: String)
signal connection_status_changed(status_text: String)
signal lobby_updated()
signal race_starting(config: Dictionary)
signal all_players_loaded()
signal connection_failed(reason: String)
signal host_disconnected()
signal player_left_mid_race(peer_id: int, player_name: String)

const MAX_PLAYERS: int = 12
const ROOM_CODE_ALPHABET: String = "ABCDEFGHJKLMNPQRSTUVWXYZ23456789"
const ROOM_CODE_LENGTH: int = 5
const INFO_HASH_PREFIX: String = "entenrennen-v1-" # 15 chars + 5 char code = exactly 20 ASCII bytes

const PUBLIC_TRACKERS: Array[String] = [
	"wss://tracker.openwebtorrent.com",
	"wss://tracker.webtorrent.dev",
	"wss://tracker.files.fm:7073/announce",
	"wss://tracker.btorrent.xyz",
]

const DEFAULT_ICE_SERVERS: Array = [
	{"urls": ["stun:stun.l.google.com:19302", "stun:stun1.l.google.com:19302", "stun:stun2.l.google.com:19302"]},
	{"urls": ["stun:stun.cloudflare.com:3478"]},
]

const OFFER_POOL_SIZE: int = 3
const HOST_ANNOUNCE_INTERVAL: float = 3.0
const CLIENT_ANNOUNCE_INTERVAL: float = 2.5
const TRACKER_RECONNECT_DELAY: float = 5.0
const ICE_GATHER_TIMEOUT: float = 2.5
const ICE_SRFLX_GRACE: float = 0.35
const PEER_CONNECT_TIMEOUT: float = 12.0
const JOIN_TIMEOUT: float = 25.0

# Public multiplayer state
var is_multiplayer: bool = false
var room_code: String = ""
var local_player_name: String = ""
var ai_count: int = 6 # Freely selectable by host (0 .. MAX_PLAYERS - human_count)

# Lobby roster: peer_id (int) -> { "name": String, "duck_index": int, "boat_index": int, "ready": bool }
var players: Dictionary = {}
var local_ready: bool = false
var _loaded_peers: Dictionary = {}
var _race_sync_started: bool = false
var _load_wait_timer: float = 0.0

# Optional custom TURN server (e.g. Cloudflare Realtime TURN or Metered.ca for strict mobile NATs)
var custom_turn_url: String = ""
var custom_turn_username: String = ""
var custom_turn_credential: String = ""

# Internal WebRTC & WebTorrent tracker state
var _rtc_peer: WebRTCMultiplayerPeer = null
var _is_host_role: bool = false
var _local_peer_id: int = 1
var _local_tracker_id: String = ""
var _info_hash: String = ""

# Tracker connections: Array of { "url": String, "ws": WebSocketPeer, "announced": bool, "last_announce": float }
var _trackers: Array[Dictionary] = []
var _connected_tracker_count: int = 0

# Host offer pool: offer_id -> { "client_id": int, "pc": WebRTCPeerConnection, "sdp": String, "ready": bool, "used": bool, "gather_timer": float, "got_srflx": bool }
var _host_offers: Dictionary = {}
var _next_client_id: int = 2
var _peer_connections: Dictionary = {} # client_id -> WebRTCPeerConnection
var _pending_peer_timers: Dictionary = {} # client_id -> float (countdown until ghost peer cleanup)

# Client join state
var _client_pc: WebRTCPeerConnection = null
var _client_offer_id: String = ""
var _client_host_tracker_id: String = ""
var _client_answer_sdp: String = ""
var _client_gather_timer: float = 0.0
var _client_answer_sent: bool = false
var _join_timer: float = 0.0
var _handshake_complete: bool = false
var _in_race: bool = false


func _ready() -> void:
	randomize()
	_local_tracker_id = _generate_tracker_peer_id()
	multiplayer.peer_connected.connect(_on_mp_peer_connected)
	multiplayer.peer_disconnected.connect(_on_mp_peer_disconnected)
	multiplayer.connected_to_server.connect(_on_mp_connected_to_server)
	multiplayer.connection_failed.connect(_on_mp_connection_failed)
	multiplayer.server_disconnected.connect(_on_mp_server_disconnected)


func is_host() -> bool:
	return (not is_multiplayer) or _is_host_role


func get_max_ai_count() -> int:
	return maxi(0, MAX_PLAYERS - players.size())


func get_effective_ai_count() -> int:
	return clampi(ai_count, 0, get_max_ai_count())


func set_ai_count(count: int) -> void:
	ai_count = clampi(count, 0, get_max_ai_count())
	if is_multiplayer and _is_host_role:
		update_host_lobby_settings()


func is_webrtc_available() -> bool:
	if not ClassDB.class_exists("WebRTCPeerConnection"):
		return false
	var test_pc := WebRTCPeerConnection.new()
	var err := test_pc.initialize({"iceServers": DEFAULT_ICE_SERVERS})
	test_pc.close()
	return err == OK


func get_ice_config() -> Dictionary:
	var servers: Array = DEFAULT_ICE_SERVERS.duplicate(true)
	if not custom_turn_url.strip_edges().is_empty():
		var turn_entry: Dictionary = {"urls": [custom_turn_url.strip_edges()]}
		if not custom_turn_username.strip_edges().is_empty():
			turn_entry["username"] = custom_turn_username.strip_edges()
		if not custom_turn_credential.strip_edges().is_empty():
			turn_entry["credential"] = custom_turn_credential.strip_edges()
		servers.append(turn_entry)
	return {"iceServers": servers}


func host_room(player_name: String) -> bool:
	leave_room()
	if not is_webrtc_available():
		var msg := "WebRTC ist auf diesem Gerät nicht verfügbar. Im Web-Export funktioniert es automatisch; auf Desktop/Android/iOS wird das Godot-Plugin 'webrtc-native' benötigt."
		emit_signal("connection_failed", msg)
		return false

	is_multiplayer = true
	_is_host_role = true
	_local_peer_id = 1
	_next_client_id = 2
	_in_race = false
	_handshake_complete = true
	local_player_name = player_name.strip_edges()
	if local_player_name.is_empty():
		local_player_name = GameData.get_selected_duck().display_name

	room_code = _generate_room_code()
	_info_hash = INFO_HASH_PREFIX + room_code
	_local_tracker_id = _generate_tracker_peer_id()

	_rtc_peer = WebRTCMultiplayerPeer.new()
	var err := _rtc_peer.create_server()
	if err != OK:
		leave_room()
		emit_signal("connection_failed", "Konnte WebRTC-Host nicht starten (Fehler %d)." % err)
		return false
	multiplayer.multiplayer_peer = _rtc_peer

	players.clear()
	local_ready = true
	players[1] = {
		"name": local_player_name,
		"duck_index": GameData.selected_duck_index,
		"boat_index": GameData.selected_boat_index,
		"ready": true,
	}

	_refill_host_offers()
	_connect_trackers()
	emit_signal("room_created", room_code)
	emit_signal("connection_status_changed", "Verbinde mit Signaling-Trackern...")
	emit_signal("lobby_updated")
	return true


func join_room(code_input: String, player_name: String) -> bool:
	leave_room()
	if not is_webrtc_available():
		var msg := "WebRTC ist auf diesem Gerät nicht verfügbar. Im Web-Export funktioniert es automatisch; auf Desktop/Android/iOS wird das Godot-Plugin 'webrtc-native' benötigt."
		emit_signal("connection_failed", msg)
		return false

	var clean_code := _sanitize_room_code(code_input)
	if clean_code.length() != ROOM_CODE_LENGTH:
		emit_signal("connection_failed", "Bitte einen %d-stelligen Raumcode eingeben." % ROOM_CODE_LENGTH)
		return false

	is_multiplayer = true
	_is_host_role = false
	_local_peer_id = 0
	_in_race = false
	_handshake_complete = false
	_join_timer = JOIN_TIMEOUT
	local_player_name = player_name.strip_edges()
	if local_player_name.is_empty():
		local_player_name = GameData.get_selected_duck().display_name

	room_code = clean_code
	_info_hash = INFO_HASH_PREFIX + room_code
	_local_tracker_id = _generate_tracker_peer_id()
	players.clear()
	local_ready = false

	_connect_trackers()
	emit_signal("connection_status_changed", "Suche Raum %s..." % room_code)
	return true


func leave_room() -> void:
	_close_trackers()
	_close_all_peer_connections()

	if _rtc_peer != null:
		_rtc_peer.close()
		_rtc_peer = null
	if multiplayer.multiplayer_peer != null:
		multiplayer.multiplayer_peer = null

	is_multiplayer = false
	_is_host_role = false
	_local_peer_id = 1
	room_code = ""
	_info_hash = ""
	players.clear()
	local_ready = false
	_loaded_peers.clear()
	_race_sync_started = false
	_load_wait_timer = 0.0
	_handshake_complete = false
	_in_race = false
	_join_timer = 0.0
	_client_offer_id = ""
	_client_host_tracker_id = ""
	_client_answer_sdp = ""
	_client_answer_sent = false


func update_local_selection() -> void:
	if not is_multiplayer:
		return
	var entry := {
		"name": local_player_name,
		"duck_index": GameData.selected_duck_index,
		"boat_index": GameData.selected_boat_index,
		"ready": true if _is_host_role else local_ready,
	}
	if _is_host_role:
		players[1] = entry
		_broadcast_lobby_state()
		emit_signal("lobby_updated")
	elif _handshake_complete and multiplayer.multiplayer_peer != null:
		_rpc_submit_player_info.rpc_id(1, entry["name"], entry["duck_index"], entry["boat_index"], local_ready)


func toggle_local_ready() -> void:
	if not is_multiplayer or _is_host_role:
		return
	local_ready = not local_ready
	if _handshake_complete and multiplayer.multiplayer_peer != null:
		_rpc_set_ready.rpc_id(1, local_ready)
	emit_signal("lobby_updated")


func get_ready_counts() -> Dictionary:
	var guest_total := 0
	var guest_ready := 0
	for pid in players.keys():
		if int(pid) == 1:
			continue
		guest_total += 1
		if bool(players[pid].get("ready", false)):
			guest_ready += 1
	return {"ready": guest_ready, "total": guest_total}


func can_host_start_race() -> bool:
	if not is_multiplayer or not _is_host_role:
		return false
	var counts := get_ready_counts()
	return counts["ready"] == counts["total"]


func update_host_lobby_settings() -> void:
	if not is_multiplayer or not _is_host_role:
		return
	_broadcast_lobby_state()
	emit_signal("lobby_updated")


func start_multiplayer_race() -> void:
	if not is_multiplayer or not _is_host_role:
		return
	if not can_host_start_race():
		return
	_in_race = true
	_loaded_peers.clear()
	_race_sync_started = false
	_load_wait_timer = 8.0
	var race_config := {
		"track_index": GameData.selected_track_index,
		"ai_difficulty": GameData.selected_ai_difficulty,
		"ai_count": get_effective_ai_count(),
		"players": players.duplicate(true),
		"seed": randi(),
	}
	_rpc_begin_race.rpc(race_config)


func notify_race_scene_loaded() -> void:
	if not is_multiplayer:
		return
	if _is_host_role:
		_mark_peer_loaded(1)
	elif multiplayer.multiplayer_peer != null:
		_rpc_notify_scene_loaded.rpc_id(1)


func _mark_peer_loaded(pid: int) -> void:
	if not _is_host_role or _race_sync_started:
		return
	_loaded_peers[pid] = true
	for expected_pid in players.keys():
		if not _loaded_peers.has(int(expected_pid)):
			return
	_race_sync_started = true
	_rpc_all_players_loaded.rpc()


func return_to_lobby_after_race() -> void:
	_in_race = false
	_loaded_peers.clear()
	_race_sync_started = false
	if is_multiplayer and _is_host_role:
		for pid in players.keys():
			players[pid]["ready"] = (int(pid) == 1)
		_broadcast_lobby_state()
		_refill_host_offers()


# --- Process Loop: Poll WebSockets & WebRTC Connections ---

func _process(delta: float) -> void:
	if not is_multiplayer:
		return

	if _rtc_peer != null:
		_rtc_peer.poll()

	_poll_trackers(delta)

	if _is_host_role:
		_poll_host_offers(delta)
		if _in_race and not _race_sync_started and _load_wait_timer > 0.0:
			_load_wait_timer -= delta
			if _load_wait_timer <= 0.0:
				_race_sync_started = true
				_rpc_all_players_loaded.rpc()
	else:
		_poll_client_join(delta)


func _connect_trackers() -> void:
	_close_trackers()
	_connected_tracker_count = 0
	for url in PUBLIC_TRACKERS:
		var ws := WebSocketPeer.new()
		var err := ws.connect_to_url(url)
		if err == OK:
			_trackers.append({
				"url": url,
				"ws": ws,
				"announced": false,
				"last_announce": -999.0,
				"was_open": false,
				"retry_at": 0.0,
			})


func _close_trackers() -> void:
	for tr in _trackers:
		var ws: WebSocketPeer = tr["ws"]
		if ws != null:
			ws.close()
	_trackers.clear()
	_connected_tracker_count = 0


func _close_all_peer_connections() -> void:
	for offer_id in _host_offers.keys():
		var o: Dictionary = _host_offers[offer_id]
		if o["pc"] != null:
			o["pc"].close()
	_host_offers.clear()

	for cid in _peer_connections.keys():
		var pc: WebRTCPeerConnection = _peer_connections[cid]
		if pc != null:
			pc.close()
	_peer_connections.clear()
	_pending_peer_timers.clear()

	if _client_pc != null:
		_client_pc.close()
		_client_pc = null


func _poll_trackers(_delta: float) -> void:
	if _in_race:
		return
	var open_count := 0
	var now := Time.get_ticks_msec() / 1000.0

	for tr in _trackers:
		var ws: WebSocketPeer = tr["ws"]
		ws.poll()
		var state := ws.get_ready_state()

		if state == WebSocketPeer.STATE_CLOSED:
			tr["was_open"] = false
			tr["announced"] = false
			if float(tr["retry_at"]) <= 0.0:
				tr["retry_at"] = now + TRACKER_RECONNECT_DELAY
			elif now >= float(tr["retry_at"]):
				tr["retry_at"] = 0.0
				var new_ws := WebSocketPeer.new()
				if new_ws.connect_to_url(String(tr["url"])) == OK:
					tr["ws"] = new_ws
			continue

		if state == WebSocketPeer.STATE_OPEN:
			open_count += 1
			tr["retry_at"] = 0.0
			if not tr["was_open"]:
				tr["was_open"] = true
				_update_tracker_status(open_count)

			while ws.get_available_packet_count() > 0:
				var raw := ws.get_packet().get_string_from_utf8()
				_handle_tracker_message(raw, tr)

			# Send initial or frequent periodic announce while in lobby
			if _is_host_role:
				var h_interval := HOST_ANNOUNCE_INTERVAL if tr["announced"] else 0.35
				if now - float(tr["last_announce"]) >= h_interval:
					if _has_ready_host_offer():
						_send_host_announce(tr)
						tr["announced"] = true
						tr["last_announce"] = now
			else:
				var c_interval := CLIENT_ANNOUNCE_INTERVAL if tr["announced"] else 0.35
				if now - float(tr["last_announce"]) >= c_interval:
					if not _handshake_complete and _client_pc == null:
						_send_client_announce(tr)
						tr["announced"] = true
						tr["last_announce"] = now

	if open_count != _connected_tracker_count:
		_connected_tracker_count = open_count
		_update_tracker_status(open_count)


func _update_tracker_status(open_count: int) -> void:
	if not is_multiplayer:
		return
	if _is_host_role:
		if open_count > 0:
			emit_signal("connection_status_changed", "Raum %s offen (%d Tracker aktiv) · Warte auf Spieler..." % [room_code, open_count])
		else:
			emit_signal("connection_status_changed", "Verbinde mit Signaling-Trackern...")
	else:
		if not _handshake_complete:
			if _client_pc != null:
				emit_signal("connection_status_changed", "WebRTC-Verbindung zum Host wird aufgebaut...")
			elif open_count > 0:
				emit_signal("connection_status_changed", "Suche Raum %s (%d Tracker aktiv)..." % [room_code, open_count])


# --- Host Offer Pool Management ---

func _refill_host_offers() -> void:
	if not _is_host_role or _in_race:
		return
	var active_unused := 0
	for oid in _host_offers.keys():
		if not _host_offers[oid]["used"]:
			active_unused += 1

	var slots_left := MAX_PLAYERS - players.size()
	var target_pool := mini(OFFER_POOL_SIZE, maxi(0, slots_left))
	while active_unused < target_pool:
		_create_single_host_offer()
		active_unused += 1


func _create_single_host_offer() -> void:
	var client_id := _next_client_id
	_next_client_id += 1
	var offer_id := "er_p%d_%s" % [client_id, _random_alnum(6)]

	var pc := WebRTCPeerConnection.new()
	var err := pc.initialize(get_ice_config())
	if err != OK:
		return

	# Add to WebRTCMultiplayerPeer BEFORE creating offer so Godot attaches its data channels!
	_rtc_peer.add_peer(pc, client_id)

	var entry := {
		"client_id": client_id,
		"pc": pc,
		"sdp": "",
		"ready": false,
		"used": false,
		"gather_timer": 0.0,
		"got_srflx": false,
	}
	_host_offers[offer_id] = entry

	pc.session_description_created.connect(func(type: String, sdp: String):
		if type == "offer" and _host_offers.has(offer_id):
			pc.set_local_description(type, sdp)
			_host_offers[offer_id]["sdp"] = sdp
			_host_offers[offer_id]["gather_timer"] = ICE_GATHER_TIMEOUT
	)
	pc.ice_candidate_created.connect(func(media: String, index: int, cand_name: String):
		if _host_offers.has(offer_id) and not _host_offers[offer_id]["ready"]:
			_host_offers[offer_id]["sdp"] = _append_ice_candidate_to_sdp(_host_offers[offer_id]["sdp"], media, index, cand_name)
			if (cand_name.find("typ srflx") >= 0 or cand_name.find("typ relay") >= 0) and not _host_offers[offer_id]["got_srflx"]:
				_host_offers[offer_id]["got_srflx"] = true
				_host_offers[offer_id]["gather_timer"] = minf(float(_host_offers[offer_id]["gather_timer"]), ICE_SRFLX_GRACE)
	)

	pc.create_offer()


func _poll_host_offers(delta: float) -> void:
	# Clean up pending peers that never finished WebRTC handshake
	var expired_cids: Array = []
	for cid in _pending_peer_timers.keys():
		_pending_peer_timers[cid] = float(_pending_peer_timers[cid]) - delta
		if float(_pending_peer_timers[cid]) <= 0.0:
			expired_cids.append(cid)
	for cid in expired_cids:
		_pending_peer_timers.erase(cid)
		if not players.has(cid):
			if _rtc_peer != null:
				_rtc_peer.remove_peer(cid)
			if _peer_connections.has(cid):
				_peer_connections[cid].close()
				_peer_connections.erase(cid)
			_refill_host_offers()

	if _in_race:
		return

	var newly_ready := false
	for oid in _host_offers.keys():
		var o: Dictionary = _host_offers[oid]
		var pc: WebRTCPeerConnection = o["pc"]
		if pc != null:
			pc.poll()
		if not o["ready"] and not String(o["sdp"]).is_empty():
			o["gather_timer"] = float(o["gather_timer"]) - delta
			if pc.get_gathering_state() == WebRTCPeerConnection.GATHERING_STATE_COMPLETE or float(o["gather_timer"]) <= 0.0:
				o["ready"] = true
				newly_ready = true

	if newly_ready:
		var now := Time.get_ticks_msec() / 1000.0
		for tr in _trackers:
			if tr["ws"].get_ready_state() == WebSocketPeer.STATE_OPEN:
				_send_host_announce(tr)
				tr["announced"] = true
				tr["last_announce"] = now


func _has_ready_host_offer() -> bool:
	for oid in _host_offers.keys():
		if _host_offers[oid]["ready"] and not _host_offers[oid]["used"]:
			return true
	return false


func _send_host_announce(tr: Dictionary) -> void:
	var offers_payload: Array = []
	for oid in _host_offers.keys():
		var o: Dictionary = _host_offers[oid]
		if o["ready"] and not o["used"]:
			offers_payload.append({
				"offer_id": oid,
				"offer": {
					"type": "offer",
					"sdp": o["sdp"],
				},
			})
	if offers_payload.is_empty():
		return

	var msg := {
		"action": "announce",
		"info_hash": _info_hash,
		"peer_id": _local_tracker_id,
		"numwant": offers_payload.size(),
		"uploaded": 0,
		"downloaded": 0,
		"left": 1,
		"offers": offers_payload,
	}
	tr["ws"].send_text(JSON.stringify(msg))


# --- Client Join Flow ---

func _send_client_announce(tr: Dictionary) -> void:
	var msg := {
		"action": "announce",
		"info_hash": _info_hash,
		"peer_id": _local_tracker_id,
		"numwant": 5,
		"uploaded": 0,
		"downloaded": 0,
		"left": 1,
	}
	tr["ws"].send_text(JSON.stringify(msg))


func _poll_client_join(delta: float) -> void:
	if _handshake_complete:
		return

	_join_timer -= delta
	if _join_timer <= 0.0:
		leave_room()
		emit_signal("connection_failed", "Raum nicht gefunden oder Zeitüberschreitung. Prüfe den Raumcode oder die Netzwerkverbindung.")
		return

	if _client_pc != null:
		_client_pc.poll()
		if not _client_answer_sent and not _client_answer_sdp.is_empty():
			_client_gather_timer -= delta
			if _client_pc.get_gathering_state() == WebRTCPeerConnection.GATHERING_STATE_COMPLETE or _client_gather_timer <= 0.0:
				_send_client_answer()


func _handle_tracker_message(raw: String, _tr: Dictionary) -> void:
	var parsed = JSON.parse_string(raw)
	if not (parsed is Dictionary):
		return

	if _is_host_role:
		# Host receives an answer from a joining client
		if parsed.has("answer") and parsed.has("offer_id"):
			var oid := String(parsed["offer_id"])
			if not _host_offers.has(oid):
				return
			var o: Dictionary = _host_offers[oid]
			if o["used"]:
				return
			var ans = parsed["answer"]
			if ans is Dictionary and ans.has("sdp"):
				o["used"] = true
				var pc: WebRTCPeerConnection = o["pc"]
				var cid: int = o["client_id"]
				_peer_connections[cid] = pc
				_pending_peer_timers[cid] = PEER_CONNECT_TIMEOUT
				pc.set_remote_description("answer", String(ans["sdp"]))
				_host_offers.erase(oid)
				_refill_host_offers()
	else:
		# Client receives an offer from the host
		if _client_pc == null and parsed.has("offer") and parsed.has("offer_id") and parsed.has("peer_id"):
			var oid := String(parsed["offer_id"])
			var host_tid := String(parsed["peer_id"])
			var assigned_id := _parse_client_id_from_offer_id(oid)
			if assigned_id < 2:
				return
			var off = parsed["offer"]
			if not (off is Dictionary and off.has("sdp")):
				return

			_local_peer_id = assigned_id
			_client_offer_id = oid
			_client_host_tracker_id = host_tid
			_client_answer_sdp = ""
			_client_answer_sent = false

			_rtc_peer = WebRTCMultiplayerPeer.new()
			var err := _rtc_peer.create_client(_local_peer_id)
			if err != OK:
				leave_room()
				emit_signal("connection_failed", "WebRTC-Client konnte nicht erstellt werden.")
				return
			multiplayer.multiplayer_peer = _rtc_peer

			_client_pc = WebRTCPeerConnection.new()
			err = _client_pc.initialize(get_ice_config())
			if err != OK:
				leave_room()
				emit_signal("connection_failed", "WebRTC-Verbindung konnte nicht initialisiert werden.")
				return

			_rtc_peer.add_peer(_client_pc, 1)

			_client_pc.session_description_created.connect(func(type: String, sdp: String):
				if type == "answer" and _client_pc != null:
					_client_pc.set_local_description(type, sdp)
					_client_answer_sdp = sdp
					_client_gather_timer = ICE_GATHER_TIMEOUT
			)
			_client_pc.ice_candidate_created.connect(func(media: String, index: int, cand_name: String):
				if not _client_answer_sent and not _client_answer_sdp.is_empty():
					_client_answer_sdp = _append_ice_candidate_to_sdp(_client_answer_sdp, media, index, cand_name)
					if cand_name.find("typ srflx") >= 0 or cand_name.find("typ relay") >= 0:
						_client_gather_timer = minf(_client_gather_timer, ICE_SRFLX_GRACE)
			)

			_client_pc.set_remote_description("offer", String(off["sdp"]))
			emit_signal("connection_status_changed", "Host gefunden! Baue WebRTC-Verbindung auf...")


func _send_client_answer() -> void:
	_client_answer_sent = true
	var msg := {
		"action": "announce",
		"info_hash": _info_hash,
		"peer_id": _local_tracker_id,
		"to_peer_id": _client_host_tracker_id,
		"offer_id": _client_offer_id,
		"answer": {
			"type": "answer",
			"sdp": _client_answer_sdp,
		},
	}
	var payload := JSON.stringify(msg)
	for tr in _trackers:
		if tr["ws"].get_ready_state() == WebSocketPeer.STATE_OPEN:
			tr["ws"].send_text(payload)


# --- Godot MultiplayerAPI Callbacks ---

func _on_mp_peer_connected(peer_id: int) -> void:
	if _is_host_role:
		_pending_peer_timers.erase(peer_id)
		if not players.has(peer_id):
			players[peer_id] = {
				"name": "Spieler %d" % peer_id,
				"duck_index": peer_id % GameData.ducks.size(),
				"boat_index": peer_id % GameData.boats.size(),
				"ready": false,
			}
		ai_count = get_effective_ai_count()
		_broadcast_lobby_state()
		emit_signal("lobby_updated")


func _on_mp_peer_disconnected(peer_id: int) -> void:
	if _is_host_role:
		var p_name := String(players.get(peer_id, {}).get("name", "Spieler"))
		players.erase(peer_id)
		_loaded_peers.erase(peer_id)
		if _peer_connections.has(peer_id):
			_peer_connections[peer_id].close()
			_peer_connections.erase(peer_id)
		_broadcast_lobby_state()
		emit_signal("lobby_updated")
		if _in_race:
			emit_signal("player_left_mid_race", peer_id, p_name)
			if not _race_sync_started:
				_mark_peer_loaded(1)
		else:
			_refill_host_offers()


func _on_mp_connected_to_server() -> void:
	_handshake_complete = true
	_close_trackers() # Client no longer needs signaling trackers once connected
	emit_signal("connection_status_changed", "Verbunden mit Raum %s!" % room_code)
	_rpc_submit_player_info.rpc_id(1, local_player_name, GameData.selected_duck_index, GameData.selected_boat_index, local_ready)


func _on_mp_connection_failed() -> void:
	leave_room()
	emit_signal("connection_failed", "Verbindung zum Host fehlgeschlagen (NAT/Firewall). Bei Mobilfunk ggf. TURN-Server eintragen.")


func _on_mp_server_disconnected() -> void:
	var was_mp := is_multiplayer
	leave_room()
	if was_mp:
		emit_signal("host_disconnected")


# --- Lobby RPCs ---

@rpc("any_peer", "call_remote", "reliable")
func _rpc_submit_player_info(p_name: String, duck_idx: int, boat_idx: int, is_ready: bool) -> void:
	if not _is_host_role:
		return
	var sender := multiplayer.get_remote_sender_id()
	if sender <= 0:
		return
	var safe_name := p_name.strip_edges().left(18)
	if safe_name.is_empty():
		safe_name = "Spieler %d" % sender
	players[sender] = {
		"name": safe_name,
		"duck_index": clampi(duck_idx, 0, GameData.ducks.size() - 1),
		"boat_index": clampi(boat_idx, 0, GameData.boats.size() - 1),
		"ready": is_ready,
	}
	_broadcast_lobby_state()
	emit_signal("lobby_updated")


@rpc("any_peer", "call_remote", "reliable")
func _rpc_set_ready(is_ready: bool) -> void:
	if not _is_host_role:
		return
	var sender := multiplayer.get_remote_sender_id()
	if sender <= 0 or not players.has(sender):
		return
	players[sender]["ready"] = is_ready
	_broadcast_lobby_state()
	emit_signal("lobby_updated")


@rpc("any_peer", "call_remote", "reliable")
func _rpc_notify_scene_loaded() -> void:
	if not _is_host_role:
		return
	var sender := multiplayer.get_remote_sender_id()
	if sender > 0:
		_mark_peer_loaded(sender)


@rpc("authority", "call_local", "reliable")
func _rpc_all_players_loaded() -> void:
	_race_sync_started = true
	emit_signal("all_players_loaded")


func _broadcast_lobby_state() -> void:
	if not _is_host_role or multiplayer.multiplayer_peer == null:
		return
	_rpc_sync_lobby.rpc(players, GameData.selected_track_index, GameData.selected_ai_difficulty, get_effective_ai_count())


@rpc("authority", "call_remote", "reliable")
func _rpc_sync_lobby(p_players: Dictionary, track_idx: int, ai_diff: int, p_ai_count: int) -> void:
	players = p_players
	GameData.selected_track_index = clampi(track_idx, 0, GameData.tracks.size() - 1)
	GameData.selected_ai_difficulty = clampi(ai_diff, 0, GameData.ai_difficulties.size() - 1)
	ai_count = clampi(p_ai_count, 0, get_max_ai_count())
	emit_signal("lobby_updated")


@rpc("authority", "call_local", "reliable")
func _rpc_begin_race(config: Dictionary) -> void:
	_in_race = true
	GameData.selected_track_index = clampi(int(config.get("track_index", 0)), 0, GameData.tracks.size() - 1)
	GameData.selected_ai_difficulty = clampi(int(config.get("ai_difficulty", 1)), 0, GameData.ai_difficulties.size() - 1)
	if config.has("players"):
		players = config["players"]
	ai_count = clampi(int(config.get("ai_count", 0)), 0, get_max_ai_count())
	emit_signal("race_starting", config)


# --- Helpers ---

func _generate_room_code() -> String:
	var out := ""
	for i in range(ROOM_CODE_LENGTH):
		out += ROOM_CODE_ALPHABET[randi() % ROOM_CODE_ALPHABET.length()]
	return out


func _sanitize_room_code(raw: String) -> String:
	var up := raw.strip_edges().to_upper()
	var clean := ""
	for i in range(up.length()):
		var ch := up.substr(i, 1)
		if ROOM_CODE_ALPHABET.find(ch) >= 0:
			clean += ch
	return clean


func _generate_tracker_peer_id() -> String:
	# Exactly 20 ASCII characters
	return "-ER0100-" + _random_alnum(12)


func _random_alnum(length: int) -> String:
	const CHARS := "abcdefghijklmnopqrstuvwxyzABCDEFGHIJKLMNOPQRSTUVWXYZ0123456789"
	var s := ""
	for i in range(length):
		s += CHARS[randi() % CHARS.length()]
	return s


func _parse_client_id_from_offer_id(oid: String) -> int:
	# Format: "er_p<id>_<rand>"
	if not oid.begins_with("er_p"):
		return -1
	var parts := oid.split("_")
	if parts.size() < 3:
		return -1
	var num_str := parts[1].substr(1)
	if not num_str.is_valid_int():
		return -1
	return int(num_str)


func _append_ice_candidate_to_sdp(sdp: String, _media: String, _index: int, cand_name: String) -> String:
	if sdp.is_empty() or cand_name.is_empty():
		return sdp
	var line := cand_name.strip_edges()
	if not line.begins_with("a="):
		line = "a=" + line
	if sdp.find(line) >= 0:
		return sdp
	var nl := "\r\n" if sdp.find("\r\n") >= 0 else "\n"
	if sdp.ends_with(nl):
		return sdp + line + nl
	return sdp + nl + line + nl
