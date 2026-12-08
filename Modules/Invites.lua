local _, ns = ...
local db = ns.db

--------------------------------------------------------------------------------
-- Invites
-- Auto-invite: a whisper that is one of your keywords (or, with "Whole
-- whisper must match" off, contains one) gets its sender invited, if the
-- sender is allowed (anyone, guild members, or guild members and friends)
-- and you can invite (not in a group, or leading it, or a raid assistant).
-- When the party is full and you lead it, it becomes a raid first and the
-- invites go out once it has. Whispers whose text or sender the game keeps
-- secret (during encounters) are skipped.
-- Auto-accept: a group invite from someone allowed by "Accept invites from"
-- is accepted and its popup closed.
-- Events: CHAT_MSG_WHISPER, GROUP_ROSTER_UPDATE, PARTY_INVITE_REQUEST
-- SavedVariables: inviteOn, inviteWords, inviteExact, inviteFrom, inviteRaid,
--   acceptFrom
--------------------------------------------------------------------------------
local waiting = {} -- names to invite once the party has become a raid

-- True when the player with guid passes the who setting (see ns.LISTS).
local function Allowed(guid, who)
  if who == "anyone" then return true end
  if not guid then return false end
  if IsGuildMember(guid) then return true end
  return who == "guildfriends"
    and (C_FriendList.IsFriend(guid) or C_BattleNet.GetGameAccountInfoByGUID(guid) ~= nil)
end

-- True when text is one of the keywords (or contains one).
local function Matches(text)
  text = strtrim(text):lower()
  for _, word in ipairs(db.inviteWords) do
    if (db.inviteExact and text == word) or (not db.inviteExact and text:find(word, 1, true)) then return true end
  end
  return false
end

ns.On("CHAT_MSG_WHISPER", function(text, sender, ...)
  if not db.inviteOn or issecretvalue(text) or issecretvalue(sender) then return end
  local guid = select(10, ...) -- the event's 12th argument
  if not Matches(text) or not Allowed(guid, db.inviteFrom) then return end
  if IsInGroup() and not ns.IsLead("player") then return end
  if ns.UnitByName(sender) then return end -- already in the group
  if not IsInRaid() and GetNumGroupMembers() >= 5 then
    if not (db.inviteRaid and UnitIsGroupLeader("player")) then return end
    waiting[#waiting + 1] = sender
    C_PartyInfo.ConvertToRaid()
    return
  end
  C_PartyInfo.InviteUnit(sender)
end)

ns.On("GROUP_ROSTER_UPDATE", function()
  if not IsInRaid() or not waiting[1] then return end
  for _, name in ipairs(waiting) do C_PartyInfo.InviteUnit(name) end
  wipe(waiting)
end)

ns.On("PARTY_INVITE_REQUEST", function(name, _, _, _, _, _, guid)
  if db.acceptFrom == "off" or IsInGroup() or issecretvalue(name) then return end
  if not Allowed(guid, db.acceptFrom) then return end
  AcceptGroup()
  -- The popup declines the invite when it closes unless it is marked accepted.
  local popup = StaticPopup_FindVisible("PARTY_INVITE")
  if popup then
    popup.inviteAccepted = true
    StaticPopup_Hide("PARTY_INVITE")
  end
end)
