local _, ns = ...
local db = ns.db

--------------------------------------------------------------------------------
-- Combat logging
-- Turns the game's combat log (Logs\WoWCombatLog.txt) on when you enter a raid
-- instance, or a dungeon with "Log combat in dungeons", and off when you leave.
-- Logging you turned on yourself (/combatlog) is left alone.
-- While "Log combat in raids" is on, the game's Advanced Combat Logging
-- (Options > System > Network), which log sites need, is turned on too if it
-- is off: when the option is turned on and whenever you change zone.
-- Events: PLAYER_ENTERING_WORLD, ZONE_CHANGED_NEW_AREA
-- SavedVariables: logOn, logDungeons, logStarted
--------------------------------------------------------------------------------

-- Turns on Advanced Combat Logging when it is off. The game refuses this in
-- combat; the next zone change tries again.
local function UseAdvancedLogging()
  if not C_CVar.GetCVarBool("advancedCombatLogging") and C_CVar.SetCVar("advancedCombatLogging", "1") then
    ns.Print("Advanced Combat Logging turned on (Options > System > Network).")
  end
end

-- Starts or stops logging for the current zone and settings. Also used by
-- the Logging tab after a change.
function ns.RefreshLogging()
  if db.logOn then UseAdvancedLogging() end
  local inInstance, kind = IsInInstance()
  local want = db.logOn and inInstance and (kind == "raid" or (db.logDungeons and kind == "party"))
  if want and not LoggingCombat() then
    LoggingCombat(true)
    db.logStarted = true
    ns.Print("Combat logging started.")
  elseif not want and db.logStarted then
    db.logStarted = false
    if LoggingCombat() then
      LoggingCombat(false)
      ns.Print("Combat logging stopped.")
    end
  end
end

ns.On("PLAYER_ENTERING_WORLD", ns.RefreshLogging)
ns.On("ZONE_CHANGED_NEW_AREA", ns.RefreshLogging)
