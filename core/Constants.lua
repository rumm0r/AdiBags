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

-- Constants for detecting WoW version.
-- WoW Forever reports its own project ID (WOW_PROJECT_CAMELOT, 18) but runs the
-- Mainline UI and API, so it takes the retail code paths. Content differences
-- (bank tabs, keyring, no reagent bank) are handled by the feature flags below.
addon.isForever = _G.WOW_PROJECT_CAMELOT ~= nil and WOW_PROJECT_ID == _G.WOW_PROJECT_CAMELOT
addon.isRetail = WOW_PROJECT_ID == WOW_PROJECT_MAINLINE or addon.isForever
addon.isClassic = WOW_PROJECT_ID == WOW_PROJECT_CLASSIC
addon.isBCC = WOW_PROJECT_ID == WOW_PROJECT_BURNING_CRUSADE_CLASSIC
addon.isWrath = WOW_PROJECT_ID == WOW_PROJECT_WRATH_CLASSIC
addon.isCata = WOW_PROJECT_ID == WOW_PROJECT_CATACLYSM_CLASSIC

-- Feature flags.
-- Bank tabs: each bank tab is its own container (Enum.BagIndex.CharacterBankTab_N /
-- AccountBankTab_N). There is no legacy BANK_CONTAINER (-1) or reagent bank (-3);
-- on these clients -1 is the keyring and -3 the account bank tab pseudo-container.
addon.hasBankTabs = addon.isRetail and Enum.BagIndex ~= nil and Enum.BagIndex.CharacterBankTab_1 ~= nil
	and C_Bank ~= nil and C_Bank.FetchPurchasedBankTabIDs ~= nil
addon.hasReagentBank = addon.isRetail and not addon.hasBankTabs
addon.hasKeyring = addon.isForever and Enum.BagIndex.Keyring ~= nil
	and (not C_ActionBar or not C_ActionBar.ShouldShowKeyring or C_ActionBar.ShouldShowKeyring())

-- Legacy bank container IDs. On bank-tab clients these are set to values that can never be
-- a real bag, so the old "bag == BANK_CONTAINER" checks are simply never true.
if addon.hasBankTabs then
	addon.BANK_CONTAINER = -1000
	addon.REAGENTBANK_CONTAINER = -1001
else
	addon.BANK_CONTAINER = _G.BANK_CONTAINER or ( Enum.BagIndex and Enum.BagIndex.Bank ) or -1
	addon.REAGENTBANK_CONTAINER = _G.REAGENTBANK_CONTAINER or ( Enum.BagIndex and Enum.BagIndex.Reagentbank ) or -3
end
addon.KEYRING_CONTAINER = addon.hasKeyring and Enum.BagIndex.Keyring or nil

-- Bank interactions. Newer clients (WoW Forever, Retail 11.2+) open the bank through
-- CharacterBanker and AccountBanker as well as the classic Banker type.
do
	local types = Enum.PlayerInteractionType or {}
	local bankTypes = {}
	for _, key in ipairs({ "Banker", "CharacterBanker", "AccountBanker" }) do
		if types[key] then bankTypes[types[key]] = key end
	end
	function addon:IsBankInteraction(kind)
		return kind ~= nil and bankTypes[kind] ~= nil
	end
	function addon:IsAccountBankInteraction(kind)
		return kind ~= nil and bankTypes[kind] == "AccountBanker"
	end
end

--<GLOBALS
local _G = _G
local BACKPACK_CONTAINER = _G.BACKPACK_CONTAINER or ( Enum.BagIndex and Enum.BagIndex.Backpack ) or 0
local REAGENTBAG_CONTAINER = ( Enum.BagIndex and Enum.BagIndex.ReagentBag ) or 5
local BANK_CONTAINER = addon.BANK_CONTAINER
local REAGENTBANK_CONTAINER = addon.REAGENTBANK_CONTAINER
local NUM_BAG_SLOTS = _G.NUM_BAG_SLOTS
local NUM_REAGENTBAG_SLOTS = _G.NUM_REAGENTBAG_SLOTS
local NUM_TOTAL_EQUIPPED_BAG_SLOTS = _G.NUM_TOTAL_EQUIPPED_BAG_SLOTS
local NUM_BANKBAGSLOTS = _G.NUM_BANKBAGSLOTS
local TRADE_GOODS = _G.Enum.ItemClass.Tradegoods
local GetItemSubClassInfo = _G.C_Item.GetItemSubClassInfo
local pairs = _G.pairs
--GLOBALS>

