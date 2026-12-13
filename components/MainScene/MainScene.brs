sub init()
    m.top.backgroundURI = "pkg:/images/background-controls.jpg"
    m.defaultBackground = m.top.backgroundURI

    m.save_feed_url = m.top.FindNode("save_feed_url")
    m.get_channel_list = m.top.FindNode("get_channel_list")
    m.get_channel_list.ObserveField("content", "SetContent")
    m.get_channel_list.ObserveField("error", "onFeedError")
    m.get_channel_list.ObserveField("status", "onTaskStatus")

    m.get_epg = m.top.FindNode("get_epg")
    if m.get_epg <> invalid then
        m.get_epg.ObserveField("resultGeneration", "onEpgResult")
    m.get_epg.ObserveField("state", "onEpgState")
    m.epgInFlight = false
    end if

    m.list = m.top.FindNode("list")
    m.list.ObserveField("itemFocused", "onChannelItemFocused")
    'MarkupList handles OK itself and may not pass it up to onKeyEvent, so the
    'selection must also be observed here or "click on a channel" does nothing.
    m.list.ObserveField("itemSelected", "onChannelItemSelected")

    m.video = m.top.FindNode("Video")
    m.video.ObserveField("state", "checkState")
    'The built-in player UI draws a full-screen buffering/trick-play bar on
    'some firmware. The app draws its own spinner and never enables it.
    m.video.enableUI = false

    'The 2D UI is authored at 1920x1080. When Roku runs the app at its native
    'HD design resolution, the UI group is scaled down so the layout looks the
    'same. The Video node is outside uiRoot (so UI panel rectangles don't cover it)
    'and is positioned in scene coordinates by applyVideoWindow().
    m.designWidth = 1920
    m.designHeight = 1080
    m.uiScale = 1
    m.uiRoot = m.top.FindNode("uiRoot")

    m.statusLabel = m.top.FindNode("statusLabel")
    m.videoMask = m.top.FindNode("videoMask")
    m.listFrame = m.top.FindNode("listFrame")
    m.epgBox = m.top.FindNode("programInfoPanel")
    if m.epgBox = invalid then m.epgBox = m.top.FindNode("epgBox")
    m.epgNowLabel = m.top.FindNode("epgNowLabel")
    m.epgNowMeta = m.top.FindNode("epgNowMeta")
    m.epgNextLabel = m.top.FindNode("epgNextLabel")
    m.infoChannelName = m.top.FindNode("infoChannelName")
    m.epgTimeRange = m.top.FindNode("epgTimeRange")
    m.epgProgressFill = m.top.FindNode("epgProgressFill")
    m.epgProgressTrack = m.top.FindNode("epgProgressTrack")
    m.previewChannelLogo = m.top.FindNode("previewChannelLogo")
    m.previewFrame = m.top.FindNode("previewFrame")
    m.headerDateTime = m.top.FindNode("headerDateTime")
    m.categoryRow = m.top.FindNode("categoryRow")
    m.categoryFocusBox = m.top.FindNode("categoryFocusBox")
    m.guideChrome = m.top.FindNode("guideChrome")
    m.bottomHelp = m.top.FindNode("bottomHelp")
    m.fullscreenEpgOverlay = m.top.FindNode("fullscreenEpgOverlay")
    m.fullscreenEpgIcon = m.top.FindNode("fullscreenEpgIcon")
    m.fullscreenEpgChannel = m.top.FindNode("fullscreenEpgChannel")
    m.fullscreenEpgProgram = m.top.FindNode("fullscreenEpgProgram")
    m.fullscreenEpgSubtitle = m.top.FindNode("fullscreenEpgSubtitle")
    m.fullscreenEpgStartTime = m.top.FindNode("fullscreenEpgStartTime")
    m.fullscreenEpgStartLabel = m.top.FindNode("fullscreenEpgStartLabel")
    m.fullscreenEpgEndTime = m.top.FindNode("fullscreenEpgEndTime")
    m.fullscreenEpgEndLabel = m.top.FindNode("fullscreenEpgEndLabel")
    m.fullscreenEpgDate = m.top.FindNode("fullscreenEpgDate")
    m.fullscreenEpgClock = m.top.FindNode("fullscreenEpgClock")
    m.fullscreenEpgProgressTrack = m.top.FindNode("fullscreenEpgProgressTrack")
    m.fullscreenEpgProgressFill = m.top.FindNode("fullscreenEpgProgressFill")
    m.fullscreenEpgRemaining = m.top.FindNode("fullscreenEpgRemaining")

    m.bufferOverlay = m.top.FindNode("bufferOverlay")
    m.bufferBox = m.top.FindNode("bufferBox")
    m.bufferSpinner = m.top.FindNode("bufferSpinner")
    m.bufferLabel = m.top.FindNode("bufferLabel")

    m.loadingOverlay = m.top.FindNode("loadingOverlay")
    m.loadingSpinner = m.top.FindNode("loadingSpinner")
    m.loadingLabel = m.top.FindNode("loadingLabel")

    m.feedPresets = getFeedPresets()
    m.pendingFeedPicker = false
    m.presetOverlay = m.top.FindNode("presetOverlay")
    m.presetList = m.top.FindNode("presetList")
    if m.presetList <> invalid then
        m.presetList.ObserveField("itemSelected", "onFeedPickerSelected")
    end if
    m.pickerActions = []

    m.categoryActions = []
    m.categoryNodes = []
    m.selectedCategoryIndex = 0
    m.focusedCategoryIndex = 0
    m.categoryFocusMode = false

    'Timers are created once and reused. Creating a new Timer per playback
    'leaked nodes in long sessions.
    m.playTimeout = CreateObject("roSGNode", "Timer")
    m.playTimeout.duration = 30
    m.playTimeout.repeat = false
    m.playTimeout.ObserveField("fire", "onPlayTimeout")
    m.top.AppendChild(m.playTimeout)

    'A second watchdog catches streams that play and then stall. It is only
    'started on the first buffering event of a stall episode, not restarted on
    'every buffering event.
    m.stallTimeout = CreateObject("roSGNode", "Timer")
    m.stallTimeout.duration = 30
    m.stallTimeout.repeat = false
    m.stallTimeout.ObserveField("fire", "onStallTimeout")
    m.top.AppendChild(m.stallTimeout)

    m.loadTimeout = CreateObject("roSGNode", "Timer")
    m.loadTimeout.duration = 60
    m.loadTimeout.repeat = false
    m.loadTimeout.ObserveField("fire", "onLoadTimeout")
    m.top.AppendChild(m.loadTimeout)

    m.focusTimer = CreateObject("roSGNode", "Timer")
    m.focusTimer.duration = 0.2
    m.focusTimer.repeat = false
    m.focusTimer.ObserveField("fire", "onStartupFocus")
    m.top.AppendChild(m.focusTimer)
    m.focusTimer.control = "start"

    m.clockTimer = CreateObject("roSGNode", "Timer")
    m.clockTimer.duration = 30
    m.clockTimer.repeat = true
    m.clockTimer.ObserveField("fire", "onClockTick")
    m.top.AppendChild(m.clockTimer)
    m.clockTimer.control = "start"

    m.statusTimer = CreateObject("roSGNode", "Timer")
    m.statusTimer.duration = 3
    m.statusTimer.repeat = false
    m.statusTimer.ObserveField("fire", "onStatusTimeout")
    m.top.AppendChild(m.statusTimer)

    m.epgOverlayTimer = CreateObject("roSGNode", "Timer")
    m.epgOverlayTimer.duration = 30
    m.epgOverlayTimer.repeat = false
    m.epgOverlayTimer.ObserveField("fire", "onEpgOverlayTimeout")
    m.top.AppendChild(m.epgOverlayTimer)

    m.epgRefreshTimer = CreateObject("roSGNode", "Timer")
    m.epgRefreshTimer.duration = 1800
    m.epgRefreshTimer.repeat = false
    m.epgRefreshTimer.ObserveField("fire", "onEpgRefreshTimeout")
    m.top.AppendChild(m.epgRefreshTimer)

    'Some streams cause Roku to resize/move the video surface after start.
    'Reassert the expected window periodically while content is active.
    m.windowGuard = CreateObject("roSGNode", "Timer")
    m.windowGuard.duration = 1
    m.windowGuard.repeat = true
    m.windowGuard.ObserveField("fire", "onWindowGuard")
    m.top.AppendChild(m.windowGuard)

    m.currentContent = invalid
    m.currentPlayUrl = ""
    m.playGeneration = 0
    m.loadGeneration = 0
    m.stalled = false
    m.epgGeneration = 0
    m.currentEpgChannelId = ""
    m.currentEpg = invalid
    m.epgLastFetchAt = 0
    m.playlistEpgUrl = ""
    m.epgRequestedForUrl = ""
    m.epgPendingContent = invalid
    m.errorDialog = invalid
    m.feedDialog = invalid
    m.keyboardDialog = invalid
    m.searchDialog = invalid
    m.loading = false
    m.isFullScreen = false
    m.loadedCount = 0
    m.currentChannelTitle = ""
    m.currentSectionTitle = ""

    m.fullContent = invalid
    m.searchQuery = ""
    m.favoritesOnly = false
    m.libraryView = ""
    m.favoriteUrls = loadUrlList("favorites")
    m.favoriteSet = urlSet(m.favoriteUrls)
    m.historyUrls = loadUrlList("history")

    'Debug prints go to the Roku debug console (telnet <roku-ip> 8085).
    'Set to false once playback is confirmed working.
    m.debug = true
    'One OK press can arrive via itemSelected, via onKeyEvent, or both.
    m.okGuard = CreateObject("roTimespan")
    m.okGuard.Mark()
    m.okGuardArmed = false
    'Throttle for the "program ended, refresh EPG" check.
    m.epgEndRetryAt = 0

    setStatus("Selecciona una categoría para cargar canales.")
    applyDesignScale()
    buildCategoryBar()
    updateHeaderDateTime()
    'Auto-load the configured/default feed.
    loadChannels()
    focusChannelList()
    applyVideoWindow()
end sub

' **************************************************************

