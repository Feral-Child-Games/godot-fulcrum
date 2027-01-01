class_name FcModelShelf
extends RefCounted
## Loads models in two threads, so that the game never waits for a file. Ask for a model early with
## [method want]; [method find] returns it once it is loaded.
##
## One thread loads the models of ships. The other does what can wait: models for a close-up, and
## the pieces of a hull, which come first if a ship with that hull blows up. Call all methods in the
## main thread.

var _bringer: Thread                ## Loads the models.
var _worker: Thread                 ## Does what can wait.
var _to_bring := Semaphore.new()
var _to_work := Semaphore.new()
var _lock := Mutex.new()
var _orders: Dictionary[String, FcModelOrder] = {} ## Every model that is wanted, by its key.
var _queue: Array[String] = []      ## Keys of the models that are still to be loaded, in order.
## The same for the second thread: close-up models, and orders for [member FcHullModel.beneath]
## only.
var _near: Array[String] = []
## The loaded models. [code]null[/code] for a file that cannot be read.
var _done: Dictionary[String, FcHullModel] = {}
var _whole: Array[String] = []      ## Keys of models whose pieces are still to be made.
var _gone: Array[FcHullModel] = []  ## Models that the second thread frees, because that takes time.
var _choice: Array[String] = []     ## Keys that only [method choose] has asked for.
var _upkeep := FcUpkeep.new()
var _is_closing := false


## Frees the models that have not been wanted lately. Call it once everything that a new visit needs
## has been wanted.
func let_go() -> void:
	_lock.lock()
	for key: String in _upkeep.unwanted():
		if _orders.has(key) and not _done.has(key) and key not in _queue:
			_upkeep.want(key)           # it is being loaded now
			continue
		if _done.get(key):
			_gone.append(_done[key])
		_drop(key)
	_lock.unlock()
	_to_work.post()


## Removes a model from all lists.
func _drop(key: String) -> void:
	for shelf: Variant in [_orders, _done, _whole, _queue, _near]:
		shelf.erase(key)


## Starts to load a model, if it is not there yet.
func want(order: FcModelOrder) -> void:
	var key := order.key()
	_upkeep.want(key)
	_choice.erase(key)
	_ask(key, order)


## Puts an order in its queue. The first one starts the threads.
func _ask(key: String, order: FcModelOrder) -> void:
	if _orders.has(key):
		return
	_lock.lock()
	_orders[key] = order
	(_near if order.is_close_up or order.is_beneath else _queue).append(key)
	_lock.unlock()
	if not _bringer:
		FcViewMaterials.noise()           # created here once, not by both threads
		_bringer = Thread.new()
		_bringer.start(_bring)
		_worker = Thread.new()
		_worker.start(_work)
	(_to_work if order.is_close_up or order.is_beneath else _to_bring).post()


## Loads these models before all others, the first one first. For a list that the player goes
## through. Models that an earlier call asked for and that are still in the queue are not loaded.
func choose(orders: Array[FcModelOrder]) -> void:
	var keys: Array[String] = []
	for order in orders:
		keys.append(order.key())
	_lock.lock()
	for old in _choice:
		if old not in keys and old in _queue:
			_drop(old)
	_lock.unlock()
	_choice.assign(_choice.filter(func(old: String) -> bool: return old in keys))
	for i in orders.size():
		_upkeep.want(keys[i])
		if not _orders.has(keys[i]):
			_choice.append(keys[i])
			_ask(keys[i], orders[i])
	bring_first(keys)


## Moves models that have been asked for to the front of the queue.
func bring_first(keys: Array[String]) -> void:
	_lock.lock()
	for i in range(keys.size() - 1, -1, -1):
		if keys[i] in _queue:
			_queue.erase(keys[i])
			_queue.push_front(keys[i])
	_lock.unlock()


## Returns [code]true[/code] once a model is loaded, or its file has turned out to be unreadable.
func has(key: String) -> bool:
	_lock.lock()
	var found := _done.has(key)
	_lock.unlock()
	return found


## Returns a model, or [code]null[/code] if it is not loaded yet or its file cannot be read.
func find(key: String) -> FcHullModel:
	_lock.lock()
	var found: FcHullModel = _done.get(key)
	_lock.unlock()
	if found:
		found.dress()
	return found


## Returns what is wrong with the file of a model, or an empty string. Call it once [method has]
## returns [code]true[/code].
func wrong_with(key: String) -> String:
	return _orders[key].wrong if _orders.has(key) else ""


## Returns a model and removes it, so that the caller owns it. Call it once [method has] returns
## [code]true[/code].
func pick_up(key: String) -> FcHullModel:
	_lock.lock()
	var found := _done[key]
	_drop(key)
	_lock.unlock()
	return found


## Cancels an order, or frees its model if it is loaded.
func leave(key: String) -> void:
	_lock.lock()
	if _done.get(key):
		_gone.append(_done[key])
	_drop(key)
	_lock.unlock()
	_to_work.post()


## Forgets all models and orders, for another campaign. A model that is being loaded is dropped
## later.
func forget() -> void:
	_lock.lock()
	_gone.append_array(_done.values())
	for shelf: Variant in [_orders, _done, _whole, _queue, _near]:
		shelf.clear()
	_lock.unlock()
	_choice.clear()


## Stops the threads and frees all models. Call it before the game quits.
func close() -> void:
	forget()
	_is_closing = true
	_to_bring.post()
	_to_work.post()
	for thread: Thread in [_bringer, _worker]:
		if thread:
			FcOurThreads.wait_for(thread)
	_bringer = null
	_worker = null


## Runs in the first thread.
func _bring() -> void:
	while true:
		_to_bring.wait()
		_lock.lock()
		var key: String = "" if _queue.is_empty() else _queue.pop_front()
		var order: FcModelOrder = _orders.get(key)
		_lock.unlock()
		if _is_closing:
			break
		if not order:                   # it is no longer wanted
			continue
		var made := order.bring()
		var close: Array[Array] = []
		if made:
			close = made.seen_close()
		_put_there(key, order, made)
		_to_work.post()
		for each in close:              # the model is already in use by now, and this can take long
			FcRehearsal.know(each[0], each[1])


## Stores a loaded model, unless its order has been dropped.
func _put_there(key: String, order: FcModelOrder, made: FcHullModel) -> void:
	_lock.lock()
	if _orders.get(key) == order:
		_done[key] = made
		if made and made.is_whole():
			_whole.append(key)
	_lock.unlock()


## Runs in the second thread.
func _work() -> void:
	while not _is_closing:
		_lock.lock()
		var lost := _whole.find_custom(func(key: String) -> bool: return _done[key].is_lost)
		var key: String = _near.pop_front() if _near and lost < 0 else ""
		var order: FcModelOrder = _orders.get(key)
		var apart: FcHullModel = _done[_whole.pop_at(maxi(lost, 0))] if _whole and not order else null
		var gone := _gone
		_gone = []
		_lock.unlock()
		gone.clear()
		if order:
			_put_there(key, order, order.bring())
		elif apart:
			apart.work_out_pieces(apart.surfaces.size())
		else:
			_to_work.wait()