-- Backpack and bags
local BAGS = { [BACKPACK_CONTAINER] = BACKPACK_CONTAINER }

local BANK = {}
local BANK_ONLY = {}
local REAGENTBANK_ONLY = {}

-- bagID -> Enum.BankType for bank-tab containers
addon.BANK_TAB_TYPE = {}

if addon.hasBankTabs then

	-- Bags (backpack + equipped bags + reagent bag, then the keyring if present)
	for i = 1, NUM_TOTAL_EQUIPPED_BAG_SLOTS do BAGS[i] = i end
	if addon.KEYRING_CONTAINER then
		BAGS[addon.KEYRING_CONTAINER] = addon.KEYRING_CONTAINER
	end

	-- Character bank tabs go in the "bank" view, account bank tabs in the
	-- secondary view (which is the reagent bank view on older clients).
	-- Tabs that are not purchased simply report 0 slots.
	for i = 1, 20 do
		local id = Enum.BagIndex["CharacterBankTab_" .. i]
		if not id then break end
		BANK_ONLY[id] = id
		addon.BANK_TAB_TYPE[id] = Enum.BankType.Character
	end
	for i = 1, 20 do
		local id = Enum.BagIndex["AccountBankTab_" .. i]
		if not id then break end
		REAGENTBANK_ONLY[id] = id
		addon.BANK_TAB_TYPE[id] = Enum.BankType.Account
	end

	for _, bags in ipairs { BANK_ONLY, REAGENTBANK_ONLY } do
		for id in pairs(bags) do BANK[id] = id end
	end

elseif addon.isRetail then

	-- Bags
	for i = 1, NUM_TOTAL_EQUIPPED_BAG_SLOTS do BAGS[i] = i end

	-- Base bank bags
	BANK_ONLY = { [BANK_CONTAINER] = BANK_CONTAINER }
	for i = NUM_TOTAL_EQUIPPED_BAG_SLOTS + 1, NUM_TOTAL_EQUIPPED_BAG_SLOTS + NUM_BANKBAGSLOTS do BANK_ONLY[i] = i end

	--- Reagent bank bags
	REAGENTBANK_ONLY = { [REAGENTBANK_CONTAINER] = REAGENTBANK_CONTAINER }

	-- All bank bags
	for _, bags in ipairs { BANK_ONLY, REAGENTBANK_ONLY } do
		for id in pairs(bags) do BANK[id] = id end
	end
else
	for i = 1, NUM_BAG_SLOTS do BAGS[i] = i end
	BANK = { [BANK_CONTAINER] = BANK_CONTAINER }
	for i = NUM_BAG_SLOTS + 1, NUM_BAG_SLOTS + NUM_BANKBAGSLOTS do BANK[i] = i end
end

-- All bags
local ALL = {}
for _, bags in ipairs { BAGS, BANK } do
	for id in pairs(bags) do ALL[id] = id end
end

