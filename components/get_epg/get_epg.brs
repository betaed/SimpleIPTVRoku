sub init()
    m.top.functionName = "getEpg"
end sub

sub getEpg()
    generation = m.top.requestGeneration
    m.top.nowTitle = ""
    m.top.nowStart = ""
    m.top.nowEnd = ""
    m.top.nowStartSec = 0
    m.top.nowEndSec = 0
    m.top.nextTitle = ""
    m.top.nextStart = ""
    m.top.nextEnd = ""
    m.top.error = ""
    m.top.status = ""
    m.top.resultChannelId = ""
    m.top.resultChannelName = ""

    channelId = cleanStr(m.top.channelId, "")
    channelName = cleanStr(m.top.channelName, "")
    epgUrl = cleanStr(m.top.epgUrl, "")

    if channelId = "" and channelName = "" then
        m.top.status = "no-channel"
        m.top.resultChannelId = channelId
    m.top.resultChannelName = channelName
    m.top.resultGeneration = generation
        return
    end if

    tried = {}

    'Skip playlist EPG URLs that are known to be huge/mismatched for this channel.
    if epgUrl <> "" and shouldSkipPlaylistEpg(epgUrl, channelId) then
        epgUrl = ""
    end if

    if epgUrl <> "" then
        xmlText = tryDownloadEpg(epgUrl, tried)
    else
        xmlText = ""
    end if

    'Fallback: resolve by tvg-id via iptv-org guides.json (only when we have an id).
    if xmlText = "" and channelId <> "" then
        m.top.status = "Resolving EPG source..."
        resolved = resolveGuideUrl(channelId)
        if resolved <> "" then
            xmlText = tryDownloadEpg(resolved, tried)
        end if
    end if

    if xmlText = "" then
        m.top.status = "no-epg"
        if m.top.error = "" then m.top.error = "EPG not available"
        m.top.resultChannelId = channelId
    m.top.resultChannelName = channelName
    m.top.resultGeneration = generation
        return
    end if

    m.top.status = "Parsing EPG..."
    nowInfo = findCurrentProgram(xmlText, channelId, channelName)
    if nowInfo = invalid then
        m.top.status = "no-epg"
        m.top.resultChannelId = channelId
    m.top.resultChannelName = channelName
    m.top.resultGeneration = generation
        return
    end if

    m.top.nowTitle = cleanStr(nowInfo.nowTitle, "")
    m.top.nowStart = cleanStr(nowInfo.nowStart, "")
    m.top.nowEnd = cleanStr(nowInfo.nowEnd, "")
    m.top.nowStartSec = toIntSafe(nowInfo.nowStartSec)
    m.top.nowEndSec = toIntSafe(nowInfo.nowEndSec)
    m.top.nextTitle = cleanStr(nowInfo.nextTitle, "")
    m.top.nextStart = cleanStr(nowInfo.nextStart, "")
    m.top.nextEnd = cleanStr(nowInfo.nextEnd, "")
    if m.top.nowTitle <> "" or m.top.nextTitle <> "" then
        m.top.status = "ok"
    else
        m.top.status = "no-epg"
    end if
    m.top.resultChannelId = channelId
    m.top.resultChannelName = channelName
    m.top.resultGeneration = generation
end sub

function tryDownloadEpg(url as string, tried as object) as string
    candidates = epgUrlCandidates(url)
    for each u in candidates
        key = LCase(u)
        if not tried.DoesExist(key) then
            tried[key] = true
            m.top.status = "Downloading EPG..."
            body = downloadText(u, 12 * 1024 * 1024, 20000)
            if body <> "" and looksLikeXml(body) then return body
        end if
    end for
    return ""
end function

function epgUrlCandidates(url as string) as object
    out = []
    u = cleanStr(url, "")
    if u = "" then return out

    'Prefer plain XML. If given .gz, try the non-gz variant first (many hosts publish both).
    if isGzipUrl(u) then
        plain = Left(u, Len(u) - 3)
        if isValidHttpUrl(plain) then out.Push(plain)
        'Only keep .gz as last resort (cannot be decompressed here).
        out.Push(u)
    else
        out.Push(u)
        gz = u + ".gz"
        if isValidHttpUrl(gz) then out.Push(gz)
    end if
    return out
end function

function looksLikeXml(body as string) as boolean
    if body = invalid then return false
    b = LCase(Left(body, 400))
    return Instr(1, b, "<tv") > 0 or Instr(1, b, "<?xml") > 0
end function

