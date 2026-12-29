class_name BossView
extends BossComponent
## Keeps the boss and the player in the picture: an attack has to be seen coming. A run moves in
## closer.


func update(player: Player) -> void:
	var cam := Game.camera as FollowCamera
	if cam == null:
		return
	var to := Geo.to(player.global_position, boss.view_point())
	var near := boss.mode == TornBoss.Mode.RUN or boss.mode == TornBoss.Mode.BREAKING
	cam.frame_offset = (to * (0.35 if near else 0.45)).limit_length(5.0 if near else 11.0)
	cam.view_scale = 1.05 if near else boss.far_view


func _exit_tree() -> void:
	if is_instance_valid(Game.camera):
		var cam := Game.camera as FollowCamera
		cam.frame_offset = Vector3.ZERO
		cam.view_scale = 1.0
