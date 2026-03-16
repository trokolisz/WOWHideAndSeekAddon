local addonName = ...

local HAS = CreateFrame("Frame", "HideAndSeekController")

local NET_PREFIX  = "HideAndSeek"
local NET_CHANNEL = "hideandseek5676"

local defaults = {
    hideDuration = 45,
    seekDuration = 180,
    autoMarkOnTarget = true,
    sessionName = "",
    framePosition = {
        point = "CENTER",
        relativePoint = "CENTER",
        x = 0,
        y = 0,
    },
    miniTimerPosition = {
        point = "CENTER",
        relativePoint = "CENTER",
        x = 0,
        y = 220,
    },
}

local phaseInfo = {
    pregame = { label = "Pregame", color = { 0.85, 0.82, 0.68 } },
    hiding = { label = "Hide Phase", color = { 0.97, 0.82, 0.32 } },
    seeking = { label = "Seek Phase", color = { 0.94, 0.38, 0.38 } },
    finished = { label = "Round Finished", color = { 0.39, 0.89, 0.57 } },
}

local function copyDefaults(source, target)
    for key, value in pairs(source) do
        if type(value) == "table" then
            target[key] = target[key] or {}
            copyDefaults(value, target[key])
        elseif target[key] == nil then
            target[key] = value
        end
    end
end

local function shortName(name)
    if not name or name == "" then
        return nil
    end

    if Ambiguate then
        name = Ambiguate(name, "short")
    end

    return name:gsub("%-.+$", "")
end

local function clampDuration(value, fallback)
    local number = tonumber(value)
    if not number then
        return fallback
    end

    number = math.floor(number)
    if number < 0 then
        return 0
    end

    return number
end

local function formatTime(seconds)
    seconds = math.max(0, math.floor(seconds or 0))
    local minutes = math.floor(seconds / 60)
    local remainder = seconds % 60
    return string.format("%02d:%02d", minutes, remainder)
end

function HAS:Print(message)
    print(string.format("|cff7fd4ff%s:|r %s", addonName or "HideAndSeek", message))
end

function HAS:CreatePanel(parent, width, height)
    local panel = CreateFrame("Frame", nil, parent, BackdropTemplateMixin and "BackdropTemplate")
    panel:SetSize(width, height)
    if panel.SetBackdrop then
        panel:SetBackdrop({
            bgFile = "Interface/Tooltips/UI-Tooltip-Background",
            edgeFile = "Interface/Tooltips/UI-Tooltip-Border",
            tile = true,
            tileSize = 8,
            edgeSize = 8,
            insets = { left = 2, right = 2, top = 2, bottom = 2 },
        })
        panel:SetBackdropColor(0.06, 0.08, 0.12, 0.92)
        panel:SetBackdropBorderColor(0.32, 0.48, 0.72, 0.9)
    end
    return panel
end

function HAS:CreateButton(parent, text, width, height, onClick)
    local button = CreateFrame("Button", nil, parent, "UIPanelButtonTemplate")
    button:SetSize(width, height)
    button:SetText(text)
    button:SetScript("OnClick", onClick)
    return button
end

function HAS:CreateEditBox(parent, width, initialValue)
    local box = CreateFrame("EditBox", nil, parent, "InputBoxTemplate")
    box:SetSize(width, 30)
    box:SetAutoFocus(false)
    box:SetNumeric(true)
    box:SetMaxLetters(4)
    box:SetText(tostring(initialValue))
    box:SetJustifyH("CENTER")
    box:SetScript("OnEscapePressed", function(editBox)
        editBox:ClearFocus()
    end)
    box:SetScript("OnEnterPressed", function(editBox)
        editBox:ClearFocus()
    end)
    return box
end

function HAS:GetUnitPlayerName(unit)
    if not UnitExists(unit) or not UnitIsPlayer(unit) then
        return nil
    end

    local name
    if UnitFullName then
        local short, realm = UnitFullName(unit)
        if short and short ~= "" then
            name = realm and realm ~= "" and (short .. "-" .. realm) or short
        end
    end

    if not name then
        name = UnitName(unit)
    end

    return shortName(name)
end

function HAS:FindPlayer(name)
    local candidate = shortName(name)
    if not candidate then
        return nil, nil
    end

    for index, player in ipairs(self.data.players) do
        if player.name == candidate then
            return index, player
        end
    end

    return nil, nil
end

function HAS:GetSortedPlayers()
    local sorted = {}
    for _, player in ipairs(self.data.players) do
        table.insert(sorted, {
            name = player.name,
            found = player.found,
            isSeeker = player.name == self.data.seeker,
        })
    end

    table.sort(sorted, function(left, right)
        if left.isSeeker ~= right.isSeeker then
            return left.isSeeker
        end
        if left.found ~= right.found then
            return not left.found
        end
        return left.name < right.name
    end)

    return sorted
end

function HAS:GetHiders()
    local hiders = {}
    for _, player in ipairs(self.data.players) do
        if player.name ~= self.data.seeker then
            table.insert(hiders, player)
        end
    end
    return hiders
end

function HAS:GetWinnerNames()
    local winners = {}
    for _, player in ipairs(self:GetHiders()) do
        if not player.found then
            table.insert(winners, player.name)
        end
    end
    table.sort(winners)
    return winners
end

function HAS:GetFoundCount()
    local total = 0
    for _, player in ipairs(self:GetHiders()) do
        if player.found then
            total = total + 1
        end
    end
    return total
