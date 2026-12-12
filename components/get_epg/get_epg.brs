' **************************************************************
' get_epg.brs
'
' Busca "ahora" y "a continuación" para UN canal en una guía XMLTV.
'
' Estrategia de caché (la guía pesa varios MB, antes se descargaba
' completa en CADA cambio de canal):
'   1. Archivo XMLTV en tmp:/ por URL (nombre: epg_<md5>_<epoch>.xml),
'      con TTL de 2 h. Se descarga a disco, no a memoria, y el tamaño se
'      valida ANTES de leerlo.
'   2. Horario ya extraído por canal, en memoria (m.epgCache.sched).
'      Volver a un canal, refrescar al terminar un programa o el refresco
'      de 30 min no vuelven a tocar la red ni el XML.
'   3. Backoff de 10 min para fuentes que fallan, para no repetir
'      timeouts de 20 s en cada canal.
'
' La interfaz del Task (get_epg.xml) NO cambia.
' **************************************************************

sub init()
    m.top.functionName = "getEpg"
end sub

' ---- Parámetros ajustables -----------------------------------

function epgCacheTtlSec() as integer
    return 7200
end function

function epgFailureBackoffSec() as integer
    return 600
end function

function epgMaxFileBytes() as integer
    return 12 * 1024 * 1024
end function

function epgDownloadTimeoutMs() as integer
    return 20000
end function

function epgMaxCachedFiles() as integer
    return 3
end function

function epgWindowAheadSec() as integer
    return 172800
end function

' ---- Punto de entrada ----------------------------------------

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
    playlistEpgUrl = cleanStr(m.top.epgUrl, "")

    if channelId = "" and channelName = "" then
        publishResult(generation, channelId, channelName, "no-channel")
        return
    end if

    initCache()
    nowSec = nowUnix()

    schedule = invalid
    if nowSec > 0 then
        m.top.status = "Loading EPG..."
        schedule = findSchedule(channelId, channelName, playlistEpgUrl, nowSec)
    end if

    if schedule = invalid then
        m.top.error = "EPG not available"
        publishResult(generation, channelId, channelName, "no-epg")
        return
    end if

    info = pickNowNext(schedule, nowSec)

    m.top.nowTitle = info.nowTitle
    m.top.nowStart = info.nowStart
    m.top.nowEnd = info.nowEnd
    m.top.nowStartSec = info.nowStartSec
    m.top.nowEndSec = info.nowEndSec
    m.top.nextTitle = info.nextTitle
    m.top.nextStart = info.nextStart
    m.top.nextEnd = info.nextEnd

    status = "no-epg"
    if info.nowTitle <> "" or info.nextTitle <> "" then status = "ok"
    if status = "no-epg" then m.top.error = "EPG not available"
    publishResult(generation, channelId, channelName, status)
end sub

' resultGeneration se asigna al final: MainScene lo observa y lee el resto
' de los campos cuando cambia.
sub publishResult(generation as integer, channelId as string, channelName as string, status as string)
    m.top.status = status
    m.top.resultChannelId = channelId
    m.top.resultChannelName = channelName
    m.top.resultGeneration = generation
end sub

' ---- Estado en memoria ---------------------------------------

sub initCache()
    'Si el Task conserva "m" entre ejecuciones, la caché sobrevive entre
    'canales; si no, simplemente se reconstruye y queda la caché en disco.
    if m.epgCache = invalid then
        m.epgCache = { sched: {}, schedCount: 0, failed: {}, re: invalid }
    end if
end sub

function getRegexes() as object
    if m.epgCache.re = invalid then
        q = Chr(34)
        m.epgCache.re = {
            startRe: CreateObject("roRegex", "\bstart\s*=\s*" + q + "([^" + q + "]*)" + q, "")
            stopRe: CreateObject("roRegex", "\bstop\s*=\s*" + q + "([^" + q + "]*)" + q, "")
            titleRe: CreateObject("roRegex", "(?is)<title[^>]*>(.*?)</title>", "")
            tagRe: CreateObject("roRegex", "(?s)<[^>]+>", "")
            timeRe: CreateObject("roRegex", "^(\d{4})(\d{2})(\d{2})(\d{2})(\d{2})(\d{2})\s*([+\-]\d{4})?", "")
        }
    end if
    return m.epgCache.re
