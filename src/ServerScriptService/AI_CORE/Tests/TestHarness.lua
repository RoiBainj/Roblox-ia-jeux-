--!nonstrict
--[[
	TestHarness — mini framework de tests (exécutable dans Roblox Studio, sans dépendance externe).

	local h = TestHarness.new("Nom de suite")
	h:test("description", function() h.eq(a, b) end)
	h:run() -> { name, passed, failed, failures = { {name, message} } }
]]

local TestHarness = {}
TestHarness.__index = TestHarness

function TestHarness.new(suiteName)
	local self = setmetatable({ name = suiteName, _tests = {} }, TestHarness)
	self.eq = function(actual, expected, label)
		if actual ~= expected then
			error(("%s attendu %s, obtenu %s"):format(label or "valeur", tostring(expected), tostring(actual)), 2)
		end
	end
	self.ok = function(cond, label)
		if not cond then
			error(label or "condition fausse", 2)
		end
	end
	self.no = function(cond, label)
		if cond then
			error(label or "condition vraie (attendue fausse)", 2)
		end
	end
	self.hasCode = function(err, code)
		if type(err) ~= "table" or err.code ~= code then
			error(
				("code d'erreur attendu %s, obtenu %s"):format(
					code,
					type(err) == "table" and tostring(err.code) or tostring(err)
				),
				2
			)
		end
	end
	self.contains = function(list, value, label)
		if not table.find(list, value) then
			error(("%s : %s absent"):format(label or "liste", tostring(value)), 2)
		end
	end
	return self
end

function TestHarness:test(description, fn)
	table.insert(self._tests, { name = description, fn = fn })
end

function TestHarness:run()
	local result = { name = self.name, passed = 0, failed = 0, failures = {} }
	for _, t in ipairs(self._tests) do
		local ok, err = pcall(t.fn)
		if ok then
			result.passed += 1
		else
			result.failed += 1
			table.insert(result.failures, { name = t.name, message = tostring(err) })
		end
	end
	return result
end

return TestHarness