end

function HAS:GetRemainingCount()
    local total = 0
    for _, player in ipairs(self:GetHiders()) do
        if not player.found then
            total = total + 1
        end
    end
    return total
end

function HAS:SetNotice(message, shouldPrint)
    self.data.notice = message
    if shouldPrint then
        self:Print(message)
    end
    self:RefreshUI()
end

function HAS:AddPlayer(name)
    local candidate = shortName(name)
    if not candidate then
        return false
    end

    if self:FindPlayer(candidate) then
        return false
    end

    table.insert(self.data.players, {
        name = candidate,
        found = false,
    })

    self:RefreshUI()
    return true
end

function HAS:RemovePlayer(name)
    local index = self:FindPlayer(name)
    if not index then
        return
    end

    if self.data.seeker == shortName(name) then
        self.data.seeker = nil
    end

    table.remove(self.data.players, index)
    self:RefreshUI()
end

function HAS:SetSeeker(name)
    local seeker = shortName(name)
    if not seeker then
        self:SetNotice("Select or scan a player to set the seeker.", true)
        return
    end

    self:AddPlayer(seeker)
    self.data.seeker = seeker
    self:SetNotice(seeker .. " is the seeker.", true)
end

function HAS:SetFound(name, found)
    local _, player = self:FindPlayer(name)
    if not player or player.name == self.data.seeker then
        return false
    end

    found = found and true or false
    if player.found == found then
        return false
    end

    player.found = found
    if found then
        self.data.lastFoundName = name
        self:SetNotice(player.name .. " was found!", true)
        self:SendNet("FOUND|" .. player.name)
    else
        self:SetNotice(player.name .. " was returned to hiding.", true)
    end

    if self.data.phase == "seeking" and self:GetRemainingCount() == 0 then
        self:FinishRound("All hiders were found.")
    end

    return true
end

function HAS:CancelTicker()
    if self.data.timer then
        self.data.timer:Cancel()
        self.data.timer = nil
    end
end

function HAS:ResetRound(clearRoster)
    self:CancelTicker()
    self.data.phase = "pregame"
    self.data.timeLeft = 0
    self.data.endsAt = nil
    self.data.notice = "Ready to scan players and start a round."
    self.data.lastFoundName = nil
    self.data.inviteQueue = {}

    if clearRoster then
        self.data.players = {}
        self.data.seeker = nil
    else
        for _, player in ipairs(self.data.players) do
            player.found = false
        end
    end

    self:SendNet("RESET")
    self:RefreshUI()
end

function HAS:BeginPhase(phase, duration, notice)
    self:CancelTicker()
    self.data.phase = phase
    self.data.timeLeft = math.max(0, duration or 0)
    self.data.endsAt = GetTime() + self.data.timeLeft

    if notice then
        self:SetNotice(notice, true)
    else
        self:RefreshUI()
    end

    -- Broadcast phase start to other addon users in the group
    local seeker = self.data.seeker or ""
    local hiderNames = {}
    for _, p in ipairs(self:GetHiders()) do
        table.insert(hiderNames, p.name)
    end
    self:SendNet(string.format("PHASE|%s|%d|%.3f|%s|%s",
        phase, math.floor(duration or 0), GetTime(), seeker, table.concat(hiderNames, ",")))

    if self.data.timeLeft <= 0 then
        self:OnTimerFinished()
        return
    end

    self.data.timer = C_Timer.NewTicker(1, function()
        local remaining = math.max(0, math.ceil(self.data.endsAt - GetTime()))
        self.data.timeLeft = remaining
        self:RefreshUI()
        if remaining <= 0 then
            self:CancelTicker()
            self:OnTimerFinished()
        end
    end)
end

function HAS:AwardPoints()
    local winners = self:GetWinnerNames()
    if #winners == 0 then
        -- All hiders were found; last one caught was hardest to find: 3 pts consolation
        if self.data.lastFoundName then
            local n = self.data.lastFoundName
            self.db.scores[n] = (self.db.scores[n] or 0) + 3
        end
    elseif #winners == 1 then
        -- Sole surviving hider gets 3 pts
        local n = winners[1]
        self.db.scores[n] = (self.db.scores[n] or 0) + 3
    else
        -- Multiple survivors each get 1 pt
        for _, n in ipairs(winners) do
            self.db.scores[n] = (self.db.scores[n] or 0) + 1
        end
    end
end

function HAS:BuildInviteQueue()
    self.data.inviteQueue = {}
    for _, name in ipairs(self:GetWinnerNames()) do
        table.insert(self.data.inviteQueue, name)
    end
end

function HAS:InviteNext()
    if #self.data.inviteQueue == 0 then
        self:SetNotice("All pending invites have been sent.", false)
        return
    end
    local name = table.remove(self.data.inviteQueue, 1)
    InviteUnit(name)
    local remaining = #self.data.inviteQueue
    if remaining > 0 then
        self:SetNotice(string.format("Invited %s. %d more to go.", name, remaining), false)
    else
        self:SetNotice(string.format("Invited %s.", name), false)
    end
    self:RefreshUI()
end

function HAS:FinishRound(reason)
    self:CancelTicker()
    self.data.phase = "finished"
    self.data.timeLeft = 0

    self:AwardPoints()
    self:BuildInviteQueue()
    self:SendNet("FINISH|" .. (reason or "Round finished."))

    local winners = self:GetWinnerNames()
    if #winners > 0 then
        self:SetNotice(string.format("%s Winners: %s", reason, table.concat(winners, ", ")), true)
    else
        self:SetNotice(reason .. " No hiders survived.", true)
    end