end function

' ---- Búsqueda del horario ------------------------------------

' Prueba las fuentes en orden (EPG de la playlist, luego guía por país) y
' devuelve el primer horario NO vacío. Antes, si la guía de la playlist
' descargaba bien pero no traía el canal, nunca se probaba la de respaldo.
function findSchedule(channelId as string, channelName as string, playlistEpgUrl as string, nowSec as integer) as object
    candidates = channelIdCandidates(channelId, channelName)
    if candidates.Count() = 0 then return invalid

    sources = buildSources(channelId, playlistEpgUrl)
    channelKey = LCase(channelId + "|" + channelName)

    for each url in sources
        items = scheduleFromSource(url, channelKey, candidates, nowSec)
        if items <> invalid and items.Count() > 0 then return items
    end for
    return invalid
end function

function buildSources(channelId as string, playlistEpgUrl as string) as object
    sources = []
    seen = {}
    if playlistEpgUrl <> "" and not shouldSkipPlaylistEpg(playlistEpgUrl, channelId) then
        addSource(sources, seen, playlistEpgUrl)
    end if
    if channelId <> "" then
        addSource(sources, seen, countryEpgFallbackUrl(channelId))
    end if
    return sources
end function

sub addSource(sources as object, seen as object, url as string)
    u = cleanStr(url, "")
    if u = "" then return
    'No se puede descomprimir .gz aquí: se usa la variante sin comprimir.
    'Ya no se prueba "url + .gz": se descargaba entero y se descartaba.
    if isGzipUrl(u) then u = Left(u, Len(u) - 3)
    if not isValidHttpUrl(u) then return
    key = LCase(u)
    if seen.DoesExist(key) then return
    seen[key] = true
    sources.Push(u)
end sub

function channelIdCandidates(channelId as string, channelName as string) as object
    out = []
    seen = {}
    addCandidate(out, seen, channelId)
    atPos = Instr(1, channelId, "@")
    if atPos > 1 then addCandidate(out, seen, Left(channelId, atPos - 1))
    'Algunas guías usan el nombre del canal como id.
    addCandidate(out, seen, channelName)
    return out
end function

sub addCandidate(out as object, seen as object, value as string)
    v = cleanStr(value, "")
    if v = "" then return
    key = LCase(v)
    if seen.DoesExist(key) then return
    seen[key] = true
    out.Push(v)
end sub

function scheduleFromSource(url as string, channelKey as string, candidates as object, nowSec as integer) as object
    cacheKey = LCase(url) + "|" + channelKey

    entry = m.epgCache.sched[cacheKey]
    if entry <> invalid then
        if nowSec < entry.expires then
            if entry.items.Count() = 0 or entry.lastStop > nowSec then return entry.items
        end if
    end if

    path = ensureLocalCopy(url, nowSec)
    if path = "" then return invalid

    xmlText = ReadAsciiFile(path)
    if xmlText = invalid or xmlText = "" then return invalid

    items = extractSchedule(xmlText, candidates, nowSec)
    xmlText = invalid 'liberar el XML cuanto antes

    storeSchedule(cacheKey, items, nowSec)
    return items
end function

sub storeSchedule(cacheKey as string, items as object, nowSec as integer)
    'Tope simple para que la caché no crezca sin límite en sesiones largas.
    if m.epgCache.schedCount >= 60 then
        m.epgCache.sched = {}
        m.epgCache.schedCount = 0
    end if

    lastStop = 0
    for each it in items
        if it.e > lastStop then lastStop = it.e
    end for

    ttl = epgCacheTtlSec()
    'Un canal sin datos se reintenta antes (30 min) que uno con datos.
    if items.Count() = 0 then ttl = 1800

    m.epgCache.sched[cacheKey] = { items: items, lastStop: lastStop, expires: nowSec + ttl }
    m.epgCache.schedCount = m.epgCache.schedCount + 1
