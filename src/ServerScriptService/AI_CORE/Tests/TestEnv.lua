--!nonstrict
--[[
	TestEnv — environnement de test : Core complet, monde généré dans un dossier jetable,
	faux DataStore en mémoire, horloge et identifiants contrôlés.
]]

local Bootstrap = require(script.Parent.Parent.Bootstrap)

local TestEnv = {}

local function deepCopy(t)
	if type(t) ~= "table" then
		return t
	end
	local out = {}
	for k, v in pairs(t) do
		out[k] = deepCopy(v)
	end
	return out
end

function TestEnv.fakeDataStoreService(opts)
	opts = opts or {}
	local data = {}
	local store = {}
	-- comme le vrai DataStore : clé de 50 caractères maximum
	local function checkKey(key)
		if type(key) ~= "string" or #key > 50 or #key == 0 then
			error("KeyNameLimit: Key name exceeds the 50 character limit (" .. tostring(key) .. ")")
		end
	end
	function store:GetAsync(key)
		checkKey(key)
		if opts.failGet then
			error("GetAsync simulé en échec")
		end
		return deepCopy(data[key])
	end
	function store:SetAsync(key, value)
		checkKey(key)
		if opts.failSet then
			error("SetAsync simulé en échec")
		end
		data[key] = deepCopy(value)
	end
	function store:UpdateAsync(key, fn)
		checkKey(key)
		if opts.failUpdate then
			error("UpdateAsync simulé en échec")
		end
		local result = fn(deepCopy(data[key]))
		if result ~= nil then
			data[key] = deepCopy(result)
		end
		return deepCopy(data[key])
	end
	function store:RemoveAsync(key)
		checkKey(key)
		data[key] = nil
	end
	local service = { _data = data, _opts = opts }
	function service:GetDataStore()
		return store
	end
	function service:GetRequestBudgetForRequestType()
		return opts.budget or 100
	end
	return service
end

-- Retourne env = { core, deps, errors, parent, player(userId), clock, advance(s), cleanup() }
function TestEnv.new(overrides)
	overrides = overrides or {}
	local parent = Instance.new("Folder")
	parent.Name = "AI_CORE_TestParent"
	parent.Parent = workspace

	local now = 1000
	local counter = 0
	local service = overrides.dataStoreService or TestEnv.fakeDataStoreService()
	local built = Bootstrap.build({
		config = overrides.config
			or { DuplicateWindowSeconds = 0, MaxActiveRequestsPerUser = 1, SaveRetryDelaySeconds = 0 },
		parent = parent,
		omit = overrides.omit,
		hub = overrides.hub,
		dataStoreService = service,
		clock = function()
			return now
		end,
		idGenerator = function()
			counter += 1
			return ("test-req-%04d"):format(counter)
		end,
	})
	local env = {
		core = built.core,
		deps = built.deps,
		errors = built.errors,
		config = built.config,
		parent = parent,
		datastore = service,
		advance = function(seconds)
			now += seconds
		end,
		player = function(userId)
			return { UserId = userId or 1001 }
		end,
	}
	function env.cleanup()
		pcall(function()
			-- arrête les runtimes démarrés par ce test (sinon leurs contrôleurs restent actifs)
			local builder = env.deps.GameBuilder
			for requestId in pairs(builder._stops) do
				builder:Cleanup(requestId)
			end
		end)
		parent:Destroy()
	end
	if not overrides.skipInit then
		local ok, errs = env.core:Initialize()
		env.initOk, env.initErrors = ok, errs
	end
	return env
end

-- Exécute fn(env) puis nettoie toujours le monde de test, même en cas d'échec.
function TestEnv.with(overrides, fn)
	local env = TestEnv.new(overrides)
	local ok, err = pcall(fn, env)
	env.cleanup()
	if not ok then
		error(err, 0)
	end
end

return TestEnv