end

function HAS:OnTimerFinished()
    if self.data.phase == "hiding" then
        self:BeginPhase("seeking", self.db.seekDuration, "Time's up — seeker may start searching!")
    elseif self.data.phase == "seeking" then
        self:FinishRound("Seek timer expired.")
    end
end

function HAS:StartRound()
    self.db.hideDuration = clampDuration(self.ui.hideBox:GetText(), self.db.hideDuration)
    self.db.seekDuration = clampDuration(self.ui.seekBox:GetText(), self.db.seekDuration)
    self.ui.hideBox:SetText(tostring(self.db.hideDuration))
    self.ui.seekBox:SetText(tostring(self.db.seekDuration))

    if not self.data.seeker then
        self:SetNotice("Pick a seeker before starting the round.", true)
        return
    end

    if #self:GetHiders() == 0 then
        self:SetNotice("Scan at least one hider before starting the round.", true)
        return
    end

    for _, player in ipairs(self.data.players) do
        player.found = false
    end

    self:BeginPhase("hiding", self.db.hideDuration, "Hide phase started. Lineup locked in.")
end

function HAS:ScanTarget()
    local name = self:GetUnitPlayerName("target")
    if not name then
        self:SetNotice("Target a player to scan them.", true)
        return
    end

    if self:AddPlayer(name) then
        self:SetNotice(name .. " scanned into the lineup.", true)
    else
        self:SetNotice(name .. " is already in the lineup.", true)
    end
end

function HAS:ScanGroup()
    local units = {}
    local added = 0

    if IsInRaid() then
        for index = 1, GetNumGroupMembers() do
            table.insert(units, "raid" .. index)
        end
    elseif IsInGroup() then
        table.insert(units, "player")
        for index = 1, GetNumSubgroupMembers() do
            table.insert(units, "party" .. index)
        end
    else
        table.insert(units, "player")
    end

    for _, unit in ipairs(units) do
        local name = self:GetUnitPlayerName(unit)
        if name and self:AddPlayer(name) then
            added = added + 1
        end
    end

    self:SetNotice(string.format("Group scan complete. Added %d player(s).", added), true)
end

function HAS:MarkTargetFound()
    local name = self:GetUnitPlayerName("target")
    if not name then
        self:SetNotice("Target a scanned hider to mark them found.", true)
        return
    end

    local _, player = self:FindPlayer(name)
    if not player or player.name == self.data.seeker then
        self:SetNotice(name .. " is not a tracked hider.", true)
        return
    end

    self:SetFound(name, true)
end

function HAS:OnPlayerTargetChanged()
    if self.data.phase ~= "seeking" or not self.db.autoMarkOnTarget then
        return
    end

    local name = self:GetUnitPlayerName("target")
    if not name then
        return
    end

    local _, player = self:FindPlayer(name)
    if player and player.name ~= self.data.seeker and not player.found then
        self:SetFound(name, true)
    end
end

function HAS:GetSummaryText()
    local hiders = #self:GetHiders()
    return string.format(
        "Scanned: %d  •  Hiders: %d  •  Found: %d  •  Remaining: %d",
        #self.data.players,
        hiders,
        self:GetFoundCount(),
        self:GetRemainingCount()
    )
end

function HAS:GetPlayerStateText(player)
    if player.isSeeker then
        return "SEEKER", 0.98, 0.72, 0.22
    end

    if player.found then
        return "FOUND", 0.95, 0.38, 0.38
    end

    if self.data.phase == "finished" then
        return "WINNER", 0.45, 0.92, 0.58
    elseif self.data.phase == "hiding" then
        return "HIDING", 0.96, 0.84, 0.34
    elseif self.data.phase == "seeking" then
        return "UNFOUND", 0.74, 0.87, 1.0
    end

    return "READY", 0.84, 0.84, 0.84
end

function HAS:RefreshRows()
    local sortedPlayers = self:GetSortedPlayers()

    for index, row in ipairs(self.ui.rows) do
        local player = sortedPlayers[index]
        if player then
            local statusText, r, g, b = self:GetPlayerStateText(player)
            row.name:SetText(player.name)
            row.status:SetText(statusText)
            row.status:SetTextColor(r, g, b)
            row.toggle.playerName = player.name
            row.remove.playerName = player.name
            row.toggle:SetEnabled(not player.isSeeker and player.found)
            if player.found and not player.isSeeker then
                row.toggle:Show()
            else
                row.toggle:Hide()
            end
            row.remove:SetEnabled(self.data.phase == "pregame" or self.data.phase == "finished")
            row:Show()
        else
            row:Hide()
        end
    end
end

