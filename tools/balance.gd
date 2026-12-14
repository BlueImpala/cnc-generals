extends SceneTree
## Computer-vs-computer balance runs (Module 27). Plays whole Normal-vs-Normal games headless and prints one
## result line per game, then a summary of win rates per faction pairing.
##   tools/balance.sh [factions=alliance,federation,rebels] [maps=desert_crossing,...] [seeds=1,2] [level=normal]
##                    [limit=2400] [only=rebels] [fog=1]   (only: pairings that include this faction;
##                    fog=0 plays without fog of war)
## A game that isn't over by `limit` game seconds goes to whoever has destroyed more value.

func _initialize() -> void:
	_main.call_deferred()


func _main() -> void:
	var runner: RefCounted = load("res://tools/balance_runner.gd").new()
	await runner.run(self)
	quit(0)
