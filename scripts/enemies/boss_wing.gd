class_name BossWing
extends BossComponent
## A few ordinary ships that fly in each time a boss shuts again. They shield nothing: they are there
## to be thrown at it, burned next to it and used to keep a chain going. Bosses with an escort of
## their own bring none.

const WARNING := 0.9
const SHIP_GAP := 0.15
const ENOUGH := 3              ## still around: no new ones

## By stage, by name (Encounters.SHIPS). An empty stage: it flies alone.
var waves: Array[Dictionary] = []
## Only when a stage begins, not after every run it closed.
var once_a_stage: bool = false


func call_in() -> void:
	var arena := get_tree().current_scene as Arena
	if arena == null or boss.phase >= waves.size() or Enemy.alive(self).size() - 1 >= ENOUGH:
		return
	for ship: String in waves[boss.phase]:
		for k in int(waves[boss.phase][ship]):
			_bring(arena, Encounters.ship_data(ship))
			await get_tree().create_timer(SHIP_GAP, false).timeout


func _bring(arena: Arena, data: EnemyData) -> void:
	var ship := await arena.spawner.call_in(data, WARNING)
	if ship != null and (boss.is_dead or boss.mode == TornBoss.Mode.FINISH or boss.mode == TornBoss.Mode.DYING):
		ship.leave()   # it came too late