function HAS:RefreshUI()
    if not self.ui then
        return
    end

    local info = phaseInfo[self.data.phase] or phaseInfo.pregame
    local totalDuration = 0
    if self.data.phase == "hiding" then
        totalDuration = self.db.hideDuration
    elseif self.data.phase == "seeking" then
        totalDuration = self.db.seekDuration
    end

    self.ui.phaseText:SetText(info.label)
    self.ui.phaseText:SetTextColor(info.color[1], info.color[2], info.color[3])
    self.ui.timerText:SetText(self.data.phase == "pregame" and "Ready" or formatTime(self.data.timeLeft))
    if totalDuration > 0 then
        self.ui.timerDetailText:SetText(string.format("/ %s", formatTime(totalDuration)))
    else
        self.ui.timerDetailText:SetText("")
    end
    self.ui.summaryText:SetText(self.data.notice or "")
    self.ui.countsText:SetText(self:GetSummaryText())
    self.ui.seekerValue:SetText(self.data.seeker or "Not selected")

    if self.ui.miniFrame then
        local hiderTotal = #self:GetHiders()
        local foundCount = self:GetFoundCount()

        self.ui.miniPhaseText:SetText(info.label)
        self.ui.miniPhaseText:SetTextColor(info.color[1], info.color[2], info.color[3])
        if totalDuration > 0 then
            self.ui.miniTimerText:SetText(string.format("%s / %s", formatTime(self.data.timeLeft), formatTime(totalDuration)))
        elseif self.data.phase == "pregame" then
            self.ui.miniTimerText:SetText("Ready")
        else
            self.ui.miniTimerText:SetText(formatTime(self.data.timeLeft))
        end
        self.ui.miniFoundText:SetText(string.format("Found: %d / %d", foundCount, hiderTotal))
    end

    if not self.ui.hideBox:HasFocus() then
        self.ui.hideBox:SetText(tostring(self.db.hideDuration))
    end
    if not self.ui.seekBox:HasFocus() then
        self.ui.seekBox:SetText(tostring(self.db.seekDuration))
    end

    local rosterLocked = self.data.phase == "hiding" or self.data.phase == "seeking"
    self.ui.scanTarget:SetEnabled(not rosterLocked)
    self.ui.scanGroup:SetEnabled(not rosterLocked)
    self.ui.setSeekerTarget:SetEnabled(not rosterLocked)
    self.ui.setSeekerSelf:SetEnabled(not rosterLocked)
    self.ui.startButton:SetEnabled(not rosterLocked)
    self.ui.resetButton:SetEnabled(true)
    self.ui.clearButton:SetEnabled(not rosterLocked)
    self.ui.markFoundButton:SetEnabled(self.data.phase == "seeking")

    local queueSize = #(self.data.inviteQueue or {})
    if queueSize > 0 then
        self.ui.inviteButton:SetText(string.format("Invite Next (%d)", queueSize))
    else
        self.ui.inviteButton:SetText("Invite Next")
    end
    self.ui.inviteButton:SetEnabled(self.data.phase == "finished" and queueSize > 0)

    self:RefreshRows()
    self:RefreshScores()
end

function HAS:SaveWindowPosition()
    if not self.ui or not self.ui.frame then
        return
    end

    local point, _, relativePoint, x, y = self.ui.frame:GetPoint(1)
    self.db.framePosition.point = point
    self.db.framePosition.relativePoint = relativePoint
    self.db.framePosition.x = x
    self.db.framePosition.y = y
end

function HAS:SaveMiniTimerPosition()
    if not self.ui or not self.ui.miniFrame then
        return
    end

    local point, _, relativePoint, x, y = self.ui.miniFrame:GetPoint(1)
    self.db.miniTimerPosition.point = point
    self.db.miniTimerPosition.relativePoint = relativePoint
    self.db.miniTimerPosition.x = x
    self.db.miniTimerPosition.y = y
end

function HAS:RestoreWindowPosition()
    local position = self.db.framePosition
    self.ui.frame:ClearAllPoints()
    self.ui.frame:SetPoint(position.point, UIParent, position.relativePoint, position.x, position.y)
end

function HAS:RestoreMiniTimerPosition()
    local position = self.db.miniTimerPosition
    self.ui.miniFrame:ClearAllPoints()
    self.ui.miniFrame:SetPoint(position.point, UIParent, position.relativePoint, position.x, position.y)
end

function HAS:ShowMainWindow()
    self.ui.frame:Show()
    self.ui.toggleButton:SetText("Hide Window")
    self.ui.miniFrame:Hide()
end

function HAS:HideMainWindow()
    self.ui.frame:Hide()
    self.ui.toggleButton:SetText("Show Window")
    self.ui.miniFrame:Show()
end

function HAS:ToggleWindow()
    if self.ui.frame:IsShown() then
        self:HideMainWindow()
    else
        self:ShowMainWindow()
    end
end

function HAS:HandleSlash(message)
    local command = string.lower((message or ""):match("^%s*(.-)%s*$"))
    if command == "" or command == "show" then
        self:ShowMainWindow()
    elseif command == "hide" then
        self:HideMainWindow()
    elseif command == "start" then
        self:StartRound()
    elseif command == "scan" then
        self:ScanTarget()
    elseif command == "found" then
        self:MarkTargetFound()
    elseif command == "reset" then
        self:ResetRound(false)
    elseif command == "scores" then
        self:ToggleScoresWindow()
    elseif command == "loopback" then
        self.data.loopback = not self.data.loopback
        self:Print("Loopback mode: " .. (self.data.loopback and "|cff00ff00ON|r (outgoing messages echo back locally for solo testing.)" or "|cffff4444OFF|r"))
    else
        self:Print("Commands: /has show, hide, start, scan, found, reset, scores, loopback")
    end
end

