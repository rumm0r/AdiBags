--[[
AdiBags - Adirelle's bag addon.
Copyright 2010-2021 Adirelle (adirelle@gmail.com)
All rights reserved.

This file is part of AdiBags.

AdiBags is free software: you can redistribute it and/or modify
it under the terms of the GNU General Public License as published by
the Free Software Foundation, either version 3 of the License, or
(at your option) any later version.

AdiBags is distributed in the hope that it will be useful,
but WITHOUT ANY WARRANTY; without even the implied warranty of
MERCHANTABILITY or FITNESS FOR A PARTICULAR PURPOSE.  See the
GNU General Public License for more details.

You should have received a copy of the GNU General Public License
along with AdiBags.  If not, see <http://www.gnu.org/licenses/>.
--]]

local addonName, addon = ...
local L = addon.L

--<GLOBALS
local _G = _G
local BACKPACK_CONTAINER = _G.BACKPACK_CONTAINER or ( Enum.BagIndex and Enum.BagIndex.Backpack ) or 0
local REAGENTBAG_CONTAINER = ( Enum.BagIndex and Enum.BagIndex.REAGENTBAG_CONTAINER ) or 5
local band = _G.bit.band
local BankFrame = _G.BankFrame
local BANK_BAG = _G.BANK_BAG
local BANK_BAG_PURCHASE = _G.BANK_BAG_PURCHASE
local BANK_CONTAINER = addon.BANK_CONTAINER
local REAGENTBANK_CONTAINER = addon.REAGENTBANK_CONTAINER
local ClearCursor = _G.ClearCursor
local ContainerIDToInventoryID = C_Container and _G.C_Container.ContainerIDToInventoryID or _G.ContainerIDToInventoryID
local COSTS_LABEL = _G.COSTS_LABEL
local CreateFrame = _G.CreateFrame
local CursorHasItem = _G.CursorHasItem
local CursorUpdate = _G.CursorUpdate
local GameTooltip = _G.GameTooltip
local GetBankSlotCost = _G.GetBankSlotCost
local GetCoinTextureString = _G.C_CurrencyInfo.GetCoinTextureString
local GetContainerItemID = C_Container and _G.C_Container.GetContainerItemID or _G.GetContainerItemID
local GetContainerItemInfo = C_Container and _G.C_Container.GetContainerItemInfo or _G.GetContainerItemInfo
local GetContainerNumFreeSlots = C_Container and _G.C_Container.GetContainerNumFreeSlots or _G.GetContainerNumFreeSlots
local GetContainerNumSlots = C_Container and _G.C_Container.GetContainerNumSlots or _G.GetContainerNumSlots
local geterrorhandler = _G.geterrorhandler
local GetInventoryItemTexture = _G.GetInventoryItemTexture
local GetItemInfo = _G.C_Item.GetItemInfo
local GetNumBankSlots = _G.GetNumBankSlots
local ipairs = _G.ipairs
local IsInventoryItemLocked = _G.IsInventoryItemLocked
local next = _G.next
local NUM_REAGENTBAG_SLOTS = _G.NUM_REAGENTBAG_SLOTS
local NUM_TOTAL_EQUIPPED_BAG_SLOTS = _G.NUM_TOTAL_EQUIPPED_BAG_SLOTS
local NUM_BANKGENERIC_SLOTS = _G.NUM_BANKGENERIC_SLOTS
local pairs = _G.pairs
local pcall = _G.pcall
local PickupBagFromSlot = _G.PickupBagFromSlot
local PickupContainerItem = C_Container and C_Container.PickupContainerItem or PickupContainerItem
local PlaySound = _G.PlaySound
local PutItemInBag = _G.PutItemInBag
local select = _G.select
local SetItemButtonDesaturated = _G.SetItemButtonDesaturated
local SetItemButtonTexture = _G.SetItemButtonTexture
local SetItemButtonTextureVertexColor = _G.SetItemButtonTextureVertexColor
local StaticPopup_Show = _G.StaticPopup_Show
local strjoin = _G.strjoin
local tinsert = _G.tinsert
local tsort = _G.table.sort
local unpack = _G.unpack
local wipe = _G.wipe
--GLOBALS>

local ITEM_SIZE = addon.ITEM_SIZE
local ITEM_SPACING = addon.ITEM_SPACING
local BAG_INSET = addon.BAG_INSET
local TOP_PADDING = addon.TOP_PADDING

