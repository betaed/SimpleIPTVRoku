sub init()
    m.top.backgroundURI = "pkg:/images/background-controls.jpg"

    m.save_feed_url = m.top.FindNode("save_feed_url")  'Save url to registry

    m.get_channel_list = m.top.FindNode("get_channel_list") 'get url from registry and parse the feed
    m.get_channel_list.ObserveField("content", "SetContent") 'Is thre content parsed? If so, goto SetContent sub and dsipay list
    m.get_channel_list.ObserveField("error", "onFeedError") 'Show an error dialog if download/parse fails
    m.get_channel_list.ObserveField("status", "onTaskStatus") 'Show download progress on screen

    m.list = m.top.FindNode("list")
    m.list.ObserveField("itemSelected", "setChannel") 

    m.video = m.top.FindNode("Video")
    m.video.ObserveField("state", "checkState")

    m.statusLabel = m.top.FindNode("statusLabel")

    'Watchdog: detect channels that stay buffering forever (offline streams)
    m.playTimeout = CreateObject("roSGNode", "Timer")
    m.playTimeout.duration = 30
    m.playTimeout.repeat = false
    m.playTimeout.ObserveField("fire", "onPlayTimeout")
    m.top.AppendChild(m.playTimeout)

    'Watchdog: avoid an endless black screen while the playlist downloads
    m.loadTimeout = CreateObject("roSGNode", "Timer")
    m.loadTimeout.duration = 60
    m.loadTimeout.repeat = false
    m.loadTimeout.ObserveField("fire", "onLoadTimeout")
    m.top.AppendChild(m.loadTimeout)

    m.currentContent = invalid
    m.errorDialog = invalid
    m.feedDialog = invalid
    m.keyboardDialog = invalid
    m.loading = false

    'Make sure there is always visible text on screen, even if a dialog is
    'dismissed with Back before a feed is selected (prevents a black screen).
    setStatus("Select an option to load channels.")

    showdialog()  'Force a keyboard dialog.  
End sub

' **************************************************************

function onKeyEvent(key as String, press as Boolean) as Boolean
    result = false
    
    if(press)'
    
    
        if(key = "right")
            m.list.SetFocus(false)
            m.top.SetFocus(true)
            m.video.translation = [0, 0]
            m.video.width = 0
            m.video.height = 0
            result = true
        else if(key = "left")
            m.list.SetFocus(true)
            m.video.translation = [800, 100]
            m.video.width = 960
            m.video.height = 540
            result = true
        else if(key = "back")
            m.list.SetFocus(true)
            m.video.translation = [800, 100]
            m.video.width = 960
            m.video.height = 540
            result = true
        else if(key = "options")
            showdialog()
            result = true
        end if
    end if
    
    return result 
end function


sub checkState()
    state = m.video.state
    if(state = "playing")
        m.playTimeout.control = "stop"
        clearOffline(m.currentContent)
        'If the stream recovered after a timeout, dismiss the error dialog
        if m.errorDialog <> invalid
            m.errorDialog.close = true
            m.errorDialog = invalid
        end if
    else if(state = "error")
        m.playTimeout.control = "stop"
        markOffline(m.currentContent)
        errMsg = m.video.errorMsg
        if errMsg = invalid then errMsg = "Unknown playback error"
        showVideoError("Error " + str(m.video.errorCode) + ": " + errMsg + ". This channel has been marked as offline.")
    else if(state = "buffering")
        'A stream that stalls after starting should also hit the watchdog.
        m.playTimeout.control = "stop"
        m.playTimeout.control = "start"
    end if
end sub

sub onPlayTimeout()
    'If the stream never reached "playing", assume it is offline/stuck
    if m.video.state <> "playing" and m.video.state <> "finished"
        markOffline(m.currentContent)
        showVideoError("The channel did not respond. It has been marked as offline. Try again or choose another channel.")
    end if
end sub