function HAS:CreateUI()
    local frame = self:CreatePanel(UIParent, 500, 680)
    frame:SetPoint("CENTER")
    frame:SetClampedToScreen(true)
    frame:SetMovable(true)
    frame:EnableMouse(true)
    frame:RegisterForDrag("LeftButton")
    frame:SetScript("OnDragStart", frame.StartMoving)
    frame:SetScript("OnDragStop", function(panel)
        panel:StopMovingOrSizing()
        self:SaveWindowPosition()
    end)

    local title = frame:CreateFontString(nil, "OVERLAY", "GameFontNormalLarge")
    title:SetPoint("TOP", 0, -16)
    title:SetText("Hide & Seek Controller")
    title:SetTextColor(0.93, 0.95, 1.0)

    local subtitle = frame:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    subtitle:SetPoint("TOP", title, "BOTTOM", 0, -6)
    subtitle:SetText("Scan players, choose the seeker, then run the round.")
    subtitle:SetTextColor(0.66, 0.8, 0.96)

    local close = CreateFrame("Button", nil, frame, "UIPanelCloseButton")
    close:SetPoint("TOPRIGHT", 0, 0)

    local statusPanel = self:CreatePanel(frame, 456, 88)
    statusPanel:SetPoint("TOP", 0, -56)

    local phaseText = statusPanel:CreateFontString(nil, "OVERLAY", "GameFontNormalLarge")
    phaseText:SetPoint("TOPLEFT", 14, -12)

    local timerText = statusPanel:CreateFontString(nil, "OVERLAY", "GameFontNormalHuge")
    timerText:SetPoint("TOPRIGHT", -16, -12)

    local timerDetailText = statusPanel:CreateFontString(nil, "OVERLAY", "GameFontNormal")
    timerDetailText:SetPoint("TOPRIGHT", timerText, "BOTTOMRIGHT", 0, -2)
    timerDetailText:SetTextColor(0.78, 0.85, 0.95)

    local summaryText = statusPanel:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    summaryText:SetPoint("TOPLEFT", phaseText, "BOTTOMLEFT", 0, -8)
    summaryText:SetPoint("RIGHT", -12, 0)
    summaryText:SetJustifyH("LEFT")
    summaryText:SetJustifyV("TOP")

    local durationsPanel = self:CreatePanel(frame, 456, 144)
    durationsPanel:SetPoint("TOP", statusPanel, "BOTTOM", 0, -16)

    local seekerLabel = durationsPanel:CreateFontString(nil, "OVERLAY", "GameFontNormal")
    seekerLabel:SetPoint("TOPLEFT", 16, -14)
    seekerLabel:SetText("Seeker")

    local seekerValue = durationsPanel:CreateFontString(nil, "OVERLAY", "GameFontHighlight")
    seekerValue:SetPoint("LEFT", seekerLabel, "RIGHT", 12, 0)
    seekerValue:SetTextColor(1.0, 0.88, 0.58)

    local setSeekerTarget = self:CreateButton(durationsPanel, "Set Target", 96, 24, function()
        self:SetSeeker(self:GetUnitPlayerName("target"))
    end)
    setSeekerTarget:SetPoint("TOPRIGHT", -120, -10)

    local setSeekerSelf = self:CreateButton(durationsPanel, "Set Me", 96, 24, function()
        self:SetSeeker(self:GetUnitPlayerName("player"))
    end)
    setSeekerSelf:SetPoint("LEFT", setSeekerTarget, "RIGHT", 8, 0)

    local hideLabel = durationsPanel:CreateFontString(nil, "OVERLAY", "GameFontNormal")
    hideLabel:SetPoint("TOPLEFT", 16, -44)
    hideLabel:SetText("Hide timer (sec)")

    local hideBox = self:CreateEditBox(durationsPanel, 70, self.db.hideDuration)
    hideBox:SetPoint("LEFT", hideLabel, "RIGHT", 12, 0)

    local seekLabel = durationsPanel:CreateFontString(nil, "OVERLAY", "GameFontNormal")
    seekLabel:SetPoint("LEFT", hideBox, "RIGHT", 24, 0)
    seekLabel:SetText("Seek timer (sec)")

    local seekBox = self:CreateEditBox(durationsPanel, 70, self.db.seekDuration)
    seekBox:SetPoint("LEFT", seekLabel, "RIGHT", 12, 0)

    local scanTarget = self:CreateButton(durationsPanel, "Scan Target", 110, 28, function()
        self:ScanTarget()
    end)
    scanTarget:SetPoint("TOPLEFT", 16, -76)

    local scanGroup = self:CreateButton(durationsPanel, "Scan Group", 110, 28, function()
        self:ScanGroup()
    end)
    scanGroup:SetPoint("LEFT", scanTarget, "RIGHT", 8, 0)

    local startButton = self:CreateButton(durationsPanel, "Start Round", 120, 28, function()
        self:StartRound()
    end)
    startButton:SetPoint("TOPRIGHT", -16, -76)

    local markFoundButton = self:CreateButton(durationsPanel, "Mark Target Found", 170, 28, function()
        self:MarkTargetFound()
    end)
    markFoundButton:SetPoint("TOPLEFT", 16, -108)

    local rosterPanel = self:CreatePanel(frame, 456, 254)
    rosterPanel:SetPoint("TOP", durationsPanel, "BOTTOM", 0, -16)

    local rosterTitle = rosterPanel:CreateFontString(nil, "OVERLAY", "GameFontNormal")
    rosterTitle:SetPoint("TOPLEFT", 14, -12)
    rosterTitle:SetText("Tracked Players")

    local countsText = rosterPanel:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    countsText:SetPoint("LEFT", rosterTitle, "RIGHT", 14, 0)
    countsText:SetTextColor(0.7, 0.78, 0.9)

    local rows = {}
    for index = 1, 8 do
        local row = CreateFrame("Frame", nil, rosterPanel)
        row:SetSize(426, 24)
        row:SetPoint("TOPLEFT", 14, -40 - ((index - 1) * 25))

        local name = row:CreateFontString(nil, "OVERLAY", "GameFontHighlight")
        name:SetPoint("LEFT", 0, 0)
        name:SetWidth(170)
        name:SetJustifyH("LEFT")

        local status = row:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
        status:SetPoint("LEFT", 176, 0)
        status:SetWidth(80)
        status:SetJustifyH("LEFT")

        local toggle = self:CreateButton(row, "Unfind", 64, 22, function(button)
            local _, player = self:FindPlayer(button.playerName)
            if player and player.found then
                self:SetFound(button.playerName, false)
            end
        end)
        toggle:SetPoint("RIGHT", -70, 0)

        local remove = self:CreateButton(row, "Remove", 64, 22, function(button)
            self:RemovePlayer(button.playerName)
        end)
        remove:SetPoint("RIGHT", 0, 0)

        row.name = name
        row.status = status
        row.toggle = toggle
        row.remove = remove
        row:Hide()

        rows[index] = row
    end

    local tips = rosterPanel:CreateFontString(nil, "OVERLAY", "GameFontDisableSmall")
    tips:SetPoint("BOTTOMLEFT", 14, 16)
    tips:SetPoint("RIGHT", -14, 0)
    tips:SetJustifyH("LEFT")
    tips:SetText("Tip: during seek, targeting a scanned hider auto-marks found. Use Unfind if needed.")

    local footer = self:CreatePanel(frame, 456, 84)
    footer:SetPoint("BOTTOM", 0, 16)

    local resetButton = self:CreateButton(footer, "Reset Round", 120, 28, function()
        self:ResetRound(false)
    end)
    resetButton:SetPoint("TOPLEFT", 16, -10)

    local clearButton = self:CreateButton(footer, "Clear Roster", 120, 28, function()
        self:ResetRound(true)
        self:SetNotice("Roster cleared.", true)
    end)
    clearButton:SetPoint("LEFT", resetButton, "RIGHT", 8, 0)

    local toggleButton = self:CreateButton(footer, "Hide Window", 120, 28, function()
        self:ToggleWindow()
    end)
    toggleButton:SetPoint("TOPRIGHT", -16, -10)

    local inviteButton = self:CreateButton(footer, "Invite Next", 160, 28, function()
        self:InviteNext()
    end)
    inviteButton:SetPoint("BOTTOMLEFT", 16, 10)

    local scoresButton = self:CreateButton(footer, "Scores", 100, 28, function()
        self:ToggleScoresWindow()
    end)
    scoresButton:SetPoint("BOTTOMRIGHT", -16, 10)

    local miniFrame = self:CreatePanel(UIParent, 240, 92)
    miniFrame:SetClampedToScreen(true)
    miniFrame:SetMovable(true)
    miniFrame:EnableMouse(true)
    miniFrame:RegisterForDrag("LeftButton")
    miniFrame:SetScript("OnDragStart", miniFrame.StartMoving)
    miniFrame:SetScript("OnDragStop", function(panel)
        panel:StopMovingOrSizing()
        self:SaveMiniTimerPosition()
    end)

    local miniPhaseText = miniFrame:CreateFontString(nil, "OVERLAY", "GameFontNormal")
    miniPhaseText:SetPoint("TOPLEFT", 10, -10)
    miniPhaseText:SetPoint("RIGHT", -78, 0)
    miniPhaseText:SetJustifyH("LEFT")

    local miniTimerText = miniFrame:CreateFontString(nil, "OVERLAY", "GameFontNormalLarge")
    miniTimerText:SetPoint("TOPLEFT", miniPhaseText, "BOTTOMLEFT", 0, -6)
    miniTimerText:SetPoint("RIGHT", -10, 0)
    miniTimerText:SetJustifyH("LEFT")

    local miniFoundText = miniFrame:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    miniFoundText:SetPoint("TOPLEFT", miniTimerText, "BOTTOMLEFT", 0, -5)
    miniFoundText:SetPoint("RIGHT", -10, 0)
    miniFoundText:SetJustifyH("LEFT")
    miniFoundText:SetTextColor(0.72, 0.82, 0.95)

    local openButton = self:CreateButton(miniFrame, "Open", 58, 24, function()
        self:ShowMainWindow()
    end)
    openButton:SetPoint("TOPRIGHT", -10, -10)

    self.ui = {
        frame = frame,
        miniFrame = miniFrame,
        phaseText = phaseText,
        timerText = timerText,
        timerDetailText = timerDetailText,
        miniPhaseText = miniPhaseText,
        miniTimerText = miniTimerText,
        miniFoundText = miniFoundText,
        summaryText = summaryText,
        seekerValue = seekerValue,
        hideBox = hideBox,
        seekBox = seekBox,
        scanTarget = scanTarget,
        scanGroup = scanGroup,
        setSeekerTarget = setSeekerTarget,
        setSeekerSelf = setSeekerSelf,
        startButton = startButton,
        markFoundButton = markFoundButton,
        countsText = countsText,
        rows = rows,
        resetButton = resetButton,
        clearButton = clearButton,
        toggleButton = toggleButton,
        inviteButton = inviteButton,
        scoresButton = scoresButton,
    }

    self:CreateScoresWindow()
    self:RestoreWindowPosition()
    self:RestoreMiniTimerPosition()
    self.ui.miniFrame:Hide()
    self:RefreshUI()
