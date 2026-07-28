-- Quest objective announcements to party/raid chat.
-- Ported from pfQuest-epoch's pfQuest-announce.lua and adapted to run
-- natively inside pfQuest-Triumvirate: config entries live directly in
-- pfQuest_defconfig (no runtime patching of a foreign addon's config),
-- objective->quest lookup uses pfQuest's own questlog/qlogid tracking
-- instead of re-scanning quest log text, and messages go to RAID chat
-- too (not just PARTY).

local compat = pfQuestCompat

local announceFrame = CreateFrame("Frame", "pfQuestAnnounceFrame")
announceFrame:RegisterEvent("UI_INFO_MESSAGE")
announceFrame:SetScript("OnEvent", function()
  if event == "UI_INFO_MESSAGE" and arg1 then
    pfQuestAnnounce_OnQuestUpdate(arg1)
  end
end)

local objectiveState = {}

-- find the quest link + item id (if any) for a given objective name
-- (e.g. "Wolf Pelt") by walking pfQuest's own tracked quest log instead
-- of blindly re-scanning quest log text like the original epoch version.
function pfQuestAnnounce_FindObjective(objectiveName)
  if not pfQuest or not pfQuest.questlog then return nil, nil end

  local lowerObj = string.lower(objectiveName)

  for questid, data in pairs(pfQuest.questlog) do
    local qlogid = data and data.qlogid

    if qlogid then
      local numObjectives = GetNumQuestLeaderBoards(qlogid)

      if numObjectives and numObjectives > 0 then
        for i = 1, numObjectives do
          local text = GetQuestLogLeaderBoard(i, qlogid)

          if text then
            local objName = string.match(text, "(.*):%s*[-%d]+%s*/%s*[-%d]+%s*$")

            if objName and string.find(string.lower(objName), lowerObj, 1, true) then
              local questLink = GetQuestLink(qlogid)
              local itemId = nil

              if pfDB and pfDB["quests"] and pfDB["quests"]["data"][questid]
                and pfDB["quests"]["data"][questid]["obj"]
                and pfDB["quests"]["data"][questid]["obj"]["I"]
              then
                for _, id in pairs(pfDB["quests"]["data"][questid]["obj"]["I"]) do
                  local itemName = GetItemInfo(id)
                  if itemName and string.find(lowerObj, string.lower(itemName), 1, true) then
                    itemId = id
                    break
                  end
                end
              end

              return questLink, itemId
            end
          end
        end
      end
    end
  end

  return nil, nil
end

function pfQuestAnnounce_OnQuestUpdate(message)
  local inParty = GetNumPartyMembers() > 0
  local inRaid = GetNumRaidMembers() > 0

  if not inParty and not inRaid then return end
  if not message or type(message) ~= "string" then return end

  local itemName, numItems, numNeeded = string.match(message, "(.*):%s*([-%d]+)%s*/%s*([-%d]+)%s*$")

  if not (itemName and numItems and numNeeded) then return end

  local iNumItems = tonumber(numItems)
  local iNumNeeded = tonumber(numNeeded)
  local stillNeeded = iNumNeeded - iNumItems

  if not objectiveState[itemName] then
    objectiveState[itemName] = { lastCount = 0, announced = false }
  end

  if objectiveState[itemName].lastCount == iNumItems then return end
  objectiveState[itemName].lastCount = iNumItems

  local questLink, itemId = pfQuestAnnounce_FindObjective(itemName)
  local itemLink = nil

  if itemId then
    local _, link = GetItemInfo(itemId)
    itemLink = link
  end

  local outMessage

  if stillNeeded < 1 then
    if pfQuest_config["announceFinished"] == "1" then
      if not objectiveState[itemName].announced then
        objectiveState[itemName].announced = true

        if pfQuest_config["announceShowItem"] == "1" and itemLink then
          if questLink then
            outMessage = "Finished " .. itemLink .. " for " .. questLink .. "."
          else
            outMessage = "I have finished collecting " .. itemLink .. "."
          end
        else
          if questLink then
            outMessage = "Finished " .. itemName .. " for " .. questLink .. "."
          else
            outMessage = "I have finished " .. itemName .. "."
          end
        end
      end
    end
  else
    objectiveState[itemName].announced = false

    if pfQuest_config["announceRemaining"] == "1" then
      local displayItem = itemLink or itemName

      if questLink then
        outMessage = "" .. displayItem .. " for " .. questLink .. " (" .. stillNeeded .. " left)"
      else
        outMessage = "" .. displayItem .. " (" .. stillNeeded .. " left)"
      end
    end
  end

  if outMessage and outMessage ~= "" then
    SendChatMessage(outMessage, inRaid and "RAID" or "PARTY")
  end
end

-- /db announce finished|remaining|item on|off
function pfQuestAnnounce_SlashHandler(arg2, arg3)
  if arg2 == "finished" then
    if arg3 == "on" then
      pfQuest_config["announceFinished"] = "1"
      DEFAULT_CHAT_FRAME:AddMessage("|cff33ffccpf|cffffffffQuest: Finished quest announcements enabled")
      return true
    elseif arg3 == "off" then
      pfQuest_config["announceFinished"] = "0"
      DEFAULT_CHAT_FRAME:AddMessage("|cff33ffccpf|cffffffffQuest: Finished quest announcements disabled")
      return true
    end
  elseif arg2 == "remaining" then
    if arg3 == "on" then
      pfQuest_config["announceRemaining"] = "1"
      DEFAULT_CHAT_FRAME:AddMessage("|cff33ffccpf|cffffffffQuest: Remaining quest announcements enabled")
      return true
    elseif arg3 == "off" then
      pfQuest_config["announceRemaining"] = "0"
      DEFAULT_CHAT_FRAME:AddMessage("|cff33ffccpf|cffffffffQuest: Remaining quest announcements disabled")
      return true
    end
  elseif arg2 == "item" then
    if arg3 == "on" then
      pfQuest_config["announceShowItem"] = "1"
      DEFAULT_CHAT_FRAME:AddMessage("|cff33ffccpf|cffffffffQuest: Item links in announcements enabled")
      return true
    elseif arg3 == "off" then
      pfQuest_config["announceShowItem"] = "0"
      DEFAULT_CHAT_FRAME:AddMessage("|cff33ffccpf|cffffffffQuest: Item links in announcements disabled")
      return true
    end
  end

  return false
end