sub markOffline(content as object)
    if content = invalid then return

    if not content.hasField("baseTitle")
        content.addField("baseTitle", "string", false)
    end if
    if not content.hasField("offline")
        content.addField("offline", "boolean", false)
    end if

    if content.offline then return

    baseTitle = content.baseTitle
    if baseTitle = invalid or baseTitle = ""
        baseTitle = content.title
        content.baseTitle = baseTitle
    end if

    content.offline = true
    content.title = baseTitle + " [OFFLINE]"
end sub

sub clearOffline(content as object)
    if content = invalid then return
    if not content.hasField("offline") then return
    if not content.offline then return

    content.offline = false
    if content.hasField("baseTitle")
        baseTitle = content.baseTitle
        if baseTitle <> invalid and baseTitle <> ""
            content.title = baseTitle
        end if
    end if
end sub

sub showVideoError(message as string)
    m.playTimeout.control = "stop"
    if m.errorDialog <> invalid
        m.errorDialog.close = true
        m.errorDialog = invalid
    end if

    dialog = CreateObject("roSGNode", "Dialog")
    dialog.title = "Channel Error"
    dialog.message = message
    dialog.buttons = ["Retry", "Back to List"]
    dialog.ObserveField("buttonSelected", "onVideoErrorButton")
    m.errorDialog = dialog
    m.top.dialog = dialog
end sub

sub onVideoErrorButton()
    dialog = m.errorDialog
    if dialog = invalid then dialog = m.top.dialog
    if dialog = invalid then return

    selected = dialog.buttonSelected
    dialog.close = true
    m.errorDialog = invalid

    if selected = 0 ' Retry the same channel
        if m.currentContent <> invalid
            playContent(m.currentContent, true)
        end if
    else ' Back to the channel list
        'Stop the stuck/stalled stream so it does not keep buffering in the background
        m.video.control = "stop"
        m.list.SetFocus(true)
    end if
end sub

sub SetContent()    
    content = m.get_channel_list.content
    if content = invalid then return

    print "SetContent: children="; content.GetChildCount()

    m.loading = false
    m.loadTimeout.control = "stop"
    m.list.content = content
    m.list.jumpToItem = 0
    m.list.SetFocus(true)
    showLoadedStatus(content)
end sub

sub loadChannels()
    m.loading = true
    m.loadTimeout.control = "stop"
    m.loadTimeout.control = "start"
    setStatus("Loading channels, please wait...")

    'Pass feed selection explicitly: Task-thread reads of m.global are
    'rendezvous/stale-prone, which made "Movies Only" still load the main feed.
    m.get_channel_list.mode = currentFeedMode()
    m.get_channel_list.mainUrl = currentFeedUrl()
    m.get_channel_list.extraUrl = currentExtraFeedUrl()
    print "Loading feed: mode="; m.get_channel_list.mode; " main="; m.get_channel_list.mainUrl; " extra="; m.get_channel_list.extraUrl
    m.get_channel_list.control = "RUN"
end sub

function currentFeedMode() as string
    mode = m.global.feedmode
    if mode = invalid then return "main"
    if GetInterface(mode, "ifString") = invalid then return "main"
    mode = mode.Trim()
    if mode <> "movies" and mode <> "both" then return "main"
    return mode
end function

sub setStatus(text as string)
    if m.statusLabel = invalid then return
    m.statusLabel.text = text
    m.statusLabel.visible = true
end sub

sub onTaskStatus()
    setStatus(m.get_channel_list.status)
end sub

sub showLoadedStatus(root as object)
    total = 0
    count = root.GetChildCount()
    if count > 0
        REM Grouped content has sections that contain channels as children.
        'ContentNode.contentType cannot be read back as a string, so use the
        'child count to tell sections from flat channel nodes.
        first = root.GetChild(0)
        if first.GetChildCount() > 0
            for s = 0 to count - 1
                total = total + root.GetChild(s).GetChildCount()
            end for
        else
            total = count
        end if
    end if
    setStatus("Loaded " + str(total).Trim() + " channels")
end sub

sub onLoadTimeout()
    'Show an error instead of an endless black screen, even if an empty
    'content event already cleared the loading flag.
    if m.get_channel_list.content <> invalid then
        m.loading = false
        return
    end if
    m.loading = false
    setStatus("The playlist is taking too long to load.")
    showFeedError("The playlist is taking too long to load. Check your internet connection and the feed URL, then try again.")