function resolveGuideUrl(channelId as string) as string
    'Do NOT download the full iptv-org guides.json (~26MB) on-device.
    'Use deterministic country-based public XMLTV feeds that match iptv-org ids.
    url = countryEpgFallbackUrl(channelId)
    if url <> "" then return url

    'Optional: use a small local cache if it already exists (never downloaded here).
    cachePath = "tmp:/epg_guides.json"
    body = ReadAsciiFile(cachePath)
    if body = invalid or body = "" then return ""

    json = ParseJson(body)
    if type(json) <> "roArray" then return ""

    needle = LCase(cleanStr(channelId, ""))
    needleBase = needle
    atPos = Instr(1, needleBase, "@")
    if atPos > 0 then needleBase = Left(needleBase, atPos - 1)

    fallback = ""
    for each item in json
        if item <> invalid and item.channel <> invalid then
            itemId = LCase(cleanStr(item.channel, ""))
            if itemId = needle or itemId = needleBase then
                if item.sources <> invalid and type(item.sources) = "roArray" then
                    for each src in item.sources
                        if src <> invalid and src.url <> invalid then
                            u = cleanStr(src.url, "")
                            if isValidHttpUrl(u) then
                                if not isGzipUrl(u) then return u
                                if fallback = "" then fallback = u
                            end if
                        end if
                    end for
                end if
            end if
        end if
    end for
    if fallback <> "" then return fallback
    return ""
end function

function shouldSkipPlaylistEpg(epgUrl as string, channelId as string) as boolean
    u = LCase(cleanStr(epgUrl, ""))
    id = LCase(cleanStr(channelId, ""))
    if u = "" then return true

    'epg.kanya.io/us/guide.xml is a huge US-only guide (39MB) and does not
    'contain MX/LatAm channel ids from iptv-org mx playlists.
    if Instr(1, u, "epg.kanya.io/us/guide.xml") > 0 then
        cc = channelCountryCode(id)
        if cc <> "" and cc <> "us" then return true
    end if

    return false
end function

function countryEpgFallbackUrl(channelId as string) as string
    cc = channelCountryCode(channelId)
    if cc = "" then return ""

    'iptv-epg.org publishes per-country XMLTV files using iptv-org-style channel ids
    '(e.g. Azteca7.mx). Sizes are manageable per country.
    if cc = "mx" then return "https://iptv-epg.org/files/epg-mx.xml"
    if cc = "es" then return "https://iptv-epg.org/files/epg-es.xml"
    if cc = "ar" then return "https://iptv-epg.org/files/epg-ar.xml"
    if cc = "co" then return "https://iptv-epg.org/files/epg-co.xml"
    if cc = "cl" then return "https://iptv-epg.org/files/epg-cl.xml"
    if cc = "pe" then return "https://iptv-epg.org/files/epg-pe.xml"
    if cc = "br" then return "https://iptv-epg.org/files/epg-br.xml"
    'US feed on iptv-epg.org is very large; skip to avoid Roku memory issues.

    return ""
end function

function channelCountryCode(channelId as string) as string
    s = LCase(cleanStr(channelId, ""))
    if s = "" then return ""
    atPos = Instr(1, s, "@")
    if atPos > 0 then s = Left(s, atPos - 1)
    dotPos = 0
    for i = Len(s) to 1 step -1
        if Mid(s, i, 1) = "." then
            dotPos = i
            exit for
        end if
    end for
    if dotPos <= 0 or dotPos = Len(s) then return ""
    cc = Mid(s, dotPos + 1)
    if Len(cc) = 2 then return cc
    return ""
end function

function isGzipUrl(url as string) as boolean
    u = LCase(cleanStr(url, ""))
    return Right(u, 3) = ".gz"
end function

function downloadText(url as string, maxBytes as integer, timeoutMs as integer) as string
    if not isValidHttpUrl(url) then return ""

    req = CreateObject("roUrlTransfer")
    req.SetURL(url)
    req.EnableEncodings(true)
    if Left(LCase(url), 8) = "https://" then
        req.SetCertificatesFile("common:/certs/ca-bundle.crt")
        req.EnablePeerVerification(true)
        req.EnableHostVerification(true)
    end if

    port = CreateObject("roMessagePort")
    req.SetMessagePort(port)
    if not req.AsyncGetToString() then return ""

    msg = wait(timeoutMs, port)
    if type(msg) <> "roUrlEvent" then
        req.AsyncCancel()
        return ""
    end if
    if msg.GetResponseCode() < 200 or msg.GetResponseCode() >= 300 then return ""

    body = msg.GetString()
    if body = invalid or body = "" then return ""
    if type(body) <> "String" and type(body) <> "roString" then return ""
    if Len(body) > maxBytes then return ""
    return body