end

function HAS:CreateScoresWindow()
    local scoresFrame = self:CreatePanel(UIParent, 300, 440)
    scoresFrame:SetPoint("LEFT", self.ui.frame, "RIGHT", 10, 0)
    scoresFrame:SetClampedToScreen(true)
    scoresFrame:SetMovable(true)
    scoresFrame:EnableMouse(true)
    scoresFrame:RegisterForDrag("LeftButton")
    scoresFrame:SetScript("OnDragStart", scoresFrame.StartMoving)
    scoresFrame:SetScript("OnDragStop", function(panel) panel:StopMovingOrSizing() end)

    local scoresClose = CreateFrame("Button", nil, scoresFrame, "UIPanelCloseButton")
    scoresClose:SetPoint("TOPRIGHT", 0, 0)

    local scoresTitle = scoresFrame:CreateFontString(nil, "OVERLAY", "GameFontNormalLarge")
    scoresTitle:SetPoint("TOP", 0, -16)
    scoresTitle:SetText("Scores")
    scoresTitle:SetTextColor(0.93, 0.95, 1.0)

    local sessionLabel = scoresFrame:CreateFontString(nil, "OVERLAY", "GameFontNormal")
    sessionLabel:SetPoint("TOPLEFT", 14, -46)
    sessionLabel:SetText("Session:")

    local sessionBox = CreateFrame("EditBox", nil, scoresFrame, "InputBoxTemplate")
    sessionBox:SetSize(190, 24)
    sessionBox:SetAutoFocus(false)
    sessionBox:SetMaxLetters(32)
    sessionBox:SetText(self.db.sessionName or "")
    sessionBox:SetJustifyH("LEFT")
    sessionBox:SetPoint("LEFT", sessionLabel, "RIGHT", 8, 0)
    sessionBox:SetScript("OnEscapePressed", function(eb) eb:ClearFocus() end)
    sessionBox:SetScript("OnEnterPressed", function(eb)
        self.db.sessionName = eb:GetText()
        eb:ClearFocus()
    end)
    sessionBox:SetScript("OnEditFocusLost", function(eb)
        self.db.sessionName = eb:GetText()
    end)

    local listPanel = self:CreatePanel(scoresFrame, 272, 310)
    listPanel:SetPoint("TOP", 0, -80)

    local listHeaderName = listPanel:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
    listHeaderName:SetPoint("TOPLEFT", 12, -8)
    listHeaderName:SetText("Player")
    listHeaderName:SetTextColor(0.7, 0.78, 0.9)

    local listHeaderPts = listPanel:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
    listHeaderPts:SetPoint("TOPRIGHT", -12, -8)
    listHeaderPts:SetText("Pts")
    listHeaderPts:SetTextColor(0.7, 0.78, 0.9)

    local scoreRows = {}
    for i = 1, 12 do
        local row = CreateFrame("Frame", nil, listPanel)
        row:SetSize(248, 22)
        row:SetPoint("TOPLEFT", 12, -26 - ((i - 1) * 23))

        local nameText = row:CreateFontString(nil, "OVERLAY", "GameFontHighlight")
        nameText:SetPoint("LEFT", 0, 0)
        nameText:SetWidth(190)
        nameText:SetJustifyH("LEFT")

        local scoreText = row:CreateFontString(nil, "OVERLAY", "GameFontNormal")
        scoreText:SetPoint("RIGHT", 0, 0)
        scoreText:SetWidth(50)
        scoreText:SetJustifyH("RIGHT")
        scoreText:SetTextColor(0.98, 0.82, 0.32)

        row.nameText = nameText
        row.scoreText = scoreText
        row:Hide()
        scoreRows[i] = row
    end

    local resetScoresButton = self:CreateButton(scoresFrame, "Reset All Scores", 160, 28, function()
        self.db.scores = {}
        self:RefreshScores()
    end)
    resetScoresButton:SetPoint("BOTTOM", 0, 14)

    self.ui.scoresFrame = scoresFrame
    self.ui.scoreRows = scoreRows
    self.ui.sessionBox = sessionBox
    scoresFrame:Hide()
