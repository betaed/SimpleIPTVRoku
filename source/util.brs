' Shared helpers used by the main thread, MainScene and Task components.
' Keep this file free of component state (no m.* reads) so it can be included
' from any SceneGraph component.

function cleanStr(v as dynamic, fallback as string) as string
    if v <> invalid then
        if GetInterface(v, "ifString") <> invalid then
            s = v.Trim()
            if s <> "" then return s
        end if
    end if
    return fallback
end function

function isHttpUrl(url as dynamic) as boolean
    if url = invalid then return false
    if GetInterface(url, "ifString") = invalid then return false
    u = LCase(url.Trim())
    if Left(u, 7) = "http://" then return true
    if Left(u, 8) = "https://" then return true
    return false
end function

function isValidFeedUrl(url as dynamic) as boolean
    'Playlist URLs are user supplied. Accept only http(s) and reject values
    'that could be used for header injection or absurdly long requests.
    if not isHttpUrl(url) then return false
    u = url.Trim()
    if Len(u) > 2048 then return false
    if Instr(1, u, Chr(10)) > 0 then return false
    if Instr(1, u, Chr(13)) > 0 then return false
    if Instr(1, u, Chr(9)) > 0 then return false
    return true
end function

function normalizeFeedMode(mode as dynamic) as string
    if mode = invalid then return "main"
    if GetInterface(mode, "ifString") = invalid then return "main"
    value = LCase(mode.Trim())
    if value = "movies" then return "movies"
    if value = "both" then return "both"
    return "main"
end function

function streamFormatForUrl(url as dynamic) as string
    'Roku auto-detects the format when streamFormat is empty. Only set a
    'format when the URL makes it unambiguous; never pass a comma-separated
    'list of formats (that is not a valid streamFormat value).
    if url = invalid then return ""
    if GetInterface(url, "ifString") = invalid then return ""
    u = LCase(url)
    if Instr(1, u, ".m3u8") > 0 then return "hls"
    if Instr(1, u, ".mpd") > 0 then return "dash"
    if Instr(1, u, ".ism") > 0 then return "ism"
    if Instr(1, u, ".mp4") > 0 then return "mp4"
    if Instr(1, u, ".m4v") > 0 then return "mp4"
    if Instr(1, u, ".mkv") > 0 then return "mkv"
    if Instr(1, u, ".mp3") > 0 then return "mp3"
    return ""
end function

sub ensureNodeField(node as object, fieldName as string, fieldType as string)
    if node = invalid then return
    if node.hasField(fieldName) then return
    node.addField(fieldName, fieldType, false)
end sub

function isSectionNode(node as object) as boolean
    if node = invalid then return false
    if node.hasField("isSection") then
        if node.isSection = true then return true
    end if
    return false
end function

function hasSectionChildren(root as object) as boolean
    if root = invalid then return false
    if root.GetChildCount() = 0 then return false
    if isSectionNode(root.GetChild(0)) then return true

    'Backward compatibility: content produced by older builds did not mark
    'sections with an isSection field.
    first = root.GetChild(0)
    return first.GetChildCount() > 0
end function

function countContent(root as object) as integer
    if root = invalid then return 0
    total = 0
    if hasSectionChildren(root) then
        for s = 0 to root.GetChildCount() - 1
            total = total + root.GetChild(s).GetChildCount()
        end for
    else
        total = root.GetChildCount()
    end if
    return total
end function

function getSectionTitle(root as object, index as integer) as string
    if not hasSectionChildren(root) then return ""
    remaining = index
    for s = 0 to root.GetChildCount() - 1
        section = root.GetChild(s)
        count = section.GetChildCount()
        if remaining < count then
            return cleanStr(section.title, "")
        end if
        remaining = remaining - count
    end for
    return ""
end function

function getSectionItem(root as object, index as integer) as object
    if root = invalid then return invalid
    if not hasSectionChildren(root) then
        if index < 0 or index >= root.GetChildCount() then return invalid
        return root.GetChild(index)
    end if

    remaining = index
    for s = 0 to root.GetChildCount() - 1
        section = root.GetChild(s)
        count = section.GetChildCount()
        if remaining < count then return section.GetChild(remaining)
        remaining = remaining - count
    end for
    return invalid
end function

function findContentByUrl(root as object, url as string) as object
    if root = invalid or url = "" then return invalid
    if hasSectionChildren(root) then
        for s = 0 to root.GetChildCount() - 1
            section = root.GetChild(s)
            for i = 0 to section.GetChildCount() - 1
                item = section.GetChild(i)
                if cleanStr(item.url, "") = url then return item
            end for
        end for
    else
        for i = 0 to root.GetChildCount() - 1
            item = root.GetChild(i)
            if cleanStr(item.url, "") = url then return item
        end for
    end if
    return invalid
end function

function cloneContentItem(item as object) as object
    if item = invalid then return invalid
    return item.clone(true)
end function
