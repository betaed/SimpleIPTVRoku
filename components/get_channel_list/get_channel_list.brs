sub init()
	m.top.functionName = "getContent"
end sub

' **********************************************

sub getContent()
	m.top.error = ""
	m.top.status = "Reading configuration..."

	REM Feed selection: main, movies, or both (see feedmode below).
	REM Guard against missing/invalid global fields so the task never aborts.
	REM These can also be passed explicitly on m.top because Task-thread reads
	REM of m.global are rendezvous/stale-prone; explicit fields always win.
	g = m.global
	if g = invalid then g = {}

	mainUrl = m.top.mainUrl
	if mainUrl = invalid then mainUrl = g.feedurl
	if type(mainUrl) = "String"
		if mainUrl.Trim() = "" then mainUrl = g.feedurl
	end if
	if mainUrl = invalid then
		mainUrl = "https://iptv-org.github.io/iptv/countries/mx.m3u"
	else if type(mainUrl) <> "String" then
		mainUrl = "https://iptv-org.github.io/iptv/countries/mx.m3u"
	else if mainUrl.Trim() = "" then
		mainUrl = "https://iptv-org.github.io/iptv/countries/mx.m3u"
	end if

	extraUrl = m.top.extraUrl
	if extraUrl = invalid
		extraUrl = g.extrafeedurl
	else if type(extraUrl) = "String"
		if extraUrl.Trim() = "" then extraUrl = g.extrafeedurl
	end if
	if extraUrl = invalid then
		extraUrl = "https://iptv-org.github.io/iptv/categories/movies.m3u"
	else if type(extraUrl) <> "String" then
		extraUrl = "https://iptv-org.github.io/iptv/categories/movies.m3u"
	else if extraUrl.Trim() = "" then
		extraUrl = "https://iptv-org.github.io/iptv/categories/movies.m3u"
	end if

	REM "main" = only the editable feed, "movies" = only the extra feed,
	REM "both" = load and combine both feeds.
	mode = m.top.mode
	if mode = invalid
		mode = g.feedmode
	else if type(mode) = "String"
		if mode.Trim() = "" then mode = g.feedmode
	end if
	if mode = invalid then
		mode = "main"
	else if type(mode) <> "String" then
		mode = "main"
	else if mode.Trim() = "" then
		mode = "main"
	end if
	mode = mode.Trim()
	if mode <> "movies" and mode <> "both" then mode = "main"

	REM Alternates for the default Mexico feed. These are only used when the
	REM configured main URL is the default one (a custom URL is used as-is).
	mxUrl = "https://iptv-org.github.io/iptv/countries/mx.m3u"
	mainUrls = [mainUrl]
	if mainUrl = mxUrl
		mainUrls = [
			"https://iptv-org.github.io/iptv/countries/mx.m3u",
			"https://raw.githubusercontent.com/iptv-org/iptv/master/streams/mx.m3u",
			"https://cdn.jsdelivr.net/gh/iptv-org/iptv@master/streams/mx.m3u"
		]
	end if

	REM Alternates for the default movies feed as well.
	extraUrls = [extraUrl]
	if extraUrl = "https://iptv-org.github.io/iptv/categories/movies.m3u"
		extraUrls = [
			"https://iptv-org.github.io/iptv/categories/movies.m3u",
			"https://raw.githubusercontent.com/iptv-org/iptv/gh-pages/categories/movies.m3u",
			"https://cdn.jsdelivr.net/gh/iptv-org/iptv@gh-pages/categories/movies.m3u"
		]
	end if

	feedUrls = []
	feedGroups = []
	feedForced = []

	if mode = "movies"
		feedUrls.Push(extraUrls)
		feedGroups.Push("Movies")
		feedForced.Push(true)
	else
		feedUrls.Push(mainUrls)
		feedGroups.Push("Channels")
		feedForced.Push(false)
		if mode = "both"
			feedUrls.Push(extraUrls)
			feedGroups.Push("Movies")
			feedForced.Push(true)
		end if
	end if

	print "Feed mode: "; mode
	m.top.status = "Feed mode: " + mode

	con = CreateObject("roSGNode", "ContentNode")
	loaded = 0
	lastError = ""

	REM ContentNode.contentType returns an integer (roInt), so it cannot be
	REM read back as a string. Keep section names in this dictionary instead.
	sections = {}

	for i = 0 to feedUrls.Count() - 1
		urls = feedUrls[i]
		print "Loading feed group "; i
		m.top.status = "Downloading playlist..."
		result = downloadFeed(urls)
		text = result.body

		REM Last resort: bundled copy of the Mexico feed (main feed only)
		if text = "" and feedForced[i] = false and mainUrl = mxUrl
			bundled = ReadAsciiFile("pkg:/mx.m3u")
			if bundled <> invalid and bundled <> "" then
				text = bundled
				print "Using bundled mx.m3u fallback"
				m.top.status = "Using bundled playlist"
			end if
		end if

		if text = ""
			lastError = "Could not download the playlist. " + result.error
			print "Feed group failed: "; result.error
		else if Instr(1, text, "#EXTM3U") = 0
			lastError = "The feed is not a valid M3U playlist. Check the feed URL and try again."
			print "Invalid M3U feed"
		else
			REM Extra feeds are grouped under a single section to avoid too many sections
			m.top.status = "Parsing playlist..."
			addFeed(con, text, feedGroups[i], feedForced[i], sections)
			loaded = loaded + 1
			print "Feed loaded; sections: "; con.GetChildCount()
			m.top.status = "Parsed " + str(con.GetChildCount()).Trim() + " sections"
		end if
	end for

	REM Drop sections left empty by malformed entries. Grouped content is then
	REM always recognizable because every section has at least one channel.
	for i = con.GetChildCount() - 1 to 0 step -1
		node = con.GetChild(i)
		if node.GetChildCount() = 0 then con.RemoveChild(node)
	end for

	if loaded = 0
		m.top.error = lastError
		m.top.status = "Error: " + lastError
		return
	end if

	if con.GetChildCount() = 0
		m.top.error = "The playlist has no channels. Check the feed URL and try again."
		m.top.status = "Error: the playlist has no channels"
		return
	end if

	m.top.status = "Playlist ready"
	m.top.content = con
