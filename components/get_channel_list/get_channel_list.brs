sub init()
	m.top.functionName = "getContent"
end sub

' **********************************************

sub getContent()
	'Capture the generation this run belongs to. MainScene uses it to ignore
	'late callbacks from a playlist that was superseded by a newer selection.
	generation = m.top.generation
	m.top.resultGeneration = generation
	m.top.content = invalid
	m.top.error = ""
	m.top.epgUrl = ""
	m.top.status = "Reading configuration..."

	'Feed selection: main, movies, or both.
	g = m.global
	if g = invalid then g = {}

	mxUrl = getFeedPresetUrl("Mexico", "")
	moviesUrl = getFeedPresetUrl("Movies", "")

	mainUrl = cleanStr(m.top.mainUrl, cleanStr(g.feedurl, mxUrl))
	extraUrl = cleanStr(m.top.extraUrl, cleanStr(g.extrafeedurl, moviesUrl))
	mode = normalizeFeedMode(cleanStr(m.top.mode, cleanStr(g.feedmode, "main")))

	if not isValidFeedUrl(mainUrl) then mainUrl = mxUrl
	if not isValidFeedUrl(extraUrl) then extraUrl = moviesUrl

	'Alternates for the default Mexico feed. They are only used when the
	'configured main URL is the default one (a custom URL is used as-is).
	mainUrls = [mainUrl]
	if mainUrl = mxUrl then
		mainUrls = [
			mxUrl,
			"https://raw.githubusercontent.com/iptv-org/iptv/master/streams/mx.m3u",
			"https://cdn.jsdelivr.net/gh/iptv-org/iptv@master/streams/mx.m3u"
		]
	end if

	'Alternates for the default movies feed as well.
	extraUrls = [extraUrl]
	if extraUrl = moviesUrl then
		extraUrls = [
			moviesUrl,
			"https://raw.githubusercontent.com/iptv-org/iptv/gh-pages/categories/movies.m3u",
			"https://cdn.jsdelivr.net/gh/iptv-org/iptv@gh-pages/categories/movies.m3u"
		]
	end if

	feedUrls = []
	feedGroups = []
	feedForced = []

	if mode = "movies" then
		feedUrls.Push(extraUrls)
		feedGroups.Push("Movies")
		feedForced.Push(true)
	else
		feedUrls.Push(mainUrls)
		feedGroups.Push("Channels")
		feedForced.Push(false)
		if mode = "both" then
			feedUrls.Push(extraUrls)
			feedGroups.Push("Movies")
			feedForced.Push(true)
		end if
	end if

	m.top.status = "Feed mode: " + mode

	con = CreateObject("roSGNode", "ContentNode")
	loaded = 0
	lastError = ""
	epgUrl = ""

	'ContentNode.contentType returns an integer (roInt), so it cannot be read
	'back as a string. Keep section names in this dictionary instead.
	sections = {}

	'Ignore duplicate URLs when the same stream appears in several feeds.
	seen = {}

	for i = 0 to feedUrls.Count() - 1
		urls = feedUrls[i]
		m.top.status = "Downloading playlist..."
		result = downloadFeed(urls)
		text = result.body

		'Last resort: bundled copy of the Mexico feed (main feed only)
		if text = "" and feedForced[i] = false and mainUrl = mxUrl then
			bundled = ReadAsciiFile("pkg:/mx.m3u")
			if bundled <> invalid and bundled <> "" then
				text = bundled
				m.top.status = "Using bundled playlist"
			end if
		end if

		if text = "" then
			lastError = "Could not download the playlist. " + result.error
		else if Instr(1, UCase(text), "#EXTM3U") = 0 then
			lastError = "The feed is not a valid M3U playlist. Check the feed URL and try again."
		else
			if epgUrl = "" then epgUrl = parseEpgUrl(text)
			m.top.status = "Parsing playlist..."
			addFeed(con, text, feedGroups[i], feedForced[i], sections, seen)
			loaded = loaded + 1
			m.top.status = "Parsed " + str(con.GetChildCount()).Trim() + " sections"
		end if
	end for

	'Drop sections left empty by malformed entries. Grouped content is then
	'always recognizable because every section has at least one channel.
	for i = con.GetChildCount() - 1 to 0 step -1
		node = con.GetChild(i)
		if node.GetChildCount() = 0 then con.RemoveChild(node)
	end for

	if loaded = 0 then
		m.top.resultGeneration = generation
		m.top.error = lastError
		m.top.status = "Error: " + lastError
		return
	end if

	if con.GetChildCount() = 0 then
		m.top.resultGeneration = generation
		m.top.error = "The playlist has no channels. Check the feed URL and try again."
		m.top.status = "Error: the playlist has no channels"
		return
	end if

	m.top.epgUrl = epgUrl
	m.top.status = "Playlist ready"
	m.top.resultGeneration = generation
	'Store the generation on the content itself. MainScene compares this
	'immutable value instead of a shared field that a newer run can overwrite.
	ensureNodeField(con, "loadGeneration", "integer")
	con.loadGeneration = generation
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
		if GetInterface(feedUrl, "ifString") = invalid then
			if firstError = "" then firstError = "invalid URL"
		else
			url = feedUrl.Trim()
			if url = "" then
				if firstError = "" then firstError = "empty URL"
			else if not isValidFeedUrl(url) then
				if firstError = "" then firstError = "invalid URL scheme"
			else
				attempt = downloadOne(url)
				if attempt.body <> "" then
					result.body = attempt.body
					return result
				end if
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

	if not isValidFeedUrl(url) then
		result.error = "invalid URL"
		return result
	end if

	searchRequest = CreateObject("roUrlTransfer")
	searchRequest.setURL(url)
	searchRequest.EnableEncodings(true)

	if Left(LCase(url), 8) = "https://" then
		searchRequest.SetCertificatesFile("common:/certs/ca-bundle.crt")
		searchRequest.EnablePeerVerification(true)
		searchRequest.EnableHostVerification(true)
	end if

	port = CreateObject("roMessagePort")
	searchRequest.SetMessagePort(port)

	if not searchRequest.AsyncGetToString() then
		result.error = "could not start request"
		return result
	end if

	'Do not let a stalled server block the whole task
	msg = wait(12000, port)
	if type(msg) <> "roUrlEvent" then
		searchRequest.AsyncCancel()
		result.error = "timeout after 12s"
		return result
	end if

	code = msg.GetResponseCode()
	if code < 200 or code >= 300 then
		reason = msg.GetFailureReason()
		result.error = "HTTP " + str(code).Trim()
		if reason <> invalid and reason <> "" then
			result.error = result.error + " (" + reason + ")"
		end if
		return result
	end if

	body = msg.GetString()
	if body = invalid or body = "" then
		result.error = "empty response body"
		return result
	end if
	if type(body) <> "String" then
		result.error = "unexpected response body"
		return result
	end if

	'8 MB is already far larger than a normal IPTV playlist. Reject bigger
	'responses instead of letting a malicious/huge feed exhaust memory.
	if Len(body) > 8 * 1024 * 1024 then
		result.error = "playlist is too large"
		return result
	end if

	result.body = body
	return result