local BAG_IDS = addon.BAG_IDS

--------------------------------------------------------------------------------
-- Swaping process
--------------------------------------------------------------------------------

local EmptyBag
do
	local swapFrame = CreateFrame("Frame")
	local otherBags = {}
	local locked = {}
	local timeout = 0
	local currentBag, currentSlot, numSlots

	function swapFrame:Done()
		self:UnregisterAllEvents()
		self:Hide()
		currentBag = nil
		wipe(locked)
		addon:SetGlobalLock(false)
	end

	local function FindSlotForItem(bags, itemId, itemCount)
		local itemFamily = addon.GetItemFamily(itemId)
		local maxStack = select(8, GetItemInfo(itemId)) or 1
		addon:Debug('FindSlotForItem', itemId, GetItemInfo(itemId), 'count=', itemCount, 'maxStack=', maxStack, 'family=', itemFamily, 'bags:', unpack(bags))
		local bestBag, bestSlot, bestScore
		for i, bag in pairs(bags) do
			local bagFamily = addon:GetBagFamily(bag)
			local scoreBonus = band(bagFamily, itemFamily or 0) ~= 0 and maxStack or 0
			local numSlots = addon:CanBagHoldFamily(bagFamily, itemFamily) and GetContainerNumSlots(bag) or 0
			for slot = 1, numSlots do
				local texture, slotCount, locked = addon:GetContainerItemTextureCountLocked(bag, slot)
				if not locked and (not texture or GetContainerItemID(bag, slot) == GetContainerItemID(bag, slot)) then
					slotCount = slotCount or 0
					if slotCount + itemCount <= maxStack then
						local slotScore = slotCount + scoreBonus
						if not bestScore or slotScore > bestScore then
							addon:Debug('FindSlotForItem', bag, slot, 'slotCount=', slotCount, 'score=', slotScore, 'NEW BEST SLOT')
							bestBag, bestSlot, bestScore = bag, slot, slotScore
						--@debug@
						else
							addon:Debug('FindSlotForItem', bag, slot, 'slotCount=', slotCount, 'score=', slotScore, '<', bestScore)
						--@end-debug@
						end
					--@debug@
					else
						addon:Debug('FindSlotForItem', bag, slot, 'slotCount=', slotCount, ': not enough space')
					--@end-debug@
					end
				end
			end
		end
		addon:Debug('FindSlotForItem =>', bestBag, bestSlot)
		return bestBag, bestSlot
	end

	function swapFrame:ProcessInner()
		if not CursorHasItem() then
			while currentSlot < numSlots do
				currentSlot = currentSlot + 1
				local itemId = GetContainerItemID(currentBag, currentSlot)
				if itemId then
					local count = addon:GetContainerItemStackCount(currentBag, currentSlot)
					PickupContainerItem(currentBag, currentSlot)
					if CursorHasItem() then
						locked[currentBag] = true
						local destBag, destSlot = FindSlotForItem(otherBags, itemId, count or 1)
						if destBag and destSlot then
							PickupContainerItem(destBag, destSlot)
							if not CursorHasItem() then
								locked[destBag] = true
								return
							end
						end
						break
					end
				end
			end
		end
		ClearCursor()
		self:Done()
	end

	function swapFrame:Process()
		local ok, msg = pcall(self.ProcessInner, self)
		if not ok then
			self:Done()
			geterrorhandler()(msg)
		else
			timeout = 2
			self:Show()
		end
	end

	swapFrame:Hide()
	swapFrame:SetScript('OnUpdate', function(self, elapsed)
		if elapsed > timeout then
			self:Done()
		else
			timeout = timeout - elapsed
		end
	end)

	swapFrame:SetScript('OnEvent', function(self, event, bagOrSlot)
		addon:Debug(event, bagOrSlot)
		if event == 'PLAYERBANKSLOTS_CHANGED' then
			if bagOrSlot > 0 and bagOrSlot <= NUM_BANKGENERIC_SLOTS then
				bagOrSlot = -1
			else
				return
			end
		end
		locked[bagOrSlot] = nil
		if not next(locked) then
			self:Process()
		end
	end)

	function EmptyBag(bag)
		ClearCursor()
		wipe(otherBags)
		local bags = BAG_IDS[BAG_IDS.BANK[bag] and "BANK_ONLY" or "BAGS"]
		for otherBag in pairs(bags) do
			-- Only keys fit in the keyring, so never use it as a destination.
			if otherBag ~= bag and otherBag ~= addon.KEYRING_CONTAINER then
				tinsert(otherBags, otherBag)
			end
		end
		if #otherBags > 0 then
			tsort(otherBags)
			currentBag, currentSlot, numSlots = bag, 0, GetContainerNumSlots(bag)
			addon:SetGlobalLock(true)
			if not addon.hasBankTabs then
				-- Bank tabs are plain containers and fire BAG_UPDATE.
				swapFrame:RegisterEvent('PLAYERBANKSLOTS_CHANGED')
			end
			swapFrame:RegisterEvent('BAG_UPDATE')
			swapFrame:Process()
		end
	end