end sub

' **********************************************

function downloadFeed(urls as object) as object
	result = { body: "", error: "" }

	if urls = invalid then
		result.error = "No URL configured."
		return result
	end if
	if type(urls) <> "roArray" then
		result.error = "Invalid URL list."
		return result
	end if

	firstError = ""

	for each feedUrl in urls
		if type(feedUrl) <> "String" then
			if firstError = "" then firstError = "invalid URL"
		else
			url = feedUrl.Trim()
			if url = "" then
				if firstError = "" then firstError = "empty URL"
			else
				print "Loading feed: "; url
				attempt = downloadOne(url)
				if attempt.body <> ""
					result.body = attempt.body
					return result
				end if

				print "Feed failed: "; url; " -> "; attempt.error
				if firstError = "" then firstError = attempt.error
			end if
		end if
	end for

	result.error = firstError
	if result.error = "" then result.error = "Unknown download error."
	return result
end function

' **********************************************

function downloadOne(url as string) as object
	result = { body: "", error: "" }

	searchRequest = CreateObject("roUrlTransfer")
	searchRequest.setURL(url)
	searchRequest.EnableEncodings(true)

	httpsReg = CreateObject("roRegex", "^https:", "")
	if httpsReg.isMatch(url)
		searchRequest.SetCertificatesFile("common:/certs/ca-bundle.crt")
		searchRequest.AddHeader("X-Roku-Reserved-Dev-Id", "")
		searchRequest.InitClientCertificates()
	end if

	port = CreateObject("roMessagePort")
	searchRequest.SetMessagePort(port)

	if not searchRequest.AsyncGetToString()
		result.error = "could not start request"
		return result
	end if

	'Do not let a stalled server block the whole task
	msg = wait(12000, port)
	if type(msg) <> "roUrlEvent"
		searchRequest.AsyncCancel()
		result.error = "timeout after 12s"
		return result
	end if

	code = msg.GetResponseCode()
	print "Feed response "; code; " "; url
	if code < 200 or code >= 300
		reason = msg.GetFailureReason()
		result.error = "HTTP " + str(code).Trim()
		if reason <> invalid and reason <> "" then
			result.error = result.error + " (" + reason + ")"
		end if
		return result
	end if

	body = msg.GetString()
	if body = invalid or body = ""
		result.error = "empty response body"
		return result
	end if

	result.body = body
	return result
end function

' **********************************************

sub addFeed(con as object, text as string, defaultGroup as string, forceGroup as boolean, sections as object)
	reHasGroups = CreateObject("roRegex", "group-title\=" + chr(34) + "?([^" + chr(34) + "]*)"+chr(34)+"?,","")
	hasGroups = reHasGroups.isMatch(text)

	reLogo = CreateObject("roRegex", "tvg-logo\s*=\s*" + chr(34) + "([^" + chr(34) + "]*)" + chr(34), "")

	reLineSplit = CreateObject ("roRegex", "(?>\r\n|[\r\n])", "")
	reExtinf = CreateObject ("roRegex", "(?i)^#EXTINF:\s*(\d+|-1|-0).*,\s*(.*)$", "")
	rePath = CreateObject ("roRegex", "^([^#].*)$", "")

	inExtinf = false
	group = invalid
	title = ""
	logo = ""

	if forceGroup or not hasGroups
		group = getSection(con, defaultGroup, sections)
	end if

	REM #EXTINF:-1 tvg-logo="" group-title="uk",BBC ONE HD
	for each line in reLineSplit.Split(text)
		if inExtinf
			maPath = rePath.Match(line)
			if maPath.Count() = 2
				path = maPath[1].Trim()
				if group <> invalid and path <> ""
					item = group.CreateChild("ContentNode")
					item.url = path
					item.title = title

					REM LabelList draws per-row icons from these fields. Use the
					REM bundled placeholder when the feed has no logo.
					iconUrl = logo
					if iconUrl = invalid or iconUrl = "" then
						iconUrl = "pkg:/images/Image-not-found.png"
					end if
					item.HDListItemIconUrl = iconUrl
					item.HDListItemIconSelectedUrl = iconUrl
				end if
				inExtinf = false
			end if
		end if

		maExtinf = reExtinf.Match(line)
		if maExtinf.Count() = 3
			if not forceGroup and hasGroups
				maGroup = reHasGroups.Match(line)
				if maGroup.Count() > 1 and maGroup[1] <> ""
					group = getSection(con, maGroup[1], sections)
				else
					group = getSection(con, defaultGroup, sections)
				end if
			end if

			length = maExtinf[1].ToInt()
			if length < 0 then length = 0
			title = maExtinf[2]

			maLogo = reLogo.Match(line)
			if maLogo.Count() > 1
				logo = maLogo[1]
			else
				logo = ""
			end if

			inExtinf = true
		end if
	end for
end sub

' **********************************************

function getSection(con as object, name as string, sections as object) as object
	REM ContentNode.contentType returns an integer (roInt), so sections are
	REM tracked in the "sections" dictionary instead of being read back.
	if sections.DoesExist(name) then return sections[name]

	group = con.CreateChild("ContentNode")
	group.contenttype = "SECTION"
	group.title = name
	sections[name] = group
	return group
end function
