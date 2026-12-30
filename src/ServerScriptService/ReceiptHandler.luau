--!strict
-- ReceiptHandler.luau
local MarketplaceService = game:GetService("MarketplaceService")
local Players = game:GetService("Players")
local ReceiptHandler = {}

export type GrantCallback = (player: Player, productId: number, receiptInfo: any) -> boolean
local DataManager: any = nil
local grantFn: GrantCallback? = nil
local receiptLocks: { [string]: boolean } = {}

function ReceiptHandler.Process(receiptInfo: any): Enum.ProductPurchaseDecision
	if not DataManager or not grantFn then return Enum.ProductPurchaseDecision.NotProcessedYet end
	local player = Players:GetPlayerByUserId(receiptInfo.PlayerId)
	if not player then return Enum.ProductPurchaseDecision.NotProcessedYet end
	local purchaseId = tostring(receiptInfo.PurchaseId)
	if receiptLocks[purchaseId] then return Enum.ProductPurchaseDecision.NotProcessedYet end
	receiptLocks[purchaseId] = true
	local decision = Enum.ProductPurchaseDecision.NotProcessedYet
	local ok, err = pcall(function()
		local prof = DataManager.getProfile(player)
		if DataManager.hasProcessedReceipt(prof, purchaseId) then decision = Enum.ProductPurchaseDecision.PurchaseGranted; return end
		local granted = (grantFn :: GrantCallback)(player, receiptInfo.ProductId, receiptInfo)
		if granted then
			DataManager.recordProcessedReceipt(prof, purchaseId)
			if DataManager.saveProfileImmediate(player) then decision = Enum.ProductPurchaseDecision.PurchaseGranted end
		end
	end)
	receiptLocks[purchaseId] = nil
	if not ok then warn("[ReceiptHandler] ProcessReceipt error: " .. tostring(err)); return Enum.ProductPurchaseDecision.NotProcessedYet end
	return decision
end

function ReceiptHandler.Init(dataMgr: any, onGrantProduct: GrantCallback)
	DataManager = dataMgr; grantFn = onGrantProduct
	MarketplaceService.ProcessReceipt = function(receiptInfo) return ReceiptHandler.Process(receiptInfo) end
end

return ReceiptHandler