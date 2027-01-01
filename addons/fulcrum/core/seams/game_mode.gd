@abstract class_name FcGameMode
extends Node
## Base class for the main script of a game.
##
## [code]game.json[/code] names the script in [code]mode[/code], and the shell ([FcMain]) creates it
## and adds it to the tree. The shell owns the window, the settings and the clock. The mode creates the
## world and its views as child nodes, handles input and advances the simulation in [method step].

## Called once, when the shell is ready and this node is in the tree. [param main] is the shell, an
## [FcMain].
@abstract func enter(main: Node) -> void


## Returns [code]true[/code] while game time passes.
func is_running() -> bool:
	return false


## Returns [code]true[/code] while the view still waits for a file. No step runs until it is ready, and
## play scripts do not count the time.
func is_reading() -> bool:
	return false


## Returns [code]true[/code] if the next step may run now. Override it to let time pass without
## steps, for example in a menu backdrop. The steps that are due meanwhile add up in
## [member FcMain.owed].
func may_step() -> bool:
	return is_running()


## Advances the game by one step, 1/60 second.
func step() -> void:
	pass
