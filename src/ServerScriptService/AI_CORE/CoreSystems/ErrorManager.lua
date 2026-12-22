--!nonstrict
--[[
	ErrorManager — création et journal des erreurs structurées.

	API :
		ErrorManager.new(clock?)                       -> ErrorManager
		:Create(code, message, moduleName?, context?, step?) -> ErrorRecord   (journalisée)
		:FromException(err, moduleName?, step?)        -> ErrorRecord   (pour les pcall)
		:GetLog(limit?)                                -> { ErrorRecord }
		:Clear()
]]

local Shared = game:GetService("ReplicatedStorage"):WaitForChild("AI_CORE_Shared")
local Constants = require(Shared:WaitForChild("Constants"))

local MAX_LOG = 200

local ErrorManager = {}
ErrorManager.__index = ErrorManager

function ErrorManager.new(clock)
	return setmetatable({
		_clock = clock or os.time,
		_log = {},
	}, ErrorManager)
end

function ErrorManager:Create(code, message, moduleName, context, step)
	local record = {
		code = tostring(code),
		message = tostring(message),
		module = moduleName,
		step = step,
		time = self._clock(),
		context = context,
	}
	table.insert(self._log, record)
	if #self._log > MAX_LOG then
		table.remove(self._log, 1)
	end
	return record
end

function ErrorManager:FromException(err, moduleName, step)
	return self:Create(Constants.ErrorCode.StepException, tostring(err), moduleName, nil, step)
end

function ErrorManager:GetLog(limit)
	local n = #self._log
	local from = limit and math.max(1, n - limit + 1) or 1
	local out = {}
	for i = from, n do
		table.insert(out, self._log[i])
	end
	return out
end

function ErrorManager:Clear()
	table.clear(self._log)
end

return ErrorManager