function onKeyEvent(key as String, press as Boolean) as Boolean
    result = false

    if not press then return false

    'While the legacy playlist picker is open it owns the remote.
    if m.presetOverlay <> invalid and m.presetOverlay.visible then
        if key = "back" or key = "left" or key = "options" then
            hideFeedPicker()
            result = true
        end if
        return result
    end if

    'Dialogs handle their own keys.
    if m.keyboardDialog <> invalid or m.searchDialog <> invalid or m.errorDialog <> invalid or m.feedDialog <> invalid then
        return false
    end if

    'Do not let the user pick a stale channel while a new playlist loads.
    if m.loading then
        if key = "back" then
            m.get_channel_list.control = "STOP"
            m.loadGeneration = m.loadGeneration + 1
            m.loadTimeout.control = "stop"
            hideLoadingOverlay()
            setStatus("Carga cancelada.")
            restoreListFocus()
        end if
        return true
    end if

    if m.isFullScreen then
        if key = "OK" then
            toggleFullscreenEpg()
            return true
        else if key = "back" or key = "left" then
            if m.fullscreenEpgOverlay <> invalid and m.fullscreenEpgOverlay.visible then
                hideFullscreenEpg()
            else
                m.isFullScreen = false
                reassertVideoWindow()
                focusChannelList()
                updateStatusForMode()
            end if
            return true
        end if
        return false
    end if

    'Category focus mode: left/right moves between category options.
    if m.categoryFocusMode then
        dbg("category mode key: " + key)
        if key = "down" then
            focusChannelList()
            return true
        else if key = "left" then
            moveCategoryFocus(-1)
            return true
        else if key = "right" then
            moveCategoryFocus(1)
            return true
        else if key = "OK" then
            onCategorySelected()
            return true
        else if key = "back" then
            focusChannelList()
            return true
        end if
    end if

    if key = "left" or key = "right" then
        'Switch to category bar (categories replace the old (*) picker).
        focusCategoryBar()
        return true
    else if key = "up" then
        'If at top of list, move to categories.
        if m.list <> invalid and m.list.itemFocused = 0 then
            focusCategoryBar()
            return true
        end if
        return false
    else if key = "OK" then
        triggerChannelOk("onKeyEvent")
        return true
    else if key = "back" then
        if m.libraryView <> "" then
            clearChannelFilter()
            return true
        end if
        return false
    else if key = "options" then
        'Keep options as a quick way to enter URL/search.
        showFeedPicker()
        return true
    end if

    return result
end function

' **************************************************************

sub checkState()
    if m.currentContent = invalid then return

    currentUrl = cleanStr(m.currentContent.url, "")
    if currentUrl = "" then return
    if m.video.content = invalid then return

    'Ignore late events from the previous channel.
    videoUrl = cleanStr(m.video.content.url, "")
    if videoUrl <> "" and videoUrl <> currentUrl then return

    state = m.video.state
    dbg("video state=" + state + " url=" + currentUrl)

    if state = "playing" then
        m.playTimeout.control = "stop"
        m.stallTimeout.control = "stop"
        m.stalled = false
        clearOffline(m.currentContent)
        hideBuffering()
        reassertVideoWindow()

        'Load EPG only after the selected channel actually starts playing.
        if m.epgRequestedForUrl <> currentUrl then
            requestEpgForContent(m.currentContent)
        end if

        'If the stream recovered after a timeout, dismiss the error dialog.
        if m.errorDialog <> invalid then
            m.errorDialog.UnobserveField("wasClosed")
            m.errorDialog.close = true
            m.errorDialog = invalid
            restoreListFocus()
        end if
    else if state = "error" then
        m.playTimeout.control = "stop"
        m.stallTimeout.control = "stop"
        m.stalled = false
        hideBuffering()
        markOffline(m.currentContent)
        errMsg = m.video.errorMsg
        if errMsg = invalid or errMsg = "" then errMsg = "Unknown playback error"
        errCode = ""
        if m.video.errorCode <> invalid then errCode = str(m.video.errorCode).Trim()
        dbg("video ERROR code=" + errCode + " msg=" + errMsg)
        showVideoError("Error " + errCode + ": " + errMsg + ". This channel has been marked as offline.")
        restoreDefaultBackground()
    else if state = "buffering" then
        showBuffering(m.currentChannelTitle)
        'Start the stall watchdog once per stall episode. Repeated buffering
        'events do not keep pushing the deadline forward.
        if not m.stalled then
            m.stalled = true
            m.stallTimeout.control = "stop"
            m.stallTimeout.control = "start"
        end if
        applyVideoWindow()
    else if state = "finished" then
        hideBuffering()
        m.stallTimeout.control = "stop"
        m.stalled = false
        restoreDefaultBackground()
    end if
end sub

sub onPlayTimeout()
    if m.currentContent = invalid then return
    if m.video.content = invalid then return
    if cleanStr(m.video.content.url, "") <> cleanStr(m.currentContent.url, "") then return

    'If the stream never reached "playing", assume it is offline/stuck.
    if m.video.state <> "playing" and m.video.state <> "finished" then
        m.stalled = false
        m.video.control = "stop"
        hideBuffering()
        markOffline(m.currentContent)
        showVideoError("The channel did not respond. It has been marked as offline. Try again or choose another channel.")
    end if
end sub

sub onStallTimeout()
    if m.currentContent = invalid then return
    if m.video.content = invalid then return
    if cleanStr(m.video.content.url, "") <> cleanStr(m.currentContent.url, "") then return

    if m.video.state = "buffering" then
        m.stalled = false
        m.video.control = "stop"
        hideBuffering()
        markOffline(m.currentContent)
        showVideoError("The channel stopped responding. It has been marked as offline. Try again or choose another channel.")
    end if
end sub

sub markOffline(content as object)
    if content = invalid then return

    ensureNodeField(content, "baseTitle", "string")
    ensureNodeField(content, "offline", "boolean")

    if content.offline then return

    baseTitle = content.baseTitle
    if baseTitle = invalid or baseTitle = "" then
        baseTitle = content.title
        content.baseTitle = baseTitle
    end if

    content.offline = true
    content.title = baseTitle + " [OFFLINE]"

    'Keep the unfiltered playlist in sync so the mark survives closing a
    'search/favorites/history view (those views hold cloned items).
    syncOfflineFlag(content, true)
end sub

sub clearOffline(content as object)
    if content = invalid then return
    if not content.hasField("offline") then return
    if not content.offline then return

    content.offline = false
    if content.hasField("baseTitle") then
        baseTitle = content.baseTitle
        if baseTitle <> invalid and baseTitle <> "" then
            content.title = baseTitle
        end if
    end if

    syncOfflineFlag(content, false)
end sub

sub syncOfflineFlag(content as object, offline as boolean)
    if m.fullContent = invalid then return

    url = cleanStr(content.url, "")
    if url = "" then return

    original = findContentByUrl(m.fullContent, url)
    if original = invalid then return
    if original.isSameNode(content) then return

    if offline then
        markOffline(original)
    else
        clearOffline(original)
    end if
end sub

sub showVideoError(message as string)
    m.playTimeout.control = "stop"
    m.stallTimeout.control = "stop"

    'Never stack dialogs: update the one already visible instead.
    if m.errorDialog <> invalid then
        m.errorDialog.message = message
        return
    end if

    dialog = CreateObject("roSGNode", "Dialog")
    dialog.title = "Channel Error"
    dialog.message = message
    dialog.buttons = ["Retry", "Back to List"]
    dialog.ObserveField("buttonSelected", "onVideoErrorButton")
    'Without this, closing the dialog with Back leaves no focused node and
    'the channel list stops responding to the remote.
    dialog.ObserveField("wasClosed", "onVideoDialogClosed")
    m.errorDialog = dialog
    m.top.dialog = dialog
end sub

sub onVideoDialogClosed()
    m.errorDialog = invalid
    restoreListFocus()
end sub

sub restoreListFocus()
    'Do not steal focus from a dialog or overlay that is still on screen.
    if m.keyboardDialog <> invalid or m.searchDialog <> invalid or m.errorDialog <> invalid or m.feedDialog <> invalid then return
    if m.loading then
        m.top.SetFocus(true)
        return
    end if

    if m.presetOverlay <> invalid and m.presetOverlay.visible and m.presetList <> invalid then
        m.presetList.SetFocus(true)
        return
    end if

    if m.isFullScreen then
        m.top.SetFocus(true)
        return
    end if

    if m.categoryFocusMode then
        focusCategoryBar()
        return
    end if

    if m.list <> invalid and m.list.content <> invalid then
        m.list.SetFocus(true)
    else
        m.top.SetFocus(true)
    end if
end sub

' **************************************************************

sub applyDesignScale()
    designWidth = 0
    designHeight = 0

    if m.top.hasField("currentDesignResolution") then
        design = m.top.currentDesignResolution
        if design <> invalid then
            w = design.width
            h = design.height
            if w <> invalid and h <> invalid and w > 0 and h > 0 then
                designWidth = w
                designHeight = h
            end if
        end if
    end if

    if designWidth <= 0 or designHeight <= 0 then
        'Older firmware may not expose currentDesignResolution yet.
        di = CreateObject("roDeviceInfo")
        ui = di.GetUIResolution()
        if ui <> invalid then
            w = ui.width
            h = ui.height
            if w <> invalid and h <> invalid and w > 0 and h > 0 then
                designWidth = w
                designHeight = h
            end if
        end if
    end if

    if designWidth <= 0 or designHeight <= 0 then
        designWidth = 1920
        designHeight = 1080
    end if

    m.designWidth = designWidth
    m.designHeight = designHeight
    m.uiScale = m.designWidth / 1920.0
    if m.uiScale = invalid or m.uiScale <= 0 then m.uiScale = 1

    if m.uiRoot <> invalid then
        m.uiRoot.scale = [m.uiScale, m.uiScale]
    end if

    applyVideoWindow()
end sub