end sub

sub onFeedError()
    message = m.get_channel_list.error
    if message = "" then return

    m.loading = false
    m.loadTimeout.control = "stop"
    setStatus("Error: " + message)
    showFeedError(message)
end sub

sub showFeedError(message as string)
    if m.top.dialog <> invalid
        m.top.dialog.close = true
    end if

    dialog = CreateObject("roSGNode", "Dialog")
    dialog.title = "Playlist Error"
    dialog.message = message
    dialog.buttons = ["Retry", "Change URL", "Use Mexico"]
    dialog.ObserveField("buttonSelected", "onFeedErrorButton")
    m.feedDialog = dialog
    m.top.dialog = dialog
end sub

sub onFeedErrorButton()
    dialog = m.feedDialog
    if dialog = invalid then dialog = m.top.dialog
    if dialog = invalid then return

    selected = dialog.buttonSelected
    dialog.close = true
    m.feedDialog = invalid

    if selected = 0 ' Retry with the same URL
        loadChannels()
    else if selected = 1 ' Let the user type a new URL
        showdialog()
    else if selected = 2 ' Fall back to the Mexico playlist
        m.global.feedurl = "https://iptv-org.github.io/iptv/countries/mx.m3u"
        m.save_feed_url.feedUrl = currentFeedUrl()
        m.save_feed_url.feedMode = currentFeedMode()
        m.save_feed_url.control = "RUN"
        loadChannels()
    end if
end sub

sub setChannel()
	root = m.list.content
	if root = invalid then return
	if root.GetChildCount() = 0 then return

	index = m.list.itemSelected
	if index < 0 then return

	'LabelList content can be a flat list or grouped in sections. In both
	'cases itemSelected is the flat item index (section roots are skipped).
	if root.GetChild(0).GetChildCount() > 0
		content = getSectionItem(root, index)
	else
		if index >= root.GetChildCount() then return
		content = root.GetChild(index)
	end if

	if content = invalid then return
	if content.url = invalid or content.url = "" then return
	print "Selected channel: "; content.title
	playContent(content, false)
end sub

function getSectionItem(root as object, index as integer) as object
	remaining = index
	for s = 0 to root.GetChildCount() - 1
		section = root.GetChild(s)
		count = section.GetChildCount()
		if remaining < count
			return section.GetChild(remaining)
		end if
		remaining = remaining - count
	end for
	return invalid
end function

sub playContent(content as object, forceRetry as boolean)
	content.streamFormat = "hls, mp4, mkv, mp3, avi, m4v, ts, mpeg-4, flv, vob, ogg, ogv, webm, mov, wmv, asf, amv, mpg, mp2, mpeg, mpe, mpv, mpeg2"

	'Avoid restarting the same channel, but allow a retry if it failed/stopped
	if not forceRetry and m.video.content <> invalid and m.video.content.url = content.url
		if m.video.state = "playing" or m.video.state = "buffering" then return
	end if

	content.HttpSendClientCertificates = true
	content.HttpCertificatesFile = "common:/certs/ca-bundle.crt"
	m.video.EnableCookies()
	m.video.SetCertificatesFile("common:/certs/ca-bundle.crt")
	m.video.InitClientCertificates()

	'Clone so the Video node always gets a fresh content object (needed to retry)
	m.video.content = content.clone(true)
	m.currentContent = content

	m.top.backgroundURI = "pkg:/images/rsgde_bg_hd.jpg"
	m.video.trickplaybarvisibilityauto = false

	m.video.control = "play"

	'Restart the watchdog for this channel
	m.playTimeout.control = "stop"
	m.playTimeout.control = "start"
end sub


