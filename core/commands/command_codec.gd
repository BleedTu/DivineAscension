class_name CommandCodec
extends RefCounted
## Turns stored command dictionaries (from saves and replays) back into [Command]s.
## Every command type is listed here.


## Returns the command, or null when the type is unknown.
static func from_dict(data: Dictionary) -> Command:
	match DictRead.get_string(data, "type"):
		MoveCommand.TYPE:
			return MoveCommand.from_fields(data)
		DiveCommand.TYPE:
			return DiveCommand.from_fields(data)
		OfferRelicCommand.TYPE:
			return OfferRelicCommand.from_fields(data)
		GroupMoveCommand.TYPE:
			return GroupMoveCommand.from_fields(data)
		PlanWayCommand.TYPE:
			return PlanWayCommand.from_fields(data)
		PlanBuildingCommand.TYPE:
			return PlanBuildingCommand.from_fields(data)
		TransferUnitsCommand.TYPE:
			return TransferUnitsCommand.from_fields(data)
		UndoTransferCommand.TYPE:
			return UndoTransferCommand.from_fields(data)
		HireMercenaryCommand.TYPE:
			return HireMercenaryCommand.from_fields(data)
		EndTurnCommand.TYPE:
			return EndTurnCommand.from_fields(data)
		BuildShipCommand.TYPE:
			return BuildShipCommand.from_fields(data)
		PirateDealCommand.TYPE:
			return PirateDealCommand.from_fields(data)
		StopRiteCommand.TYPE:
			return StopRiteCommand.from_fields(data)
		AtoneCommand.TYPE:
			return AtoneCommand.from_fields(data)
		RaiseCaravanCommand.TYPE:
			return RaiseCaravanCommand.from_fields(data)
		RecruitCommand.TYPE:
			return RecruitCommand.from_fields(data)
		CastRitualCommand.TYPE:
			return CastRitualCommand.from_fields(data)
		EquipItemCommand.TYPE:
			return EquipItemCommand.from_fields(data)
		UseItemCommand.TYPE:
			return UseItemCommand.from_fields(data)
		TakeItemsCommand.TYPE:
			return TakeItemsCommand.from_fields(data)
		GiveItemCommand.TYPE:
			return GiveItemCommand.from_fields(data)
		SetSpellsCommand.TYPE:
			return SetSpellsCommand.from_fields(data)
		DismissUnitsCommand.TYPE:
			return DismissUnitsCommand.from_fields(data)
		SetFormationCommand.TYPE:
			return SetFormationCommand.from_fields(data)
		SetHotkeysCommand.TYPE:
			return SetHotkeysCommand.from_fields(data)
		SetBattleOrderCommand.TYPE:
			return SetBattleOrderCommand.from_fields(data)
		ArrangeArmyCommand.TYPE:
			return ArrangeArmyCommand.from_fields(data)
		PlaceUnitsCommand.TYPE:
			return PlaceUnitsCommand.from_fields(data)
		BuildCommand.TYPE:
			return BuildCommand.from_fields(data)
		WorkCommand.TYPE:
			return WorkCommand.from_fields(data)
		CultOrderCommand.TYPE:
			return CultOrderCommand.from_fields(data)
		LeviathanCommand.TYPE:
			return LeviathanCommand.from_fields(data)
		InfiltrateCommand.TYPE:
			return InfiltrateCommand.from_fields(data)
		ChangingCommand.TYPE:
			return ChangingCommand.from_fields(data)
		SetHungerCommand.TYPE:
			return SetHungerCommand.from_fields(data)
		SetShareCommand.TYPE:
			return SetShareCommand.from_fields(data)
		GrowCommand.TYPE:
			return GrowCommand.from_fields(data)
		SetCaravansCommand.TYPE:
			return SetCaravansCommand.from_fields(data)
		SetStandingCommand.TYPE:
			return SetStandingCommand.from_fields(data)
		SetTaxCommand.TYPE:
			return SetTaxCommand.from_fields(data)
		ChooseRulerCommand.TYPE:
			return ChooseRulerCommand.from_fields(data)
		GiveInCommand.TYPE:
			return GiveInCommand.from_fields(data)
		JudgeCommand.TYPE:
			return JudgeCommand.from_fields(data)
		EndReignCommand.TYPE:
			return EndReignCommand.from_fields(data)
		DebugCommand.TYPE:
			return DebugCommand.from_fields(data)
		DeclareWarCommand.TYPE:
			return DeclareWarCommand.from_fields(data)
		ImperialCommand.TYPE:
			return ImperialCommand.from_fields(data)
	return null