sub applyVideoWindow()
    if m.video = invalid then return

    'Video is a Scene child behind uiRoot. Scale manually to match UI design coords.
    scale = m.uiScale
    if scale = invalid or scale <= 0 then scale = 1

    if m.isFullScreen then
        expectedX = 0
        expectedY = 0
        expectedW = 1920 * scale
        expectedH = 1080 * scale
    else
        expectedX = 1280 * scale
        expectedY = 208 * scale
        expectedW = 560 * scale
        expectedH = 315 * scale
    end if

    'Only write when values actually change. Rewriting width/height on a
    'playing Video node can rebuild the video surface and make the picture
    'look zoomed/cropped even when the reported size is correct.
    needsUpdate = false
    if m.video.width < expectedW - 1 or m.video.width > expectedW + 1 then needsUpdate = true
    if m.video.height < expectedH - 1 or m.video.height > expectedH + 1 then needsUpdate = true
    if m.video.translation[0] < expectedX - 1 or m.video.translation[0] > expectedX + 1 then needsUpdate = true
    if m.video.translation[1] < expectedY - 1 or m.video.translation[1] > expectedY + 1 then needsUpdate = true
    if needsUpdate then
        m.video.translation = [expectedX, expectedY]
        m.video.width = expectedW
        m.video.height = expectedH
    end if

    'Keep streams that try to draw the video plane full screen inside the
    'window. clippingRect is not available on every firmware/player.
    'Avoid clippingRect: on some firmware it can scale/crop the video surface
    'unexpectedly (especially in fullscreen). The guide layout already masks preview.

    wantListVisible = not m.isFullScreen
    if m.videoMask <> invalid and m.videoMask.visible <> wantListVisible then
        m.videoMask.visible = wantListVisible
    end if
    if m.listFrame <> invalid and m.listFrame.visible <> wantListVisible then
        m.listFrame.visible = wantListVisible
    end if
    'In new layout the program info panel stays visible in list mode.
    if m.epgBox <> invalid and m.epgBox.id = "programInfoPanel" then
        if m.epgBox.visible <> wantListVisible then m.epgBox.visible = wantListVisible
    else if m.epgBox <> invalid then
        showEpg = wantListVisible and shouldShowPreviewEpg()
        if m.epgBox.visible <> showEpg then m.epgBox.visible = showEpg
    end if
    if not wantListVisible then
        'Entering fullscreen keeps overlay state only if user toggles it.
    else
        hideFullscreenEpg()
    end if
    if m.list <> invalid and m.list.visible <> wantListVisible then
        m.list.visible = wantListVisible
    end if
    if m.guideChrome <> invalid then
        m.guideChrome.visible = wantListVisible
    end if
    'uiRoot stays visible in fullscreen (fullscreen EPG overlay lives inside it).
    if m.uiRoot <> invalid and not m.uiRoot.visible then
        m.uiRoot.visible = true
    end if
    'Hide the preview frame border in fullscreen.
    if m.previewFrame <> invalid then m.previewFrame.visible = wantListVisible

    positionBufferOverlay()
end sub

sub positionBufferOverlay()
    if m.bufferBox = invalid then return
    if m.isFullScreen then
        m.bufferBox.translation = [860, 480]
    else
        'Centered over preview (preview at 1280,208 size 560x315)
        m.bufferBox.translation = [1460, 305]
    end if
    if m.bufferSpinner <> invalid then
        if m.isFullScreen then
            m.bufferSpinner.translation = [920, 500]
        else
            m.bufferSpinner.translation = [1520, 320]
        end if
    end if
    if m.bufferLabel <> invalid then
        if m.isFullScreen then
            m.bufferLabel.translation = [660, 560]
            m.bufferLabel.width = 600
        else
            m.bufferLabel.translation = [1280, 390]
            m.bufferLabel.width = 560
        end if
    end if
end sub

sub showBuffering(title as String)
    if m.bufferOverlay = invalid then return
    if m.bufferLabel <> invalid then
        if title <> invalid and title <> "" then
            m.bufferLabel.text = "Loading " + title + "..."
        else
            m.bufferLabel.text = "Loading channel..."
        end if
    end if
    positionBufferOverlay()
    m.bufferOverlay.visible = true
    if m.bufferSpinner <> invalid then m.bufferSpinner.control = "start"
end sub

sub hideBuffering()
    if m.bufferOverlay = invalid then return
    m.bufferOverlay.visible = false
    if m.bufferSpinner <> invalid then m.bufferSpinner.control = "stop"
end sub

sub showLoadingOverlay(text as string)
    m.loading = true
    if m.loadingLabel <> invalid then m.loadingLabel.text = cleanStr(text, "Loading channels...")
    if m.loadingOverlay <> invalid then m.loadingOverlay.visible = true
    if m.loadingSpinner <> invalid then m.loadingSpinner.control = "start"

    'Move focus off the list; onKeyEvent also blocks navigation while loading.
    m.top.SetFocus(true)
end sub

sub hideLoadingOverlay()
    m.loading = false
    if m.loadingOverlay <> invalid then m.loadingOverlay.visible = false
    if m.loadingSpinner <> invalid then m.loadingSpinner.control = "stop"
end sub

sub reassertVideoWindow()
    applyVideoWindow()
end sub

sub restoreDefaultBackground()
    if m.defaultBackground <> invalid and m.defaultBackground <> "" then
        m.top.backgroundURI = m.defaultBackground
    end if
end sub

' **************************************************************

sub onKeyboardDialogClosed()
    m.keyboardDialog = invalid

    'Opening the named-playlist picker must wait until the dialog has really
    'closed; otherwise the dialog gives the focus back to the list and the
    'picker never receives the remote.
    if m.pendingFeedPicker then
        m.pendingFeedPicker = false
        showFeedPicker()
    else
        restoreListFocus()
    end if
end sub

sub showFeedPicker()
    if m.presetOverlay = invalid or m.presetList = invalid then
        restoreListFocus()
        return
    end if

    m.feedPresets = getFeedPresets()
    root = CreateObject("roSGNode", "ContentNode")
    m.pickerActions = []

    for i = 0 to m.feedPresets.Count() - 1
        preset = m.feedPresets[i]
        item = root.CreateChild("ContentNode")
        item.title = cleanStr(preset.name, "playlist")
        m.pickerActions.Push({ action: "preset", index: i })
    end for

    addPickerItem(root, "Enter playlist URL...", "url")

    if m.fullContent <> invalid then
        addPickerItem(root, "Search channels...", "search")
    end if
    if m.fullContent <> invalid and m.favoriteUrls <> invalid and m.favoriteUrls.Count() > 0 then
        addPickerItem(root, "Show favorites", "favorites")
    end if
    if m.currentContent <> invalid then
        currentUrl = cleanStr(m.currentContent.url, "")
        if m.favoriteSet.DoesExist(currentUrl) then
            addPickerItem(root, "Remove from favorites", "togglefavorite")
        else
            addPickerItem(root, "Add to favorites", "togglefavorite")
        end if
    end if
    if m.fullContent <> invalid and m.historyUrls <> invalid and m.historyUrls.Count() > 0 then
        addPickerItem(root, "Show history", "history")
    end if

    'Highlight the playlist that is currently loaded.
    currentUrl = currentFeedUrl()
    if currentFeedMode() = "movies" then currentUrl = currentExtraFeedUrl()
    selected = 0
    for i = 0 to m.feedPresets.Count() - 1
        if cleanStr(m.feedPresets[i].url, "") = currentUrl then selected = i
    end for

    m.presetList.content = root
    m.presetOverlay.visible = true
    m.presetList.jumpToItem = selected
    m.presetList.SetFocus(true)
end sub

sub addPickerItem(root as object, title as string, action as string)
    item = root.CreateChild("ContentNode")
    item.title = title
    m.pickerActions.Push({ action: action })
end sub

sub onStartupFocus()
    applyDesignScale()

    if m.presetOverlay <> invalid and m.presetOverlay.visible and m.presetList <> invalid then
        if m.keyboardDialog = invalid and m.searchDialog = invalid and m.errorDialog = invalid and m.feedDialog = invalid and not m.loading then
            m.presetList.SetFocus(true)
        end if
    end if
end sub

sub hideFeedPicker()
    if m.presetOverlay <> invalid then m.presetOverlay.visible = false
    restoreListFocus()
end sub

sub onFeedPickerSelected()
    if m.presetList = invalid then return

    index = m.presetList.itemSelected
    if index < 0 or index >= m.pickerActions.Count() then return

    action = m.pickerActions[index]
    hideFeedPicker()

    if action.action = "preset" then
        applyFeedPreset(action.index)
    else if action.action = "url" then
        showdialog()
    else if action.action = "search" then
        showSearchDialog()
    else if action.action = "favorites" then
        applyChannelFilter("", true)
    else if action.action = "history" then
        showHistory()
    else if action.action = "togglefavorite" then
        toggleCurrentFavorite()
    end if
end sub

sub applyFeedPreset(index as integer)
    if m.feedPresets = invalid then m.feedPresets = getFeedPresets()
    if index < 0 or index >= m.feedPresets.Count() then return

    preset = m.feedPresets[index]
    name = cleanStr(preset.name, "playlist")
    url = cleanStr(preset.url, "")
    if not isValidFeedUrl(url) then
        setStatus("Invalid playlist URL.")
        showFeedError("The playlist URL is not valid. Use an http:// or https:// address.")
        return
    end if

    mode = normalizeFeedMode(preset.mode)
    if mode = "movies" then
        m.global.extrafeedurl = url
        m.global.feedmode = "movies"
    else if mode = "both" then
        m.global.feedurl = url
        m.global.feedmode = "both"
    else
        m.global.feedurl = url
        m.global.feedmode = "main"
    end if

    saveCurrentFeeds()
    setStatus("Loading " + name + "...")
    loadChannels()
end sub

sub onVideoErrorButton()
    dialog = m.errorDialog
    if dialog = invalid then dialog = m.top.dialog
    if dialog = invalid then return

    selected = dialog.buttonSelected
    dialog.UnobserveField("wasClosed")
    dialog.close = true
    m.errorDialog = invalid

    if selected = 0 then
        'Retry the same channel.
        if m.currentContent <> invalid then
            playContent(m.currentContent, true)
        end if
    else
        'Back to the channel list. Stop the stuck stream so it does not keep
        'buffering in the background.
        m.video.control = "stop"
        hideBuffering()
        m.playTimeout.control = "stop"
        m.stallTimeout.control = "stop"
        m.stalled = false
        m.isFullScreen = false
        applyVideoWindow()
        restoreDefaultBackground()
    end if

    restoreListFocus()
end sub

' **************************************************************

