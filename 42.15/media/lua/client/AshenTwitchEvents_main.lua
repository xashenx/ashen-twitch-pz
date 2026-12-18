Events.OnGameBoot.Add(print("------------=Twitch Events: alpha v0.56.1=------------"))
local json = require("json")
local myevents = require("AshenTwitchEvents_Events")
local MyEventsTable = {}
AshenTwitchEvents = AshenTwitchEvents or {}
AshenTwitchEvents.client = AshenTwitchEvents.client or {}

AshenTwitchEvents.client.getreward = function()
    local ReadReward = AshenTwitchStorage.reader("arewards.txt", true)
    if ReadReward == nil then return end
    local json_string = ReadReward:readLine()
    ReadReward:close()
    if json_string ~= nil then
      MyEventsTable = json:decode(json_string)
      local EmptyRewardFile = AshenTwitchStorage.writer("arewards.txt")
      EmptyRewardFile:write("")
      EmptyRewardFile:close()
      -- a blank/whitespace-only line decodes to nil: nothing to redeem
      if type(MyEventsTable) == "table" then
        AshenTwitchEvents.client.performHandshake(MyEventsTable)
      end
    end
end

Events.EveryOneMinute.Add(AshenTwitchEvents.client.getreward)
