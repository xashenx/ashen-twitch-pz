Events.OnGameBoot.Add(print("------------=Twitch Events: alpha v0.56.1=------------"))
local json = require("json")
local myevents = require("AshenTwitchEvents_Events")
local MyEventsTable = {}
AshenTwitchEvents = AshenTwitchEvents or {}
AshenTwitchEvents.client = AshenTwitchEvents.client or {}

AshenTwitchEvents.client.getreward = function()
    if not AshenTwitchEvents.client.filesReady then AshenTwitchEvents.client.initFiles() end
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

-- Crea (vuoti) arewards.txt e aresult.txt all'avvio, cosi' il bridge li trova subito
-- senza aspettare il primo minuto di gioco. Il contenuto gia' presente non viene toccato.
AshenTwitchEvents.client.initFiles = function()
    for _, name in ipairs({"arewards.txt", "aresult.txt"}) do
        AshenTwitchStorage.ensure(name)
    end
    AshenTwitchEvents.client.filesReady = true
    print("AshenTwitch: file di scambio pronti (arewards.txt, aresult.txt)")
end

Events.OnGameStart.Add(AshenTwitchEvents.client.initFiles)

Events.EveryOneMinute.Add(AshenTwitchEvents.client.getreward)