end

function HAS:ToggleScoresWindow()
    if self.ui.scoresFrame:IsShown() then
        self.ui.scoresFrame:Hide()
    else
        self.ui.scoresFrame:Show()
        self:RefreshScores()
    end
end

function HAS:RefreshScores()
    if not self.ui or not self.ui.scoresFrame or not self.ui.scoresFrame:IsShown() then
        return
    end

    local sorted = {}
    for name, score in pairs(self.db.scores) do
        table.insert(sorted, { name = name, score = score })
    end
    table.sort(sorted, function(a, b)
        if a.score ~= b.score then return a.score > b.score end
        return a.name < b.name
    end)

    for i, row in ipairs(self.ui.scoreRows) do
        local entry = sorted[i]
        if entry then
            row.nameText:SetText(entry.name)
            row.scoreText:SetText(tostring(entry.score))
            row:Show()
        else
            row:Hide()
        end
    end

    if self.ui.sessionBox and not self.ui.sessionBox:HasFocus() then
        self.ui.sessionBox:SetText(self.db.sessionName or "")
    end
end

function HAS:SendNet(payload)
    local channelNum = GetChannelName(NET_CHANNEL)
    if channelNum and channelNum ~= 0 then
        C_ChatInfo.SendAddonMessage(NET_PREFIX, payload, "CHANNEL", channelNum)
        self:Print("|cff888888[Net →]|r " .. payload)
    else
        self:Print("|cffff8800[Net] Not in channel, packet not sent:|r " .. payload)
    end
    if self.data.loopback then
        self:OnNetMessage(payload, "__loopback__")
    end