end

--------------------------------------------------------------------------------
-- Regular bag buttons
--------------------------------------------------------------------------------
local bagButtonClass, bagButtonProto
if addon.isRetail then
	bagButtonClass, bagButtonProto = addon:NewClass("BagSlotButton", "ItemButton", nil, "ABEvent-1.0")
else
	bagButtonClass, bagButtonProto = addon:NewClass("BagSlotButton", "Button", "ItemButtonTemplate", "ABEvent-1.0")
end

function bagButtonProto:OnCreate(bag)
	self.bag = bag
	self.invSlot = ContainerIDToInventoryID(bag)

	self:GetNormalTexture():SetSize(64 * 37 / ITEM_SIZE, 64 * 37 / ITEM_SIZE)
	self:SetSize(ITEM_SIZE, ITEM_SIZE)

	self:EnableMouse(true)
	self:RegisterForDrag("LeftButton")
	self:RegisterForClicks("LeftButtonUp", "RightButtonUp")

	self:SetScript('OnShow', self.OnShow)
	self:SetScript('OnHide', self.OnHide)
	self:SetScript('OnEnter', self.OnEnter)
	self:SetScript('OnLeave', self.OnLeave)
	self:SetScript('OnDragStart', self.OnDragStart)
	self:SetScript('OnReceiveDrag', self.OnClick)
	self:SetScript('OnClick', self.OnClick)
	self.UpdateTooltip = self.OnEnter

	self.Count = _G[self:GetName().."Count"]
end

function bagButtonProto:UpdateLock()
	if addon.globalLock then
		self:Disable()
		SetItemButtonDesaturated(self, true)
	else
		self:Enable()
		SetItemButtonDesaturated(self, IsInventoryItemLocked(self.invSlot))
	end
end

function bagButtonProto:Update()
	local icon = GetInventoryItemTexture("player", self.invSlot)
	self.hasItem = not not icon
	if self.hasItem then
		local total, free = GetContainerNumSlots(self.bag), GetContainerNumFreeSlots(self.bag)
		if total > 0 then
			self.isEmpty = (total == free)
			self.Count:SetFormattedText("%d", total-free)
			if free == 0 then
				self.Count:SetTextColor(1, 0, 0)
			else
				self.Count:SetTextColor(1, 1, 1)
			end
			self.Count:Show()
		else
			self.Count:Hide()
		end
	else
		icon = [[Interface\PaperDoll\UI-PaperDoll-Slot-Bag]]
		self.Count:Hide()
	end
	SetItemButtonTexture(self, icon)
	self:UpdateLock()
end

function bagButtonProto:OnShow()
	self:RegisterEvent("BAG_UPDATE")
	self:RegisterEvent("ITEM_LOCK_CHANGED")
	self:RegisterMessage("AdiBags_GlobalLockChanged", "Update")
	self:Update()
end

function bagButtonProto:OnHide()
	self:UnregisterAllEvents()
	self:UnregisterAllMessages()
end

function bagButtonProto:OnEnter()
	GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
	if not GameTooltip:SetInventoryItem("player", self.invSlot) then
		if self.tooltipText then
			GameTooltip:SetText(self.tooltipText)
		end
	elseif not self.isEmpty then
		GameTooltip:AddLine(L['Right-click to try to empty this bag.'])
		GameTooltip:Show()
	end
	CursorUpdate(self)
end

function bagButtonProto:OnLeave()
	if GameTooltip:GetOwner() == self then
		GameTooltip:Hide()
	end
end

local pendingUpdate = {}