sub SetContent()
    content = m.get_channel_list.content
    if content = invalid then return

    'Ignore a late result from a playlist that has already been superseded.
    'The generation travels with the content node, so it cannot be overwritten
    'by a newer task run between the field update and this callback.
    if not content.hasField("loadGeneration") then return
    if content.loadGeneration <> m.loadGeneration then return

    m.loadTimeout.control = "stop"
    hideLoadingOverlay()
    hideBuffering()
    m.playTimeout.control = "stop"
    m.stallTimeout.control = "stop"
    m.stalled = false

    'The load may have timed out and shown the feed dialog while the task was
    'still finishing. Do not leave that stale dialog over a loaded playlist.
    if m.feedDialog <> invalid then
        dialog = m.feedDialog
        m.feedDialog = invalid
        dialog.UnobserveField("wasClosed")
        dialog.close = true
    end if

    m.fullContent = content
    applyFavoriteFlags(content, m.favoriteSet)

    m.list.content = content
    m.list.jumpToItem = 0

    m.isFullScreen = false
    m.searchQuery = ""
    m.favoritesOnly = false
    m.libraryView = ""

    m.currentContent = invalid
    m.currentChannelTitle = ""
    m.currentSectionTitle = ""
    m.playlistEpgUrl = cleanStr(m.get_channel_list.epgUrl, "")
    clearEpgDisplay()

    if m.video.state <> "stopped" then m.video.control = "stop"
    restoreDefaultBackground()

    reassertVideoWindow()
    m.list.SetFocus(true)

    showLoadedStatus(content)
end sub

sub loadChannels()
    m.loadGeneration = m.loadGeneration + 1
    m.get_channel_list.generation = m.loadGeneration

    m.loadTimeout.control = "stop"
    m.loadTimeout.control = "start"

    setStatus("Cargando canales, por favor espera...")
    showLoadingOverlay("Cargando canales...")

    'Pass feed selection explicitly: Task-thread reads of m.global are
    'rendezvous/stale-prone, which made "Movies Only" still load the main feed.
    m.get_channel_list.mode = currentFeedMode()
    m.get_channel_list.mainUrl = currentFeedUrl()
    m.get_channel_list.extraUrl = currentExtraFeedUrl()
    'Restart cleanly if a previous run is still active.
    m.get_channel_list.control = "STOP"
    m.get_channel_list.control = "RUN"
end sub

function currentFeedMode() as string
    return normalizeFeedMode(m.global.feedmode)
end function

sub setStatus(text as string)
    if m.statusLabel = invalid then return
    m.statusLabel.text = text
    m.statusLabel.visible = true
end sub

sub onTaskStatus()
    if m.loading then setStatus(m.get_channel_list.status)
end sub

sub showLoadedStatus(root as object)
    m.loadedCount = countContent(root)
    if m.loadedCount > 0 then
        showListStatus()
    else
        setStatus("The playlist has no channels.")
    end if
end sub

sub showListStatus()
    if m.loadedCount > 0 then
        setStatus("Loaded " + str(m.loadedCount).Trim() + " channels")
    end if
end sub

sub showFilteredStatus()
    count = countContent(m.list.content)
    setStatus("Showing " + str(count).Trim() + " channels")
end sub

sub updateStatusForMode()
    if m.isFullScreen then
        setStatus(channelStatusText())
        if m.statusTimer <> invalid then
            m.statusTimer.control = "stop"
            m.statusTimer.control = "start"
        end if
    else
        if m.statusTimer <> invalid then m.statusTimer.control = "stop"
        if m.libraryView <> "" then
            showFilteredStatus()
        else
            showListStatus()
        end if
    end if
end sub

sub onStatusTimeout()
    if m.isFullScreen and m.statusLabel <> invalid then m.statusLabel.visible = false
end sub

sub onClockTick()
    updateHeaderDateTime()
    'Keep fullscreen overlay clock/date fresh while visible.
    if m.fullscreenEpgOverlay <> invalid and m.fullscreenEpgOverlay.visible then
        if m.fullscreenEpgDate <> invalid then m.fullscreenEpgDate.text = currentDateText()
        if m.fullscreenEpgClock <> invalid then m.fullscreenEpgClock.text = currentTimeText()
        refreshEpgProgressUI()
    end if
    'Refresh preview progress bar.
    refreshPreviewEpgProgress()
    'When the current program ends, ask for the next one.
    checkEpgProgramEnded()
end sub

'The EPG task serves repeat requests from its cache, so refreshing when the
'current program ends is cheap. Retries are throttled to once every 2 minutes
'in case the guide has no newer data.
sub checkEpgProgramEnded()
    if m.currentContent = invalid then return
    if m.video = invalid or m.video.state <> "playing" then return
    if m.currentEpg = invalid then return
    if m.epgRequestedForUrl = "" then return

    endSec = 0
    if m.currentEpg.DoesExist("nowEndSec") then endSec = toIntSafe(m.currentEpg.nowEndSec)
    if endSec <= 0 then return

    nowSec = CreateObject("roDateTime").AsSeconds()
    if nowSec < endSec then return
    if nowSec < m.epgEndRetryAt then return

    m.epgEndRetryAt = nowSec + 120
    dbg("EPG program ended, refreshing")
    requestEpgForContent(m.currentContent, true)
end sub

sub updateHeaderDateTime()
    if m.headerDateTime = invalid then return
    m.headerDateTime.text = currentDateText() + "  " + currentTimeText()
end sub

sub buildCategoryBar()
    if m.categoryRow = invalid then return
    m.feedPresets = getFeedPresets()

    children = m.categoryRow.getChildren(-1, 0)
    if children <> invalid and children.Count() > 0 then
        for each c in children
            m.categoryRow.removeChild(c)
        end for
    end if

    m.categoryActions = []
    m.categoryNodes = []
    m.categoryScrollX = 0
    m.categoryRow.translation = [10, 10]

    selected = 0
    currentUrl = currentFeedUrl()
    if currentFeedMode() = "movies" then currentUrl = currentExtraFeedUrl()

    for i = 0 to m.feedPresets.Count() - 1
        preset = m.feedPresets[i]
        name = cleanStr(preset.name, "Lista")
        m.categoryActions.Push({ action: "preset", index: i })
        if cleanStr(preset.url, "") = currentUrl then selected = i

        node = CreateObject("roSGNode", "Group")
        w = (Len(name) * 13) + 24
        if w < 90 then w = 90

        'Focus background (hidden by default). Separate from the underline so
        'the focused option looks different from the selected one.
        bg = CreateObject("roSGNode", "Rectangle")
        bg.id = "bg"
        bg.translation = [0, 0]
        bg.width = w
        bg.height = 44
        bg.color = "0x00000000"
        node.appendChild(bg)

        'Underline = the option whose playlist is currently loaded
        underline = CreateObject("roSGNode", "Rectangle")
        underline.id = "underline"
        underline.translation = [0, 44]
        underline.width = w
        underline.height = 4
        underline.color = "0x00000000"
        node.appendChild(underline)

        lbl = CreateObject("roSGNode", "Label")
        lbl.id = "label"
        lbl.width = w
        lbl.height = 48
        lbl.horizAlign = "center"
        lbl.vertAlign = "center"
        lbl.font = "font:MediumSystemFont"
        lbl.color = "0xD0D3DCFF"
        lbl.text = name
        node.appendChild(lbl)

        node.addField("catWidth", "integer", false)
        node.catWidth = w

        m.categoryRow.appendChild(node)
        m.categoryNodes.Push(node)
    end for

    m.selectedCategoryIndex = selected
    m.focusedCategoryIndex = selected
    updateCategoryStyles()
end sub

sub updateCategoryStyles()
    if m.categoryNodes = invalid then return
    for i = 0 to m.categoryNodes.Count() - 1
        node = m.categoryNodes[i]
        if node = invalid then exit for
        bg = node.findNode("bg")
        underline = node.findNode("underline")
        lbl = node.findNode("label")
        isSelected = (i = m.selectedCategoryIndex)
        isFocused = (m.categoryFocusMode and i = m.focusedCategoryIndex)

        bgColor = "0x00000000"
        lineColor = "0x00000000"
        textColor = "0xD0D3DCFF"
        textFont = "font:MediumSystemFont"

        'Selected = loaded playlist: blue underline.
        if isSelected then
            lineColor = "0x0878FFFF"
            textColor = "0xFFFFFFFF"
            textFont = "font:MediumBoldSystemFont"
        end if
        'Focused = where the remote is: filled background. Shown independently
        'of the selection, so moving the focus is always visible.
        if isFocused then
            bgColor = "0x0878FFAA"
            textColor = "0xFFFFFFFF"
            textFont = "font:MediumBoldSystemFont"
        end if

        if bg <> invalid then bg.color = bgColor
        if underline <> invalid then underline.color = lineColor
        if lbl <> invalid then
            lbl.color = textColor
            lbl.font = textFont
        end if
    end for
    ensureCategoryVisible()
    updateCategoryFocusBox()
end sub

'Draws the focus indicator as one rectangle placed from code (same layout math
'as ensureCategoryVisible), so it does not depend on how the LayoutGroup
'renders its children.
sub updateCategoryFocusBox()
    if m.categoryFocusBox = invalid then return
    visibleBox = false
    if m.categoryFocusMode and m.categoryNodes <> invalid then
        idx = m.focusedCategoryIndex
        if idx >= 0 and idx < m.categoryNodes.Count() then
            left = 0
            for i = 0 to idx - 1
                left = left + m.categoryNodes[i].catWidth + 36
            end for
            scrollX = 0
            if m.categoryScrollX <> invalid then scrollX = m.categoryScrollX
            m.categoryFocusBox.translation = [10 + left - scrollX, 10]
            m.categoryFocusBox.width = m.categoryNodes[idx].catWidth
            m.categoryFocusBox.height = 44
            visibleBox = true
            r = m.categoryNodes[idx].sceneBoundingRect()
            dbg("category box idx=" + idx.ToStr() + " computedLeft=" + left.ToStr() + " nodeSceneRect x=" + r.x.ToStr() + " w=" + r.width.ToStr())
        end if
    end if
    m.categoryFocusBox.visible = visibleBox
end sub