end

function HAS:OnNetMessage(payload, sender)
    -- Ignore our own echoed messages (but allow loopback test)
    if sender ~= "__loopback__" and shortName(sender) == shortName(UnitName("player")) then return end

    local parts = {}
    for part in payload:gmatch("[^|]+") do
        table.insert(parts, part)
    end
    local cmd = parts[1]
    if not cmd then return end

    if cmd == "PHASE" then
        local phase      = parts[2]
        local duration   = tonumber(parts[3]) or 0
        local sentAt     = tonumber(parts[4]) or GetTime()
        local seeker     = parts[5] or ""
        local playersStr = parts[6] or ""

        -- Rebuild roster from broadcast
        self.data.seeker  = seeker ~= "" and seeker or nil
        self.data.players = {}
        if seeker ~= "" then
            table.insert(self.data.players, { name = seeker, found = false })
        end
        for pname in playersStr:gmatch("[^,]+") do
            table.insert(self.data.players, { name = pname, found = false })
        end

        -- Correct for latency so the timer matches the organiser's
        local elapsed   = math.max(0, GetTime() - sentAt)
        local remaining = math.max(0, duration - elapsed)

        self:CancelTicker()
        self.data.phase         = phase
        self.data.timeLeft      = math.ceil(remaining)
        self.data.endsAt        = GetTime() + remaining
        self.data.lastFoundName = nil
        self.data.inviteQueue   = {}
        self.data.notice = phase == "hiding"
            and "Hide phase — find your spot!"
            or  "Seek phase — the seeker is hunting!"

        if remaining > 0 then
            self.data.timer = C_Timer.NewTicker(1, function()
                local rem = math.max(0, math.ceil(self.data.endsAt - GetTime()))
                self.data.timeLeft = rem
                self:RefreshUI()
                if rem <= 0 then
                    self:CancelTicker()
                    return
                end
            end)
        end
        self:RefreshUI()

    elseif cmd == "FOUND" then
        local name = parts[2]
        if not name then return end
        if not self:FindPlayer(name) then
            self:AddPlayer(name)
        end
        local _, player = self:FindPlayer(name)
        if player then
            player.found = true
            self.data.lastFoundName = name
        end
        self:SetNotice(name .. " was found!", true)

    elseif cmd == "FINISH" then
        self:CancelTicker()
        self.data.phase    = "finished"
        self.data.timeLeft = 0
        self:AwardPoints()
        local noticeParts = {}
        for i = 2, #parts do table.insert(noticeParts, parts[i]) end
        self.data.notice = #noticeParts > 0
            and table.concat(noticeParts, "|")
            or  "Round finished."
        self:RefreshUI()

    elseif cmd == "RESET" then
        self:CancelTicker()
        self.data.phase         = "pregame"
        self.data.timeLeft      = 0
        self.data.endsAt        = nil
        self.data.notice        = "Ready to scan players and start a round."
        self.data.lastFoundName = nil
        self.data.inviteQueue   = {}
        for _, player in ipairs(self.data.players) do
            player.found = false
        end
        self:RefreshUI()
    end
end

function HAS:OnLogin()
    HideAndSeekDB = HideAndSeekDB or {}
    copyDefaults(defaults, HideAndSeekDB)

    self.db = HideAndSeekDB
    self.db.scores = self.db.scores or {}
    C_ChatInfo.RegisterAddonMessagePrefix(NET_PREFIX)
    JoinChannelByName(NET_CHANNEL)
    self.data = {
        players = {},
        seeker = nil,
        phase = "pregame",
        timeLeft = 0,
        endsAt = nil,
        timer = nil,
        notice = "Ready to scan players and start a round.",
        lastFoundName = nil,
        inviteQueue = {},
        loopback = false,
    }

    self:CreateUI()

    SLASH_HIDEANDSEEK1 = "/has"
    SLASH_HIDEANDSEEK2 = "/hideandseek"
    SlashCmdList.HIDEANDSEEK = function(message)
        self:HandleSlash(message)
    end

    self:Print("Loaded. Use /has to show the control window.")
end

HAS:SetScript("OnEvent", function(_, event, ...)
    if event == "PLAYER_LOGIN" then
        HAS:OnLogin()
    elseif event == "PLAYER_TARGET_CHANGED" then
        HAS:OnPlayerTargetChanged()
    elseif event == "CHAT_MSG_ADDON" then
        local prefix, payload, _, sender = ...
        if prefix == NET_PREFIX then
            HAS:OnNetMessage(payload, sender)
        end
    end
end)

HAS:RegisterEvent("PLAYER_LOGIN")
HAS:RegisterEvent("PLAYER_TARGET_CHANGED")
HAS:RegisterEvent("CHAT_MSG_ADDON")