-- Polypode Map: Map — petite carte de zone permanente (fenêtre, moteur de carte de Blizzard, options)

local ADDON_NAME, ns = ...
local P = ns.P -- Polypode, ou table locale sans lui (Locale.lua)
local Font = P.Font or function(name) return name end -- police du thème Polypode (Polypode 2.36)
local L = ns.L

-- Menu contextuel : celui de Polypode à la manette (P.ContextMenu, Polypode 2.35.0 : un menu de
-- Blizzard ouvert par un addon y est bloqué), sinon celui de Blizzard.
local function ContextMenu(owner, generator)
	if P and P.ContextMenu then
		return P.ContextMenu(owner, generator)
	end
	return MenuUtil.CreateContextMenu(owner, generator)
end

-- La carte est une instance du moteur commun aux cartes de Blizzard (MapCanvasMixin, celui de la
-- carte du monde et de la carte de zone Maj + M), construite par l'addon sans toucher aux cadres de
-- Blizzard : mêmes images de carte, mêmes fournisseurs de repères (quêtes, points d'intérêt,
-- groupe...), aucun hook sur BattlefieldMapFrame ni WorldMapFrame. La fenêtre (PolypodeMapFrame)
-- se déplace par son en-tête (affiché au survol), se redimensionne par la poignée bas-droite, se
-- fige ; la molette zoome (plus de niveaux que Blizzard : CreateZoomLevels), le glisser déplace la
-- vue ; hors survol, la carte suit le joueur (carte de sa zone, centrée sur lui) et peut être
-- estompée. Clic gauche = ping (Members.lua), Alt + clic droit = point TomTom (Plugins.lua).
-- Réglages par personnage dans PolypodeMapDB (panneau Options → AddOns → Polypode → Map, et petite
-- fenêtre du clic droit sur le bouton « Map » ou sur l'en-tête).

local MIN_WIDTH, MIN_HEIGHT, MAX_WIDTH, MAX_HEIGHT = 160, 120, 1600, 1200
local HEADER_HEIGHT = 18
local TICK = 0.1 -- secondes : survol, coordonnées
local FOLLOW_INTERVAL = 0.2 -- secondes : suivi du joueur
local ZOOM_STEPS_PER_LAYER = 8 -- niveaux de zoom par couche de carte (Blizzard en donne 2 ou 3)
local ZOOM_STEP_FACTOR = 1.25
local PLAYER_PIN_SIZE, PARTY_PIN_SIZE, RAID_PIN_SIZE = 16, 10, 8 -- repères de groupe de Blizzard

-- Réglages par personnage (PolypodeMapDB), complétés à ADDON_LOADED.
local DEFAULTS = {
	shown = true, -- fenêtre affichée
	locked = false, -- ni déplacement ni redimensionnement
	point = "TOPRIGHT", relativePoint = "TOPRIGHT", x = -230, y = -230,
	width = 300, height = 220,
	scale = 100, -- % taille de la fenêtre
	opacity = 100, -- % opacité hors survol
	strata = "DIALOG", -- plan le plus haut utilisable (les fenêtres d'options restent devant : Raise)
	followPlayer = true, -- hors survol : carte du joueur, centrée sur lui
	headerAlways = false, -- en-tête (zone, coordonnées) affiché même hors survol
	autoFit = false, -- cadre ajusté aux proportions de chaque nouvelle carte (comme le clic sur l'en-tête)
	borderSize = 1, -- épaisseur du cadre autour de la carte (pixels, 0 = aucun)
	borderColor = "black", -- couleur du cadre (BORDER_COLORS)
	pinScale = 70, -- % taille des icônes de Blizzard (quêtes, points d'intérêt...)
	memberScale = 100, -- % taille des repères des personnages
	showNames = true, -- nom au-dessus des repères des personnages
	showAll = false, -- tous les personnages du roster au lieu de l'équipe sélectionnée
	showQuests = true, -- quêtes, objectifs bonus, suivi de contenu
	showWorldQuests = true, -- expéditions
	showHereBeDragons = true, -- points TomTom (et autres addons HereBeDragons)
	showHandyNotes = true,
	showBtWQuests = true, -- quêtes disponibles et objectifs de BtWQuests
	showMidnightRoutine = true, -- point de navigation de MidnightRoutine
	showNaowhRoute = true, -- chemin du trajet en cours de Naowh Forever (Journeys)
	ping = true, -- clic gauche = ping montré aux autres clients
	revealMap = true, -- parties inexplorées des zones, teintées (WoW Forever, Zones.lua)
	showZoneLevels = true, -- tranche de niveaux après le nom de la zone dans l'en-tête (Zones.lua)
	zoom = 0, -- 0 à 1 : niveau de zoom gardé d'une carte à l'autre
	minimapButton = not ns.hasPolypode, -- bouton de la minicarte (par défaut : seulement sans Polypode)
	minimapAngle = 215, -- position du bouton autour de la minicarte (degrés)
}
ns.DEFAULTS = DEFAULTS

function ns.Settings()
	return PolypodeMapDB or DEFAULTS
end
local Settings_ = ns.Settings

local function IsSecret(value)
	return issecretvalue ~= nil and issecretvalue(value)
end
ns.IsSecret = IsSecret

-- WoW Forever (client 16xxx), comme MapUtils : données de ZoneData.lua propres à ce client.
function ns.IsForever()
	local toc = select(4, GetBuildInfo()) or 0
	return toc >= 16000 and toc < 20000
end

local frame, canvas, header, zoneText, coordText, grip, lockButton
local zoomButtons = {} -- boutons + / − de l'interface manette (affichés au survol, UpdateHover)
local hovered = false
local providers = {} -- [groupe] = { fournisseur, ... } ajoutés à la carte

-- REPÈRES DES MODULES -------------------------------------------------------------------------

-- Le moteur crée chaque repère depuis un modèle XML (CreateFramePool) ; les repères de ce module
-- et ceux de HereBeDragons n'ont pas de modèle : leur réserve est déclarée à l'avance, le cadre
-- recevant son mixin à la création (même principe que HereBeDragons-Pins sur la carte du monde).
function ns.RegisterPinPool(map, template, mixin)
	if map.pinPools[template] or not CreateUnsecuredRegionPoolInstance then
		return map.pinPools[template] ~= nil
	end
	local function Create()
		local pin = CreateFrame("Frame", nil, map:GetCanvas())
		pin:SetSize(1, 1)
		Mixin(pin, mixin)
		-- Lu par AcquirePin avant OnLoad : survol (infobulle) sans capter les clics.
		pin:SetMouseMotionEnabled(mixin.mouseMotion == true)
		pin:SetMouseClickEnabled(false)
		return pin
	end
	local function Reset(_, pin, new)
		-- Le pool remet aussi à zéro un repère tout juste créé (Pools.lua, Acquire : CallReset(object, new)),
		-- avant que AcquirePin appelle son OnLoad : rien à libérer, et OnReleased y trouverait des champs
		-- encore absents (ScaleAnimation du ping, 1.16.4).
		if new then
			pin:Hide()
			pin:ClearAllPoints()
			return
		end
		local owner = pin:GetMap()
		if owner and owner.UnregisterPin then
			owner:UnregisterPin(pin)
		end
		pin:Hide()
		pin:ClearAllPoints()
		pin:OnReleased()
		pin.pinTemplate = nil
		pin:SetOwningMap(nil)
	end
	map.pinPools[template] = CreateUnsecuredRegionPoolInstance(template, Create, Reset)
	return true
end

-- CARTE ---------------------------------------------------------------------------------------

-- Niveaux de couches des repères (ordre de la carte du monde), plus ceux de ce module au-dessus
-- des membres du groupe.
local FRAME_LEVELS = {
	"PIN_FRAME_LEVEL_MAP_EXPLORATION", "PIN_FRAME_LEVEL_EVENT_OVERLAY", "PIN_FRAME_LEVEL_FOG_OF_WAR",
	"PIN_FRAME_LEVEL_QUEST_BLOB", "PIN_FRAME_LEVEL_SCENARIO_BLOB", "PIN_FRAME_LEVEL_MAP_HIGHLIGHT",
	"PIN_FRAME_LEVEL_DIG_SITE", "PIN_FRAME_LEVEL_DUNGEON_ENTRANCE", "PIN_FRAME_LEVEL_DELVE_ENTRANCE",
	"PIN_FRAME_LEVEL_FLIGHT_POINT", "PIN_FRAME_LEVEL_INVASION", "PIN_FRAME_LEVEL_PET_TAMER",
	"PIN_FRAME_LEVEL_SELECTABLE_GRAVEYARD", "PIN_FRAME_LEVEL_DRAGONRIDING_RACE", "PIN_FRAME_LEVEL_AREA_POI",
	"PIN_FRAME_LEVEL_GOSSIP", "PIN_FRAME_LEVEL_MAP_LINK", "PIN_FRAME_LEVEL_ENCOUNTER",
	{ "PIN_FRAME_LEVEL_VIGNETTE", 200 }, "PIN_FRAME_LEVEL_QUEST_OFFER", "PIN_FRAME_LEVEL_SCENARIO",
	"PIN_FRAME_LEVEL_BONUS_OBJECTIVE", { "PIN_FRAME_LEVEL_WORLD_QUEST", 500 }, "PIN_FRAME_LEVEL_AREA_POI_EVENT",
	"PIN_FRAME_LEVEL_QUEST_PING", "PIN_FRAME_LEVEL_TRACKED_CONTENT", "PIN_FRAME_LEVEL_ACTIVE_QUEST",
	"PIN_FRAME_LEVEL_SUPER_TRACKED_CONTENT", "PIN_FRAME_LEVEL_SUPER_TRACKED_QUEST",
	"PIN_FRAME_LEVEL_VEHICLE_BELOW_GROUP_MEMBER", "PIN_FRAME_LEVEL_BATTLEFIELD_FLAG",
	"PIN_FRAME_LEVEL_WAYPOINT_LOCATION", "PIN_FRAME_LEVEL_GROUP_MEMBER", "PIN_FRAME_LEVEL_POLYPODE_MEMBER",
	"PIN_FRAME_LEVEL_VEHICLE_ABOVE_GROUP_MEMBER", "PIN_FRAME_LEVEL_CORPSE", "PIN_FRAME_LEVEL_POLYPODE_PING",
	"PIN_FRAME_LEVEL_AREA_POI_BANNER",
}
-- Un niveau inconnu retombe sur le niveau par défaut ; TOPMOST (MidnightRoutine) est géré par le moteur.
table.insert(FRAME_LEVELS, 1, "PIN_FRAME_LEVEL_STORY_LINE") -- objectifs de BtWQuests, sous le reste

-- Fournisseurs de Blizzard par groupe (chacun testé : WoW Forever n'a pas tout) ; l'ordre suit la
-- carte du monde. « base » est toujours présent, les autres suivent les options.
local PROVIDER_GROUPS = {
	base = {
		"MapExplorationDataProviderMixin", "MapHighlightDataProviderMixin", "BattlefieldFlagDataProviderMixin",
		"VehicleDataProviderMixin", "EncounterJournalDataProviderMixin", "FogOfWarDataProviderMixin",
		"DeathMapDataProviderMixin", "ScenarioDataProviderMixin", "VignetteDataProviderMixin",
		"InvasionDataProviderMixin", "GossipDataProviderMixin", "FlightPointDataProviderMixin",
		"PetTamerDataProviderMixin", "DigSiteDataProviderMixin", "DungeonEntranceDataProviderMixin",
		"DelveEntranceDataProviderMixin", "MapLinkDataProviderMixin", "SelectableGraveyardDataProviderMixin",
		"AreaPOIDataProviderMixin", "AreaPOIEventDataProviderMixin", "QuestSessionDataProviderMixin",
		"DragonridingRaceDataProviderMixin",
	},
	-- QuestBlob : zone bleue des objectifs de la quête suivie (super-suivi), survolée ou mise en avant,
	-- comme sur la carte du monde (1.15.0).
	quests = {
		"QuestOfferDataProviderMixin", "BonusObjectiveDataProviderMixin", "QuestBlobDataProviderMixin",
		"QuestDataProviderMixin",
		"ContentTrackingDataProviderMixin", "WaypointLocationDataProviderMixin",
		"SuperTrackWaypointDataProviderMixin",
	},
}

-- QuestCache (Blizzard_ObjectAPI) : réserve d'objets de quête commune à toute l'interface, créés au
-- premier QuestCache:Get(questID) puis gardés. Appelé depuis notre exécution teintée (style des
-- repères de quête : POIButtonUtil.GetStyle, POIButtonMixin:GetQuestClassification), il créait des
-- objets teintés, que le journal de quêtes de la carte du monde relisait (QuestLogQuests_Update →
-- POIButtonUtil.GetStyle) : boutons du journal teintés, puis navigation manette, et
-- SetPreferredGamepadInteractTarget bloquée à l'ouverture et à la fermeture de la carte du monde
-- (diagnostic du 2026-12-16, 1.17.12). Sur notre carte, mêmes valeurs lues directement.
local function QuestStyle(questID)
	local style = POIButtonUtil.Style
	if C_QuestLog.IsComplete(questID) then
		return style.QuestComplete
	elseif C_QuestLog.IsQuestDisabledForSession and C_QuestLog.IsQuestDisabledForSession(questID) then
		return style.QuestDisabled
	end
	return style.QuestInProgress
end

local function QuestClassification(self)
	local questID = self.GetQuestID and self:GetQuestID()
	if questID and C_QuestInfoSystem and C_QuestInfoSystem.GetQuestClassification then
		return C_QuestInfoSystem.GetQuestClassification(questID)
	end
	return nil
end

-- Copie de QuestDataProviderMixin:AddQuest, style par QuestStyle au lieu de POIButtonUtil.GetStyle.
local function AddQuestWithoutCache(self, questID, x, y, frameLevelOffset, isWaypoint)
	local pin = self:GetMap():AcquirePin(self:GetPinTemplate())
	pin:SetQuestID(questID)
	pin.dataProvider = self
	local isSuperTracked = questID == C_SuperTrack.GetSuperTrackedQuestID()
	pin.isSuperTracked = isSuperTracked
	if isSuperTracked then
		pin:UseFrameLevelType("PIN_FRAME_LEVEL_SUPER_TRACKED_QUEST")
	else
		pin:UseFrameLevelType("PIN_FRAME_LEVEL_ACTIVE_QUEST", frameLevelOffset)
	end
	pin.Display:ClearAllPoints()
	pin.Display:SetPoint("CENTER")
	pin:SetSelected(isSuperTracked)
	pin:SetStyle(isWaypoint and POIButtonUtil.Style.Waypoint or QuestStyle(questID))
	pin:UpdateButtonStyle()
	pin:EvaluateManagedHighlight()
	if MapPinHighlight_CheckHighlightPin then
		MapPinHighlight_CheckHighlightPin(pin:GetHighlightType(), pin, pin.NormalTexture)
	end
	pin:SetPosition(x, y)
	return pin
end

-- Caches communs des cartes (SharedMapPoiTemplates.lua : questCache, taskCache, areaPOICache,
-- remplis par GetQuestsOnMapCached / GetTasksOnMapCached / GetAreaPOIsForPlayerByMapIDCached, vidés
-- par ClearCachedActivitiesForPlayer, qui remplace ces tables). Vidés par notre moteur (OnUpdate,
-- OnShow, OnMapChanged) ou remplis par nos fournisseurs, ils étaient teintés ; les fournisseurs de la
-- carte du monde les relisent même carte fermée (QuestDataProviderMixin garde son rappel
-- « Supertracking.OnChanged » après OnHide) : en combat, au changement de quête suivie,
-- SetPassThroughButtons bloquée sur un repère de quête de la carte du monde (WoW Forever,
-- 2026-12-17, 1.17.15). Notre carte n'y touche plus : nos fournisseurs lisent les fonctions du jeu
-- directement (copies ci-dessous, identiques sur Retail et Forever), notre moteur ne vide plus rien.
local function TasksOnMap(mapID) -- GetTasksOnMapCached sans cache (avec AddIndicatorQuestsToTasks)
	local tasks = C_TaskQuest.GetQuestsOnMap(mapID)
	local questsOnMap = C_QuestLog.GetQuestsOnMap(mapID)
	if questsOnMap then
		for _, info in ipairs(questsOnMap) do
			if info.isMapIndicatorQuest and (info.type ~= Enum.QuestTagType.Islands
				or (ShouldShowIslandsWeeklyPOI and ShouldShowIslandsWeeklyPOI())) then
				info.inProgress = true
				info.numObjectives = C_QuestLog.GetNumQuestObjectives(info.questID)
				info.mapID = mapID
				info.isQuestStart = false
				info.isDaily = false
				info.isCombatAllyQuest = false
				info.isMeta = false
				tasks = tasks or {}
				table.insert(tasks, info)
			end
		end
	end
	return tasks
end

-- Copie de QuestDataProviderMixin:RefreshAllData (C_QuestLog.GetQuestsOnMap au lieu du cache).
local function QuestRefreshAllData(self, fromOnShow)
	self:RemoveAllData()
	local mapID = self:GetMap():GetMapID()
	if not mapID or not GetCVarBool("questPOI") then
		return
	end
	local pinsToQuantize = {}
	local mapInfo = C_Map.GetMapInfo(mapID)
	local questsOnMap = C_QuestLog.GetQuestsOnMap(mapID)
	local doesMapShowTaskObjectives = C_TaskQuest.DoesMapShowTaskQuestObjectives(mapID)
	local function CheckAddQuest(questID, x, y, isMapIndicatorQuest, frameLevelOffset, isWaypoint)
		if self:ShouldShowQuest(questID, mapInfo.mapType, doesMapShowTaskObjectives, isMapIndicatorQuest) then
			table.insert(pinsToQuantize, self:AddQuest(questID, x, y, frameLevelOffset, isWaypoint))
		end
	end
	if questsOnMap then
		for i, info in ipairs(questsOnMap) do
			CheckAddQuest(info.questID, info.x, info.y, info.isMapIndicatorQuest, i)
		end
	end
	local waypointQuestID = QuestMapFrame_GetFocusedQuestID() or C_SuperTrack.GetSuperTrackedQuestID()
	if waypointQuestID then
		local x, y = C_QuestLog.GetNextWaypointForMap(waypointQuestID, mapID)
		if x and y then
			CheckAddQuest(waypointQuestID, x, y, false, questsOnMap and (#questsOnMap + 1) or 0, true)
		end
	end
	self.poiQuantizer:ClearAndQuantize(pinsToQuantize)
	for _, pin in pairs(pinsToQuantize) do
		pin:SetPosition(pin.quantizedX or pin.normalizedX, pin.quantizedY or pin.normalizedY)
	end
	self:UpdatePing()
end

-- Copie de AreaPOIDataProviderMixin:RefreshAllData.
local function AreaPOIRefreshAllData(self, fromOnShow)
	self:RemoveAllData()
	local mapID = self:GetMap():GetMapID()
	for _, areaPoiID in ipairs(C_AreaPoiInfo.GetAreaPOIForMap(mapID) or {}) do
		local poiInfo = C_AreaPoiInfo.GetAreaPOIInfo(mapID, areaPoiID)
		if poiInfo then
			poiInfo.dataProvider = self
			self:GetMap():AcquirePin(self:GetPinTemplate(), poiInfo)
		end
	end
end

-- Copie de BonusObjectiveDataProviderMixin:RefreshAllData.
local function BonusRefreshAllData(self, fromOnShow)
	self:RemoveAllData()
	local mapID = self:GetMap():GetMapID()
	if not mapID or self.hidePins then
		return
	end
	local taskInfo = TasksOnMap(mapID)
	if taskInfo and #taskInfo > 0 then
		self:CancelCallbacks()
		self.cancelCallbacks = {}
		for _, info in ipairs(taskInfo) do
			local callback = QuestEventListener:AddCancelableCallback(info.questID, function()
				if MapUtil.ShouldShowTask(mapID, info) then
					local pinTemplate = self:GetPinTemplateFromTask(info)
					if pinTemplate then
						info.dataProvider = self
						self:GetMap():AcquirePin(pinTemplate, info)
					end
				end
			end)
			tinsert(self.cancelCallbacks, callback)
		end
	end
end

-- Copie de WorldQuestDataProviderMixin:RefreshAllData, suivie de la partie propre à
-- WorldMap_WorldQuestDataProviderMixin (regroupement des repères).
local function WorldQuestRefreshAllData(self, fromOnShow)
	local pinsToRemove = {}
	for questID in pairs(self.activePins) do
		pinsToRemove[questID] = true
	end
	local taskInfo
	local mapCanvas = self:GetMap()
	local mapID = mapCanvas:GetMapID()
	if mapID then
		taskInfo = TasksOnMap(mapID)
		self.matchWorldMapFilters = MapUtil.MapShouldShowWorldQuestFilters(mapID)
	end
	if taskInfo and GetCVarBool("questPOIWQ") then
		for _, info in ipairs(taskInfo) do
			if self:ShouldMapShowQuest(mapID, info) or self:ShouldShowQuest(info) and HaveQuestData(info.questID) then
				if QuestUtils_IsQuestWorldQuest(info.questID) or info.isMapIndicatorQuest then
					if self:DoesWorldQuestInfoPassFilters(info) then
						pinsToRemove[info.questID] = nil
						local pin = self.activePins[info.questID]
						if pin then
							pin:RefreshVisuals()
							pin.numObjectives = info.numObjectives
							pin:SetPosition(info.x, info.y)
							pin:AddIconWidgets()
						else
							self.activePins[info.questID] = self:AddWorldQuest(info)
						end
					end
				end
			end
		end
	end
	for questID in pairs(pinsToRemove) do
		mapCanvas:RemovePin(self.activePins[questID])
		self.activePins[questID] = nil
	end
	self:UpdatePing()
	mapCanvas:TriggerEvent("WorldQuestsUpdate", mapCanvas:GetNumActivePinsByTemplate(self:GetPinTemplate()))
	-- WorldMap_WorldQuestDataProviderMixin:RefreshAllData
	if self.poiQuantizer then
		self.poiQuantizer:ClearAndQuantize(self.activePins)
		for _, pin in pairs(self.activePins) do
			pin:SetPosition(pin.quantizedX or pin.normalizedX, pin.quantizedY or pin.normalizedY)
		end
	end
end

-- Offres de quête tirées des tâches (QuestOfferDataProviderMixin:AddTaskInfoToQuestOffers et ses
-- fonctions locales : questOfferPinData, InitializeCommonQuestOfferData, CreateQuestOfferFromTaskInfo,
-- CheckAddOffer).
local function OfferPinData()
	local classification = Enum.QuestClassification
	return {
		[classification.Normal] = { level = 1, atlas = "QuestNormal" },
		[classification.Questline] = { level = 1, atlas = "QuestNormal" },
		[classification.Recurring] = { level = 2, atlas = "UI-QuestPoiRecurring-QuestBang" },
		[classification.Meta] = { level = 3, atlas = "quest-wrapper-available" },
		[classification.Calling] = { level = 4, atlas = "Quest-DailyCampaign-Available" },
		[classification.Campaign] = { level = 5, atlas = "Quest-Campaign-Available" },
		[classification.Legendary] = { level = 6, atlas = "UI-QuestPoiLegendary-QuestBang" },
		[classification.Important] = { level = 7, atlas = "importantavailablequesticon" },
	}
end
local offerPinData

local function OfferAddTaskInfo(self, questOffers, mapID)
	offerPinData = offerPinData or OfferPinData()
	local taskInfo = TasksOnMap(mapID)
	if not taskInfo then
		return
	end
	for _, info in ipairs(taskInfo) do
		local questClassification = C_QuestInfoSystem.GetQuestClassification(info.questID)
		local pinData = offerPinData[questClassification]
		if pinData and not questOffers[info.questID] then
			info.questClassification = questClassification
			info.pinLevel = pinData.level
			info.questIcon = pinData.atlas
			info.pinAlpha = info.isHidden and 0.5 or 1 -- avant isHidden, comme chez Blizzard
			info.questLineName = nil
			local title = C_TaskQuest.GetQuestInfoByQuestID(info.questID)
			info.questName = title
			info.questLineID = nil
			info.isHidden = C_QuestLog.IsQuestTrivial(info.questID)
			info.isLegendary = questClassification == Enum.QuestClassification.Legendary
			info.isCampaign = false
			info.isImportant = questClassification == Enum.QuestClassification.Important
			info.isAccountCompleted = C_QuestLog.IsQuestFlaggedCompletedOnAccount(info.questID)
			info.floorLocation = Enum.QuestLineFloorLocation.Same
			info.isLocalStory = false
			questOffers[info.questID] = info
		end
	end
end

-- [mixin] = { [méthode d'origine] = copie } : remplacée seulement si le fournisseur a bien la
-- méthode d'origine (Blizzard_WorldMap peut manquer : WorldMap_WorldQuestDataProviderMixin chargé à la
-- demande sur Retail ; une version différente garde la fonction de Blizzard).
local CACHE_FREE_METHODS = {
	QuestDataProviderMixin = { RefreshAllData = QuestRefreshAllData },
	AreaPOIDataProviderMixin = { RefreshAllData = AreaPOIRefreshAllData },
	BonusObjectiveDataProviderMixin = { RefreshAllData = BonusRefreshAllData },
	WorldMap_WorldQuestDataProviderMixin = { RefreshAllData = WorldQuestRefreshAllData },
	QuestOfferDataProviderMixin = { AddTaskInfoToQuestOffers = OfferAddTaskInfo },
}

local function CreateProvider(mixinName)
	local mixin = _G[mixinName]
	if type(mixin) ~= "table" then
		return nil
	end
	local ok, provider = pcall(CreateFromMixins, mixin)
	provider = ok and provider or nil
	if provider and mixinName == "QuestDataProviderMixin" and POIButtonUtil and POIButtonUtil.Style
		and provider.AddQuest then
		provider.AddQuest = AddQuestWithoutCache
	end
	if provider and CACHE_FREE_METHODS[mixinName] then
		for method, copy in pairs(CACHE_FREE_METHODS[mixinName]) do
			if type(provider[method]) == "function" then
				provider[method] = copy
			end
		end
	end
	return provider
end

local function CreateWorldQuestProvider()
	local provider = CreateProvider("WorldMap_WorldQuestDataProviderMixin")
	if provider then
		pcall(provider.SetMatchWorldMapFilters, provider, true)
		pcall(provider.SetUsesSpellEffect, provider, true)
		pcall(provider.SetCheckBounties, provider, true)
	end
	return provider
end

local function CreateGroupMembersProvider()
	local provider = CreateProvider("GroupMembersDataProviderMixin")
	if provider then
		local scale = Settings_().memberScale / 100
		provider:SetUnitPinSize("player", PLAYER_PIN_SIZE * scale)
		provider:SetUnitPinSize("party", PARTY_PIN_SIZE * scale)
		provider:SetUnitPinSize("raid", RAID_PIN_SIZE * scale)
		ns.groupMembersProvider = provider
	end
	return provider
end

-- Ajoute (wanted) ou retire les fournisseurs d'un groupe. Carte masquée pendant l'opération :
-- plusieurs fournisseurs (expéditions) démarrent un minuteur dans OnShow et l'arrêtent dans
-- OnHide, que RemoveDataProvider n'appelle pas.
local function SetProviderGroup(group, wanted, factory)
	local present = providers[group] ~= nil
	if present == (wanted == true) then
		return
	end
	local shown = canvas:IsShown()
	if shown then
		canvas:Hide()
	end
	if wanted then
		providers[group] = {}
		for _, item in ipairs(factory()) do
			local ok = pcall(canvas.AddDataProvider, canvas, item)
			if ok then
				table.insert(providers[group], item)
			end
		end
	else
		for _, item in ipairs(providers[group]) do
			pcall(canvas.RemoveDataProvider, canvas, item)
		end
		providers[group] = nil
	end
	if shown then
		canvas:Show()
	end
end

local function ProvidersFromNames(names)
	return function()
		local list = {}
		for _, name in ipairs(names) do
			list[#list + 1] = CreateProvider(name)
		end
		return list
	end
end

-- Fournisseurs optionnels selon les réglages (appelé aussi par les options et Plugins.lua).
function ns.ApplyProviders()
	if not canvas then
		return
	end
	if ns.mapFrozen then
		-- Carte figée (carte du monde ouverte) : appliqué à la reprise.
		ns.providersPending = true
		return
	end
	local db = Settings_()
	SetProviderGroup("quests", db.showQuests, ProvidersFromNames(PROVIDER_GROUPS.quests))
	SetProviderGroup("worldQuests", db.showWorldQuests, function()
		return { CreateWorldQuestProvider() }
	end)
	if ns.ApplyPluginProviders then
		ns.ApplyPluginProviders(SetProviderGroup)
	end
end

-- Zoom : plus de niveaux que Blizzard (×1,25 par cran, sans dépasser la couche suivante).
local function ExtendZoomLevels(scroll)
	local baseCreate = scroll.CreateZoomLevels
	function scroll:CreateZoomLevels()
		baseCreate(self)
		local levels, extended = self.zoomLevels, {}
		for index, level in ipairs(levels) do
			extended[#extended + 1] = level
			local nextLevel = levels[index + 1]
			if not nextLevel or nextLevel.layerIndex ~= level.layerIndex then
				local count = 0
				for back = #extended, 1, -1 do
					if extended[back].layerIndex ~= level.layerIndex then
						break
					end
					count = count + 1
				end
				while count < ZOOM_STEPS_PER_LAYER do
					local scale = extended[#extended].scale * ZOOM_STEP_FACTOR
					if nextLevel and scale >= nextLevel.scale then
						break
					end
					extended[#extended + 1] = { scale = scale, layerIndex = level.layerIndex }
					count = count + 1
				end
			end
		end
		self.zoomLevels = extended
	end
end

-- Molette : zoom progressif (×1,2 par cran, pas d'un niveau à l'autre) qui garde fixe le point
-- sous le curseur, au lieu du zoom de Blizzard qui recentre la vue sur le curseur et, en zoom
-- avant, déplace la vue avant d'agrandir. Le moteur anime l'échelle ; après chacune de ses images,
-- la vue est recalée pour que le point visé reste sous le curseur (centre = p + (c0 - p) × s0 / s).
local WHEEL_ZOOM_FACTOR = 1.2
local ZOOM_LERP = 0.25 -- vitesse d'animation (Blizzard : 0,15)

local function SmoothWheelZoom(map, scroll, onZoom)
	scroll:SetScalingMode("SCALING_MODE_LINEAR")
	scroll.normalizedZoomLerpAmount = ZOOM_LERP
	scroll.normalizedPanXLerpAmount = ZOOM_LERP
	scroll.normalizedPanYLerpAmount = ZOOM_LERP
	local anchor -- { px, py, cx, cy, s0 } : point visé, centre et échelle au début du zoom

	-- Zoom de delta crans vers le point (px, py) de la carte, qui reste fixe à l'écran.
	local function Zoom(self, delta, px, py)
		if not (self.zoomLevels and #self.zoomLevels > 0) then
			return
		end
		local minScale, maxScale = self:GetScaleForMinZoom(), self:GetScaleForMaxZoom()
		local current = self:GetCanvasScale()
		local target = Clamp((self.targetScale or current) * WHEEL_ZOOM_FACTOR ^ delta, minScale, maxScale)
		if target == self.targetScale then
			return
		end
		local cx, cy = self:GetCurrentScrollX() or 0.5, self:GetCurrentScrollY() or 0.5
		anchor = { px = px or cx, py = py or cy, cx = cx, cy = cy, s0 = current }
		self:SetZoomTarget(target)
		onZoom()
	end

	scroll:SetScript("OnMouseWheel", function(self, delta)
		Zoom(self, delta, self:GetNormalizedCursorPosition())
	end)

	-- Boutons + / − de l'interface manette (sans molette) : zoom vers le centre de la vue.
	ns.ZoomStep = function(delta)
		Zoom(scroll, delta)
	end

	scroll:HookScript("OnUpdate", function(self)
		if not anchor or not self.currentScale then
			return
		end
		local ratio = anchor.s0 / self.currentScale
		local x = anchor.px + (anchor.cx - anchor.px) * ratio
		local y = anchor.py + (anchor.cy - anchor.py) * ratio
		local minX, maxX, minY, maxY = self:CalculateScrollExtentsAtScale(self.currentScale)
		x = minX <= maxX and Clamp(x, minX, maxX) or 0.5
		y = minY <= maxY and Clamp(y, minY, maxY) or 0.5
		self.targetScrollX, self.currentScrollX = x, x
		self.targetScrollY, self.currentScrollY = y, y
		self:SetNormalizedHorizontalScroll(x)
		self:SetNormalizedVerticalScroll(y)
		map:OnCanvasPanChanged()
		if self.currentScale == self.targetScale then
			anchor = nil
		end
	end)

	-- Glisser la vue pendant l'animation : le point visé est abandonné.
	scroll:HookScript("OnMouseDown", function()
		anchor = nil
	end)
	scroll:HookScript("OnHide", function()
		anchor = nil
	end)
end

local function PlayerMapID()
	return MapUtil and MapUtil.GetDisplayableMapForPlayer and MapUtil.GetDisplayableMapForPlayer()
end

-- Niveau de zoom gardé (0 à 1), appliqué à la carte affichée.
local function ApplyZoom()
	local scroll = canvas.ScrollContainer
	if not (scroll.zoomLevels and #scroll.zoomLevels > 0) then
		return
	end
	local scale = Lerp(scroll:GetScaleForMinZoom(), scroll:GetScaleForMaxZoom(), Settings_().zoom or 0)
	scroll:SetZoomTarget(scale)
end

local function SaveZoom()
	local scroll = canvas.ScrollContainer
	if scroll.zoomLevels and scroll.targetScale and #scroll.zoomLevels > 0 then
		local minScale, maxScale = scroll:GetScaleForMinZoom(), scroll:GetScaleForMaxZoom()
		Settings_().zoom = maxScale > minScale and PercentageBetween(scroll.targetScale, minScale, maxScale) or 0
	end
end

-- Carte figée (voir UpdateBlizzardMapPause) : pas de changement de carte, qui viderait les caches
-- communs des cartes de Blizzard ; la reprise revient à la carte du joueur.
local function SetMap(mapID)
	if mapID and not ns.mapFrozen and mapID ~= canvas:GetMapID() then
		canvas:SetMapID(mapID)
		ApplyZoom()
	end
end

-- Vue centrée sur le joueur (bornée aux extrémités de la carte).
local function CenterOnPlayer()
	local scroll = canvas.ScrollContainer
	if not scroll.zoomLevels then
		return
	end
	local ok, pos = pcall(C_Map.GetPlayerMapPosition, canvas:GetMapID(), "player")
	if not ok or not pos then
		return
	end
	local x, y = pos:GetXY()
	if IsSecret(x) or IsSecret(y) then
		return
	end
	local minX, maxX, minY, maxY = scroll:CalculateScrollExtentsAtScale(scroll.targetScale or scroll:GetCanvasScale())
	x = minX <= maxX and Clamp(x, minX, maxX) or 0.5
	y = minY <= maxY and Clamp(y, minY, maxY) or 0.5
	scroll:SetPanTarget(x, y)
end

-- AcquirePin finit par CheckMouseButtonPassthrough → SetPassThroughButtons, interdit en combat. Sur
-- notre carte, l'exécution est toujours teintée (le moteur relit des champs que notre code écrit :
-- zoom, défilement) : en combat, chaque repère ajouté par un fournisseur de Blizzard (quêtes...)
-- déclenchait une action bloquée. Chaque réserve de repères est enveloppée à sa création : en combat,
-- le réglage du clic droit traversant est sauté (nos propres repères l'ignorent déjà).
-- Survol d'un repère de quête (QuestPinMixin:OnMouseEnter / OnMouseLeave) : en plus de l'infobulle,
-- POIButtonHighlightManager et EventRegistry « MapCanvas.QuestPin.OnEnter / OnLeave », auxquels le
-- journal de quêtes de la carte du monde répond (QuestLogQuests_Update, surbrillance). Depuis notre
-- exécution teintée, ses boutons étaient réécrits teintés (ne serait-ce que par la sortie de la
-- souris quand la carte du monde s'ouvre par-dessus), puis la navigation manette les reprenait :
-- SetPreferredGamepadInteractTarget bloquée (diagnostic du 2026-12-16). Sur notre carte :
-- l'infobulle seule (titre, type, temps restant, objectifs).
local function QuestPinEnter(self)
	local questID = self.GetQuestID and self:GetQuestID()
	if not questID then return end
	local title = C_QuestLog.GetTitleForQuestID(questID)
	if title and SetQuestTitleLevelAndDifficultyColor then
		title = SetQuestTitleLevelAndDifficultyColor(questID, title)
	end
	GameTooltip:SetOwner(self, "ANCHOR_CURSOR_RIGHT", 5, 2)
	GameTooltip:SetText(title or "")
	pcall(function()
		if QuestUtils_AddQuestTypeToTooltip then
			QuestUtils_AddQuestTypeToTooltip(GameTooltip, questID, NORMAL_FONT_COLOR)
		end
		if GameTooltip_CheckAddQuestTimeToTooltip then
			GameTooltip_CheckAddQuestTimeToTooltip(GameTooltip, questID)
		end
		local logIndex = C_QuestLog.GetLogIndexForQuestID(questID)
		if logIndex and GetNumQuestLeaderBoards then
			for i = 1, GetNumQuestLeaderBoards(logIndex) do
				local text, _, finished = GetQuestLogLeaderBoard(i, logIndex)
				if text and not finished then
					GameTooltip:AddLine(QUEST_DASH .. text, 1, 1, 1, true)
				end
			end
		end
	end)
	GameTooltip:Show()
end

local function QuestPinLeave(self)
	if GameTooltip:GetOwner() == self then
		GameTooltip:Hide()
	end
end

local function NoOp() end

local function GuardPin(pin)
	if not pin then return end
	-- Avant AcquirePin, qui pose les scripts OnEnter / OnLeave depuis pin.OnMouseEnter / OnMouseLeave,
	-- et avant OnAcquired (UpdateTooltip = self.OnMouseEnter).
	if pin.polypodeQuestHover or (QuestPinMixin and pin.OnMouseEnter == QuestPinMixin.OnMouseEnter) then
		pin.OnMouseEnter = QuestPinEnter
		pin.OnMouseLeave = QuestPinLeave
		pin.UpdateTooltip = QuestPinEnter
		pin.polypodeQuestHover = true
	end
	-- Catégorie de la quête (style du repère) lue sans QuestCache (voir QuestStyle, 1.17.12).
	if POIButtonMixin and pin.GetQuestClassification == POIButtonMixin.GetQuestClassification then
		pin.GetQuestClassification = QuestClassification
	end
	-- Légende de la carte du monde (EventRegistry « MapLegendPinOnEnter / OnLeave ») : sans objet ici.
	if pin.OnLegendPinMouseEnter then
		pin.OnLegendPinMouseEnter = NoOp
		pin.OnLegendPinMouseLeave = NoOp
	end
	local check = not pin.polypodeGuarded and pin.CheckMouseButtonPassthrough
	if check then
		pin.CheckMouseButtonPassthrough = function(self, ...)
			if not InCombatLockdown() then
				return check(self, ...)
			end
		end
		pin.polypodeGuarded = true
	end
	-- Même cas pour les points d'intérêt (SuperTrackablePinMixin:OnAcquired → UpdateMousePropagation →
	-- SetPropagateMouseClicks, protégée) : bloquée sur Forever, BugGrabber du 2026-12-30.
	local propagate = not pin.polypodePropagateGuarded and pin.UpdateMousePropagation
	if propagate then
		pin.UpdateMousePropagation = function(self, ...)
			if not InCombatLockdown() then
				return propagate(self, ...)
			end
		end
		pin.polypodePropagateGuarded = true
	end
	-- Maj + clic sur le point de navigation du jeu (WaypointLocationPinMixin) : lien dans le chat,
	-- puis CopyToClipboard de la commande /way, fonction protégée bloquée depuis notre exécution
	-- teintée (ADDON_ACTION_FORBIDDEN). La copie est sautée sur notre carte, le lien reste.
	if pin and pin.CopySlashCommandToClipboard and not pin.polypodeNoClipboard then
		pin.CopySlashCommandToClipboard = function() end
		pin.polypodeNoClipboard = true
	end
end

local function GuardPinPools(map)
	local function Wrap(pool)
		local acquire = type(pool) == "table" and pool.Acquire
		if acquire then
			pool.Acquire = function(self, ...)
				local pin, isNew = acquire(self, ...)
				GuardPin(pin)
				return pin, isNew
			end
		end
	end
	for _, pool in pairs(map.pinPools) do
		Wrap(pool)
	end
	setmetatable(map.pinPools, {
		__newindex = function(pools, template, pool)
			Wrap(pool)
			rawset(pools, template, pool)
		end,
	})
end

local function CreateCanvas(parent)
	-- Équivalent du modèle MapCanvasFrameTemplate, construit en Lua : le conteneur défilant doit
	-- exister avant MapCanvasMixin.OnLoad.
	local map = CreateFrame("Frame", "PolypodeMapCanvas", parent)
	map:Hide()
	map:EnableMouse(true)
	local scroll = CreateFrame("ScrollFrame", nil, map, "MapCanvasFrameScrollContainerTemplate")
	scroll:ClearAllPoints()
	scroll:SetAllPoints(map)
	map.ScrollContainer = scroll
	ExtendZoomLevels(scroll)
	-- Cadre de bordure attendu par MapCanvasMixin (EvaluateLockReasons, dès OnLoad) : sur les
	-- cartes de Blizzard, il bloque la souris quand la carte est verrouillée. Transparent ici.
	local border = CreateFrame("Frame", nil, map)
	border:SetAllPoints(map)
	border:EnableMouse(false)
	map.BorderFrame = border

	Mixin(map, MapCanvasMixin)
	map:OnLoad()
	GuardPinPools(map)
	-- Interface manette (WoW Forever) : à chaque image, MapCanvasMixin:OnUpdate appelle
	-- UpdateGamepadCursor, qui « survole » (EnterMapPin : infobulle...) les repères situés sous le
	-- curseur virtuel de la manette (SoftCursor, affiché dès qu'une fenêtre est pilotée à la
	-- manette) et fait défiler la carte près de ses bords. Sur notre carte, ces survols partaient de
	-- notre exécution teintée et teintaient l'état de la manette de Blizzard : la barre manette
	-- voyait ensuite SetPreferredGamepadInteractTarget bloquée à chaque fenêtre (fiche de
	-- personnage...), sans que la carte soit touchée (taint.log du 2026-12-04). Notre carte ne se
	-- pilote pas à la manette : ce suivi est coupé (le survol à la souris reste celui des repères).
	map.UpdateGamepadCursor = function() end
	-- Interface manette toujours : MapCanvasMixin:UnregisterPin (chaque repère retiré, à chaque
	-- rafraîchissement d'un fournisseur) appelle ExitMapPin → OnMouseLeave du repère. Pour un repère
	-- de quête : POIButtonHighlightManager:ClearHighlight et EventRegistry « MapCanvas.QuestPin.OnLeave »,
	-- auquel le journal de quêtes de la carte du monde répond par QuestLogQuests_Update. Depuis notre
	-- exécution teintée, ses boutons de quête (layoutIndex, sortKey...) étaient réécrits teintés ; la
	-- navigation manette les reprenait (SmartNavigation.currentButton) et teintait la gestion de la
	-- manette : SetPreferredGamepadInteractTarget bloquée à l'ouverture et à la fermeture de la carte du
	-- monde (diagnostic du 2026-12-16). Sur notre carte, rien n'est « survolé » par la
	-- manette (UpdateGamepadCursor coupée, currentPoIPins toujours vide) : seule la partie des
	-- repères masquants est gardée.
	map.UnregisterPin = function(self, pin)
		if pin:IsPinSuppressor() then
			tDeleteItem(self.pinSuppressors, pin)
			self:SetPinSuppressionDirty()
		end
	end
	-- Caches communs des cartes (voir TasksOnMap) : copies de MapCanvasMixin:OnUpdate, OnShow et
	-- OnMapChanged sans ClearCachedActivitiesForPlayer, qui remplaçait ces caches depuis notre
	-- exécution teintée (nos fournisseurs ne s'en servent plus).
	local function ProviderShow(provider)
		provider:OnShow()
	end
	local function ProviderMapChanged(provider)
		provider:OnMapChanged()
	end
	map.OnUpdate = function(self)
		self:UpdatePinSuppression()
		self:UpdatePinNudging()
		self:ProcessCursorHandlers()
		self:RunDataProviderOnUpdate()
	end
	map.OnShow = function(self)
		self:RefreshAll(true)
		secureexecuterange(self.dataProviders, ProviderShow)
		self:RegisterEvent("HANDLE_UI_ACTION")
	end
	map.OnMapChanged = function(self)
		secureexecuterange(self.dataProviders, ProviderMapChanged)
	end
	map:SetScript("OnUpdate", map.OnUpdate)
	map:SetScript("OnEvent", map.OnEvent)
	map:SetScript("OnHide", map.OnHide)
	map:SetScript("OnShow", function(self)
		local mapID = PlayerMapID() or self.mapID
		if mapID then
			self:SetMapID(mapID)
		end
		self:OnShow()
		ApplyZoom()
	end)

	map:SetShouldZoomInOnClick(false)
	map:SetShouldPanOnClick(false)
	map:SetShouldNavigateOnClick(false)
	map:SetShouldZoomInstantly(false)
	map:SetGlobalPinScale(Settings_().pinScale / 100)

	local levels = map:GetPinFrameLevelsManager()
	for _, level in ipairs(FRAME_LEVELS) do
		if type(level) == "table" then
			levels:AddFrameLevel(level[1], level[2])
		elseif level == "PIN_FRAME_LEVEL_ACTIVE_QUEST" and C_QuestLog and C_QuestLog.GetMaxNumQuests then
			levels:AddFrameLevel(level, C_QuestLog.GetMaxNumQuests())
		else
			levels:AddFrameLevel(level)
		end
	end

	-- Clics sur la carte (pas les glissers) : ping, point TomTom... (handlers des autres fichiers).
	map:AddCanvasClickHandler(function(_, button, cursorX, cursorY)
		for _, handler in ipairs(ns.clickHandlers) do
			if handler(button, cursorX, cursorY) then
				return true
			end
		end
		return false
	end)

	SmoothWheelZoom(map, scroll, SaveZoom)
	return map
end

ns.clickHandlers = {} -- fonctions(bouton, x, y) → true si le clic est traité ; x, y normalisés

-- Carte affichée (uiMapID).
function ns.GetMapID()
	return canvas and canvas:GetMapID()
end

-- FENÊTRE -------------------------------------------------------------------------------------

local function SavePosition()
	local db = Settings_()
	local point, _, relativePoint, x, y = frame:GetPoint(1)
	db.point, db.relativePoint, db.x, db.y = point, relativePoint, x, y
	db.width, db.height = frame:GetSize()
	if ns.OnLayoutChanged then
		ns.OnLayoutChanged() -- copie de la disposition pour les autres personnages (Profiles.lua)
	end
end

-- Couleurs du cadre : { valeur, r, g, b } ; "class" = couleur de classe du personnage joué. Libellés
-- (traduits) dans BuildSettingsPanel.
local BORDER_COLORS = {
	{ "black", 0, 0, 0 }, { "grey", 0.5, 0.5, 0.5 }, { "white", 1, 1, 1 },
	{ "gold", 1, 0.82, 0 }, { "blue", 0.3, 0.65, 1 }, { "class" },
}

local function BorderColor()
	local value = Settings_().borderColor
	if value == "class" then
		local _, class = UnitClass("player")
		local color = class and (C_ClassColor and C_ClassColor.GetClassColor(class) or RAID_CLASS_COLORS[class])
		if color then
			return color.r, color.g, color.b
		end
	end
	for _, choice in ipairs(BORDER_COLORS) do
		if choice[1] == value and choice[2] then
			return choice[2], choice[3], choice[4]
		end
	end
	return 0, 0, 0
end

-- Cadre de la carte : bordure de borderSize pixels (0 = aucune) ; carte, en-tête et poignée
-- posés à l'intérieur.
local function ApplyBorder()
	local size = Settings_().borderSize or 1
	frame:SetBackdrop({ bgFile = "Interface\\Buttons\\WHITE8x8",
		edgeFile = size > 0 and "Interface\\Buttons\\WHITE8x8" or nil, edgeSize = size })
	frame:SetBackdropColor(0, 0, 0, 0.6)
	frame:SetBackdropBorderColor(BorderColor())
	canvas:ClearAllPoints()
	canvas:SetPoint("TOPLEFT", size, -size)
	canvas:SetPoint("BOTTOMRIGHT", -size, size)
	header:ClearAllPoints()
	header:SetPoint("TOPLEFT", size, -size)
	header:SetPoint("TOPRIGHT", -size, -size)
	grip:ClearAllPoints()
	grip:SetPoint("BOTTOMRIGHT", -size, size)
end

local function ApplyLayout()
	local db = Settings_()
	ApplyBorder()
	frame:SetScale(db.scale / 100)
	frame:SetSize(Clamp(db.width, MIN_WIDTH, MAX_WIDTH), Clamp(db.height, MIN_HEIGHT, MAX_HEIGHT))
	frame:ClearAllPoints()
	frame:SetPoint(db.point, UIParent, db.relativePoint, db.x, db.y)
	frame:SetFrameStrata(db.strata)
	header:SetFrameLevel(frame:GetFrameLevel() + 5000)
	grip:SetFrameLevel(frame:GetFrameLevel() + 5000)
	canvas:SetGlobalPinScale(db.pinScale / 100)
	canvas:OnFrameSizeChanged()
	ApplyZoom()
end
ns.ApplyLayout = function()
	if frame then
		ApplyLayout()
	end
end

local function UpdateLockButton()
	local locked = Settings_().locked
	lockButton:SetNormalTexture(locked and "Interface\\Buttons\\LockButton-Locked-Up"
		or "Interface\\Buttons\\LockButton-Unlocked-Up")
	grip:SetShown(hovered and not locked)
end

function ns.SetLocked(locked)
	Settings_().locked = locked
	if frame then
		UpdateLockButton()
	end
end

-- Couleur du nom de zone selon le statut JcJ (comme la carte de zone).
local PVP_COLORS = {
	sanctuary = { 0.41, 0.8, 0.94 }, arena = { 1, 0.1, 0.1 }, friendly = { 0.1, 1, 0.1 },
	hostile = { 1, 0.1, 0.1 }, contested = { 1, 0.7, 0 },
}

local function UpdateZoneText()
	local text = GetMinimapZoneText and GetMinimapZoneText() or ""
	local mapID = canvas:GetMapID()
	if mapID ~= PlayerMapID() then
		local info = mapID and C_Map.GetMapInfo(mapID)
		text = info and info.name or text
	end
	if ns.ZoneLevelText then
		text = text .. ns.ZoneLevelText(mapID) -- niveaux de la zone affichée (Zones.lua)
	end
	zoneText:SetText(text)
	local getPvPInfo = C_PvP and C_PvP.GetZonePVPInfo or GetZonePVPInfo
	local pvpType = getPvPInfo and getPvPInfo()
	local color = mapID == PlayerMapID() and PVP_COLORS[pvpType or ""] or { 1, 0.82, 0 }
	zoneText:SetTextColor(color[1], color[2], color[3])
end

-- Nom de zone redessiné (option showZoneLevels, disposition copiée) si la carte est construite.
function ns.RefreshZoneText()
	if zoneText and canvas then
		UpdateZoneText()
	end
end

local function FormatCoords(x, y)
	return string.format("%.1f, %.1f", x * 100, y * 100)
end

local function UpdateCoords()
	if hovered and canvas.ScrollContainer.zoomLevels then
		local x, y = canvas.ScrollContainer:GetNormalizedCursorPosition()
		coordText:SetText("|cff8cc8ff" .. FormatCoords(x, y) .. "|r")
		return
	end
	local ok, pos = pcall(C_Map.GetPlayerMapPosition, canvas:GetMapID(), "player")
	local x, y
	if ok and pos then
		x, y = pos:GetXY()
	end
	if x and not IsSecret(x) and not IsSecret(y) then
		coordText:SetText(FormatCoords(x, y))
	else
		coordText:SetText("")
	end
end

local function UpdateHover(isOver)
	hovered = isOver
	local db = Settings_()
	frame:SetAlpha(hovered and 1 or db.opacity / 100)
	header:SetShown(hovered or db.headerAlways)
	grip:SetShown(hovered and not db.locked)
	local zoomShown = hovered and ns.IsGamepad()
	for _, button in ipairs(zoomButtons) do
		button:SetShown(zoomShown)
	end
	if hovered then
		UpdateZoneText()
	end
end
ns.RefreshHover = function()
	if frame then
		UpdateHover(hovered)
	end
end

function ns.ShowOptions(owner)
	if P.ToggleOptionsPopup and ns.settingsPopup then
		P.ToggleOptionsPopup(owner, ns.settingsPopup)
	elseif ns.settingsCategory and Settings and Settings.OpenToCategory then
		Settings.OpenToCategory(ns.settingsCategory:GetID())
	end
end

-- Interface manette de Blizzard (P.IsGamepadUI, Polypode 2.15.1, testée avant usage) : Alt / Maj
-- + clic y sont malaisés ; dans ce mode seulement, clic droit sur la carte = point TomTom
-- (Plugins.lua) et clic droit sur le bouton Map = menu (options, recentrage). À la souris, rien
-- ne change.
function ns.IsGamepad()
	return P.IsGamepadUI ~= nil and P.IsGamepadUI()
end

local function ShowHeaderTooltip(owner)
	GameTooltip:SetOwner(owner, "ANCHOR_TOP")
	GameTooltip:AddLine(L["Polypode Map"])
	GameTooltip:AddLine(L["Glisser l'en-tête : déplacer la carte (sauf si elle est figée)"], 1, 1, 1, ns.wrapTooltips)
	GameTooltip:AddLine(L["Clic gauche sur l'en-tête : ajuster le cadre aux proportions de la carte affichée"],
		1, 1, 1, ns.wrapTooltips)
	GameTooltip:AddLine(L["Clic droit sur l'en-tête : options"], 1, 1, 1, ns.wrapTooltips)
	GameTooltip:AddLine(ns.IsGamepad() and L["Boutons + et - en bas à gauche : zoom ; glisser sur la carte : déplacer la vue"]
		or L["Molette : zoom ; glisser sur la carte : déplacer la vue"], 1, 1, 1, ns.wrapTooltips)
	if ns.hasPolypode and Settings_().ping then
		GameTooltip:AddLine(L["Clic sur la carte : ping montré aux autres personnages"], 1, 1, 1, ns.wrapTooltips)
	end
	if TomTom and TomTom.AddWaypoint then
		GameTooltip:AddLine(ns.IsGamepad() and L["Clic droit sur la carte : point TomTom"]
			or L["Alt + clic droit sur la carte : point TomTom"], 1, 1, 1, ns.wrapTooltips)
	end
	if P.ShowTooltip then
		P.ShowTooltip()
	else
		GameTooltip:Show()
	end
end

local function Build()
	frame = CreateFrame("Frame", "PolypodeMapFrame", UIParent, "BackdropTemplate")
	frame:Hide()
	frame:SetMovable(true)
	frame:SetResizable(true)
	frame:SetClampedToScreen(true)
	if frame.SetResizeBounds then
		frame:SetResizeBounds(MIN_WIDTH, MIN_HEIGHT, MAX_WIDTH, MAX_HEIGHT)
	end
	-- Cadre (bordure) posé par ApplyBorder, depuis ApplyLayout.

	canvas = CreateCanvas(frame)
	canvas:SetPoint("TOPLEFT", 1, -1)
	canvas:SetPoint("BOTTOMRIGHT", -1, 1)
	ns.canvas = canvas

	-- En-tête posé sur la carte (aucune place perdue), affiché au survol.
	header = CreateFrame("Frame", nil, frame)
	header:SetPoint("TOPLEFT", 1, -1)
	header:SetPoint("TOPRIGHT", -1, -1)
	header:SetHeight(HEADER_HEIGHT)
	header:EnableMouse(true)
	header:RegisterForDrag("LeftButton")
	local background = header:CreateTexture(nil, "BACKGROUND")
	background:SetAllPoints()
	background:SetColorTexture(0, 0, 0, 0.65)
	header:SetScript("OnDragStart", function(self)
		self.dragged = true -- le relâchement qui suit n'est pas un clic
		if not Settings_().locked then
			frame:StartMoving()
		end
	end)
	header:SetScript("OnDragStop", function()
		frame:StopMovingOrSizing()
		SavePosition()
	end)
	header:SetScript("OnMouseDown", function(self)
		self.dragged = false
	end)
	header:SetScript("OnMouseUp", function(self, button)
		if button == "RightButton" then
			ns.ShowOptions(self)
		elseif button == "LeftButton" and not self.dragged then
			ns.FitToMap()
		end
		self.dragged = false
	end)
	header:SetScript("OnEnter", ShowHeaderTooltip)
	-- Double-clic sur l'en-tête : taille par défaut, sauf fenêtre figée (Polypode 2.12). Le premier
	-- clic a déjà ajusté le cadre à la carte (ns.FitToMap) ; le second remet la taille par défaut, et
	-- son relâchement n'est pas un clic (dragged, comme après un glisser).
	if P.EnableTitleDoubleClick then
		P.EnableTitleDoubleClick(header, function()
			header.dragged = true
			if not Settings_().locked then
				frame:SetSize(DEFAULTS.width, DEFAULTS.height)
				SavePosition()
			end
		end, HEADER_HEIGHT)
	end
	header:SetScript("OnLeave", function()
		GameTooltip:Hide()
	end)

	local close = CreateFrame("Button", nil, header, "UIPanelCloseButton")
	close:SetSize(20, 20)
	close:SetPoint("RIGHT", 2, 0)
	close:SetScript("OnClick", function()
		P.ToggleMap(false)
	end)

	lockButton = CreateFrame("Button", nil, header)
	lockButton:SetSize(14, 14)
	lockButton:SetPoint("RIGHT", close, "LEFT", 0, 0)
	lockButton:SetScript("OnClick", function()
		ns.SetLocked(not Settings_().locked)
	end)
	lockButton:SetScript("OnEnter", function(self)
		GameTooltip:SetOwner(self, "ANCHOR_TOP")
		GameTooltip:AddLine(Settings_().locked and L["Carte figée"] or L["Carte libre"])
		GameTooltip:AddLine(L["Clic : figer / libérer (déplacement et taille)"], 1, 1, 1, ns.wrapTooltips)
		if P.ShowTooltip then
			P.ShowTooltip()
		else
			GameTooltip:Show()
		end
	end)
	lockButton:SetScript("OnLeave", function()
		GameTooltip:Hide()
	end)

	coordText = header:CreateFontString(nil, "OVERLAY", Font("GameFontHighlightSmall"))
	coordText:SetPoint("RIGHT", lockButton, "LEFT", -4, 0)
	coordText:SetJustifyH("RIGHT")
	zoneText = header:CreateFontString(nil, "OVERLAY", Font("GameFontNormalSmall"))
	zoneText:SetPoint("LEFT", 5, 0)
	zoneText:SetPoint("RIGHT", coordText, "LEFT", -6, 0)
	zoneText:SetJustifyH("LEFT")
	zoneText:SetWordWrap(false)

	-- Interface manette (ns.IsGamepad) : ni molette ni Alt ; boutons + / − en bas à gauche, affichés
	-- au survol (UpdateHover), zoom de deux crans vers le centre de la vue (ns.ZoomStep).
	local function ZoomButton(texturePrefix, delta, tip)
		local button = CreateFrame("Button", nil, frame)
		button:SetSize(20, 20)
		button:SetFrameLevel(frame:GetFrameLevel() + 5000)
		button:SetNormalTexture(texturePrefix .. "-Up")
		button:SetPushedTexture(texturePrefix .. "-Down")
		button:SetHighlightTexture("Interface\\Buttons\\UI-PlusButton-Hilight", "ADD")
		button:SetScript("OnClick", function()
			if ns.ZoomStep then
				ns.ZoomStep(delta)
			end
		end)
		button:SetScript("OnEnter", function(self)
			GameTooltip:SetOwner(self, "ANCHOR_TOP")
			GameTooltip:AddLine(tip)
			if P.ShowTooltip then
				P.ShowTooltip()
			else
				GameTooltip:Show()
			end
		end)
		button:SetScript("OnLeave", function()
			GameTooltip:Hide()
		end)
		button:Hide()
		zoomButtons[#zoomButtons + 1] = button
		return button
	end
	local zoomOut = ZoomButton("Interface\\Buttons\\UI-MinusButton", -2, L["Dézoomer"])
	local zoomIn = ZoomButton("Interface\\Buttons\\UI-PlusButton", 2, L["Zoomer"])
	zoomOut:SetPoint("BOTTOMLEFT", 6, 6)
	zoomIn:SetPoint("LEFT", zoomOut, "RIGHT", 4, 0)

	-- Poignée de redimensionnement (bas-droite), affichée au survol si la carte n'est pas figée.
	grip = CreateFrame("Button", nil, frame)
	grip:SetSize(16, 16)
	grip:SetPoint("BOTTOMRIGHT", -1, 1)
	grip:SetNormalTexture("Interface\\ChatFrame\\UI-ChatIM-SizeGrabber-Up")
	grip:SetPushedTexture("Interface\\ChatFrame\\UI-ChatIM-SizeGrabber-Down")
	grip:SetHighlightTexture("Interface\\ChatFrame\\UI-ChatIM-SizeGrabber-Highlight")
	-- Pendant le redimensionnement, le coin haut-gauche reste fixe (ancre TOPLEFT, gardée par
	-- SavePosition) et la taille ne dépasse pas la place jusqu'aux bords de l'écran (unités de la
	-- fenêtre, qui a sa propre échelle) : la carte étant retenue dans l'écran, le jeu la repousserait
	-- et elle s'agrandirait d'un coup (comme Polypode Histoire 1.14.1). Départ depuis la souris.
	grip:SetScript("OnMouseDown", function()
		if Settings_().locked then
			return
		end
		local left, top = frame:GetLeft(), frame:GetTop()
		if left and top then
			local right = UIParent:GetRight() * UIParent:GetEffectiveScale() / frame:GetEffectiveScale()
			frame:ClearAllPoints()
			frame:SetPoint("TOPLEFT", UIParent, "BOTTOMLEFT", left, top)
			if frame.SetResizeBounds then
				frame:SetResizeBounds(MIN_WIDTH, MIN_HEIGHT, Clamp(right - left, MIN_WIDTH, MAX_WIDTH),
					Clamp(top, MIN_HEIGHT, MAX_HEIGHT))
			end
		end
		frame:StartSizing("BOTTOMRIGHT", true)
	end)
	grip:SetScript("OnMouseUp", function()
		frame:StopMovingOrSizing()
		SavePosition()
		canvas:OnFrameSizeChanged() -- niveaux de zoom recalculés pour la nouvelle taille
		ApplyZoom()
	end)

	-- Carte du monde ou carte de vol de Blizzard ouverte : notre carte est figée (dernière image
	-- gardée). Le moteur de carte vide à chaque image et à chaque changement de carte des caches
	-- communs à toutes les cartes (ClearCachedActivitiesForPlayer de SharedMapPoiTemplates.lua :
	-- quêtes, expéditions, points d'intérêt), que nos fournisseurs remplissent ensuite. Faits depuis
	-- notre exécution teintée, ces caches teintaient la carte du monde qui les relisait : en combat,
	-- SetPassThroughButtons bloquée sur ses repères de quête (WoW Forever, 2026-12-16). Figée, notre
	-- carte ne les touche plus et la carte du monde les refait elle-même. Depuis 1.17.15, notre carte
	-- n'y touche plus du tout (voir TasksOnMap) ; le gel reste pour les autres réserves communes.
	-- Gel : la partie « masquage » du moteur (MapCanvasMixin.OnHide : événements, minuteurs et
	-- rappels des fournisseurs coupés, leurs repères restent affichés), plus de OnUpdate ni de
	-- OnEvent, repères insensibles à la souris (un clic sur une quête changerait le suivi depuis
	-- notre exécution, et la carte du monde se rafraîchirait teintée). Reprise : réglages d'origine,
	-- puis notre OnShow (carte du joueur, caches vidés, tout redessiné).
	local pinMouse = {} -- [repère] = { clic, survol } d'avant le gel
	local function Freeze()
		MapCanvasMixin.OnHide(canvas)
		canvas:SetScript("OnUpdate", nil)
		canvas:SetScript("OnEvent", nil)
		pcall(function()
			for pin in canvas:EnumerateAllPins() do
				pinMouse[pin] = { pin:IsMouseClickEnabled(), pin:IsMouseMotionEnabled() }
				pin:SetMouseClickEnabled(false)
				pin:SetMouseMotionEnabled(false)
			end
		end)
		ns.mapFrozen = true
	end
	-- Remet les réglages d'avant le gel, sans redessiner.
	local function Unfreeze()
		ns.mapFrozen = false
		for pin, mouse in pairs(pinMouse) do
			pin:SetMouseClickEnabled(mouse[1])
			pin:SetMouseMotionEnabled(mouse[2])
		end
		wipe(pinMouse)
		canvas:SetScript("OnUpdate", canvas.OnUpdate)
		canvas:SetScript("OnEvent", canvas.OnEvent)
	end
	-- Fournisseurs changés dans les options pendant le gel : appliqués après la reprise (fournisseurs
	-- de nouveau actifs, SetProviderGroup pouvant masquer puis réafficher la carte).
	local function ApplyPendingProviders()
		if ns.providersPending then
			ns.providersPending = false
			ns.ApplyProviders()
		end
	end
	-- Petite carte masquée pendant le gel (fenêtre fermée...) : le masquage du moteur est déjà fait.
	canvas:SetScript("OnHide", function(self)
		if ns.mapFrozen then
			Unfreeze()
			ApplyPendingProviders()
			return
		end
		MapCanvasMixin.OnHide(self)
	end)

	local BLIZZARD_MAPS = { "WorldMapFrame", "FlightMapFrame" }
	local function BlizzardMapShown()
		for _, name in ipairs(BLIZZARD_MAPS) do
			local other = _G[name]
			if type(other) == "table" and other.IsShown and other:IsShown() then
				return true
			end
		end
		return false
	end
	local function UpdateBlizzardMapPause()
		local paused = BlizzardMapShown()
		if paused == (ns.mapFrozen == true) or not canvas:IsVisible() then
			return
		end
		if paused then
			Freeze()
		else
			Unfreeze()
			canvas:GetScript("OnShow")(canvas)
			ApplyPendingProviders()
			if ns.OnBlizzardMapClosed then
				ns.OnBlizzardMapClosed() -- icônes de HereBeDragons reprises (Plugins.lua)
			end
		end
	end
	-- Vérifié à chaque image par notre propre OnUpdate, jamais par HookScript sur la carte du monde :
	-- une accroche s'exécute au milieu du code de Blizzard (ouverture / fermeture de la fenêtre) et
	-- teinte la suite. En 1.17.1, à la fermeture, la gestion de la manette qui suivait
	-- (FrameControlsManager → barre d'actions de la manette) voyait SetPreferredGamepadInteractTarget
	-- refusée (Forever, 2026-12-16).

	-- Survol, coordonnées et suivi du joueur.
	local elapsedTick, elapsedFollow = 0, 0
	frame:SetScript("OnUpdate", function(_, elapsed)
		UpdateBlizzardMapPause()
		elapsedTick = elapsedTick + elapsed
		if elapsedTick < TICK then
			return
		end
		elapsedFollow = elapsedFollow + elapsedTick
		elapsedTick = 0
		local isOver = frame:IsMouseOver()
		if isOver ~= hovered then
			UpdateHover(isOver)
		end
		if header:IsShown() then
			UpdateCoords()
		end
		if elapsedFollow >= FOLLOW_INTERVAL then
			elapsedFollow = 0
			if Settings_().followPlayer and not hovered and not ns.mapFrozen then
				local before = canvas:GetMapID()
				SetMap(PlayerMapID())
				if before ~= canvas:GetMapID() and header:IsShown() then
					UpdateZoneText()
				end
				CenterOnPlayer()
			end
		end
	end)

	-- Fournisseurs de Blizzard, puis ceux des réglages, puis ceux des autres fichiers : ajoutés
	-- carte masquée (avant le premier affichage).
	providers.base = {}
	for _, name in ipairs(PROVIDER_GROUPS.base) do
		local provider = CreateProvider(name)
		if provider and pcall(canvas.AddDataProvider, canvas, provider) then
			table.insert(providers.base, provider)
		end
	end
	local labels = CreateProvider("AreaLabelDataProviderMixin") -- nom des sous-zones au survol
	if labels then
		pcall(labels.SetOffsetY, labels, -10)
		if pcall(canvas.AddDataProvider, canvas, labels) then
			table.insert(providers.base, labels)
		end
	end
	local group = CreateGroupMembersProvider() -- flèche du joueur, points du groupe
	if group and pcall(canvas.AddDataProvider, canvas, group) then
		table.insert(providers.base, group)
	end
	if ns.InitMembers then
		ns.InitMembers(canvas)
	end
	ns.ApplyProviders()
	if ns.InitPlugins then
		ns.InitPlugins(canvas)
	end
	if ns.InitReveal then
		ns.InitReveal(canvas) -- zones inexplorées sur le repère d'exploration
	end

	-- Option autoFit : chaque changement de carte (zone, suivi du joueur, lien de carte) ajuste le
	-- cadre, à l'image suivante (la carte finit de se mettre en place dans SetMapID).
	local fitPending = false
	hooksecurefunc(canvas, "OnMapChanged", function()
		if not Settings_().autoFit or fitPending then
			return
		end
		fitPending = true
		C_Timer.After(0, function()
			fitPending = false
			ns.FitToMap()
		end)
	end)

	ApplyLayout()
	UpdateLockButton()
	UpdateHover(false)
	canvas:Show()
	P.ui.mapFrame = frame
end

-- Cadre ajusté aux proportions de la carte affichée (clic gauche sur l'en-tête) : largeur gardée,
-- hauteur recalculée ; si elle sort des bornes, c'est la largeur qui s'adapte. Rien si la carte
-- est figée. Vue dézoomée, la carte remplit alors tout le cadre.
function ns.FitToMap()
	if not (frame and canvas) or Settings_().locked then
		return
	end
	local layers = C_Map.GetMapArtLayers(canvas:GetMapID())
	local layer = layers and layers[1]
	if not (layer and layer.layerWidth and layer.layerWidth > 0 and layer.layerHeight > 0) then
		return
	end
	local ratio = layer.layerHeight / layer.layerWidth
	local border = 2 * (Settings_().borderSize or 1) -- cadre des deux côtés
	local width = frame:GetWidth()
	local height = (width - border) * ratio + border
	if height < MIN_HEIGHT or height > MAX_HEIGHT then
		height = Clamp(height, MIN_HEIGHT, MAX_HEIGHT)
		width = Clamp((height - border) / ratio + border, MIN_WIDTH, MAX_WIDTH)
	end
	frame:SetSize(width, height)
	SavePosition()
	canvas:OnFrameSizeChanged() -- niveaux de zoom recalculés pour la nouvelle taille
	ApplyZoom()
end

-- Taille des repères du groupe (Blizzard) et de ceux de Polypode.
function ns.ApplyMemberScale()
	local provider = ns.groupMembersProvider
	if provider then
		local scale = Settings_().memberScale / 100
		provider:SetUnitPinSize("player", PLAYER_PIN_SIZE * scale)
		provider:SetUnitPinSize("party", PARTY_PIN_SIZE * scale)
		provider:SetUnitPinSize("raid", RAID_PIN_SIZE * scale)
		if provider.pin then
			provider.pin:SynchronizePinSizes()
		end
	end
	if ns.RefreshMembers then
		ns.RefreshMembers()
	end
end

-- Affiche / masque la carte (bouton « Map », /poly map) ; show nil = bascule.
local built = false
function P.ToggleMap(show)
	if not built then
		-- Construction précédente interrompue par une erreur : cadre vide écarté, on recommence.
		if frame then
			frame:Hide()
			frame = nil
		end
		Build()
		built = true
	end
	if show == nil then
		show = not frame:IsShown()
	end
	Settings_().shown = show
	frame:SetShown(show)
end

-- OPTIONS -------------------------------------------------------------------------------------

local function BuildSettingsPanel()
	if not (Settings and Settings.RegisterProxySetting) then
		return
	end
	local category, layout
	if P.optionsCategory and Settings.RegisterVerticalLayoutSubcategory then
		category, layout = Settings.RegisterVerticalLayoutSubcategory(P.optionsCategory, L["Map"])
	else
		category, layout = Settings.RegisterVerticalLayoutCategory(L["Polypode Map"])
	end
	-- Chaque réglage est aussi rappelé dans la petite fenêtre du clic droit (P.ToggleOptionsPopup).
	local popupItems = {}
	local function Color(text)
		return P.ColorClicks and P.ColorClicks(text) or text
	end
	local function Register(field, varType, label, onChange)
		return Settings.RegisterProxySetting(category, "POLYPODE_MAP_" .. field:upper(), varType, label,
			DEFAULTS[field],
			function()
				return Settings_()[field]
			end,
			function(value)
				Settings_()[field] = value
				if onChange then
					onChange(value)
				end
				if ns.OnLayoutChanged then
					ns.OnLayoutChanged()
				end
			end)
	end
	local function AddCheck(field, label, tooltip, onChange)
		local setting = Register(field, Settings.VarType.Boolean, label, onChange)
		tooltip = Color(tooltip)
		Settings.CreateCheckbox(category, setting, tooltip)
		popupItems[#popupItems + 1] = { kind = "check", setting = setting, tooltip = tooltip }
	end
	local function PercentText(value)
		return string.format("%d %%", value)
	end
	-- formatter : texte de la valeur (pourcentage par défaut).
	local function AddSlider(field, label, min, max, step, tooltip, onChange, formatter)
		formatter = formatter or PercentText
		local setting = Register(field, Settings.VarType.Number, label, onChange)
		tooltip = Color(tooltip)
		local options = Settings.CreateSliderOptions(min, max, step)
		if MinimalSliderWithSteppersMixin then
			options:SetLabelFormatter(MinimalSliderWithSteppersMixin.Label.Right, formatter)
		end
		Settings.CreateSlider(category, setting, options, tooltip)
		popupItems[#popupItems + 1] = { kind = "slider", setting = setting, min = min, max = max, step = step,
			format = formatter, tooltip = tooltip }
	end
	local function AddDropdown(field, label, values, tooltip, onChange)
		local setting = Register(field, Settings.VarType.String, label, onChange)
		tooltip = Color(tooltip)
		Settings.CreateDropdown(category, setting, function()
			local container = Settings.CreateControlTextContainer()
			for _, value in ipairs(values) do
				container:Add(value[1], value[2])
			end
			return container:GetData()
		end, tooltip)
		popupItems[#popupItems + 1] = { kind = "dropdown", setting = setting, values = values, tooltip = tooltip }
	end

	-- En tête : disposition (copier depuis un autre personnage, par défaut, annuler), Profiles.lua.
	if ns.AddLayoutSettings then
		ns.AddLayoutSettings(category, layout, popupItems)
	end

	AddCheck("shown", L["Afficher la carte"],
		ns.hasPolypode and L["Petite carte de zone permanente. Même effet que le bouton « Map » de Polypode et /poly map."]
			or L["Petite carte de zone permanente. Même effet que le bouton de la minicarte et /pmap."],
		function(value)
			P.ToggleMap(value)
		end)
	AddCheck("minimapButton", L["Bouton de la minicarte"],
		L["Bouton rond au bord de la minicarte : clic gauche, afficher / masquer la carte ; clic droit, options ; "
		.. "glisser, le déplacer autour de la minicarte."],
		function()
			if ns.ApplyMinimapButton then
				ns.ApplyMinimapButton()
			end
		end)
	AddCheck("locked", L["Figer la carte"],
		L["Empêche de déplacer (glisser l'en-tête) et de redimensionner (poignée bas-droite) la carte. "
		.. "Même effet que le cadenas de l'en-tête."],
		function(value)
			ns.SetLocked(value)
		end)
	AddCheck("followPlayer", L["Suivre le joueur"],
		L["Quand la souris n'est pas sur la carte : affiche la carte de votre zone, centrée sur vous."])
	AddCheck("autoFit", L["Ajuster le cadre à chaque carte"],
		L["À chaque changement de carte (zone, suivi du joueur, lien de carte), le cadre prend les proportions "
		.. "de la nouvelle carte, comme au clic gauche sur l'en-tête : largeur gardée, hauteur recalculée. "
		.. "Sans effet si la carte est figée."],
		function(value)
			if value then
				ns.FitToMap()
			end
		end)
	AddCheck("headerAlways", L["En-tête toujours visible"],
		L["Affiche en permanence le nom de la zone et vos coordonnées en haut de la carte (sinon : au survol)."],
		ns.RefreshHover)
	AddSlider("opacity", L["Opacité hors survol"], 10, 100, 5,
		L["Opacité de la carte quand la souris n'est pas dessus (100 % = opaque)."], ns.RefreshHover)
	AddSlider("scale", L["Taille de la fenêtre"], 50, 200, 5,
		L["Échelle de toute la fenêtre de la carte."], ns.ApplyLayout)
	AddSlider("borderSize", L["Épaisseur du cadre"], 0, 10, 1,
		L["Cadre autour de la carte, en pixels (0 = aucun, 1 = fin trait noir par défaut)."], ns.ApplyLayout,
		function(value)
			return L["%d px"]:format(value)
		end)
	local borderLabels = { black = L["Noir"], grey = L["Gris"], white = L["Blanc"], gold = L["Doré"], blue = L["Bleu"],
		class = L["Couleur de classe"] }
	local borderValues = {}
	for _, choice in ipairs(BORDER_COLORS) do
		borderValues[#borderValues + 1] = { choice[1], borderLabels[choice[1]] }
	end
	AddDropdown("borderColor", L["Couleur du cadre"], borderValues,
		L["Couleur du cadre autour de la carte (avec une épaisseur d'au moins 1 pixel)."], ns.ApplyLayout)
	AddSlider("pinScale", L["Taille des icônes"], 30, 150, 5,
		L["Taille des icônes de Blizzard sur la carte (quêtes, points d'intérêt, maîtres de vol...)."],
		ns.ApplyLayout)
	AddSlider("memberScale", L["Taille des personnages"], 50, 250, 10,
		L["Taille de votre flèche, des points du groupe et des repères des personnages de Polypode."],
		ns.ApplyMemberScale)
	if ns.hasPolypode then
		AddCheck("showNames", L["Noms des personnages"],
			L["Affiche le nom de chaque personnage de Polypode au-dessus de son repère."],
			function()
				if ns.RefreshMembers then
					ns.RefreshMembers()
				end
			end)
		AddCheck("showAll", L["Tous les personnages"],
			L["Montre tous les personnages du roster de Polypode, et non seulement ceux de l'équipe sélectionnée."],
			function()
				if ns.RefreshMembers then
					ns.RefreshMembers()
				end
			end)
	end
	AddCheck("showQuests", L["Quêtes"],
		L["Quêtes en cours, quêtes disponibles, objectifs bonus et contenu suivi."], ns.ApplyProviders)
	AddCheck("showWorldQuests", L["Expéditions"], L["Expéditions (quêtes mondiales) de la zone."], ns.ApplyProviders)
	AddCheck("showHereBeDragons", L["Points TomTom"],
		L["Points de TomTom (et des autres addons qui passent par HereBeDragons) sur la carte. "
		.. "Alt + clic droit sur la carte : nouveau point TomTom."], ns.ApplyProviders)
	AddCheck("showHandyNotes", "HandyNotes", L["Notes des modules de HandyNotes, si l'addon est installé."],
		ns.ApplyProviders)
	AddCheck("showBtWQuests", "BtWQuests",
		L["Quêtes disponibles des chaînes de BtWQuests et objectifs des quêtes suivies, si l'addon est installé "
		.. "(ses propres options d'affichage sur la carte restent valables). Clic sur un repère : point de navigation."],
		ns.ApplyProviders)
	AddCheck("showMidnightRoutine", "MidnightRoutine",
		L["Point de navigation de la routine en cours de MidnightRoutine, si l'addon est installé."], ns.ApplyProviders)
	AddCheck("showNaowhRoute", "Naowh Forever",
		L["Chemin du trajet en cours de Naowh Forever (Journeys), en pointillés comme sur sa carte du monde, "
		.. "si l'addon est installé (WoW Forever)."], ns.ApplyProviders)
	if ns.REVEAL_DATA then
		AddCheck("revealMap", L["Zones inexplorées"],
			L["Montre en bleuté les parties des zones que ce personnage n'a pas encore explorées "
			.. "(données reprises de l'addon MapUtils, WoW Forever)."], ns.RefreshReveal)
	end
	AddCheck("showZoneLevels", L["Niveau des zones"],
		L["Dans l'en-tête, ajoute après le nom de la zone sa tranche de niveaux, en couleur selon la "
		.. "difficulté pour ce personnage."], ns.RefreshZoneText)
	if ns.hasPolypode then
		AddCheck("ping", L["Ping au clic"],
			L["Clic sur la carte : signal animé à cet endroit, montré aussi sur la carte des autres personnages "
			.. "(qui ont Polypode Map)."])
	end
	AddDropdown("strata", L["Plan de la fenêtre"], {
		{ "FULLSCREEN_DIALOG", L["7 - Plein écran (dialogue)"] }, { "FULLSCREEN", L["6 - Plein écran"] },
		{ "DIALOG", L["5 - Dialogue (défaut)"] }, { "HIGH", L["4 - Haut"] }, { "MEDIUM", L["3 - Moyen"] },
		{ "LOW", L["2 - Bas"] }, { "BACKGROUND", L["1 - Arrière-plan"] },
	}, L["Plan d'affichage de la carte par rapport au reste de l'interface, du plus haut (7) au plus bas (1). "
		.. "Par défaut « Dialogue » : devant les barres d'action et la plupart des fenêtres ; descendre si la "
		.. "carte cache quelque chose. Au-dessus de « Dialogue », elle peut passer devant les menus."],
		ns.ApplyLayout)

	Settings.RegisterAddOnCategory(category)
	ns.settingsCategory = category
	ns.settingsPopup = { key = "Map", title = L["Options de la carte"], items = popupItems, category = category }
end

-- INTÉGRATION À POLYPODE ----------------------------------------------------------------------

ns.OnLanguageApplied(function()
	if not P.AddTitleButton then
		return
	end
	local function TooltipLines()
		if ns.IsGamepad() then
			return {
				L["Polypode Map"],
				L["Clic gauche : afficher / masquer la petite carte de zone (personnages de l'équipe, quêtes, TomTom)."],
				L["Clic droit : options de la carte, recentrer la carte"],
			}
		end
		return {
			L["Polypode Map"],
			L["Clic gauche : afficher / masquer la petite carte de zone (personnages de l'équipe, quêtes, TomTom)."],
			L["Maj + clic gauche : recentrer la carte (position, taille et plan par défaut), comme /poly map reset"],
			L["Clic droit : options de la carte"],
		}
	end
	P.AddTitleButton({
		text = L["Map"],
		width = 50,
		rightClick = true,
		onClick = function(button, mouseButton)
			if mouseButton == "RightButton" and ns.IsGamepad() and MenuUtil then
				-- Interface manette : Maj + clic malaisé, le recentrage passe par ce menu.
				ContextMenu(button, function(_, root)
					root:CreateTitle(L["Polypode Map"])
					root:CreateButton(L["Options de la carte"], function()
						ns.ShowOptions(button)
					end)
					root:CreateButton(L["Recentrer la carte"], ns.ResetMap)
					root:CreateButton(L["Disposition de la carte..."], function()
						ns.ShowLayoutMenu(button)
					end)
				end)
			elseif mouseButton == "RightButton" then
				ns.ShowOptions(button)
			elseif IsShiftKeyDown() then
				ns.ResetMap()
			else
				P.ToggleMap()
			end
		end,
		-- Infobulle qui suit le mode (Polypode 2.19.0 : fonction acceptée), sinon liste fixe.
		tooltip = P.TITLE_TOOLTIP_FUNCTION and TooltipLines or TooltipLines(),
		onCreate = function(button)
			P.ui.mapButton = button
		end,
	})
end)

-- Carte remise au centre de l'écran, à sa taille et à son plan par défaut, et affichée.
function ns.ResetMap()
	local db = Settings_()
	for _, field in ipairs({ "point", "relativePoint", "x", "y", "width", "height", "scale", "strata" }) do
		db[field] = DEFAULTS[field]
	end
	db.point, db.relativePoint, db.x, db.y = "CENTER", "CENTER", 0, 0
	db.locked = false
	P.ToggleMap(true)
	ApplyLayout()
	UpdateLockButton()
end

-- /poly map : bascule ; /poly map reset : carte recentrée.
local function SlashMap(args)
	if args and args[1] and args[1]:lower() == "reset" then
		ns.ResetMap()
	else
		P.ToggleMap()
	end
end

-- /pmap (et /pmap reset), avec ou sans Polypode.
SLASH_POLYPODEMAP1 = "/pmap"
SlashCmdList.POLYPODEMAP = function(message)
	local args = {}
	for word in (message or ""):gmatch("%S+") do
		args[#args + 1] = word
	end
	SlashMap(args)
end

ns.OnLanguageApplied(function()
	if P.RegisterSlashCommand then
		P.RegisterSlashCommand("map", SlashMap, L["afficher / masquer la petite carte de zone (map reset : la recentrer)"])
		P.RegisterSlashCommand("carte", SlashMap) -- alias
	end
end)

-- Équipe sélectionnée, roster changés : les repères suivent.
if P.RefreshUI then
	hooksecurefunc(P, "RefreshUI", function()
		if ns.RefreshMembers then
			ns.RefreshMembers()
		end
	end)
end

-- ÉVÉNEMENTS ----------------------------------------------------------------------------------

local events = CreateFrame("Frame")
events:RegisterEvent("ADDON_LOADED")
events:RegisterEvent("PLAYER_LOGIN")
events:RegisterEvent("PLAYER_ENTERING_WORLD")
events:RegisterEvent("ZONE_CHANGED_NEW_AREA")
events:RegisterEvent("ZONE_CHANGED")
events:RegisterEvent("ZONE_CHANGED_INDOORS")
events:SetScript("OnEvent", function(_, event, addonName)
	if event == "ADDON_LOADED" then
		if addonName == ADDON_NAME then
			local isNew = PolypodeMapDB == nil -- premier lancement de la carte sur ce personnage
			PolypodeMapDB = PolypodeMapDB or {}
			for key, value in pairs(DEFAULTS) do
				if PolypodeMapDB[key] == nil then
					PolypodeMapDB[key] = value
				end
			end
			-- 1.2.0 : plan par défaut passé de « Bas » à « Dialogue », repris une fois.
			if not PolypodeMapDB.strataDialog then
				PolypodeMapDB.strata = DEFAULTS.strata
				PolypodeMapDB.strataDialog = true
			end
			-- Dispositions partagées ; disposition par défaut pour un nouveau personnage (Profiles.lua).
			if ns.OnSettingsLoaded then
				ns.OnSettingsLoaded(isNew)
			end
			-- Relevés du diagnostic de teinte (1.17.4 à 1.17.13, retiré en 1.17.14) : effacés.
			PolypodeMapDB.taintTrace, PolypodeMapDB.taintScan, PolypodeMapDB.taintStacks = nil, nil, nil
		end
	elseif event == "PLAYER_LOGIN" then
		C_Timer.After(0, BuildSettingsPanel) -- Polypode crée P.optionsCategory à son PLAYER_LOGIN
		if Settings_().shown then
			P.ToggleMap(true)
		end
	elseif frame and frame:IsShown() then
		-- Nouvelle zone : carte du joueur (même sans suivi), nom de zone à jour.
		if event ~= "ZONE_CHANGED" and event ~= "ZONE_CHANGED_INDOORS" then
			SetMap(PlayerMapID())
		end
		UpdateZoneText()
	end
end)