'Keeps the focused option on screen when there are more options than fit in
'the bar (the row scrolls horizontally).
sub ensureCategoryVisible()
    if m.categoryRow = invalid or m.categoryNodes = invalid then return
    if m.categoryNodes.Count() = 0 then return
    if m.categoryScrollX = invalid then m.categoryScrollX = 0

    idx = m.selectedCategoryIndex
    if m.categoryFocusMode then idx = m.focusedCategoryIndex
    if idx < 0 or idx >= m.categoryNodes.Count() then return

    spacing = 36
    viewWidth = 1780
    left = 0
    for i = 0 to idx - 1
        left = left + m.categoryNodes[i].catWidth + spacing
    end for
    right = left + m.categoryNodes[idx].catWidth

    offset = m.categoryScrollX
    if right - offset > viewWidth then offset = right - viewWidth
    if left - offset < 0 then offset = left
    if offset <> m.categoryScrollX then
        m.categoryScrollX = offset
        m.categoryRow.translation = [10 - offset, 10]
    end if
end sub

sub markSelectedCategory(index as integer)
    m.selectedCategoryIndex = index
    updateCategoryStyles()
end sub

sub onCategorySelected()
    index = m.focusedCategoryIndex
    if index < 0 or index >= m.categoryActions.Count() then return
    action = m.categoryActions[index]
    if action.action = "preset" then
        markSelectedCategory(index)
        applyFeedPreset(action.index)
        focusChannelList()
    end if
end sub

sub focusCategoryBar()
    m.categoryFocusMode = true
    m.focusedCategoryIndex = m.selectedCategoryIndex
    if m.list <> invalid then m.list.SetFocus(false)
    m.top.SetFocus(true)
    updateCategoryStyles()
end sub

sub focusChannelList()
    m.categoryFocusMode = false
    updateCategoryStyles()
    if m.list <> invalid then
        m.list.SetFocus(true)
    end if
end sub

sub moveCategoryFocus(delta as integer)
    if m.categoryNodes = invalid or m.categoryNodes.Count() = 0 then return
    newIndex = m.focusedCategoryIndex + delta
    if newIndex < 0 then newIndex = 0
    if newIndex >= m.categoryNodes.Count() then newIndex = m.categoryNodes.Count() - 1
    dbg("category focus: " + m.focusedCategoryIndex.ToStr() + " -> " + newIndex.ToStr() + " of " + m.categoryNodes.Count().ToStr())
    m.focusedCategoryIndex = newIndex
    updateCategoryStyles()
end sub

sub refreshPreviewEpgProgress()
    if m.epgProgressFill = invalid then return
    if m.currentEpg = invalid then
        m.epgProgressFill.width = 0
        if m.epgTimeRange <> invalid then m.epgTimeRange.text = ""
        return
    end if
    nowStartSec = 0
    nowEndSec = 0
    if m.currentEpg.DoesExist("nowStartSec") then nowStartSec = toIntSafe(m.currentEpg.nowStartSec)
    if m.currentEpg.DoesExist("nowEndSec") then nowEndSec = toIntSafe(m.currentEpg.nowEndSec)
    if nowStartSec > 0 and nowEndSec > nowStartSec then
        nowSec = CreateObject("roDateTime").AsSeconds()
        duration = nowEndSec - nowStartSec
        elapsed = nowSec - nowStartSec
        if elapsed < 0 then elapsed = 0
        if elapsed > duration then elapsed = duration
        m.epgProgressFill.width = Int((560.0 * elapsed) / duration)
        if m.epgTimeRange <> invalid then
            remaining = nowEndSec - nowSec
            if remaining < 0 then remaining = 0
            m.epgTimeRange.text = cleanStr(m.currentEpg.nowStart, "") + " - " + cleanStr(m.currentEpg.nowEnd, "") + "   " + formatRemaining(remaining)
        end if
    else
        m.epgProgressFill.width = 0
    end if
end sub

sub refreshEpgProgressUI()
    if m.currentEpg = invalid then return
    if m.fullscreenEpgProgressFill = invalid then return
    nowStartSec = 0
    nowEndSec = 0
    if m.currentEpg.DoesExist("nowStartSec") then nowStartSec = toIntSafe(m.currentEpg.nowStartSec)
    if m.currentEpg.DoesExist("nowEndSec") then nowEndSec = toIntSafe(m.currentEpg.nowEndSec)
    if nowStartSec > 0 and nowEndSec > nowStartSec then
        nowSec = CreateObject("roDateTime").AsSeconds()
        duration = nowEndSec - nowStartSec
        elapsed = nowSec - nowStartSec
        if elapsed < 0 then elapsed = 0
        if elapsed > duration then elapsed = duration
        m.fullscreenEpgProgressFill.width = Int((300.0 * elapsed) / duration)
        if m.fullscreenEpgRemaining <> invalid then
            remaining = nowEndSec - nowSec
            if remaining < 0 then remaining = 0
            m.fullscreenEpgRemaining.text = formatRemaining(remaining)
        end if
    end if
end sub

' **************************************************************
' EPG (selected channel only, temporary)
' **************************************************************

sub requestEpgForContent(content as object, silent = false as boolean)
    'silent = refresh in place: keep the information on screen until the
    'new result arrives instead of blanking the panel and the fullscreen overlay.
    if not silent then clearEpgDisplay()

    if content = invalid then return

    'Mark this URL as the one we are requesting EPG for. clearEpgDisplay()
    'resets this to "" to invalidate in-flight results on channel switch.
    requestedUrl = cleanStr(content.url, "")
    m.epgRequestedForUrl = requestedUrl

    channelId = ""
    if content.hasField("tvgId") then channelId = cleanStr(content.tvgId, "")
    channelName = cleanStr(content.title, "")

    'Only fetch when we have some identifier or a playlist EPG URL.
    epgUrl = cleanStr(m.playlistEpgUrl, "")
    if channelId = "" and channelName = "" then
        showEpgUnavailable()
        return
    end if

    if m.get_epg = invalid then return

    m.epgGeneration = m.epgGeneration + 1
    m.currentEpgChannelId = channelId
    if not silent then m.currentEpg = invalid
    m.epgLastFetchAt = CreateObject("roDateTime").AsSeconds()

    if m.epgRefreshTimer <> invalid then
        m.epgRefreshTimer.control = "stop"
        m.epgRefreshTimer.control = "start"
    end if

    taskState = LCase(cleanStr(m.get_epg.state, ""))
    if taskState = "run" then
        'Do not STOP a running Task from the render thread (can timeout/hang).
        'Queue this request; onEpgState()/onEpgResult() will start it when idle.
        m.epgPendingContent = content
        if not silent then showEpgLoading(channelName)
        return
    end if

    m.epgPendingContent = invalid
    'Task is idle: safe to reset before re-running.
    m.get_epg.control = "STOP"
    m.get_epg.channelId = channelId
    m.get_epg.channelName = channelName
    m.get_epg.epgUrl = epgUrl
    m.get_epg.requestGeneration = m.epgGeneration
    m.get_epg.control = "RUN"

    if not silent then showEpgLoading(channelName)
end sub

sub onEpgState()
    'When the task finishes, kick off any pending request for the latest channel.
    if m.get_epg = invalid then return
    if LCase(cleanStr(m.get_epg.state, "")) = "run" then return
    if m.epgPendingContent = invalid then return

    pending = m.epgPendingContent
    m.epgPendingContent = invalid

    'Only start pending if it is still the channel we want.
    pendingUrl = cleanStr(pending.url, "")
    if m.currentContent = invalid then return
    if pendingUrl = "" or pendingUrl <> cleanStr(m.currentContent.url, "") then return

    requestEpgForContent(pending)
end sub

sub onEpgResult()
    if m.get_epg = invalid then return

    'If the user switched channels while a request was running, start the
    'latest pending request once the task is idle.
    if m.get_epg.resultGeneration <> m.epgGeneration then
        if m.epgPendingContent <> invalid and LCase(cleanStr(m.get_epg.state, "")) <> "run" then
            pending = m.epgPendingContent
            m.epgPendingContent = invalid
            pendingUrl = cleanStr(pending.url, "")
            if m.currentContent <> invalid and pendingUrl <> "" and pendingUrl = cleanStr(m.currentContent.url, "") then
                requestEpgForContent(pending)
            end if
        end if
        'If still running or no pending, onEpgState() will handle the handoff.
        return
    end if

    'Only accept the result for the channel that is currently playing.
    if m.currentContent = invalid then return
    currentUrl = cleanStr(m.currentContent.url, "")
    if currentUrl = "" then return
    if m.epgRequestedForUrl <> currentUrl then return
    if m.video = invalid or m.video.content = invalid then return
    if cleanStr(m.video.content.url, "") <> currentUrl then return

    'Extra guard: result must be for the currently selected channel.
    resultChannelId = cleanStr(m.get_epg.resultChannelId, "")
    resultChannelName = cleanStr(m.get_epg.resultChannelName, "")
    currentChannelId = ""
    if m.currentContent.hasField("tvgId") then currentChannelId = cleanStr(m.currentContent.tvgId, "")
    currentChannelName = cleanStr(m.currentContent.title, "")
    if resultChannelId <> "" or currentChannelId <> "" then
        if LCase(resultChannelId) <> LCase(currentChannelId) then return
    else
        if LCase(resultChannelName) <> LCase(currentChannelName) then return
    end if

    status = cleanStr(m.get_epg.status, "")
    if status <> "ok" then
        m.currentEpg = invalid
        showEpgUnavailable()
        return
    end if

    m.currentEpg = {
        nowTitle: cleanStr(m.get_epg.nowTitle, "")
        nowStart: cleanStr(m.get_epg.nowStart, "")
        nowEnd: cleanStr(m.get_epg.nowEnd, "")
        nowStartSec: m.get_epg.nowStartSec
        nowEndSec: m.get_epg.nowEndSec
        nextTitle: cleanStr(m.get_epg.nextTitle, "")
        nextStart: cleanStr(m.get_epg.nextStart, "")
        nextEnd: cleanStr(m.get_epg.nextEnd, "")
    }
    m.epgLastFetchAt = CreateObject("roDateTime").AsSeconds()
    renderEpg()

    'Refresh after 30 minutes of watching (resource-conscious, temporary).
    if m.epgRefreshTimer <> invalid then
        m.epgRefreshTimer.control = "stop"
        m.epgRefreshTimer.control = "start"
    end if