end function

function findCurrentProgram(xmlText as string, channelId as string, channelName as string) as object
    'Parse XMLTV. Prefer a lightweight scan (no DOM) to keep memory low on Roku.
    if xmlText = "" then return invalid

    matchId = cleanStr(channelId, "")
    nameLower = LCase(cleanStr(channelName, ""))

    nowSec = nowUnix()
    if nowSec = 0 then return invalid

    'Lightweight scan: works well for per-country guides (epg-mx.xml etc).
    result = findCurrentProgramByScan(xmlText, matchId, nameLower, nowSec)
    if result <> invalid then return result

    'Fallback to DOM for smaller XMLTV documents.
    if Len(xmlText) > 4000000 then return invalid

    xml = CreateObject("roXMLElement")
    if not xml.Parse(xmlText) then return invalid

    programs = xml.GetNamedElements("programme")
    if programs = invalid then return invalid

    bestNow = invalid
    bestNext = invalid

    for each p in programs
        attrs = p.GetAttributes()
        if attrs = invalid then attrs = {}

        pChannel = cleanStr(attrs.channel, "")
        if channelMatches(pChannel, matchId, nameLower) then
            startSec = parseXmltvTime(attrs.start)
            stopSec = parseXmltvTime(attrs.stop)
            if startSec > 0 and stopSec > startSec then
                title = getChildText(p, "title")
                if startSec <= nowSec and stopSec > nowSec then
                    if bestNow = invalid or startSec >= bestNow.startSec then
                        bestNow = { startSec: startSec, stopSec: stopSec, title: title }
                    end if
                else if startSec > nowSec then
                    if bestNext = invalid or startSec < bestNext.startSec then
                        bestNext = { startSec: startSec, stopSec: stopSec, title: title }
                    end if
                end if
            end if
        end if
    end for

    if bestNow = invalid and bestNext = invalid then return invalid

    out = { nowTitle: "", nowStart: "", nowEnd: "", nowStartSec: 0, nowEndSec: 0, nextTitle: "", nextStart: "", nextEnd: "" }
    if bestNow <> invalid then
        out.nowTitle = bestNow.title
        out.nowStart = formatClock(bestNow.startSec)
        out.nowEnd = formatClock(bestNow.stopSec)
        out.nowStartSec = bestNow.startSec
        out.nowEndSec = bestNow.stopSec
        if bestNext = invalid then
            bestNext = findNextProgram(programs, matchId, nameLower, bestNow.stopSec)
        end if
    end if
    if bestNext <> invalid then
        out.nextTitle = bestNext.title
        out.nextStart = formatClock(bestNext.startSec)
        out.nextEnd = formatClock(bestNext.stopSec)
    end if
    return out
end function

function findNextProgram(programs as object, matchId as string, nameLower as string, afterSec as integer) as object
    bestNext = invalid
    for each p in programs
        attrs = p.GetAttributes()
        if attrs = invalid then attrs = {}
        pChannel = cleanStr(attrs.channel, "")
        if channelMatches(pChannel, matchId, nameLower) then
            startSec = parseXmltvTime(attrs.start)
            stopSec = parseXmltvTime(attrs.stop)
            if startSec >= afterSec and stopSec > startSec then
                if bestNext = invalid or startSec < bestNext.startSec then
                    bestNext = {
                        startSec: startSec
                        stopSec: stopSec
                        title: getChildText(p, "title")
                    }
                end if
            end if
        end if
    end for
    return bestNext
end function

function channelMatches(pChannel as string, matchId as string, nameLower as string) as boolean
    if pChannel = "" then return false
    pLower = LCase(pChannel)
    if matchId <> "" then
        mLower = LCase(matchId)
        if pLower = mLower then return true
        'Handle feed-qualified ids like Channel.mx@SD
        mBase = mLower
        atPos = Instr(1, mBase, "@")
        if atPos > 0 then mBase = Left(mBase, atPos - 1)
        pBase = pLower
        atPos2 = Instr(1, pBase, "@")
        if atPos2 > 0 then pBase = Left(pBase, atPos2 - 1)
        if pBase = mLower or pLower = mBase or pBase = mBase then return true
    end if
    'Name fallback is risky; only exact-ish match.
    if nameLower <> "" and pLower = nameLower then return true
    return false
end function

function getChildText(node as object, name as string) as string
    if node = invalid then return ""
    kids = node.GetNamedElements(name)
    if kids = invalid or kids.Count() = 0 then return ""
    t = kids[0].GetText()
    if t = invalid then return ""
    return cleanStr(t, "")
end function