end function

' **********************************************

sub addFeed(con as object, text as string, defaultGroup as string, forceGroup as boolean, sections as object, seen as object)
	reLineSplit = CreateObject("roRegex", "\r\n|\r|\n", "")
	reExtinf = CreateObject("roRegex", "(?i)^#EXTINF:", "")
	lowerText = LCase(text)
	hasGroups = Instr(1, lowerText, "group-title") > 0 or Instr(1, lowerText, "#extgrp") > 0

	inExtinf = false
	currentGroup = ""
	pendingTitle = ""
	pendingLogo = ""
	pendingGroup = ""
	pendingTvgId = ""
	pendingHeaders = []

	for each rawLine in reLineSplit.Split(text)
		line = rawLine.Trim()
		if Len(line) > 0 then
			if Left(line, 1) = "#" then
				if reExtinf.IsMatch(line) then
					inExtinf = true
					pendingTitle = parseExtinfTitle(line)
					pendingLogo = parseAttribute(line, "tvg-logo")
					pendingGroup = parseAttribute(line, "group-title")
					pendingTvgId = parseAttribute(line, "tvg-id")
				else if UCase(Left(line, 8)) = "#EXTGRP:" then
					currentGroup = Mid(line, 9).Trim()
				else if UCase(Left(line, 11)) = "#EXTVLCOPT:" then
					pendingHeaders = addVlcOption(pendingHeaders, Mid(line, 12))
				else if UCase(Left(line, 10)) = "#KODIPROP:" then
					'Kodi properties often carry the same HTTP header hints used
					'by VLC options. Unknown properties are ignored.
					pendingHeaders = addVlcOption(pendingHeaders, Mid(line, 11))
				end if
			else
				if inExtinf then
					url = line
					headers = pendingHeaders

					'Some playlists append HTTP headers to the URL:
					'  http://host/live.m3u8|User-Agent=Mozilla&Referer=...
					pipe = Instr(1, url, "|")
					if pipe > 0 then
						suffix = Mid(url, pipe + 1)
						url = Left(url, pipe - 1).Trim()
						headers = parseUrlHeaders(headers, suffix)
					end if

					if isValidFeedUrl(url) then
						if seen = invalid or not seen.DoesExist(url) then
							groupName = defaultGroup
							if not forceGroup and hasGroups then
								if pendingGroup <> "" then
									groupName = pendingGroup
								else if currentGroup <> "" then
									groupName = currentGroup
								end if
							end if

							group = getSection(con, groupName, sections)
							item = group.CreateChild("ContentNode")
							item.url = url
							item.title = cleanStr(pendingTitle, "Unnamed channel")

							iconUrl = pendingLogo
							if iconUrl = "" then iconUrl = "pkg:/images/Image-not-found.png"
							item.HDListItemIconUrl = iconUrl
							item.HDListItemIconSelectedUrl = iconUrl

							if pendingTvgId <> "" then
								ensureNodeField(item, "tvgId", "string")
								item.tvgId = pendingTvgId
							end if

							if headers <> invalid and headers.Count() > 0 then
								ensureNodeField(item, "HttpHeaders", "array")
								item.HttpHeaders = headers
							end if

							if seen <> invalid then seen[url] = true
						end if
					end if

					inExtinf = false
					pendingTitle = ""
					pendingLogo = ""
					pendingGroup = ""
					pendingTvgId = ""
					pendingHeaders = []
				end if
			end if
		end if
	end for
