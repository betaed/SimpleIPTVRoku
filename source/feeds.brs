' Named playlist presets.
'
' The list lives in feeds.json at the package root so URLs are defined once
' and then referenced by name from the app:
'
'   [
'     { "id": "mexico", "name": "Mexico", "url": "https://.../mx.m3u", "mode": "main" },
'     { "id": "movies", "name": "Movies", "url": "https://.../movies.m3u", "mode": "movies" }
'   ]
'
' "mode" is optional and normalized to:
'   "main"   -> loads the URL as the main playlist (default)
'   "movies" -> loads the URL as the movies/extra playlist
'   "both"   -> loads the URL as main and keeps the extra playlist

function defaultFeedUrl(name as string) as string
    'Last-resort URLs, used only when feeds.json is missing/invalid or when a
    'named entry has been removed. Keep the real list in feeds.json.
    key = LCase(cleanStr(name, ""))
    if key = "mexico" then return "https://iptv-org.github.io/iptv/countries/mx.m3u"
    if key = "movies" then return "https://iptv-org.github.io/iptv/categories/movies.m3u"
    return ""
end function

function getFeedPresets() as object
    'Cache the parsed list. It is read from the package, so it only changes
    'when the app is reinstalled (which restarts the app).
    if m.feedPresetCache <> invalid then return m.feedPresetCache

    defaults = [
        { id: "mexico", name: "Mexico", url: defaultFeedUrl("Mexico"), mode: "main" },
        { id: "movies", name: "Movies", url: defaultFeedUrl("Movies"), mode: "movies" }
    ]

    text = ReadAsciiFile("pkg:/feeds.json")
    if text = invalid or text = "" then
        m.feedPresetCache = defaults
        return defaults
    end if

    data = ParseJson(text)
    if data = invalid or type(data) <> "roArray" then
        m.feedPresetCache = defaults
        return defaults
    end if

    presets = []
    for each entry in data
        if type(entry) = "roAssociativeArray" then
            if entry.DoesExist("name") and entry.DoesExist("url") then
                name = entry["name"]
                url = entry["url"]
                if type(name) = "String" and type(url) = "String" then
                    name = name.Trim()
                    url = url.Trim()
                    if name <> "" and url <> "" then
                        id = ""
                        if entry.DoesExist("id") then
                            id = entry["id"]
                            if type(id) = "String" then
                                id = id.Trim()
                            else
                                id = ""
                            end if
                        end if
                        if id = "" then id = LCase(name)

                        mode = "main"
                        if entry.DoesExist("mode") then
                            mode = normalizeFeedMode(entry["mode"])
                        end if

                        presets.Push({ id: id, name: name, url: url, mode: mode })
                    end if
                end if
            end if
        end if
    end for

    if presets.Count() = 0 then presets = defaults
    m.feedPresetCache = presets
    return presets
end function

function getFeedPreset(name as string) as object
    wanted = LCase(cleanStr(name, ""))
    if wanted = "" then return invalid

    for each preset in getFeedPresets()
        presetId = LCase(cleanStr(preset.id, ""))
        presetName = LCase(cleanStr(preset.name, ""))
        if presetId = wanted or presetName = wanted then return preset
    end for
    return invalid
end function

function getFeedPresetUrl(name as string, fallback as string) as string
    preset = getFeedPreset(name)
    if preset = invalid then
        if fallback <> "" then return fallback
        return defaultFeedUrl(name)
    end if

    url = preset.url
    if type(url) <> "String" or url.Trim() = "" then
        if fallback <> "" then return fallback
        return defaultFeedUrl(name)
    end if
    return url.Trim()
end function