sub showdialog()
    print ">>>  ENTERING KEYBOARD <<<"

    currentUrl = cleanStr(m.global.feedurl, "http://iptv-org.github.io/iptv/countries/mx.m3u")
    if currentUrl = invalid then
        currentUrl = "https://iptv-org.github.io/iptv/countries/mx.m3u"
    else if GetInterface(currentUrl, "ifString") = invalid then
        currentUrl = "https://iptv-org.github.io/iptv/countries/mx.m3u"
    else if currentUrl.Trim() = "" then
        currentUrl = "https://iptv-org.github.io/iptv/countries/mx.m3u"
    end if

    keyboarddialog = createObject("roSGNode", "KeyboardDialog")
    keyboarddialog.backgroundUri = "pkg:/images/rsgde_bg_hd.jpg"
    keyboarddialog.title = "PLAYLIST URL (OK loads the Main feed)"

    'OK applies the main feed, button 1 switches to the movies feed,
    'button 2 restores the Mexico playlist.
    keyboarddialog.buttons=["OK (Main)", "Movies Only", "Use Mexico"]
    keyboarddialog.optionsDialog=true

    'Keep our own reference. m.top.dialog becomes invalid as soon as the
    'dialog closes, but the buttonSelected handler still needs the dialog.
    m.keyboardDialog = keyboarddialog
    keyboarddialog.observeFieldScoped("buttonSelected","onKeyPress")  'observe button selection -> onKeyPress

    m.top.dialog = keyboarddialog
    keyboarddialog.text = currentUrl
    keyboarddialog.keyboard.textEditBox.cursorPosition = len(currentUrl)
    keyboarddialog.keyboard.textEditBox.maxTextLength = 300
end sub


sub onKeyPress()
    dialog = m.keyboardDialog
    if dialog = invalid then dialog = m.top.dialog

    'Never fail silently: if the dialog reference is gone, still load the
    'default feed so the user does not end up on a black screen.
    if dialog = invalid then
        print "Option selected: dialog reference was invalid; loading main feed"
        setStatus("Loading main feed...")
        loadChannels()
        return
    end if

    selected = dialog.buttonSelected
    url = dialog.text
    m.keyboardDialog = invalid
    dialog.close = true

    if selected = 0 ' OK: load the main (editable) feed
        print "Option selected: OK (Main)"
        if url = invalid then url = ""
        if url.Trim() <> "" then m.global.feedurl = url
        m.global.feedmode = "main"
        m.save_feed_url.feedUrl = currentFeedUrl()
        m.save_feed_url.feedMode = currentFeedMode()
        m.save_feed_url.control = "RUN"
        setStatus("Loading main feed...")
        loadChannels()
    else if selected = 1 ' Movies Only: load just the extra movies feed
        print "Option selected: Movies Only"
        m.global.feedmode = "movies"
        print "DEBUG after set: "; m.global.feedmode
        m.save_feed_url.feedUrl = currentFeedUrl()
        m.save_feed_url.feedMode = currentFeedMode()
        m.save_feed_url.control = "RUN"
        setStatus("Loading movies feed...")
        loadChannels()
    else if selected = 2 ' Use Mexico: restore the Mexico main feed
        print "Option selected: Use Mexico"
        m.global.feedurl = "https://iptv-org.github.io/iptv/countries/mx.m3u"
        m.global.feedmode = "main"
        m.save_feed_url.feedUrl = currentFeedUrl()
        m.save_feed_url.feedMode = currentFeedMode()
        m.save_feed_url.control = "RUN"
        setStatus("Loading Mexico feed...")
        loadChannels()
    end if
end sub

function cleanStr(v as dynamic, fallback as string) as string
    if v <> invalid
        if GetInterface(v, "ifString") <> invalid
            s = v.Trim()
            if s <> "" then return s 
        end if
    end if
    return fallback
end function

function currentFeedUrl() as string
    defaultUrl = "https://iptv-org.github.io/iptv/countries/mx.m3u"
    url = m.global.feedurl
    if url = invalid then return defaultUrl
    if GetInterface(url, "ifString") = invalid then return defaultUrl
    if url.Trim() = "" then return defaultUrl
    return url
end function

function currentExtraFeedUrl() as string
    defaultUrl = "https://iptv-org.github.io/iptv/categories/movies.m3u"
    url = m.global.extrafeedurl
    if url = invalid then return defaultUrl
    if GetInterface(url, "ifString") = invalid then return defaultUrl
    if url.Trim() = "" then return defaultUrl
    return url
end function