end sub

' ---- Caché de archivos XMLTV en tmp:/ ------------------------

' Devuelve la ruta local de la guía (fresca, o vieja si la red falla) o "".
function ensureLocalCopy(url as string, nowSec as integer) as string
    fs = CreateObject("roFileSystem")
    hash = urlHash(url)
    cached = findCachedFile(fs, hash)

    stalePath = ""
    if cached <> invalid and cachedFileUsable(fs, cached.path) then
        stalePath = cached.path
        if nowSec - cached.fetchedAt < epgCacheTtlSec() then return cached.path
    end if

    urlKey = LCase(url)
    failedUntil = m.epgCache.failed[urlKey]
    if failedUntil <> invalid and nowSec < failedUntil then return stalePath

    m.top.status = "Downloading EPG..."
    path = downloadToCache(fs, url, hash, nowSec)
    if path <> "" then
        if m.epgCache.failed.DoesExist(urlKey) then m.epgCache.failed.Delete(urlKey)
        return path
    end if

    m.epgCache.failed[urlKey] = nowSec + epgFailureBackoffSec()
    return stalePath
end function

function downloadToCache(fs as object, url as string, hash as string, nowSec as integer) as string
    partPath = "tmp:/epg_" + hash + ".part"
    finalPath = "tmp:/epg_" + hash + "_" + nowSec.ToStr() + ".xml"
    if fs.Exists(partPath) then fs.Delete(partPath)

    req = CreateObject("roUrlTransfer")
    req.SetUrl(url)
    req.EnableEncodings(true)
    if Left(LCase(url), 8) = "https://" then
        req.SetCertificatesFile("common:/certs/ca-bundle.crt")
        req.EnablePeerVerification(true)
        req.EnableHostVerification(true)
    end if

    port = CreateObject("roMessagePort")
    req.SetMessagePort(port)

    'A disco: el cuerpo nunca pasa por la memoria del Task.
    if not req.AsyncGetToFile(partPath) then return ""

    msg = wait(epgDownloadTimeoutMs(), port)
    if type(msg) <> "roUrlEvent" then
        req.AsyncCancel()
        if fs.Exists(partPath) then fs.Delete(partPath)
        return ""
    end if

    code = msg.GetResponseCode()
    if code < 200 or code >= 300 then
        if fs.Exists(partPath) then fs.Delete(partPath)
        return ""
    end if

    'El límite se aplica ANTES de leer el archivo a memoria.
    if not cachedFileUsable(fs, partPath) or not looksLikeXmlFile(partPath) then
        if fs.Exists(partPath) then fs.Delete(partPath)
        return ""
    end if

    removeOldCopies(fs, hash)
    if not fs.Rename(partPath, finalPath) then
        if fs.Exists(partPath) then fs.Delete(partPath)
        return ""
    end if

    enforceCacheLimit(fs)
    return finalPath
end function

function cachedFileUsable(fs as object, path as string) as boolean
    stat = fs.Stat(path)
    if stat = invalid then return false
    if stat.size = invalid then return false
    if stat.size < 64 then return false
    if stat.size > epgMaxFileBytes() then return false
    return true
end function

'Valida la cabecera sin cargar el archivo (descarta HTML de error o binarios).
function looksLikeXmlFile(path as string) as boolean
    ba = CreateObject("roByteArray")
    if not ba.ReadFile(path, 0, 512) then return false
    head = LCase(ba.ToAsciiString())
    return Instr(1, head, "<tv") > 0 or Instr(1, head, "<?xml") > 0
end function

