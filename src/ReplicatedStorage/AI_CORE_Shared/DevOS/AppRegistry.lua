--!nonstrict
--[[
	AppRegistry — liste des applications du bureau DevOS.

	Côté client, un ModuleScript requis par plusieurs LocalScripts renvoie la même table :
	chaque script (Créer mon jeu, Mes projets, BloxHub...) s'inscrit ici et le bureau
	(AI_CORE_DevOS) les affiche dans la barre des tâches et le menu Démarrer.

		AppRegistry.register({ id, title, icon, order, mount, unmount?, size? })
			mount(container: Frame)    remplit la fenêtre à son ouverture
			unmount(container: Frame)  facultatif : appelé avant la destruction de la fenêtre
			                           (pour récupérer un panneau reparenté dedans)
		AppRegistry.get(id) -> app?
		AppRegistry.list() -> { app }  trié par order, puis par id
		AppRegistry.changed : BindableEvent (Fire(id) à chaque inscription)
		AppRegistry.new() -> registre indépendant (tests)
]]

local AppRegistry = {}

function AppRegistry.new()
	local apps = {}
	local registry = {
		changed = Instance.new("BindableEvent"),
	}

	function registry.register(app)
		assert(type(app) == "table", "AppRegistry.register : app requise")
		assert(type(app.id) == "string" and app.id ~= "", "AppRegistry.register : id requis")
		assert(type(app.title) == "string", "AppRegistry.register : title requis")
		assert(type(app.order) == "number", "AppRegistry.register : order requis")
		assert(type(app.mount) == "function", "AppRegistry.register : mount requis")
		apps[app.id] = app
		registry.changed:Fire(app.id)
		return app
	end

	function registry.get(id)
		return apps[id]
	end

	function registry.list()
		local list = {}
		for _, app in pairs(apps) do
			table.insert(list, app)
		end
		table.sort(list, function(a, b)
			if a.order ~= b.order then
				return a.order < b.order
			end
			return a.id < b.id
		end)
		return list
	end

	return registry
end

-- registre partagé par les scripts du client
local default = AppRegistry.new()
AppRegistry.register = default.register
AppRegistry.get = default.get
AppRegistry.list = default.list
AppRegistry.changed = default.changed

return AppRegistry
