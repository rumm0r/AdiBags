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

local addonName = ...
---@class AdiBags: AceAddon
local addon = LibStub('AceAddon-3.0'):GetAddon(addonName)
local L = addon.L

--<GLOBALS
local _G = _G
local BACKPACK_CONTAINER = _G.BACKPACK_CONTAINER or ( Enum.BagIndex and Enum.BagIndex.Backpack ) or 0
local REAGENTBAG_CONTAINER = ( Enum.BagIndex and Enum.BagIndex.REAGENTBAG_CONTAINER ) or 5
local ContainerFrame_GenerateFrame = _G.ContainerFrame_GenerateFrame
local ContainerFrame_GetOpenFrame = _G.ContainerFrame_GetOpenFrame
local GetContainerNumSlots = C_Container and _G.C_Container.GetContainerNumSlots or _G.GetContainerNumSlots
local NUM_BAG_SLOTS = _G.NUM_BAG_SLOTS
local NUM_REAGENTBAG_SLOTS = _G.NUM_REAGENTBAG_SLOTS
local NUM_TOTAL_EQUIPPED_BAG_SLOTS = _G.NUM_TOTAL_EQUIPPED_BAG_SLOTS
local NUM_BANKBAGSLOTS = _G.NUM_BANKBAGSLOTS
local NUM_CONTAINER_FRAMES = _G.NUM_CONTAINER_FRAMES
local pairs = _G.pairs
--GLOBALS>

--------------------------------------------------------------------------------
-- Bag-related function hooks
--------------------------------------------------------------------------------

local hookedBags = {}
addon.hookedBags = hookedBags

-- Taint-safe bag hooks (Mainline-API clients: WoW Forever, Retail).
-- Replacing Blizzard's bag functions (RawHook) taints every Blizzard code path that calls
-- them, and anything restricted that runs afterwards gets blocked. Example: MailFrame_Show
-- calls OpenAllBags() and then C_ChatInfo.PerformEmote(), so opening a mailbox would fail
-- with "blocked from an action only available to the Blizzard UI".
-- So on these clients Blizzard's functions always run untouched; Blizzard's own bag windows
-- are hidden (reparented) and AdiBags only post-hooks them (hooksecurefunc).
-- Blizzard's functions call each other (ToggleAllBags -> CloseBag/CloseBackpack, OpenBackpack ->
-- OpenBag, ...). Post-hooks fire innermost first and outermost last, so each hook just records
-- what was asked and the LAST request (the outermost call, i.e. what the player actually did)
-- is applied on the next frame.
addon.useSecureBagHooks = addon.isRetail
local containersFrames = {}
do
	for i = 1, NUM_CONTAINER_FRAMES, 1 do
		containersFrames[i] = _G["ContainerFrame"..i]
	end
end

local IterateBuiltInContainers
do
	local GetContainerNumSlots = GetContainerNumSlots
	local function iter(maxContainer, id)
		while id < maxContainer do
			id = id + 1
			if not hookedBags[id] and GetContainerNumSlots(id) > 0 then
				return id
			end
		end
	end

	local function none() end

	function IterateBuiltInContainers()
		if addon.useSecureBagHooks then
			return none
		end
		if addon:GetInteractingWindow() == "BANKFRAME" then
			if addon.hasBankTabs then
				local last = NUM_TOTAL_EQUIPPED_BAG_SLOTS
				for id in pairs(addon.BAG_IDS.BANK) do
					if id > last then last = id end
				end
				return iter, last, -1
			elseif addon.isRetail then
				return iter, NUM_TOTAL_EQUIPPED_BAG_SLOTS+1 + NUM_BANKBAGSLOTS, -1
			else
				return iter, NUM_BAG_SLOTS + NUM_BANKBAGSLOTS, -1
			end
		else
			return iter, NUM_BAG_SLOTS, -1
		end
	end
end

function addon:GetContainerFrame(id, spawn)
	if addon.useSecureBagHooks then
		-- Blizzard's own bag windows manage themselves in this mode.
		return
	end
	for _, frame in pairs(containersFrames) do
		if frame:IsShown() and frame:GetID() == id then
			return frame
		end
	end
	if spawn then
		local size = GetContainerNumSlots(id)
		if size > 0 then
			local frame = ContainerFrame_GetOpenFrame(id)
			ContainerFrame_GenerateFrame(frame, size, id)
		end
	end
end

function addon:ToggleAllBags()
	local open, total = 0, 0
	for i, bag in self:IterateBags() do
		if bag:CanOpen() then
			total = total + 1
			if bag:IsOpen() then
				open = open + 1
			end
		end
	end
	for id in IterateBuiltInContainers() do
		total = total + 1
		if self:GetContainerFrame(id) then
			open = open + 1
		end
	end
	if open == total then
		return self:CloseAllBags()
	else
		return self:OpenAllBags()
	end
end

function addon:OpenAllBags(requesterFrame)
	if requesterFrame then return end -- UpdateInteractingWindow takes care of these cases
	for _, bag in self:IterateBags() do
		bag:Open()
	end
	for id in IterateBuiltInContainers() do
		self:GetContainerFrame(id, true)
	end
end

function addon:CloseAllBags(requesterFrame)
	if requesterFrame then return end -- UpdateInteractingWindow takes care of these cases
	local found = false
	for i, bag in self:IterateBags() do
		if bag:Close() then
			found = true
		end
	end
	for id in IterateBuiltInContainers() do
		local frame = self:GetContainerFrame(id)
		if frame then
			frame:Hide()
			found = 1
		end
	end
	return found