function bagButtonProto:OnClick(button)
	if self.hasItem and button == "RightButton" then
		if not self.isEmpty then
			EmptyBag(self.bag)
		end
	else
		if not PutItemInBag(self.invSlot) and self.hasItem then
			PickupBagFromSlot(self.invSlot)
		end
		pendingUpdate[self.invSlot] = true
	end
end

function bagButtonProto:OnDragStart()
	if self.hasItem then
		PickupBagFromSlot(self.invSlot)
		pendingUpdate[self.invSlot] = true
	end
end

function bagButtonProto:BAG_UPDATE(event, bag, ...)
	if bag == self.bag then
		return self:Update()
	end
end

function bagButtonProto:ITEM_LOCK_CHANGED(event, invSlot, containerSlot)
	if not (containerSlot and invSlot == self.invSlot) or pendingUpdate[self.invSlot] then
		return self:Update()
	end
end

--------------------------------------------------------------------------------
-- Bank bag buttons
--------------------------------------------------------------------------------

local bankButtonClass, bankButtonProto = addon:NewClass("BankSlotButton", "BagSlotButton")

function bankButtonProto:OnClick(button)
	if self.toPurchase then
		PlaySound(SOUNDKIT.IG_MAINMENU_OPTION)
		StaticPopup_Show("CONFIRM_BUY_BANK_SLOT")
	else
		return bagButtonProto.OnClick(self, button)
	end
end

function bankButtonProto:UpdateStatus()
	local numSlots = GetNumBankSlots()
	local bankSlot
	if addon.isRetail then
		bankSlot = self.bag - NUM_TOTAL_EQUIPPED_BAG_SLOTS
	else 
		bankSlot = self.bag - NUM_BAG_SLOTS
	end
	self.toPurchase = nil
	if bankSlot <= numSlots then
		SetItemButtonTextureVertexColor(self, 1, 1, 1)
		self.tooltipText = BANK_BAG
	else
		SetItemButtonTextureVertexColor(self, 1, 0.1, 0.1)
		local cost = GetBankSlotCost(bankSlot)
		if bankSlot == numSlots + 1 then
			BankFrame.nextSlotCost = cost
			self.tooltipText = strjoin("",
				BANK_BAG_PURCHASE, "\n",
				COSTS_LABEL, " ", GetCoinTextureString(cost), "\n",
				L["Click to purchase"]
			)
			self.toPurchase = true
		else
			self.tooltipText = strjoin("", BANK_BAG_PURCHASE, "\n", COSTS_LABEL, " ", GetCoinTextureString(cost))
		end
	end
end

function bankButtonProto:Update()
	bagButtonProto.Update(self)
	self:UpdateStatus()
end

function bankButtonProto:PLAYERBANKSLOTS_CHANGED(event, bankSlot)
	if bankSlot - NUM_BANKGENERIC_SLOTS == self.bag - NUM_BAG_SLOTS then
		self:Update()
	end
end

function bankButtonProto:OnShow()
	self:RegisterEvent("PLAYERBANKSLOTS_CHANGED")
	self:RegisterEvent("PLAYERBANKBAGSLOTS_CHANGED", "UpdateStatus")
	self:RegisterEvent("PLAYER_MONEY", "UpdateStatus")
	bagButtonProto.OnShow(self)
end

--------------------------------------------------------------------------------
-- Bank tab bag buttons (bank-tab clients such as WoW Forever)
--
-- On these clients the bank is made of tabs. Tab 1 is the base bank; tabs 2+ are
-- bag slots: buying one gives a slot that holds a bag, and the bag's contents
-- show up as container Enum.BagIndex.CharacterBankTab_N. The bag item itself
-- lives at (Enum.BagIndex.Characterbanktab, N). Mirrors Blizzard's
-- BankItemButtonBagMixin, which can't be reused because it expects BankFrame as
-- its parent.
--------------------------------------------------------------------------------

