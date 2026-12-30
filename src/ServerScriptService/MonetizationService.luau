--!strict
-- MonetizationService: PolicyService compliance, MarketplaceService receipts/passes, Crystal payments & Studio Test Mode

local MarketplaceService = game:GetService("MarketplaceService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local ServerScriptService = game:GetService("ServerScriptService")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local UpgradeAndShopConfig = require(Shared:WaitForChild("UpgradeAndShopConfig"))
local PolicyManager = require(ServerScriptService:WaitForChild("PolicyManager"))
local ReceiptHandler = require(ServerScriptService:WaitForChild("ReceiptHandler"))

local MonetizationService = {}

local DataManager: any = nil
local SimulationEngine: any = nil

local function grantItemEffect(player: Player, item: any, sourceLabel: string): boolean
	local prof = DataManager.getProfile(player)
	if item.kind == "pass" then
		prof.OwnedPasses[item.id] = true
		if item.id == "pass_vip" then prof.UnlockedHeroes.hero_dracul = true
		elseif item.id == "pass_seraph" or item.id == "pass_architect" then prof.UnlockedHeroes.hero_seraph = true end
		DataManager.markDirty(player)
		DataManager.syncProfileToClient(player)
		DataManager.sendToast(player, sourceLabel .. "Активировано: " .. item.titleRU, sourceLabel .. "Activated: " .. item.titleEN, item.colorHex or "#E5C07B")
		return true
	elseif item.kind == "currency" then
		local g = item.goldAmount or 0
		local c = item.crystalAmount or 0
		if g > 0 then prof.Gold += g; prof.Stats.TotalGoldEarned += g end
		if c > 0 then prof.Crystals += c end
		DataManager.markDirty(player)
		DataManager.syncProfileToClient(player)
		DataManager.sendToast(player, sourceLabel .. "Получено: " .. item.titleRU, sourceLabel .. "Received: " .. item.titleEN, item.colorHex or "#E5C07B")
		return true
	elseif item.kind == "drop" then
		local ok = SimulationEngine.triggerSupplyDrop(player, item.id)
		if ok then DataManager.sendToast(player, sourceLabel .. "ДРОП: " .. item.titleRU, sourceLabel .. "DROP: " .. item.titleEN, item.colorHex or "#55FFFF") end
		return ok
	elseif item.kind == "mob_donate" then
		local ok = SimulationEngine.triggerMobDonation(player, item.id)
		if ok then DataManager.sendToast(player, sourceLabel .. "ПРИЗЫВ: " .. item.titleRU, sourceLabel .. "SUMMON: " .. item.titleEN, item.colorHex or "#FF44FF") end
		return ok
	end
	return false
end

local function findShopItemByRobloxId(id: number, kindFilter: string?): any
	if id <= 0 then return nil end
	for _, sku in ipairs(UpgradeAndShopConfig.ShopItemOrder) do
		local item = UpgradeAndShopConfig.ShopItems[sku]
		if item and item.robloxId == id and (not kindFilter or item.kind == kindFilter) then return item end
	end
	return nil
end

function MonetizationService.checkPlayerPolicies(player: Player)
	local prof = DataManager.getProfile(player)
	PolicyManager.LoadForPlayer(player)
	prof.PolicyRestricted = PolicyManager.IsPaidRandomRestricted(player)
	for _, sku in ipairs(UpgradeAndShopConfig.ShopItemOrder) do
		local item = UpgradeAndShopConfig.ShopItems[sku]
		if item and item.kind == "pass" and item.robloxId and item.robloxId > 0 then
			local hasOk, owns = pcall(function() return MarketplaceService:UserOwnsGamePassAsync(player.UserId, item.robloxId) end)
			if hasOk and owns then
				prof.OwnedPasses[item.id] = true
				if item.id == "pass_vip" then prof.UnlockedHeroes.hero_dracul = true
				elseif item.id == "pass_seraph" or item.id == "pass_architect" then prof.UnlockedHeroes.hero_seraph = true end
			end
		end
	end
	DataManager.syncProfileToClient(player)
end

function MonetizationService.handleDonatePurchase(player: Player, skuId: string, useCrystals: boolean?)
	local item = UpgradeAndShopConfig.ShopItems[skuId]
	if not item then return end
	local prof = DataManager.getProfile(player)
	if (item.kind == "drop" or item.kind == "mob_donate") and not SimulationEngine.isPlayerInRun(player) then
		DataManager.sendToast(player, "Запустите забег, чтобы призвать на арену!", "Start a run first to summon on the arena!", "#FFCC44")
		return
	end
	if item.kind == "pass" and prof.OwnedPasses[item.id] then
		DataManager.sendToast(player, "Эта привилегия уже активна!", "You already own this pass!", "#4CC9B0")
		return
	end
	if useCrystals and item.crystalPrice and item.crystalPrice > 0 then
		if prof.Crystals < item.crystalPrice then
			DataManager.sendToast(player, "Недостаточно кристаллов ❖!", "Not enough Crystals ❖!", "#E05A5A")
			return
		end
		prof.Crystals -= item.crystalPrice
		DataManager.markDirty(player)
		DataManager.syncProfileToClient(player)
		grantItemEffect(player, item, "[❖] ")
		return
	end
	if item.isRandom and prof.PolicyRestricted and not useCrystals then
		DataManager.sendToast(player, "Покупка случайных наборов ограничена в вашем регионе. Используйте Кристаллы ❖!", "Paid random items are restricted in your region. Use Abyss Crystals ❖!", "#F28C38")
		return
	end
	if item.robloxId and item.robloxId > 0 then
		if item.kind == "pass" then pcall(function() MarketplaceService:PromptGamePassPurchase(player, item.robloxId) end)
		else pcall(function() MarketplaceService:PromptProductPurchase(player, item.robloxId) end) end
		return
	end
	if RunService:IsStudio() then
		grantItemEffect(player, item, "[STUDIO ТЕСТ] ")
	else
		-- Production safety: NEVER silently spend Crystals when user clicked a Robux button for an unlinked SKU!
		DataManager.sendToast(player, "Товар за Robux скоро станет доступен в магазине.", "This Robux item is not yet linked in Roblox.", "#E5C07B")
	end
end

function MonetizationService.init(dataMgr: any, simEngine: any)
	DataManager = dataMgr
	SimulationEngine = simEngine
	ReceiptHandler.Init(DataManager, function(player: Player, productId: number)
		local item = findShopItemByRobloxId(productId, nil)
		if not item then return false end
		return grantItemEffect(player, item, "")
	end)
	MarketplaceService.PromptGamePassPurchaseFinished:Connect(function(player, gamePassId, wasPurchased)
		if not wasPurchased then return end
		local item = findShopItemByRobloxId(gamePassId, "pass")
		if item then grantItemEffect(player, item, ""); DataManager.saveProfile(player) end
	end)
end

return MonetizationService