-- Expansion names
addon.EXPANSION_MAP = {
	[_G.LE_EXPANSION_CLASSIC] = _G.EXPANSION_NAME0,
	[_G.LE_EXPANSION_BURNING_CRUSADE] = _G.EXPANSION_NAME1
}
if addon.isRetail or addon.isWrath or addon.isCata then
	addon.EXPANSION_MAP[_G.LE_EXPANSION_WRATH_OF_THE_LICH_KING] = _G.EXPANSION_NAME2
	addon.EXPANSION_MAP[_G.LE_EXPANSION_CATACLYSM] = _G.EXPANSION_NAME3
	addon.EXPANSION_MAP[_G.LE_EXPANSION_MISTS_OF_PANDARIA] = _G.EXPANSION_NAME4
	addon.EXPANSION_MAP[_G.LE_EXPANSION_WARLORDS_OF_DRAENOR] = _G.EXPANSION_NAME5
	addon.EXPANSION_MAP[_G.LE_EXPANSION_LEGION] = _G.EXPANSION_NAME6
	addon.EXPANSION_MAP[_G.LE_EXPANSION_BATTLE_FOR_AZEROTH] = _G.EXPANSION_NAME7
	addon.EXPANSION_MAP[_G.LE_EXPANSION_SHADOWLANDS] = _G.EXPANSION_NAME8
	addon.EXPANSION_MAP[_G.LE_EXPANSION_DRAGONFLIGHT] = _G.EXPANSION_NAME9
end

if addon.isRetail then
	addon.EXPANSION_MAP[_G.LE_EXPANSION_WAR_WITHIN] = _G.EXPANSION_NAME10
end

-- Tradeskill subclassID -> subclassName
-- Note that this differs from what GetItemSubClassInfo returns (in comments); non-retail client returns aren't obsoleted.
addon.TRADESKILL_MAP = {
	[ 0] = GetItemSubClassInfo(TRADE_GOODS, 0),  -- "Trade Goods (OBSOLETE)"
	[ 1] = L["Engineering"],                     -- "Parts"
	[ 2] = GetItemSubClassInfo(TRADE_GOODS, 2),  -- "Explosives (OBSOLETE)"
	[ 3] = GetItemSubClassInfo(TRADE_GOODS, 3),  -- "Devices (OBSOLETE)"
	[ 4] = GetItemSubClassInfo(TRADE_GOODS, 4),  -- "Jewelcrafting"
	[ 5] = L["Tailoring"],                       -- "Cloth"
	[ 6] = L["Leatherworking"],                  -- "Leather"
	[ 7] = L["Mining"],                          -- "Metal & Stone"
	[ 8] = GetItemSubClassInfo(TRADE_GOODS, 8),  -- "Cooking"
	[ 9] = L["Herbalism"],                       -- "Herb"
	[10] = GetItemSubClassInfo(TRADE_GOODS, 10), -- "Elemental"
	[11] = GetItemSubClassInfo(TRADE_GOODS, 11), -- "Other"
	[12] = GetItemSubClassInfo(TRADE_GOODS, 12), -- "Enchanting"
	[13] = GetItemSubClassInfo(TRADE_GOODS, 13), -- "Materials (OBSOLETE)"
	[14] = GetItemSubClassInfo(TRADE_GOODS, 14), -- "Item Enchantment (OBSOLETE)"
	[15] = GetItemSubClassInfo(TRADE_GOODS, 15), -- "Weapon Enchantment - Obsolete"
	[16] = GetItemSubClassInfo(TRADE_GOODS, 16), -- "Inscription"
	[17] = GetItemSubClassInfo(TRADE_GOODS, 17), -- "Explosives and Devices (OBSOLETE)"
	[18] = GetItemSubClassInfo(TRADE_GOODS, 18), -- "Optional Reagents"
	[19] = GetItemSubClassInfo(TRADE_GOODS, 19), -- "Finishing Reagents"
}

addon.BAG_IDS = {
	BAGS = BAGS,
	BANK = BANK,
	BANK_ONLY = BANK_ONLY,
	REAGENTBANK_ONLY = REAGENTBANK_ONLY,
	ALL = ALL
}

