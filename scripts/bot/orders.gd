class_name Orders
extends RefCounted

## Bot orders and team calls go into the match as part of a PlayerCommand,
## so they replay with the commands.

enum Kind { NONE, DEFEND_FLAG, ESCORT_ME, ATTACK_GENERATOR, COVER_ME, TAKE_FLAG, REPAIR_BASE, SET_ROLE, WAYPOINT,
	FLAG_RUN, COVER_EXIT, REPAIR_GENERATOR, ACK_CALL, PASS_TO_ME, OPEN, BOARD_MY_VEHICLE }
const NAMES := {
	Kind.DEFEND_FLAG: "Defend the flag", Kind.ESCORT_ME: "Escort me", Kind.ATTACK_GENERATOR: "Attack the generator",
	Kind.COVER_ME: "Cover me", Kind.TAKE_FLAG: "Take the flag", Kind.REPAIR_BASE: "Repair the base",
	Kind.SET_ROLE: "Set a role", Kind.WAYPOINT: "Waypoint", Kind.BOARD_MY_VEHICLE: "Board my vehicle",
}
## The orders on the menu, in order.
const MENU: Array[int] = [Kind.DEFEND_FLAG, Kind.ESCORT_ME, Kind.ATTACK_GENERATOR, Kind.COVER_ME, Kind.TAKE_FLAG, Kind.REPAIR_BASE, Kind.BOARD_MY_VEHICLE]
## Team calls. Pass to me and I'm open only go out while a teammate carries
## their flag, and Pass to me is also an order to a bot carrier.
const TEAM_CALLS: Array[int] = [Kind.FLAG_RUN, Kind.COVER_EXIT, Kind.REPAIR_GENERATOR, Kind.PASS_TO_ME, Kind.OPEN]
const CALL_NAMES := {Kind.FLAG_RUN: "I'll run the flag", Kind.COVER_EXIT: "Cover this exit",
	Kind.REPAIR_GENERATOR: "Generator needs repair", Kind.PASS_TO_ME: "Pass to me", Kind.OPEN: "I'm open"}
const CALL_MARKERS := {Kind.FLAG_RUN: "Flag run", Kind.COVER_EXIT: "Cover exit", Kind.REPAIR_GENERATOR: "Repair generator",
	Kind.PASS_TO_ME: "Pass to me", Kind.OPEN: "Open"}
const CALL_ICONS := {Kind.FLAG_RUN: "R", Kind.COVER_EXIT: "E", Kind.REPAIR_GENERATOR: "G", Kind.PASS_TO_ME: "P", Kind.OPEN: "O"}
## Roles a person in commander mode can hand out, and AUTO to give a bot
## back to the commander.
const AUTO := 15
const ROLES: Array[int] = [BotBrain.Role.OFFENCE, BotBrain.Role.DEFENCE, BotBrain.Role.LIGHT_DEFENCE, BotBrain.Role.MIDFIELD, BotBrain.Role.ESCORT, AUTO]


## SET_ROLE's argument: the bot's id, or 0 for the nearest bot, and the role.
static func role_arg(bot_id: int, role: int) -> int:
	return bot_id * 16 + role


static func arg_bot(arg: int) -> int:
	return arg / 16


static func arg_role(arg: int) -> int:
	return arg % 16


static func role_name(role: int) -> String:
	return "auto" if role == AUTO else BotBrain.ROLE_NAMES[role]
