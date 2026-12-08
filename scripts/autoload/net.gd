extends Node
## Connects to or hosts a Shard. The server is authoritative for HP, damage,
## deaths and Brands; each client owns its own movement and inputs.

signal status_changed(text: String)

const DEFAULT_PORT := 24680
const MAX_PLAYERS := 50
const WORLD_SCENE := "res://scenes/world.tscn"
const MENU_SCENE := "res://scenes/main_menu.tscn"

var dedicated := false
var last_error := ""
## Peers whose world has finished loading. Entities and effects are only
## replicated to these, so a joining client never gets packets for nodes it
## hasn't built yet.
var ready_peers := {}


func peer_visible(peer: int) -> bool:
	return peer == 1 or ready_peers.has(peer)


## Every MultiplayerSynchronizer in the game uses this filter.
func make_sync(sync_name: String, cfg: SceneReplicationConfig) -> MultiplayerSynchronizer:
	var s := MultiplayerSynchronizer.new()
	s.name = sync_name
	s.replication_config = cfg
	s.public_visibility = true   # filters below narrow this down
	s.add_visibility_filter(peer_visible)
	return s


func _ready() -> void:
	multiplayer.connected_to_server.connect(_on_connected)
	multiplayer.connection_failed.connect(_on_failed)
	multiplayer.server_disconnected.connect(_on_server_gone)
	# Dedicated server: godot --headless -- --server [--port 24680]
	var args := OS.get_cmdline_user_args()
	if "--server" in args:
		dedicated = true
		var port := DEFAULT_PORT
		var i := args.find("--port")
		if i != -1 and i + 1 < args.size():
			port = int(args[i + 1])
		host.call_deferred(port)


func host(port: int = DEFAULT_PORT) -> bool:
	var peer := ENetMultiplayerPeer.new()
	var err := peer.create_server(port, MAX_PLAYERS)
	if err != OK:
		last_error = "Could not open port %d (error %d)" % [port, err]
		status_changed.emit(last_error)
		return false
	multiplayer.multiplayer_peer = peer
	print("[Shard] Hosting on port %d%s" % [port, " (dedicated)" if dedicated else ""])
	get_tree().change_scene_to_file(WORLD_SCENE)
	return true


func join(ip: String, port: int = DEFAULT_PORT) -> bool:
	var peer := ENetMultiplayerPeer.new()
	var err := peer.create_client(ip, port)
	if err != OK:
		last_error = "Could not start connection (error %d)" % err
		status_changed.emit(last_error)
		return false
	multiplayer.multiplayer_peer = peer
	status_changed.emit("Connecting to %s:%d..." % [ip, port])
	return true


func leave() -> void:
	ready_peers.clear()
	if multiplayer.multiplayer_peer:
		multiplayer.multiplayer_peer.close()
	multiplayer.multiplayer_peer = OfflineMultiplayerPeer.new()
	get_tree().change_scene_to_file(MENU_SCENE)


func _on_connected() -> void:
	status_changed.emit("Connected.")
	get_tree().change_scene_to_file(WORLD_SCENE)


func _on_failed() -> void:
	multiplayer.multiplayer_peer = OfflineMultiplayerPeer.new()
	last_error = "Could not reach that Shard."
	status_changed.emit(last_error)


func _on_server_gone() -> void:
	last_error = "The Shard closed."
	multiplayer.multiplayer_peer = OfflineMultiplayerPeer.new()
	get_tree().change_scene_to_file(MENU_SCENE)