end sub

sub onEpgRefreshTimeout()
    'Refresh EPG only for the currently selected (and playing) channel.
    if m.currentContent = invalid then return
    currentUrl = cleanStr(m.currentContent.url, "")
    if currentUrl = "" then return
    if m.video = invalid or m.video.state <> "playing" then return
    if m.video.content = invalid then return
    if cleanStr(m.video.content.url, "") <> currentUrl then return
    'Re-request for the same channel (clears previous info).
    requestEpgForContent(m.currentContent)
end sub

sub clearEpgDisplay()
    'Invalidate any in-flight EPG response so a previous channel's result
    'cannot be shown after switching channels.
    m.epgGeneration = m.epgGeneration + 1
    m.epgRequestedForUrl = ""
    m.epgPendingContent = invalid
    m.currentEpg = invalid
    m.currentEpgChannelId = ""
    m.epgLastFetchAt = 0
    m.epgEndRetryAt = 0
    if m.epgRefreshTimer <> invalid then m.epgRefreshTimer.control = "stop"
    hideFullscreenEpg()
    if m.epgNowLabel <> invalid then m.epgNowLabel.text = "Sin información"
    if m.epgNowMeta <> invalid then m.epgNowMeta.text = ""
    if m.epgNextLabel <> invalid then m.epgNextLabel.text = ""
    if m.epgTimeRange <> invalid then m.epgTimeRange.text = ""
    if m.epgProgressFill <> invalid then m.epgProgressFill.width = 0
    'Keep program info panel visible in the new guide layout.
    if m.epgBox <> invalid and m.epgBox.id <> "programInfoPanel" then m.epgBox.visible = false
end sub

sub showEpgLoading(channelName as string)
    if m.epgNowLabel <> invalid then m.epgNowLabel.text = "EPG: loading..."
    if m.epgNowMeta <> invalid then m.epgNowMeta.text = cleanStr(channelName, "")
    if m.epgNextLabel <> invalid then m.epgNextLabel.text = ""
    if m.epgBox <> invalid and not m.isFullScreen then m.epgBox.visible = true
end sub

sub showEpgUnavailable()
    if m.epgNowLabel <> invalid then m.epgNowLabel.text = "Sin información"
    if m.epgNowMeta <> invalid then m.epgNowMeta.text = ""
    if m.epgNextLabel <> invalid then m.epgNextLabel.text = "No hay información de EPG disponible para este canal."
    if m.epgTimeRange <> invalid then m.epgTimeRange.text = ""
    if m.epgProgressFill <> invalid then m.epgProgressFill.width = 0
    if m.epgBox <> invalid and not m.isFullScreen then m.epgBox.visible = true
end sub

sub renderEpg()
    if m.currentEpg = invalid then
        showEpgUnavailable()
        return
    end if

    nowTitle = cleanStr(m.currentEpg.nowTitle, "")
    nowStart = cleanStr(m.currentEpg.nowStart, "")
    nowEnd = cleanStr(m.currentEpg.nowEnd, "")
    nextTitle = cleanStr(m.currentEpg.nextTitle, "")
    nextStart = cleanStr(m.currentEpg.nextStart, "")
    nextEnd = cleanStr(m.currentEpg.nextEnd, "")

    if nowTitle = "" and nextTitle = "" then
        showEpgUnavailable()
        return
    end if

    if m.epgNowLabel <> invalid then
        if nowTitle <> "" then
            m.epgNowLabel.text = nowTitle
        else
            m.epgNowLabel.text = "Sin información"
        end if
    end if

    if m.epgNowMeta <> invalid then
        if nowStart <> "" or nowEnd <> "" then
            m.epgNowMeta.text = nowStart + " - " + nowEnd
        else
            m.epgNowMeta.text = ""
        end if
    end if

    if m.epgNextLabel <> invalid then
        if nextTitle <> "" then
            meta = ""
            if nextStart <> "" or nextEnd <> "" then meta = " (" + nextStart + " - " + nextEnd + ")"
            m.epgNextLabel.text = "A continuación: " + nextTitle + meta
        else
            m.epgNextLabel.text = ""
        end if
    end if

    refreshPreviewEpgProgress()

    if m.epgBox <> invalid and not m.isFullScreen then m.epgBox.visible = true

    'If fullscreen overlay is visible, keep it in sync.
    if m.fullscreenEpgOverlay <> invalid and m.fullscreenEpgOverlay.visible then
        showFullscreenEpg()
    end if
end sub

function shouldShowPreviewEpg() as boolean
    if m.epgBox = invalid then return false
    if m.epgNowLabel = invalid then return false
    t = cleanStr(m.epgNowLabel.text, "")
    return t <> ""
end function

sub toggleFullscreenEpg()
    if m.fullscreenEpgOverlay = invalid then return
    if m.fullscreenEpgOverlay.visible then
        hideFullscreenEpg()
    else
        showFullscreenEpg()
    end if
end sub

sub showFullscreenEpg()
    if m.fullscreenEpgOverlay = invalid then return

    channelName = UCase(cleanStr(m.currentChannelTitle, ""))
    iconUrl = "pkg:/images/Image-not-found.png"
    if m.currentContent <> invalid then
        if m.currentContent.hasField("HDListItemIconUrl") then
            candidate = cleanStr(m.currentContent.HDListItemIconUrl, "")
            if candidate <> "" then iconUrl = candidate
        end if
        if channelName = "" then channelName = UCase(cleanStr(m.currentContent.title, ""))
    end if

    nowTitle = ""
    nowStart = ""
    nowEnd = ""
    nowStartSec = 0
    nowEndSec = 0
    if m.currentEpg <> invalid then
        nowTitle = cleanStr(m.currentEpg.nowTitle, "")
        nowStart = cleanStr(m.currentEpg.nowStart, "")
        nowEnd = cleanStr(m.currentEpg.nowEnd, "")
        if m.currentEpg.DoesExist("nowStartSec") then nowStartSec = toIntSafe(m.currentEpg.nowStartSec)
        if m.currentEpg.DoesExist("nowEndSec") then nowEndSec = toIntSafe(m.currentEpg.nowEndSec)
    end if

    if nowTitle = "" then
        'No program name: show "No information" and leave times blank.
        programText = "No information"
        subtitleText = ""
        startText = ""
        endText = ""
        remainingText = ""
        progressWidth = 0
    else
        programText = nowTitle
        subtitleText = cleanStr(m.currentEpg.nextTitle, "")
        if subtitleText <> "" then
            subtitleText = "A continuación: " + subtitleText
        end if
        startText = nowStart
        endText = nowEnd

        progressWidth = 0
        remainingText = ""
        nowSec = CreateObject("roDateTime").AsSeconds()
        if nowStartSec > 0 and nowEndSec > nowStartSec then
            duration = nowEndSec - nowStartSec
            elapsed = nowSec - nowStartSec
            if elapsed < 0 then elapsed = 0
            if elapsed > duration then elapsed = duration
            progressWidth = Int((300.0 * elapsed) / duration)
            if progressWidth < 0 then progressWidth = 0
            if progressWidth > 300 then progressWidth = 300

            remaining = nowEndSec - nowSec
            if remaining < 0 then remaining = 0
            remainingText = formatRemaining(remaining)
        end if
    end if

    if m.fullscreenEpgIcon <> invalid then m.fullscreenEpgIcon.uri = iconUrl
    if m.fullscreenEpgChannel <> invalid then m.fullscreenEpgChannel.text = channelName
    if m.fullscreenEpgProgram <> invalid then m.fullscreenEpgProgram.text = programText
    if m.fullscreenEpgSubtitle <> invalid then m.fullscreenEpgSubtitle.text = subtitleText
    if m.fullscreenEpgStartTime <> invalid then m.fullscreenEpgStartTime.text = startText
    if m.fullscreenEpgEndTime <> invalid then m.fullscreenEpgEndTime.text = endText
    if m.fullscreenEpgDate <> invalid then m.fullscreenEpgDate.text = currentDateText()
    if m.fullscreenEpgClock <> invalid then m.fullscreenEpgClock.text = currentTimeText()
    if m.fullscreenEpgProgressFill <> invalid then m.fullscreenEpgProgressFill.width = progressWidth
    if m.fullscreenEpgRemaining <> invalid then m.fullscreenEpgRemaining.text = remainingText

    m.fullscreenEpgOverlay.visible = true
    if m.epgOverlayTimer <> invalid then
        m.epgOverlayTimer.control = "stop"
        m.epgOverlayTimer.control = "start"
    end if
end sub

function toIntSafe(value as dynamic) as integer
    if value = invalid then return 0
    if GetInterface(value, "ifInt") <> invalid then return value
    if GetInterface(value, "ifLongInt") <> invalid then return Int(value)
    if GetInterface(value, "ifFloat") <> invalid then return Int(value)
    if GetInterface(value, "ifDouble") <> invalid then return Int(value)
    if GetInterface(value, "ifString") <> invalid then
        s = value.Trim()
        if s = "" then return 0
        return Val(s)
    end if
    return 0
end function

function currentTimeText() as string
    dt = CreateObject("roDateTime")
    dt.ToLocalTime()
    h = dt.GetHours()
    m = dt.GetMinutes()
    ampm = "AM"
    hh = h
    if hh >= 12 then ampm = "PM"
    if hh = 0 then
        hh = 12
    else if hh > 12 then
        hh = hh - 12
    end if
    return str(hh).Trim() + ":" + zeroPad2(m) + " " + ampm
end function

function zeroPad2(value as integer) as string
    if value < 10 then return "0" + str(value).Trim()
    return str(value).Trim()
end function

function formatRemaining(seconds as integer) as string
    if seconds <= 0 then return "0 min restantes"
    mins = Int(seconds / 60)
    if mins < 1 then mins = 1
    if mins < 60 then
        if mins = 1 then return "1 min restante"
        return str(mins).Trim() + " min restantes"
    end if
    hrs = Int(mins / 60)
    remMins = mins mod 60
    if hrs = 1 and remMins = 0 then return "1 h restante"
    if remMins = 0 then return str(hrs).Trim() + " h restantes"
    return str(hrs).Trim() + " h " + str(remMins).Trim() + " min restantes"