end

function addon:OpenBag(id)
	local ourBag = hookedBags[id]
	if ourBag then
		return ourBag:Open()
	else
		local frame = self:GetContainerFrame(id, true)
		if frame then
			frame:Hide()
		end
	end
end

function addon:CloseBag(id)
	local ourBag = hookedBags[id]
	if ourBag then
		return ourBag:Close()
	end
end

function addon:ToggleBag(id)
	local ourBag = hookedBags[id]
	if ourBag then
		return ourBag:Toggle()
	else
		local frame = self:GetContainerFrame(id, true)
		if frame then
			frame:Hide()
		end
	end
end

function addon:OpenBackpack()
	local ourBackpack = hookedBags[BACKPACK_CONTAINER]
	if ourBackpack then
		self.backpackWasOpen = ourBackpack:IsOpen()
		ourBackpack:Open()
	else
		local frame = self:GetContainerFrame(BACKPACK_CONTAINER, true)
		self.backpackWasOpen = not not frame
	end
	return self.backpackWasOpen
end

function addon:CloseBackpack()
	if self.backpackWasOpen then
		return
	end
	local ourBackpack = hookedBags[BACKPACK_CONTAINER]
	if ourBackpack then
		return ourBackpack:Close()
	else
		local frame = self:GetContainerFrame(BACKPACK_CONTAINER)
		if frame then
			frame:Hide()
		end
	end
end

function addon:ToggleBackpack()
	local ourBackpack = hookedBags[BACKPACK_CONTAINER]
	if ourBackpack then
		return ourBackpack:Toggle()
	end
	local frame = self:GetContainerFrame(BACKPACK_CONTAINER)
	if frame then
		self:CloseAllBags()
	else
		self:OpenBackpack()
	end
end

function addon:CloseSpecialWindows()
	return self:CloseAllBags()
end

--------------------------------------------------------------------------------
-- Taint-safe hooks (see addon.useSecureBagHooks above)
--------------------------------------------------------------------------------

do
	local UIHider
	-- Hide (or restore) Blizzard's own bag windows. Not protected frames, so this is allowed anytime.
	function addon:SetBlizzardBagFramesHidden(hidden)
		if not UIHider then
			UIHider = CreateFrame("Frame")
			UIHider:Hide()
		end
		local parent = hidden and UIHider or UIParent
		if _G.ContainerFrameCombinedBags then
			_G.ContainerFrameCombinedBags:SetParent(parent)
		end
		for _, frame in pairs(containersFrames) do
			frame:SetParent(parent)
		end
	end

	local pending, pendingArg, scheduled = nil, nil, false

	local function ApplyPending()
		scheduled = false
		local intent, arg = pending, pendingArg
		pending, pendingArg = nil, nil
		if not intent or not addon:IsEnabled() then return end
		if intent == "toggleAll" then
			addon:ToggleAllBags()
		elseif intent == "openAll" then
			addon:OpenAllBags()
		elseif intent == "closeAll" then
			addon:CloseAllBags()
		elseif intent == "toggleBackpack" then
			addon:ToggleBackpack()
		elseif intent == "openBackpack" then
			addon:OpenBackpack()
		elseif intent == "closeBackpack" then
			addon:CloseBackpack()
		elseif intent == "toggleBag" then
			addon:ToggleBag(arg)
		elseif intent == "openBag" then
			addon:OpenBag(arg)
		elseif intent == "closeBag" then
			addon:CloseBag(arg)
		end
	end

	-- intent false = a call made on behalf of a window (merchant, mail, bank...): cancel whatever
	-- the nested calls asked for; AdiBags_InteractingWindowChanged handles those cases.
	local function Queue(intent, arg)
		pending, pendingArg = intent, arg
		if not scheduled then
			scheduled = true
			C_Timer.After(0, ApplyPending)
		end
	end

	local handlers = {
		ToggleAllBags = function() Queue("toggleAll") end,
		OpenAllBags = function(requesterFrame) Queue(not requesterFrame and "openAll" or false) end,
		CloseAllBags = function(requesterFrame) Queue(not requesterFrame and "closeAll" or false) end,
		ToggleBackpack = function() Queue("toggleBackpack") end,
		OpenBackpack = function() Queue("openBackpack") end,
		CloseBackpack = function() Queue("closeBackpack") end,
		ToggleBag = function(id) Queue("toggleBag", id) end,
		OpenBag = function(id) Queue("openBag", id) end,
		CloseBag = function(id) Queue("closeBag", id) end,
	}

	local installed = false
	function addon:EnableSecureBagHooks()
		self:SetBlizzardBagFramesHidden(true)
		self.secureBagHooksActive = true
		if installed then return end -- hooksecurefunc can't be undone; the flag turns them off
		installed = true
		for name, handler in pairs(handlers) do
			if type(_G[name]) == "function" then
				hooksecurefunc(name, function(...)
					if addon.secureBagHooksActive then return handler(...) end
				end)
			end
		end
		hooksecurefunc("CloseSpecialWindows", function()
			if addon.secureBagHooksActive then addon:CloseSpecialWindows() end
		end)
	end

	function addon:DisableSecureBagHooks()
		self.secureBagHooksActive = false
		pending, pendingArg = nil, nil
		self:SetBlizzardBagFramesHidden(false)
	end
end
