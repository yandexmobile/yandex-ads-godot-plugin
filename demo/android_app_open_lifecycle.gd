extends RefCounted

signal activity_stopped(at: int)
signal activity_resumed(at: int)

var _runtime: Object
var _activity: JavaObject
var _lifecycle: JavaObject
var _observer: JavaObject


func start() -> bool:
	_runtime = Engine.get_singleton("AndroidRuntime")
	if _runtime == null:
		return false
	_activity = _runtime.getActivity()
	if _activity == null:
		return false
	_lifecycle = _activity.getLifecycle()
	_observer = JavaClassWrapper.create_proxy(self, ["androidx.lifecycle.LifecycleEventObserver"])
	if _lifecycle == null or _observer == null:
		return false
	_change_observation(true)
	return true


func stop() -> void:
	if _lifecycle != null and _observer != null:
		_change_observation(false)


func _change_observation(add: bool) -> void:
	# The Runnable retains this receiver until registration or removal runs on the UI thread.
	var receiver := self
	var change := func() -> void:
		if add:
			receiver._lifecycle.addObserver(receiver._observer)
		else:
			receiver._lifecycle.removeObserver(receiver._observer)
	_activity.runOnUiThread(_runtime.createRunnableFromGodotCallable(change))


func onStateChanged(owner: JavaObject, event: JavaObject) -> void:
	if not _activity.equals(owner):
		return
	var state: String = event.name()
	if state == "ON_STOP" or state == "ON_RESUME":
		_deliver.call_deferred(state, Time.get_ticks_usec())


func _deliver(state: String, at: int) -> void:
	if state == "ON_STOP":
		activity_stopped.emit(at)
	else:
		activity_resumed.emit(at)