end function

function currentDateText() as string
    dt = CreateObject("roDateTime")
    dt.ToLocalTime()
    days = ["Dom.", "Lun.", "Mar.", "Mié.", "Jue.", "Vie.", "Sáb."]
    months = ["ene.", "feb.", "mar.", "abr.", "may.", "jun.", "jul.", "ago.", "sep.", "oct.", "nov.", "dic."]
    dayIndex = dt.GetDayOfWeek()
    if dayIndex < 0 or dayIndex > 6 then dayIndex = 0
    monthIndex = dt.GetMonth() - 1
    if monthIndex < 0 or monthIndex > 11 then monthIndex = 0
    day = dt.GetDayOfMonth()
    year = dt.GetYear()
    return days[dayIndex] + " " + str(day).Trim() + " de " + months[monthIndex] + " " + str(year).Trim()
end function

sub hideFullscreenEpg()
    if m.epgOverlayTimer <> invalid then m.epgOverlayTimer.control = "stop"
    if m.fullscreenEpgOverlay <> invalid then m.fullscreenEpgOverlay.visible = false
end sub

sub onEpgOverlayTimeout()
    hideFullscreenEpg()
end sub

sub onWindowGuard()
    if m.currentContent = invalid then return
    if m.video = invalid then return
    state = ""
    if m.video.state <> invalid then state = m.video.state
    if state = "stopped" or state = "none" or state = "" then return
    'Some streams redraw the video plane outside the expected window after
    'startup or after a rendition switch. Reassert the window periodically.
    applyVideoWindow()
end sub

function channelStatusText() as string
    title = m.currentChannelTitle
    if title = invalid then title = ""
    title = title.Trim()

    section = m.currentSectionTitle
    if section = invalid then section = ""
    section = section.Trim()

    if section = "" then
        if currentFeedMode() = "movies" then
            section = "Movies"
        else
            section = "Channels"
        end if
    end if

    if title = "" then return section
    return section + "-" + title
end function

sub onLoadTimeout()
    if m.get_channel_list.resultGeneration <> m.loadGeneration then return
    'The task already produced content; its observer may still be queued.
    'Let SetContent() finish the transition instead of leaving a stale overlay.
    if m.get_channel_list.content <> invalid then return
    if not m.loading then return

    m.loadTimeout.control = "stop"
    hideLoadingOverlay()
    setStatus("The playlist is taking too long to load.")
    showFeedError("The playlist is taking too long to load. Check your internet connection and the feed URL, then try again.")
end sub

sub onFeedError()
    if m.get_channel_list.resultGeneration <> m.loadGeneration then return

    message = m.get_channel_list.error
    if message = "" then return

    m.loadTimeout.control = "stop"
    hideLoadingOverlay()
    setStatus("Error: " + message)
    showFeedError(message)
end sub

sub showFeedError(message as string)
    'Never stack dialogs: keep the one already on screen up to date.
    if m.feedDialog <> invalid then
        m.feedDialog.message = message
        return
    end if

    dialog = CreateObject("roSGNode", "Dialog")
    dialog.title = "Playlist Error"
    dialog.message = message
    dialog.buttons = ["Retry", "Change URL", "Use Mexico"]
    dialog.ObserveField("buttonSelected", "onFeedErrorButton")
    'Dialogs do not return key focus to the list when closed with Back/Home.
    dialog.ObserveField("wasClosed", "onFeedDialogClosed")
    m.feedDialog = dialog
    m.top.dialog = dialog
end sub

sub onFeedDialogClosed()
    m.feedDialog = invalid
    restoreListFocus()
end sub

sub onFeedErrorButton()
    dialog = m.feedDialog
    if dialog = invalid then dialog = m.top.dialog
    if dialog = invalid then return

    selected = dialog.buttonSelected
    dialog.UnobserveField("wasClosed")
    dialog.close = true
    m.feedDialog = invalid

    if selected = 0 then
        loadChannels()
        restoreListFocus()
    else if selected = 1 then
        showdialog()
    else if selected = 2 then
        mexicoUrl = getFeedPresetUrl("Mexico", "")
        if isValidFeedUrl(mexicoUrl) then
            m.global.feedurl = mexicoUrl
            m.global.feedmode = "main"
            saveCurrentFeeds()
            loadChannels()
        else
            setStatus("The default playlist URL is not configured.")
        end if
        restoreListFocus()
    end if
end sub

' **************************************************************

sub onChannelItemFocused()
    'No auto-play on focus. Update side info for the focused channel (lightweight).
    updateFocusedChannelInfo()
end sub

sub updateFocusedChannelInfo()
    content = getFocusedChannelContent()
    if content = invalid then return
    name = cleanStr(content.title, "")
    name = name.Replace(" [OFFLINE]", "")
    if m.infoChannelName <> invalid then m.infoChannelName.text = name
    logo = "pkg:/images/Image-not-found.png"
    if content.hasField("HDListItemIconUrl") then
        c = cleanStr(content.HDListItemIconUrl, "")
        if c <> "" then logo = c
    end if
    if m.previewChannelLogo <> invalid then m.previewChannelLogo.uri = logo
end sub

function getFocusedChannelContent() as object
    root = invalid
    if m.list <> invalid then root = m.list.content
    if root = invalid then return invalid
    if root.GetChildCount() = 0 then return invalid
    index = m.list.itemFocused
    if index < 0 then index = 0

    if hasSectionChildren(root) then
        return getSectionItem(root, index)
    end if
    if index >= root.GetChildCount() then return invalid
    return root.GetChild(index)
end function

function getSelectedChannelContent() as object
    root = invalid
    if m.list <> invalid then root = m.list.content
    if root = invalid then return invalid
    if root.GetChildCount() = 0 then return invalid
    index = m.list.itemSelected
    if index < 0 then index = m.list.itemFocused
    if index < 0 then return invalid

    if hasSectionChildren(root) then
        return getSectionItem(root, index)
    end if
    if index >= root.GetChildCount() then return invalid
    return root.GetChild(index)
end function

sub onChannelItemSelected()
    'Fired when the list consumes the OK key. Same guards as onKeyEvent, since
    'this path does not go through it.
    if m.loading then return
    if m.isFullScreen then return
    if m.categoryFocusMode then return
    if m.presetOverlay <> invalid and m.presetOverlay.visible then return
    if m.keyboardDialog <> invalid or m.searchDialog <> invalid or m.errorDialog <> invalid or m.feedDialog <> invalid then return
    triggerChannelOk("itemSelected")
end sub

'Single entry point for OK on a channel. Handles each press once even if it
'is reported both by itemSelected and by onKeyEvent.
sub triggerChannelOk(source as string)
    dbg("OK received via " + source)
    if m.okGuardArmed and m.okGuard.TotalMilliseconds() < 400 then
        dbg("OK ignored (duplicate of the same press)")
        return
    end if
    m.okGuard.Mark()
    m.okGuardArmed = true
    handleChannelOk()
end sub

sub dbg(message as string)
    if m.debug = true then print "[MainScene] "; message
end sub

sub handleChannelOk()
    content = getFocusedChannelContent()
    if content = invalid then
        dbg("handleChannelOk: no content for focused item")
        return
    end if
    dbg("handleChannelOk: title=" + cleanStr(content.title, "?") + " url=" + cleanStr(content.url, "(none)"))
    if content.url = invalid or cleanStr(content.url, "") = "" then
        dbg("handleChannelOk: item has no URL (section header?)")
        return
    end if

    currentUrl = ""
    if m.currentContent <> invalid then currentUrl = cleanStr(m.currentContent.url, "")
    selectedUrl = cleanStr(content.url, "")

    isCurrentPlaying = false
    if m.video <> invalid and m.video.state = "playing" and currentUrl <> "" and currentUrl = selectedUrl then
        isCurrentPlaying = true
    end if

    if isCurrentPlaying then
        'Second OK on same playing channel: go fullscreen.
        hideFullscreenEpg()
        m.isFullScreen = true
        'The list is hidden in fullscreen. Move focus to the scene so the hidden
        'list does not swallow OK/up/down; onKeyEvent handles fullscreen keys.
        m.top.SetFocus(true)
        reassertVideoWindow()
        updateStatusForMode()
        return
    end if

    'First OK (or different channel): load preview.
    'try/catch so a runtime error in the play path is printed instead of
    'silently stopping playback.
    try
        selectAndPlayChannel(content)
    catch err
        dbg("ERROR while starting playback: " + cleanStr(err.message, "unknown"))
        print err
        setStatus("Playback error: " + cleanStr(err.message, "unknown"))
    end try
end sub

sub selectAndPlayChannel(content as object)
    if content = invalid then return
    dbg("selectAndPlayChannel: start")

    root = m.list.content
    if root <> invalid and hasSectionChildren(root) then
        idx = m.list.itemFocused
        if idx < 0 then idx = 0
        m.currentSectionTitle = getSectionTitle(root, idx)
    else
        m.currentSectionTitle = ""
    end if

    m.currentChannelTitle = content.title
    dbg("selectAndPlayChannel: section=[" + m.currentSectionTitle + "]")
    hideFullscreenEpg()
    clearEpgDisplay()
    dbg("selectAndPlayChannel: epg cleared")
    updateFocusedChannelInfo()
    dbg("selectAndPlayChannel: info updated, calling playContent")
    playContent(content, false)

    if m.list <> invalid then m.list.SetFocus(true)
end sub