addon.FAMILY_TAGS = {
--@noloc[[
	[0x00001] = L["QUIVER_TAG"], -- Quiver
	[0x00002] = L["AMMO_TAG"], -- Ammo Pouch
	[0x00004] = L["SOUL_BAG_TAG"], -- Soul Bag
	[0x00008] = L["LEATHERWORKING_BAG_TAG"], -- Leatherworking Bag
	[0x00010] = L["INSCRIPTION_BAG_TAG"], -- Inscription Bag
	[0x00020] = L["HERB_BAG_TAG"], -- Herb Bag
	[0x00040] = L["ENCHANTING_BAG_TAG"] , -- Enchanting Bag
	[0x00080] = L["ENGINEERING_BAG_TAG"], -- Engineering Bag
	[0x00100] = L["KEYRING_TAG"], -- Keyring
	[0x00200] = L["GEM_BAG_TAG"], -- Gem Bag
	[0x00400] = L["MINING_BAG_TAG"], -- Mining Bag
	[0x00800] = L["REAGENT_BAG_TAG"], -- Reagent Bag
	[0x08000] = L["TACKLE_BOX_TAG"], -- Tackle Box
	[0x10000] = L["COOKING_BAR_TAG"], -- Refrigerator
--@noloc]]
}

addon.FAMILY_ICONS = {
	[0x00001] = [[Interface\Icons\INV_Misc_Ammo_Arrow_01]], -- Quiver
	[0x00002] = [[Interface\Icons\INV_Misc_Ammo_Bullet_05]], -- Ammo Pouch
	[0x00004] = [[Interface\Icons\INV_Misc_Gem_Amethyst_02]], -- Soul Bag
	[0x00008] = [[Interface\Icons\Trade_LeatherWorking]], -- Leatherworking Bag
	[0x00010] = [[Interface\Icons\INV_Inscription_Tradeskill01]], -- Inscription Bag
	[0x00020] = [[Interface\Icons\Trade_Herbalism]], -- Herb Bag
	[0x00040] = [[Interface\Icons\Trade_Engraving]], -- Enchanting Bag
	[0x00080] = [[Interface\Icons\Trade_Engineering]], -- Engineering Bag
	[0x00100] = [[Interface\Icons\INV_Misc_Key_14]], -- Keyring
	[0x00200] = [[Interface\Icons\INV_Misc_Gem_BloodGem_01]], -- Gem Bag
	[0x00400] = [[Interface\Icons\Trade_Mining]], -- Mining Bag
	[0x00800] = [[Interface\Icons\INV_10_Tailoring_CraftingOptionalReagent_ExtraPockets_Color2]], -- Reagent Bag
	[0x08000] = [[Interface\Icons\Trade_Fishing]], -- Tackle Box
	[0x10000] = [[Interface\Icons\INV_Misc_Bag_Cooking]], -- Refrigerator
}

addon.ITEM_SIZE = 37
addon.ITEM_SPACING = 4
addon.SECTION_SPACING = addon.ITEM_SIZE / 3 + addon.ITEM_SPACING
addon.BAG_INSET = 8
addon.TOP_PADDING = 32
addon.HEADER_SIZE = 14 + addon.ITEM_SPACING
addon.EMPTY_SLOT_FILE = [[Interface\BUTTONS\UI-EmptySlot]]

addon.BACKDROP = {
	bgFile = [[Interface\Tooltips\UI-Tooltip-Background]],
	edgeFile = [[Interface\Tooltips\UI-Tooltip-Border]],
	tile = false,
	edgeSize = 16,
	insets = { left = 3, right = 3, top = 3, bottom = 3 },
}

addon.BagFontDefault = addon:GetFontDefaults(GameFontHighlightLarge)
addon.BagFontDefault.r, addon.BagFontDefault.g, addon.BagFontDefault.b = 1, 1, 1
addon.SectionFontDefault = addon:GetFontDefaults(GameFontNormalLeft)