function findCurrentProgramByScan(xmlText as string, matchId as string, nameLower as string, nowSec as integer) as object
    'Scan <programme ...> blocks with regex to avoid DOM memory overhead.
    if xmlText = "" then return invalid

    q = Chr(34)
    reAttr = CreateObject("roRegex", "([A-Za-z_:][A-Za-z0-9_:.-]*)" + Chr(92) + "s*=" + Chr(92) + "s*" + q + "([^" + q + "]*)" + q, "")
    reTitle = CreateObject("roRegex", "(?is)<title[^>]*>(.*?)</title>", "")
    reTag = CreateObject("roRegex", "(?is)<[^>]+>", "")

    candidates = channelIdCandidates(matchId)
    matches = invalid
    for each cid in candidates
        'Target only programmes for this channel to keep match count small.
        q = Chr(34)
        pattern = "(?is)<programme" + Chr(92) + "b([^>]*" + Chr(92) + "bchannel=" + q + regexEscape(cid) + q + "[^>]*)>(.*?)</programme>"
        reProg = CreateObject("roRegex", pattern, "")
        found = reProg.MatchAll(xmlText)
        if found <> invalid and found.Count() > 0 then
            matches = found
            exit for
        end if
    end for

    if matches = invalid or matches.Count() = 0 then
        'Fallback: no id match found. Do not scan all programmes (too expensive).
        return invalid
    end if

    bestNow = invalid
    bestNext = invalid

    for each pm in matches
        if pm.Count() >= 3 then
            attrsText = pm[1]
            body = pm[2]

            attrs = {}
            am = reAttr.MatchAll(attrsText)
            if am <> invalid then
                for each a in am
                    if a.Count() > 2 then attrs[LCase(a[1])] = a[2]
                end for
            end if

            pChannel = cleanStr(attrs["channel"], "")
            if channelMatches(pChannel, matchId, nameLower) then
                startSec = parseXmltvTime(attrs["start"])
                stopSec = parseXmltvTime(attrs["stop"])
                if startSec > 0 and stopSec > startSec then
                    title = ""
                    tm = reTitle.Match(body)
                    if tm.Count() > 1 then
                        title = decodeXmlEntities(reTag.ReplaceAll(tm[1], "")).Trim()
                    end if

                    if startSec <= nowSec and stopSec > nowSec then
                        if bestNow = invalid or startSec >= bestNow.startSec then
                            bestNow = { startSec: startSec, stopSec: stopSec, title: title }
                        end if
                    else if startSec > nowSec then
                        if bestNext = invalid or startSec < bestNext.startSec then
                            bestNext = { startSec: startSec, stopSec: stopSec, title: title }
                        end if
                    end if
                end if
            end if
        end if
    end for

    if bestNow = invalid and bestNext = invalid then return invalid

    out = { nowTitle: "", nowStart: "", nowEnd: "", nowStartSec: 0, nowEndSec: 0, nextTitle: "", nextStart: "", nextEnd: "" }
    if bestNow <> invalid then
        out.nowTitle = bestNow.title
        out.nowStart = formatClock(bestNow.startSec)
        out.nowEnd = formatClock(bestNow.stopSec)
        out.nowStartSec = bestNow.startSec
        out.nowEndSec = bestNow.stopSec
        'Find next after now ends (within same matched set).
        for each pm in matches
            if pm.Count() >= 3 then
                attrsText = pm[1]
                body = pm[2]
                attrs = {}
                am = reAttr.MatchAll(attrsText)
                if am <> invalid then
                    for each a in am
                        if a.Count() > 2 then attrs[LCase(a[1])] = a[2]
                    end for
                end if
                pChannel = cleanStr(attrs["channel"], "")
                if channelMatches(pChannel, matchId, nameLower) then
                    startSec = parseXmltvTime(attrs["start"])
                    stopSec = parseXmltvTime(attrs["stop"])
                    if startSec >= bestNow.stopSec and stopSec > startSec then
                        if bestNext = invalid or startSec < bestNext.startSec then
                            title = ""
                            tm = reTitle.Match(body)
                            if tm.Count() > 1 then
                                title = decodeXmlEntities(reTag.ReplaceAll(tm[1], "")).Trim()
                            end if
                            bestNext = { startSec: startSec, stopSec: stopSec, title: title }
                        end if
                    end if
                end if
            end if
        end for
    end if
    if bestNext <> invalid then
        out.nextTitle = bestNext.title
        out.nextStart = formatClock(bestNext.startSec)
        out.nextEnd = formatClock(bestNext.stopSec)
    end if
    return out
end function