sub playContent(content as object, forceRetry as boolean)
    if content = invalid then return
    dbg("playContent: start forceRetry=" + forceRetry.ToStr())

    url = cleanStr(content.url, "")
    if not isValidFeedUrl(url) then
        dbg("playContent: invalid URL [" + url + "]")
        showVideoError("This channel has an invalid URL.")
        return
    end if

    'Avoid restarting the same channel, but allow a retry if it failed/stopped.
    if not forceRetry and m.video.content <> invalid and m.video.content.url = url then
        if m.video.state = "playing" then
            'Channel is already playing correctly; load EPG now if not loaded.
            if m.epgRequestedForUrl <> url then
                requestEpgForContent(m.currentContent)
            end if
            return
        end if
        if m.video.state = "buffering" then return
    end if

    'Stop the previous stream before switching. Otherwise a late error or a
    'leftover watchdog from the previous channel can fire after the user has
    'selected another one, showing a dialog and stealing the list focus.
    dbg("playContent: stopping previous stream (state=" + m.video.state + ")")
    m.playTimeout.control = "stop"
    m.stallTimeout.control = "stop"
    m.stalled = false
    if m.video.state <> "stopped" then m.video.control = "stop"

    'Clone so the Video node always gets a fresh content object (needed to
    'retry). streamFormat is a single format or an empty string for
    'autodetection; never a comma-separated list.
    playItem = content.clone(true)
    playItem.streamFormat = streamFormatForUrl(url)
    playItem.HttpCertificatesFile = "common:/certs/ca-bundle.crt"

    dbg("play url=" + url + " streamFormat=[" + cleanStr(playItem.streamFormat, "") + "]")

    m.video.EnableCookies()
    m.video.SetCertificatesFile("common:/certs/ca-bundle.crt")

    dbg("playContent: assigning content to Video")
    m.video.content = playItem
    m.currentContent = content
    m.currentPlayUrl = url
    m.playGeneration = m.playGeneration + 1
    m.epgRequestedForUrl = ""

    m.top.backgroundURI = "pkg:/images/rsgde_bg_hd.jpg"
    m.video.enableUI = false
    m.video.trickplaybarvisibilityauto = false

    'Set the play window before starting, not just after: this keeps Roku
    'from entering its "full page video" mode for the first frame.
    applyVideoWindow()

    m.video.control = "play"
    dbg("playContent: play issued, state=" + m.video.state)
    showBuffering(m.currentChannelTitle)
    reassertVideoWindow()
    if m.windowGuard <> invalid then m.windowGuard.control = "start"

    'Absolute startup watchdog for this channel.
    m.playTimeout.control = "stop"
    m.playTimeout.control = "start"

    recordHistory(content)
end sub

' **************************************************************

sub showdialog()
    currentUrl = currentFeedUrl()

    keyboarddialog = CreateObject("roSGNode", "KeyboardDialog")
    keyboarddialog.backgroundUri = "pkg:/images/rsgde_bg_hd.jpg"
    keyboarddialog.title = "PLAYLIST URL"

    'OK applies the main feed, button 1 switches to the movies feed,
    'button 2 opens the named playlist picker.
    keyboarddialog.buttons = ["OK (Main)", "Movies Only", "Feeds..."]
    'Do not set optionsDialog on a KeyboardDialog: the Options key belongs to
    'the internal Keyboard (case toggle), and the dialog is closed with Back.

    m.keyboardDialog = keyboarddialog
    keyboarddialog.observeFieldScoped("buttonSelected", "onKeyPress")
    keyboarddialog.ObserveField("wasClosed", "onKeyboardDialogClosed")

    m.top.dialog = keyboarddialog
    keyboarddialog.text = currentUrl
    keyboarddialog.keyboard.textEditBox.cursorPosition = Len(currentUrl)
    keyboarddialog.keyboard.textEditBox.maxTextLength = 2048
end sub

sub onKeyPress()
    dialog = m.keyboardDialog
    if dialog = invalid then dialog = m.top.dialog

    'Never fail silently: if the dialog reference is gone, still load the
    'default feed so the user does not end up on a black screen.
    if dialog = invalid then
        setStatus("Cargando lista principal...")
        loadChannels()
        return
    end if

    selected = dialog.buttonSelected
    url = dialog.text
    m.keyboardDialog = invalid

    if selected = 2 then
        'Feeds...: open the named playlist picker after the dialog closes.
        m.pendingFeedPicker = true
        dialog.close = true
        return
    end if

    'wasClosed stays observed: onKeyboardDialogClosed restores list focus
    'once the dialog has really finished closing.
    dialog.close = true

    if selected = 0 then
        candidate = cleanStr(url, "")
        if candidate <> "" then
            if not isValidFeedUrl(candidate) then
                setStatus("Invalid playlist URL.")
                showFeedError("Enter a valid http:// or https:// playlist URL.")
                restoreListFocus()
                return
            end if
            m.global.feedurl = candidate
        end if
        m.global.feedmode = "main"
        saveCurrentFeeds()
        setStatus("Cargando lista principal...")
        loadChannels()
    else if selected = 1 then
        moviesUrl = getFeedPresetUrl("Movies", "")
        if not isValidFeedUrl(moviesUrl) then
            setStatus("The movies playlist URL is not configured.")
            showFeedError("The movies playlist URL is not configured.")
            restoreListFocus()
            return
        end if
        m.global.extrafeedurl = moviesUrl
        m.global.feedmode = "movies"
        saveCurrentFeeds()
        setStatus("Cargando lista de películas...")
        loadChannels()
    end if
end sub

' **************************************************************

sub saveCurrentFeeds()
    m.save_feed_url.feedUrl = currentFeedUrl()
    m.save_feed_url.feedMode = currentFeedMode()
    m.save_feed_url.feedExtraUrl = currentExtraFeedUrl()
    m.save_feed_url.control = "RUN"
end sub

function currentFeedUrl() as string
    defaultUrl = getFeedPresetUrl("Mexico", "")
    url = m.global.feedurl
    if url = invalid then return defaultUrl
    if GetInterface(url, "ifString") = invalid then return defaultUrl
    if url.Trim() = "" then return defaultUrl
    if not isValidFeedUrl(url) then return defaultUrl
    return url
end function

function currentExtraFeedUrl() as string
    defaultUrl = getFeedPresetUrl("Movies", "")
    url = m.global.extrafeedurl
    if url = invalid then return defaultUrl
    if GetInterface(url, "ifString") = invalid then return defaultUrl
    if url.Trim() = "" then return defaultUrl
    if not isValidFeedUrl(url) then return defaultUrl
    return url
end function

' **************************************************************

sub showSearchDialog()
    if m.fullContent = invalid then return

    dialog = CreateObject("roSGNode", "KeyboardDialog")
    dialog.backgroundUri = "pkg:/images/rsgde_bg_hd.jpg"
    dialog.title = "Search channels"
    dialog.buttons = ["Search", "Cancel"]
    dialog.text = m.searchQuery
    dialog.ObserveField("buttonSelected", "onSearchButton")
    dialog.ObserveField("wasClosed", "onSearchDialogClosed")

    m.searchDialog = dialog
    m.top.dialog = dialog
    dialog.keyboard.textEditBox.cursorPosition = Len(m.searchQuery)
    dialog.keyboard.textEditBox.maxTextLength = 120
end sub

sub onSearchButton()
    dialog = m.searchDialog
    if dialog = invalid then dialog = m.top.dialog
    if dialog = invalid then return

    selected = dialog.buttonSelected
    query = dialog.text
    dialog.UnobserveField("wasClosed")
    dialog.close = true
    m.searchDialog = invalid

    if selected = 0 then
        applyChannelFilter(query, false)
    else
        restoreListFocus()
    end if
end sub

sub onSearchDialogClosed()
    m.searchDialog = invalid
    restoreListFocus()
end sub

sub applyChannelFilter(query as string, favoritesOnly as boolean)
    if m.fullContent = invalid then return

    q = cleanStr(query, "")
    favoriteFilter = invalid
    if favoritesOnly then favoriteFilter = m.favoriteSet

    filtered = filterContentByQuery(m.fullContent, q, favoriteFilter)
    count = countContent(filtered)

    m.searchQuery = q
    m.favoritesOnly = favoritesOnly
    if favoritesOnly then
        m.libraryView = "favorites"
    else if q <> "" then
        m.libraryView = "search"
    else
        m.libraryView = ""
    end if

    m.list.content = filtered
    m.list.jumpToItem = 0
    m.isFullScreen = false
    applyVideoWindow()
    m.list.visible = true
    m.list.SetFocus(true)

    if count = 0 then
        if favoritesOnly then
            setStatus("No favorites yet.")
        else
            setStatus("No channels match your search.")
        end if
    else if favoritesOnly then
        setStatus("Favorites: " + str(count).Trim() + " channels")
    else
        setStatus("Showing " + str(count).Trim() + " of " + str(m.loadedCount).Trim() + " channels")
    end if
end sub

sub clearChannelFilter()
    m.searchQuery = ""
    m.favoritesOnly = false
    m.libraryView = ""

    if m.fullContent <> invalid then
        m.list.content = m.fullContent
        m.list.jumpToItem = 0
    end if

    m.isFullScreen = false
    applyVideoWindow()
    m.list.SetFocus(true)
    showListStatus()
end sub

sub showHistory()
    if m.fullContent = invalid then return

    content = buildContentFromUrlList(m.fullContent, m.historyUrls, "History")
    count = countContent(content)
    if count = 0 then
        setStatus("History is empty.")
        restoreListFocus()
        return
    end if

    m.searchQuery = ""
    m.favoritesOnly = false
    m.libraryView = "history"
    m.list.content = content
    m.list.jumpToItem = 0
    m.isFullScreen = false
    applyVideoWindow()
    m.list.visible = true
    m.list.SetFocus(true)
    setStatus("History: " + str(count).Trim() + " channels")
end sub

sub toggleCurrentFavorite()
    if m.currentContent = invalid then return

    url = cleanStr(m.currentContent.url, "")
    if url = "" then return

    if isInUrlList(m.favoriteUrls, url) then
        m.favoriteUrls = removeUrlFromList(m.favoriteUrls, url)
        setStatus("Removed from favorites.")
    else
        m.favoriteUrls = addUrlToList(m.favoriteUrls, url, 50)
        setStatus("Added to favorites.")
    end if

    m.favoriteSet = urlSet(m.favoriteUrls)
    saveUrlList("favorites", m.favoriteUrls)

    if m.fullContent <> invalid then applyFavoriteFlags(m.fullContent, m.favoriteSet)
    if m.favoritesOnly then
        applyChannelFilter("", true)
    else if m.libraryView = "search" then
        applyChannelFilter(m.searchQuery, false)
    else if m.libraryView = "history" then
        showHistory()
    else
        restoreListFocus()
    end if
end sub

sub recordHistory(content as object)
    url = cleanStr(content.url, "")
    if url = "" then return

    m.historyUrls = addUrlToList(m.historyUrls, url, 50)
    saveUrlList("history", m.historyUrls)
end sub