function findCachedFile(fs as object, hash as string) as object
    best = invalid
    prefix = "epg_" + hash + "_"
    files = fs.GetDirectoryListing("tmp:/")
    if files = invalid then return invalid
    for each name in files
        if Left(name, Len(prefix)) = prefix and Right(name, 4) = ".xml" then
            stamp = Mid(name, Len(prefix) + 1, Len(name) - Len(prefix) - 4).ToInt()
            if best = invalid or stamp > best.fetchedAt then
                best = { path: "tmp:/" + name, fetchedAt: stamp }
            end if
        end if
    end for
    return best
end function

sub removeOldCopies(fs as object, hash as string)
    prefix = "epg_" + hash + "_"
    files = fs.GetDirectoryListing("tmp:/")
    if files = invalid then return
    for each name in files
        if Left(name, Len(prefix)) = prefix and Right(name, 4) = ".xml" then fs.Delete("tmp:/" + name)
    end for
end sub

'Conserva solo las guías más recientes para no llenar tmp:/.
sub enforceCacheLimit(fs as object)
    files = fs.GetDirectoryListing("tmp:/")
    if files = invalid then return

    entries = []
    for each name in files
        if Left(name, 4) = "epg_" and Right(name, 4) = ".xml" then
            underscore = 0
            for i = Len(name) to 1 step -1
                if Mid(name, i, 1) = "_" then
                    underscore = i
                    exit for
                end if
            end for
            stamp = 0
            if underscore > 0 then stamp = Mid(name, underscore + 1, Len(name) - underscore - 4).ToInt()
            entries.Push({ name: name, stamp: stamp })
        end if
    end for

    while entries.Count() > epgMaxCachedFiles()
        oldest = 0
        for i = 1 to entries.Count() - 1
            if entries[i].stamp < entries[oldest].stamp then oldest = i
        end for
        fs.Delete("tmp:/" + entries[oldest].name)
        entries.Delete(oldest)
    end while
end sub

function urlHash(url as string) as string
    ba = CreateObject("roByteArray")
    ba.FromAsciiString(LCase(url))
    digest = CreateObject("roEVPDigest")
    digest.Setup("md5")
    return digest.Process(ba)
end function

' ---- Extracción (una sola pasada por el XML) -----------------

' Devuelve [{ s: inicio, e: fin, t: título }] con los programas del canal
' entre "hace 10 min" y 48 h hacia adelante.
function extractSchedule(xmlText as string, candidates as object, nowSec as integer) as object
    items = []
    prog = buildProgrammeRegex(candidates)
    if prog = invalid then return items

    matches = prog.MatchAll(xmlText)
    if matches = invalid then return items

    re = getRegexes()
    minStop = nowSec - 600
    maxStart = nowSec + epgWindowAheadSec()

    for each pm in matches
        if pm.Count() >= 3 then
            startM = re.startRe.Match(pm[1])
            stopM = re.stopRe.Match(pm[1])
            if startM.Count() > 1 and stopM.Count() > 1 then
                startSec = parseXmltvTime(startM[1])
                stopSec = parseXmltvTime(stopM[1])
                if startSec > 0 and stopSec > startSec and stopSec > minStop and startSec < maxStart then
                    items.Push({ s: startSec, e: stopSec, t: extractTitle(pm[2], re) })
                end if
            end if
        end if
        if items.Count() >= 300 then exit for
    end for

    return items
end function

' Un solo regex con todos los ids posibles. Acepta sufijo de feed
' (Canal.mx vs Canal.mx@SD) en cualquier dirección.
function buildProgrammeRegex(candidates as object) as object
    if candidates.Count() = 0 then return invalid
    q = Chr(34)
    alt = ""
    for each c in candidates
        if alt <> "" then alt = alt + "|"
        alt = alt + regexEscape(c)
    end for
    pattern = "(?is)<programme\b([^>]*\bchannel=" + q + "(?:" + alt + ")(?:@[^" + q + "]*)?" + q + "[^>]*)>(.*?)</programme>"
    return CreateObject("roRegex", pattern, "")