function channelIdCandidates(matchId as string) as object
    out = []
    id = cleanStr(matchId, "")
    if id = "" then return out
    out.Push(id)
    atPos = Instr(1, id, "@")
    if atPos > 0 then
        base = Left(id, atPos - 1)
        if base <> "" then out.Push(base)
    end if
    'Also try without country suffix? no, too risky.
    return out
end function

function regexEscape(value as string) as string
    s = cleanStr(value, "")
    if s = "" then return ""
    'Channel ids are usually [A-Za-z0-9._@-]; escape only what matters.
    bs = Chr(92)
    s = s.Replace(bs, bs + bs)
    s = s.Replace(".", bs + ".")
    s = s.Replace("+", bs + "+")
    s = s.Replace("-", bs + "-")
    return s
end function

function toIntSafe(value as dynamic) as integer
    if value = invalid then return 0
    if GetInterface(value, "ifInt") <> invalid then return value
    if GetInterface(value, "ifLongInt") <> invalid then return Int(value)
    if GetInterface(value, "ifFloat") <> invalid then return Int(value)
    if GetInterface(value, "ifDouble") <> invalid then return Int(value)
    if GetInterface(value, "ifString") <> invalid then
        sv = cleanStr(value, "")
        if sv = "" then return 0
        return Int(Val(sv))
    end if
    return 0
end function

function decodeXmlEntities(s as string) as string
    if s = invalid then return ""
    r = s
    r = r.Replace("&amp;", "&")
    r = r.Replace("&lt;", "<")
    r = r.Replace("&gt;", ">")
    r = r.Replace("&quot;", Chr(34))
    r = r.Replace("&apos;", "'")
    return r
end function

function parseXmltvTime(value as dynamic) as integer
    s = cleanStr(value, "")
    if s = "" then return 0
    'Formats: YYYYMMDDHHmmss +ZZZZ or YYYYMMDDHHmmss ZZZZ or YYYYMMDDHHmmss
    re = CreateObject("roRegex", "^(\d{4})(\d{2})(\d{2})(\d{2})(\d{2})(\d{2})\s*([+\-]\d{4})?", "")
    m = re.Match(s)
    if m.Count() < 7 then return 0

    year = Val(m[1])
    month = Val(m[2])
    day = Val(m[3])
    hour = Val(m[4])
    minute = Val(m[5])
    second = Val(m[6])

    base = dateToUnix(year, month, day, hour, minute, second)
    if base = 0 then return 0

    offsetSec = 0
    if m.Count() > 7 and cleanStr(m[7], "") <> "" then
        tz = m[7]
        sign = 1
        if Left(tz, 1) = "-" then sign = -1
        tzNum = Mid(tz, 2)
        if Len(tzNum) = 4 then
            tHours = Val(Left(tzNum, 2))
            tMins = Val(Right(tzNum, 2))
            offsetSec = sign * ((tHours * 3600) + (tMins * 60))
        end if
    end if

    'Convert local-with-offset to UTC epoch.
    return base - offsetSec
end function

function dateToUnix(year as integer, month as integer, day as integer, hour as integer, minute as integer, second as integer) as integer
    'Days since 1970-01-01 (UTC) using civil date algorithm.
    if month < 1 or month > 12 then return 0
    if day < 1 or day > 31 then return 0

    a = Int((14 - month) / 12)
    y = year + 4800 - a
    m = month + (12 * a) - 3
    julian = day + Int(((153 * m) + 2) / 5) + (365 * y) + Int(y / 4) - Int(y / 100) + Int(y / 400) - 32045
    days = julian - 2440588
    return (days * 86400) + (hour * 3600) + (minute * 60) + second
end function

function nowUnix() as integer
    dt = CreateObject("roDateTime")
    dt.Mark() ' ensure initialized
    return dt.AsSeconds()
end function

function formatClock(unixSec as integer) as string
    if unixSec <= 0 then return ""
    dt = CreateObject("roDateTime")
    dt.FromSeconds(unixSec)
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
    return str(hh).Trim() + ":" + zeroPad(m) + " " + ampm
end function

function zeroPad(value as integer) as string
    if value < 10 then return "0" + str(value).Trim()
    return str(value).Trim()
end function

function cleanStr(value as dynamic, fallback as string) as string
    if value = invalid then return fallback
    if GetInterface(value, "ifString") = invalid then return fallback
    s = value.Trim()
    if s = "" then return fallback
    return s
end function

function isValidHttpUrl(url as dynamic) as boolean
    if url = invalid then return false
    if GetInterface(url, "ifString") = invalid then return false
    s = LCase(url.Trim())
    return Left(s, 7) = "http://" or Left(s, 8) = "https://"
end function
