class_name BuildingSimulation
extends RefCounted

## Règles communes aux bâtiments vivants et à leur représentation sauvegardée.
static func advance_queue(queue: Array, work_seconds: float) -> Array[Dictionary]:
	var completed: Array[Dictionary] = []
	var remaining := maxf(0.0, work_seconds)
	while not queue.is_empty():
		var head: Dictionary = queue[0]
		var left := maxf(0.0, float(head.get("time_left", 0.0)))
		if left > remaining:
			head["time_left"] = left - remaining
			break
		remaining -= left
		completed.append(queue.pop_front())
	return completed


static func grant_completed(completed: Array[Dictionary]) -> void:
	for head in completed:
		if String(head.get("kind", "")) == "resource":
			ResourceManager.grant(String(head.get("unit_id", "")), 1.0)
		else:
			ArmyManager.grant_unit(String(head.get("unit_id", "")), 1)


static func produce(data: BuildingData, requested: float) -> float:
	var resource := data.produces_resource
	var amount := minf(maxf(0.0, requested), maxf(0.0, ResourceManager.get_cap(resource) - ResourceManager.get_amount(resource)))
	for input_id in data.consumes_resources:
		var ratio := float(data.consumes_resources[input_id])
		if ratio > 0.0:
			amount = minf(amount, maxf(0.0, ResourceManager.get_amount(String(input_id))) / ratio)
	if amount <= 0.0:
		return 0.0
	for input_id in data.consumes_resources:
		var ratio := maxf(0.0, float(data.consumes_resources[input_id]))
		ResourceManager.amounts[String(input_id)] = ResourceManager.get_amount(String(input_id)) - amount * ratio
	ResourceManager.amounts[resource] = ResourceManager.get_amount(resource) + amount
	return amount
