# AdiBags for WoW Forever

Unofficial port of [AdiBags](https://github.com/AdiAddons/AdiBags) by Adirelle to WoW Forever (1.60.1, interface 16001).
Install with WowUp (Get Addons → Install from URL → `https://github.com/rumm0r/adibags`) or unzip both folders into `Interface/AddOns`.

## v1.10.29-forever12

### Changes
- The theme options no longer show a **Reagent Bank** entry (WoW Forever has no reagent bank). That entry already styled the account bank view, so it's now labelled **Account Bank**; your colors and fonts are kept.
- New option **Recent Items section in the bank** (`/adibags` → Items), off by default. When it's off, items you deposit, or that move around in the bank, go straight into their category instead of collecting in Recent Items. Turn it on to get the old behavior back. Your bags still use Recent Items as before.

## v1.10.29-forever11 (previous)

### Fixes
- Fixed the bank closing when you click its **S** (sort) button, or the backpack's S button while at the bank. Sorting now keeps your windows open.
- Fixed wrong item icons in the bank after sorting: items the sort swapped could keep showing each other's icon until the bank was reopened.

## v1.10.29-forever10

### Fixes
- Fixed the options window failing to open with "DefaultFilters.lua: table index is nil". Item categories that don't exist in WoW Forever (glyphs, gems) are no longer listed, and their "count as trade goods" options are hidden.

## v1.10.29-forever9

### Fixes
- Opening a mailbox, merchant, trade or auction house window no longer risks "blocked from an action only available to the Blizzard UI". AdiBags no longer replaces Blizzard's bag functions; it hides Blizzard's bag windows and follows them instead.
- The bank no longer interferes with Blizzard's bank window code. As a result:
  - right-click deposits at the bank work reliably;
  - new characters get their free first bank tab automatically again.

### Unchanged
- Bag keys and buttons behave as before: B, the backpack key, bag bar clicks, Esc and loot alerts.

## Earlier Forever releases
- **forever8:** buying bank bag slots and the first account bank tab no longer triggers "blocked from Blizzard UI".
- **forever7:** first release for Forever:
  - the bank uses tabs, with bank bag slots and an account bank switch;
  - keys go in the keyring, with an option to show empty keyring slots;
  - accurate free-space counts;
  - opens at every kind of banker;
  - fix for "blocked" when using food and other items.

Please report problems with the full error text (BugSack/BugGrabber).