end sub

' **********************************************

function getSection(con as object, name as string, sections as object) as object
	sectionName = cleanStr(name, "Channels")
	if sections.DoesExist(sectionName) then return sections[sectionName]

	'CreateChild appends the section to the playlist root. Creating the node
	'with CreateObject() and forgetting to attach it left the playlist empty.
	group = con.CreateChild("ContentNode")
	ensureNodeField(group, "isSection", "boolean")
	group.isSection = true
	group.contenttype = "SECTION"
	group.title = sectionName
	sections[sectionName] = group
	return group
end function

' **********************************************

function parseEpgUrl(text as string) as string
	re = CreateObject("roRegex", "(?i)(x-tvg-url|url-tvg)\s*=\s*" + Chr(34) + "([^" + Chr(34) + "]*)" + Chr(34), "")
	match = re.Match(text)
	if match.Count() > 2 then return match[2].Trim()
	return ""
end function

' **********************************************

function parseExtinfTitle(line as string) as string
	comma = findExtinfComma(line)
	if comma <= 0 then return ""
	return Mid(line, comma + 1).Trim()
end function

function findExtinfComma(line as string) as integer
	inQuotes = false
	for i = 1 to Len(line)
		ch = Mid(line, i, 1)
		if ch = Chr(34) then
			inQuotes = not inQuotes
		else if ch = "," and not inQuotes then
			return i
		end if
	end for
	return -1
end function

' **********************************************

function parseAttribute(line as string, attr as string) as string
	quoted = "(?i)" + attr + "\s*=\s*" + Chr(34) + "([^" + Chr(34) + "]*)" + Chr(34)
	reQuoted = CreateObject("roRegex", quoted, "")
	match = reQuoted.Match(line)
	if match.Count() > 1 then return match[1].Trim()

	unquoted = "(?i)" + attr + "\s*=\s*([^,\s]+)"
	reUnquoted = CreateObject("roRegex", unquoted, "")
	match = reUnquoted.Match(line)
	if match.Count() > 1 then return match[1].Trim()

	return ""
end function

' **********************************************

function parseUrlHeaders(headers as object, suffix as string) as object
	result = headers
	if result = invalid then result = []

	reAmp = CreateObject("roRegex", "&", "")
	for each token in reAmp.Split(suffix)
		equals = Instr(1, token, "=")
		if equals > 0 then
			name = LCase(Left(token, equals - 1).Trim())
			value = Mid(token, equals + 1).Trim()
			if name = "user-agent" or name = "http-user-agent" then
				result = addHeader(result, "User-Agent", value)
			else if name = "referer" or name = "referrer" or name = "http-referer" or name = "http-referrer" then
				result = addHeader(result, "Referer", value)
			else if name = "origin" or name = "http-origin" then
				result = addHeader(result, "Origin", value)
			end if
		end if
	end for

	return result
end function

function addVlcOption(headers as object, option as string) as object
	result = headers
	if result = invalid then result = []

	equals = Instr(1, option, "=")
	if equals <= 0 then return result

	name = LCase(Left(option, equals - 1).Trim())
	value = Mid(option, equals + 1).Trim()

	if name = "http-user-agent" then return addHeader(result, "User-Agent", value)
	if name = "http-referrer" or name = "http-referer" then return addHeader(result, "Referer", value)
	if name = "http-origin" then return addHeader(result, "Origin", value)
	return result
end function

function addHeader(headers as object, name as string, value as string) as object
	result = []
	if headers <> invalid then
		for each existing in headers
			existingName = LCase(Left(existing, Len(name) + 1))
			if existingName <> LCase(name + ":") then result.Push(existing)
		end for
	end if
	result.Push(name + ": " + value)
	return result
end function
