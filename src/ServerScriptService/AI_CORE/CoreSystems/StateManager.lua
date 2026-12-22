--!nonstrict
--[[
	StateManager — machine à états des demandes. Seules les transitions listées sont permises.

	Pending     -> Running | Cancelled | Failed
	Running     -> Completed | Failed | NeedsReview | Cancelled
	NeedsReview -> Running (reprise) | Completed | Cancelled | Failed
	Failed      -> Running (reprise, si sûre)
	Completed, Cancelled : terminaux

	API :
		StateManager.new(errorManager, clock?)
		StateManager.CanTransition(from, to) -> boolean
		StateManager.IsTerminal(state)       -> boolean
		StateManager.IsActive(state)         -> boolean   (Pending ou Running)
		:Transition(request, to, reason?)    -> (true) | (false, ErrorRecord)
]]

local Shared = game:GetService("ReplicatedStorage"):WaitForChild("AI_CORE_Shared")
local Constants = require(Shared:WaitForChild("Constants"))
local S = Constants.RequestState

local TRANSITIONS = {
	[S.Pending] = { [S.Running] = true, [S.Cancelled] = true, [S.Failed] = true },
	[S.Running] = { [S.Completed] = true, [S.Failed] = true, [S.NeedsReview] = true, [S.Cancelled] = true },
	[S.NeedsReview] = { [S.Running] = true, [S.Completed] = true, [S.Cancelled] = true, [S.Failed] = true },
	[S.Failed] = { [S.Running] = true },
	[S.Completed] = {},
	[S.Cancelled] = {},
}

local StateManager = {}
StateManager.__index = StateManager

function StateManager.new(errorManager, clock)
	return setmetatable({ _errors = errorManager, _clock = clock or os.time }, StateManager)
end

function StateManager.CanTransition(from, to)
	local row = TRANSITIONS[from]
	return row ~= nil and row[to] == true
end

function StateManager.IsTerminal(state)
	return state == S.Completed or state == S.Cancelled
end

function StateManager.IsActive(state)
	return state == S.Pending or state == S.Running
end

function StateManager:Transition(request, to, reason)
	local from = request.state
	if not StateManager.CanTransition(from, to) then
		return false,
			self._errors:Create(
				Constants.ErrorCode.InvalidTransition,
				("Transition interdite %s -> %s"):format(tostring(from), tostring(to)),
				"StateManager",
				{ requestId = request.id }
			)
	end
	local now = self._clock()
	table.insert(request.history, { from = from, to = to, at = now, reason = reason })
	request.state = to
	request.updatedAt = now
	return true
end

return StateManager