end function

function extractTitle(body as string, re as object) as string
    tm = re.titleRe.Match(body)
    if tm.Count() < 2 then return ""
    return cleanTitle(tm[1], re)
end function

' Antes, un título dentro de <![CDATA[...]]> desaparecía porque el regex
' que quita etiquetas se llevaba el bloque CDATA completo.
function cleanTitle(raw as string, re as object) as string
    s = raw.Replace("<![CDATA[", "")
    s = s.Replace("]]>", "")
    s = re.tagRe.ReplaceAll(s, "")
    return decodeXmlEntities(s).Trim()
end function

function pickNowNext(items as object, nowSec as integer) as object
    out = { nowTitle: "", nowStart: "", nowEnd: "", nowStartSec: 0, nowEndSec: 0, nextTitle: "", nextStart: "", nextEnd: "" }

    bestNow = invalid
    for each it in items
        if it.s <= nowSec and it.e > nowSec then
            if bestNow = invalid or it.s >= bestNow.s then bestNow = it
        end if
    end for

    afterSec = nowSec
    if bestNow <> invalid then
        afterSec = bestNow.e
        out.nowTitle = bestNow.t
        out.nowStart = formatClock(bestNow.s)
        out.nowEnd = formatClock(bestNow.e)
        out.nowStartSec = bestNow.s
        out.nowEndSec = bestNow.e
    end if

    bestNext = invalid
    for each it in items
        if it.s >= afterSec and it.s > nowSec then
            if bestNext = invalid or it.s < bestNext.s then bestNext = it
        end if
    end for

    if bestNext <> invalid then
        out.nextTitle = bestNext.t
        out.nextStart = formatClock(bestNext.s)
        out.nextEnd = formatClock(bestNext.e)
    end if

    return out
end function

' ---- Fuentes -------------------------------------------------

function shouldSkipPlaylistEpg(epgUrl as string, channelId as string) as boolean
    u = LCase(cleanStr(epgUrl, ""))
    id = LCase(cleanStr(channelId, ""))
    if u = "" then return true

    'epg.kanya.io/us/guide.xml es una guía enorme solo de EE.UU. (39 MB) y no
    'contiene ids MX/LatAm de las playlists de iptv-org.
    if Instr(1, u, "epg.kanya.io/us/guide.xml") > 0 then
        cc = channelCountryCode(id)
        if cc <> "" and cc <> "us" then return true
    end if

    return false
end function

function countryEpgFallbackUrl(channelId as string) as string
    cc = channelCountryCode(channelId)
    if cc = "" then return ""

    'iptv-epg.org publica un XMLTV por país con ids estilo iptv-org
    '(p. ej. Azteca7.mx). La guía de EE.UU. se omite por su tamaño.
    if cc = "mx" then return "https://iptv-epg.org/files/epg-mx.xml"
    if cc = "es" then return "https://iptv-epg.org/files/epg-es.xml"
    if cc = "ar" then return "https://iptv-epg.org/files/epg-ar.xml"
    if cc = "co" then return "https://iptv-epg.org/files/epg-co.xml"
    if cc = "cl" then return "https://iptv-epg.org/files/epg-cl.xml"
    if cc = "pe" then return "https://iptv-epg.org/files/epg-pe.xml"
    if cc = "br" then return "https://iptv-epg.org/files/epg-br.xml"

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

' ---- Texto y fechas ------------------------------------------

' Escapa todos los metacaracteres. Antes faltaban ( ) [ ] $ ^ | ? * { },
' y un tvg-id con alguno generaba un regex inválido.
function regexEscape(value as string) as string
    meta = "\.+*?()[]{}|^$"
    out = ""
    for i = 1 to Len(value)
        ch = Mid(value, i, 1)
        if Instr(1, meta, ch) > 0 then out = out + Chr(92)
        out = out + ch
    end for
    return out