addon.DEFAULT_SETTINGS = {
	profile = {
		enabled = true,
		bags = {
			["*"] = true,
		},
    deprecationPhase = 1,
		positionMode = "manual",
		positions = {
			anchor = { point = "BOTTOMRIGHT", xOffset = -32, yOffset = 200 },
			Backpack = { point = "BOTTOMRIGHT", xOffset = -32, yOffset = 200 },
			Bank = { point = "TOPLEFT", xOffset = 32, yOffset = -104 },
		},
		scale = 1.0,
		columnWidth = {
			Backpack = 4,
			Bank = 6,
		},
		maxHeight = 0.60,
		qualityHighlight = true,
		qualityOpacity = 1.0,
		dimJunk = true,
		questIndicator = true,
		showBagType = true,
		filters = { ['*'] = true },
		filterPriorities = {},
		sortingOrder = 'default',
		bankRecentItems = false, -- off: items added to the open bank go straight into their category
		modules = { ['*'] = true },
		virtualStacks = {
			['*'] = false,
			freeSpace = true,
			notWhenTrading = 1,
		},
		experiments = {},
		theme = {
			currentTheme = "default",
			backpack = {
				background = "Blizzard Dialog Background",
				border = "Blizzard Tooltip",
				borderWidth = 16,
				insets = 3,
				color = { 0, 0, 0, 1 },
			},
			bank = {
				background = "Blizzard Dialog Background",
				border = "Blizzard Tooltip",
				borderWidth = 16,
				insets = 3,
				color = { 0, 0, 0.0, 1 },
			},
			reagentBank = {
				background = "Blizzard Dialog Background",
				border = "Blizzard Tooltip",
				borderWidth = 16,
				insets = 3,
				color = { 0, 0.0, 0, 1 },
			},
			themes = {
				default = {
					backpack = {
						background = "Blizzard Dialog Background",
						border = "Blizzard Tooltip",
						borderWidth = 16,
						insets = 3,
						color = { 0, 0, 0, 1 },
						bagFont = addon.BagFontDefault,
						sectionFont = addon.SectionFontDefault,
					},
					bank = {
						background = "Blizzard Dialog Background",
						border = "Blizzard Tooltip",
						borderWidth = 16,
						insets = 3,
						color = { 0, 0, 0.0, 1 },
						bagFont = addon.BagFontDefault,
						sectionFont = addon.SectionFontDefault,

					},
					reagentBank = {
						background = "Blizzard Dialog Background",
						border = "Blizzard Tooltip",
						borderWidth = 16,
						insets = 3,
						color = { 0, 0.0, 0, 1 },
						bagFont = addon.BagFontDefault,
						sectionFont = addon.SectionFontDefault,
					},
				},
			},
		},
		rightClickConfig = true,
		autoOpen = true,
		hideAnchor = true,
		autoDeposit = false,
		compactLayout = false,
		gridLayout = false,
	},
	char = {
		collapsedSections = {
			['*'] = false,
		},
	},
}

--- Constants used by annotations that also can be used by the addon itself.

---@enum ItemBindType The binding types for items.
Enum.ItemBindType = {
  LE_ITEM_BIND_NONE = 0,
  LE_ITEM_BIND_ON_ACQUIRE = 1,
  LE_ITEM_BIND_ON_EQUIP = 2,
  LE_ITEM_BIND_ON_USE = 3,
  LE_ITEM_BIND_QUEST = 4,
}

---@enum ExpansionType The expansion type for items.
Enum.ExpansionType = {
  LE_EXPANSION_CLASSIC = 0,
  LE_EXPANSION_BURNING_CRUSADE = 1,
  LE_EXPANSION_WRATH_OF_THE_LICH_KING = 2,
  LE_EXPANSION_CATACLYSM = 3,
  LE_EXPANSION_MISTS_OF_PANDARIA = 4,
  LE_EXPANSION_WARLORDS_OF_DRAENOR = 5,
  LE_EXPANSION_LEGION = 6,
  LE_EXPANSION_BATTLE_FOR_AZEROTH = 7,
  LE_EXPANSION_SHADOWLANDS = 8,
  LE_EXPANSION_DRAGONFLIGHT = 9,
  LE_EXPANSION_WAR_WITHIN = 10,
}
