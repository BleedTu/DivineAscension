class_name CommandResult
extends RefCounted
## What came of submitting a command: accepted with the events it caused, or refused with a reason the UI
## can show.

var ok: bool = false
## Why the command was refused; empty when accepted.
var reason: String = ""
var events: Array[GameEvent] = []


static func accepted(caused: Array[GameEvent] = []) -> CommandResult:
	var result: CommandResult = CommandResult.new()
	result.ok = true
	result.events = caused
	return result


static func refused(why: String) -> CommandResult:
	var result: CommandResult = CommandResult.new()
	result.reason = why
	return result