local bankTabButtonClass, bankTabButtonProto
if addon.hasBankTabs then

	-- C_Bank.PurchaseBankTab is restricted: called from addon code (even via Blizzard's
	-- confirm popup with addon-made data) it is blocked as "only available to the Blizzard
	-- UI". Blizzard provides BankPanelPurchaseButtonScriptTemplate for addons: its OnClick
	-- is Blizzard's own, it reads the bank type from the 'overrideBankType' attribute and
	-- shows the confirm popup securely. We lay one over our button and only show/hide it;
	-- never set or wrap its OnClick.
	function addon:CreateSecureBankPurchaseButton(parent, bankType, onEnter, onLeave)
		if not C_XMLUtil or not C_XMLUtil.GetTemplateInfo or not C_XMLUtil.GetTemplateInfo("BankPanelPurchaseButtonScriptTemplate") then
			return nil
		end
		local button = CreateFrame("Button", nil, parent, "BankPanelPurchaseButtonScriptTemplate")
		button:SetAttribute("overrideBankType", bankType)
		button:SetAllPoints(parent)
		button:SetFrameLevel(parent:GetFrameLevel() + 5)
		button:RegisterForClicks("LeftButtonUp")
		if onEnter then button:HookScript("OnEnter", function() onEnter(parent) end) end
		if onLeave then button:HookScript("OnLeave", function() onLeave(parent) end) end
		button:Hide()
		return button
	end
	bankTabButtonClass, bankTabButtonProto = addon:NewClass("BankTabBagButton", "ItemButton", nil, "ABEvent-1.0")

	local function IsTabPurchased(bankType, bag)
		local ids = C_Bank.FetchPurchasedBankTabIDs(bankType)
		if ids then
			for _, id in ipairs(ids) do
				if id == bag then return true end
			end
		end
		return false
	end

	function bankTabButtonProto:OnCreate(bag)
		self.bag = bag
		self.bankType = addon.BANK_TAB_TYPE[bag]
		if self.bankType == Enum.BankType.Account then
			self.holderBag = Enum.BagIndex.Accountbanktab
			self.bagSlotID = bag - Enum.BagIndex.AccountBankTab_1 + 1
		else
			self.holderBag = Enum.BagIndex.Characterbanktab
			self.bagSlotID = bag - Enum.BagIndex.CharacterBankTab_1 + 1
		end

		self:GetNormalTexture():SetSize(64 * 37 / ITEM_SIZE, 64 * 37 / ITEM_SIZE)
		self:SetSize(ITEM_SIZE, ITEM_SIZE)

		self:EnableMouse(true)
		self:RegisterForDrag("LeftButton")
		self:RegisterForClicks("LeftButtonUp", "RightButtonUp")

		self:SetScript('OnShow', self.OnShow)
		self:SetScript('OnHide', self.OnHide)
		self:SetScript('OnEnter', self.OnEnter)
		self:SetScript('OnLeave', self.OnLeave)
		self:SetScript('OnDragStart', self.OnDragStart)
		self:SetScript('OnReceiveDrag', self.OnClick)
		self:SetScript('OnClick', self.OnClick)
		self.UpdateTooltip = self.OnEnter

		self.Count = self.Count or _G[self:GetName().."Count"]

		self.PurchaseButton = addon:CreateSecureBankPurchaseButton(self, self.bankType, self.OnEnter, self.OnLeave)
	end

	-- Tab 1 is the base bank, not a bag slot: it only shows up here while it is unclaimed.
	function bankTabButtonProto:IsBaseBank()
		return self.bagSlotID == 1
	end

	function bankTabButtonProto:GetHolderInfo()
		if self:IsBaseBank() then return nil end
		return GetContainerItemInfo(self.holderBag, self.bagSlotID)
	end

	function bankTabButtonProto:UpdateLock()
		if addon.globalLock then
			self:Disable()
			SetItemButtonDesaturated(self, true)
		else
			self:Enable()
			local info = self:GetHolderInfo()
			SetItemButtonDesaturated(self, info and info.isLocked or false)
		end
	end

	function bankTabButtonProto:Update()
		local info = self:GetHolderInfo()
		local icon = info and info.iconFileID
		self.hasItem = not not icon
		self.isEmpty = true
		if self.hasItem then
			local total, free = GetContainerNumSlots(self.bag), GetContainerNumFreeSlots(self.bag)
			if total > 0 then
				self.isEmpty = (total == free)
				self.Count:SetFormattedText("%d", total-free)
				if free == 0 then
					self.Count:SetTextColor(1, 0, 0)
				else
					self.Count:SetTextColor(1, 1, 1)
				end
				self.Count:Show()
			else
				self.Count:Hide()
			end
		elseif self:IsBaseBank() then
			icon = [[Interface\Icons\INV_Misc_Bag_10_Blue]]
			self.Count:Hide()
		else
			icon = [[Interface\PaperDoll\UI-PaperDoll-Slot-Bag]]
			self.Count:Hide()
		end
		SetItemButtonTexture(self, icon)
		self:UpdateStatus()
		self:UpdateLock()
	end

	function bankTabButtonProto:UpdateStatus()
		self.toPurchase = nil
		if IsTabPurchased(self.bankType, self.bag) then
			SetItemButtonTextureVertexColor(self, 1, 1, 1)
			self.tooltipText = self:IsBaseBank() and L["Bank"] or BANK_BAG
			if self.PurchaseButton then self.PurchaseButton:Hide() end
			return
		end
		SetItemButtonTextureVertexColor(self, 1, 0.1, 0.1)
		local numPurchased = C_Bank.FetchNumPurchasedBankTabs(self.bankType) or 0
		local tabData = C_Bank.FetchNextPurchasableBankTabData(self.bankType)
		if tabData and self.bagSlotID == numPurchased + 1 then
			self.tooltipText = strjoin("",
				BANK_BAG_PURCHASE, "\n",
				COSTS_LABEL, " ", GetCoinTextureString(tabData.tabCost or 0), "\n",
				L["Click to purchase"]
			)
			self.toPurchase = true
		else
			self.tooltipText = BANK_BAG_PURCHASE
		end
		if self.PurchaseButton then
			-- Showing/hiding is fine out of combat; this frame isn't protected.
			self.PurchaseButton:SetShown(self.toPurchase and not InCombatLockdown())
		end
	end

	function bankTabButtonProto:OnShow()
		self:RegisterEvent("BAG_UPDATE")
		self:RegisterEvent("BAG_CONTAINER_UPDATE", "Update")
		self:RegisterEvent("BANK_TABS_CHANGED", "Update")
		self:RegisterEvent("PLAYERBANKSLOTS_CHANGED", "Update")
		self:RegisterEvent("ITEM_LOCK_CHANGED")
		self:RegisterEvent("PLAYER_MONEY", "UpdateStatus")
		self:RegisterMessage("AdiBags_GlobalLockChanged", "Update")
		self:Update()
	end

	function bankTabButtonProto:OnHide()
		self:UnregisterAllEvents()
		self:UnregisterAllMessages()
	end

	function bankTabButtonProto:OnEnter()
		GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
		if self.hasItem and GameTooltip:SetBagItem(self.holderBag, self.bagSlotID) then
			if not self.isEmpty then
				GameTooltip:AddLine(L['Right-click to try to empty this bag.'])
				GameTooltip:Show()
			end
		elseif self.tooltipText then
			GameTooltip:SetText(self.tooltipText)
		end
		CursorUpdate(self)
	end

	bankTabButtonProto.OnLeave = bagButtonProto.OnLeave

	function bankTabButtonProto:OnClick(button)
		-- Purchases go through the secure PurchaseButton overlay, never through here.
		if self.toPurchase or self:IsBaseBank() then
			return
		elseif self.hasItem and button == "RightButton" then
			if not self.isEmpty then
				EmptyBag(self.bag)
			end
		else
			-- Puts the bag on the cursor into the slot, or picks up the bag in the slot.
			PickupContainerItem(self.holderBag, self.bagSlotID)
		end
	end

	function bankTabButtonProto:OnDragStart()
		if self.hasItem and not self:IsBaseBank() then
			PickupContainerItem(self.holderBag, self.bagSlotID)
		end
	end

	function bankTabButtonProto:BAG_UPDATE(event, bag)
		if bag == self.bag then
			return self:Update()
		end
	end

	function bankTabButtonProto:ITEM_LOCK_CHANGED(event, bag, slot)
		if bag == self.holderBag and slot == self.bagSlotID then
			return self:Update()
		end
	end