end function

' &amp; se decodifica al final: antes iba primero, y "&amp;lt;" acababa
' convertido en "<".
function decodeXmlEntities(value as string) as string
    r = value
    if Instr(1, r, "&") = 0 then return r
    r = r.Replace("&lt;", "<")
    r = r.Replace("&gt;", ">")
    r = r.Replace("&quot;", Chr(34))
    r = r.Replace("&apos;", "'")
    r = decodeNumericEntities(r)
    r = r.Replace("&amp;", "&")
    return r
end function

function decodeNumericEntities(value as string) as string
    if Instr(1, value, "&#") = 0 then return value
    re = CreateObject("roRegex", "&#(x?[0-9A-Fa-f]{1,5});", "")
    r = value
    for each hit in re.MatchAll(value)
        token = hit[1]
        code = 0
        if Left(LCase(token), 1) = "x" then
            code = Val("&H" + Mid(token, 2))
        else
            code = Int(Val(token))
        end if
        if code > 31 and code < 65536 then r = r.Replace(hit[0], Chr(code))
    end for
    return r
end function

function parseXmltvTime(value as dynamic) as integer
    s = cleanStr(value, "")
    if s = "" then return 0
    'Formatos: YYYYMMDDHHmmss +ZZZZ, YYYYMMDDHHmmss ZZZZ o YYYYMMDDHHmmss
    parts = getRegexes().timeRe.Match(s)
    if parts.Count() < 7 then return 0

    base = dateToUnix(Int(Val(parts[1])), Int(Val(parts[2])), Int(Val(parts[3])), Int(Val(parts[4])), Int(Val(parts[5])), Int(Val(parts[6])))
    if base = 0 then return 0

    offsetSec = 0
    if parts.Count() > 7 and cleanStr(parts[7], "") <> "" then
        tz = parts[7]
        sign = 1
        if Left(tz, 1) = "-" then sign = -1
        tzNum = Mid(tz, 2)
        if Len(tzNum) = 4 then
            tHours = Int(Val(Left(tzNum, 2)))
            tMins = Int(Val(Right(tzNum, 2)))
            offsetSec = sign * ((tHours * 3600) + (tMins * 60))
        end if
    end if

    'Hora local con desfase -> epoch UTC.
    return base - offsetSec
end function

function dateToUnix(year as integer, month as integer, day as integer, hour as integer, minute as integer, second as integer) as integer
    'Días desde 1970-01-01 (UTC), algoritmo de fecha civil.
    if month < 1 or month > 12 then return 0
    if day < 1 or day > 31 then return 0

    a = Int((14 - month) / 12)
    y = year + 4800 - a
    mo = month + (12 * a) - 3
    julian = day + Int(((153 * mo) + 2) / 5) + (365 * y) + Int(y / 4) - Int(y / 100) + Int(y / 400) - 32045
    days = julian - 2440588
    return (days * 86400) + (hour * 3600) + (minute * 60) + second
end function

function nowUnix() as integer
    dt = CreateObject("roDateTime")
    dt.Mark()
    return dt.AsSeconds()
end function

function formatClock(unixSec as integer) as string
    if unixSec <= 0 then return ""
    dt = CreateObject("roDateTime")
    dt.FromSeconds(unixSec)
    dt.ToLocalTime()

    hh = dt.GetHours()
    mins = dt.GetMinutes()
    ampm = "AM"
    if hh >= 12 then ampm = "PM"
    if hh = 0 then
        hh = 12
    else if hh > 12 then
        hh = hh - 12
    end if
    return hh.ToStr() + ":" + zeroPad(mins) + " " + ampm
end function

function zeroPad(value as integer) as string
    if value < 10 then return "0" + value.ToStr()
    return value.ToStr()
end function

' ---- Utilidades (duplicadas en util.brs; ver nota en la respuesta) ----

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