end

--------------------------------------------------------------------------------
-- Backpack bag panel scripts
--------------------------------------------------------------------------------

local function Panel_OnShow(self)
	PlaySound(self.openSound)
	addon:SendMessage('AdiBags_FiltersChanged', true)
end

local function Panel_OnHide(self)
	PlaySound(self.closeSound)
	addon:SendMessage('AdiBags_FiltersChanged', true)
end

local function Panel_UpdateSkin(self)
	local backdrop, r, g, b, a = addon:GetContainerSkin(self:GetParent().name)
	self:SetBackdrop(backdrop)
	self:SetBackdropColor(r, g, b, a)
	local m = max(r, g, b)
	if m == 0 then
		self:SetBackdropBorderColor(0.5, 0.5, 0.5, a)
	else
		self:SetBackdropBorderColor(0.5+(0.5*r/m), 0.5+(0.5*g/m), 0.5+(0.5*b/m), a)
	end
end

local function Panel_ConfigChanged(self, event, name)
	if strsplit('.', name) == 'theme' then
		return Panel_UpdateSkin(self)
	end
end

--------------------------------------------------------------------------------
-- Panel creation
--------------------------------------------------------------------------------

function addon:CreateBagSlotPanel(container, name, bags, isBank)
	local self = CreateFrame("Frame", container:GetName().."Bags", container, "BackdropTemplate")
	self:SetPoint("BOTTOMLEFT", container, "TOPLEFT", 0, 4)

	self.openSound = isBank and SOUNDKIT.IG_MAINMENU_OPEN or SOUNDKIT.IG_BACKPACK_OPEN
	self.closeSound = isBank and SOUNDKIT.IG_MAINMENU_CLOSE or SOUNDKIT.IG_BACKPACK_CLOSE
	self:SetScript('OnShow', Panel_OnShow)
	self:SetScript('OnHide', Panel_OnHide)

	local title = self:CreateFontString(nil, "OVERLAY")
	self.Title = title
	title:SetFontObject(addon.fonts[string.lower(name)].bagFont)
	title:SetText(L["Equipped bags"])
	title:SetJustifyH("LEFT")
	title:SetPoint("TOPLEFT", BAG_INSET, -BAG_INSET)

	tsort(bags)
	self.buttons = {}
	local buttonClass = isBank and (bankTabButtonClass or bankButtonClass) or bagButtonClass
	local x = BAG_INSET
	local height = 0
	for i, bag in ipairs(bags) do
		if addon.KEYRING_CONTAINER and bag == addon.KEYRING_CONTAINER then
			-- The keyring has no bag slot.
		elseif bankTabButtonClass and addon.BANK_TAB_TYPE[bag] then
			-- Bank tab 1 is the base bank and has no bag slot; account tabs are not shown here.
			local unclaimedBaseBank = bag == Enum.BagIndex.CharacterBankTab_1
				and (C_Bank.FetchNumPurchasedBankTabs(Enum.BankType.Character) or 0) == 0
			if addon.BANK_TAB_TYPE[bag] == Enum.BankType.Character and (bag > Enum.BagIndex.CharacterBankTab_1 or unclaimedBaseBank) then
				local button = bankTabButtonClass:Create(bag)
				button:SetParent(self)
				button:SetPoint("TOPLEFT", x, -TOP_PADDING)
				button:Show()
				x = x + ITEM_SIZE + ITEM_SPACING
				tinsert(self.buttons, button)
			end
		elseif bag ~= BACKPACK_CONTAINER and bag ~= BANK_CONTAINER and bag ~= REAGENTBANK_CONTAINER and bag ~= bag ~= REAGENTBAG_CONTAINER then
			local button = buttonClass:Create(bag)
			button:SetParent(self)
			button:SetPoint("TOPLEFT", x, -TOP_PADDING)
			button:Show()
			x = x + ITEM_SIZE + ITEM_SPACING
			tinsert(self.buttons, button)
		elseif bag == REAGENTBAG_CONTAINER then
			local titleReagent = self:CreateFontString(nil, "OVERLAY")
			self.TitleReagent = titleReagent
			titleReagent:SetFontObject(addon.font.bank.bagFont)
			titleReagent:SetText(L["Reagent"])
			titleReagent:SetJustifyH("RIGHT")
			titleReagent:SetPoint("TOPRIGHT", -BAG_INSET, -BAG_INSET)

			local button = buttonClass:Create(bag)
			button:SetParent(self)
			button:SetPoint("TOPLEFT", x + ITEM_SIZE, -TOP_PADDING)
			button:Show()
			x = x + ITEM_SIZE + ITEM_SPACING + ITEM_SIZE
			tinsert(self.buttons, button)
		end
	end

	self:SetWidth(x + BAG_INSET)
	self:SetHeight(BAG_INSET + TOP_PADDING + ITEM_SIZE)

	LibStub('ABEvent-1.0').RegisterMessage(self:GetName(), 'AdiBags_ConfigChanged', Panel_ConfigChanged, self)
	Panel_UpdateSkin(self)

	return self
end
