' Persistent channel collections and ContentNode filtering.
' These helpers are pure (they only read/write the registry section named
' "profile") and are included by MainScene.

function loadUrlList(key as string) as object
    urls = []
    reg = CreateObject("roRegistrySection", "profile")
    if reg.Exists(key) then
        text = reg.Read(key)
        if text <> invalid and text <> "" then
            reLines = CreateObject("roRegex", "[\r\n]+", "")
            for each line in reLines.Split(text)
                url = line.Trim()
                if url <> "" then urls.Push(url)
            end for
        end if
    end if
    return urls
end function

sub saveUrlList(key as string, urls as object)
    text = ""
    if urls <> invalid then
        for i = 0 to urls.Count() - 1
            if i > 0 then text = text + Chr(10)
            text = text + urls[i]
        end for
    end if
    reg = CreateObject("roRegistrySection", "profile")
    reg.Write(key, text)
    reg.Flush()
end sub

function urlSet(urls as object) as object
    result = {}
    if urls <> invalid then
        for each url in urls
            if url <> invalid then result[url] = true
        end for
    end if
    return result
end function

function isInUrlList(urls as object, url as string) as boolean
    if urls = invalid or url = "" then return false
    for each existing in urls
        if existing = url then return true
    end for
    return false
end function

function addUrlToList(urls as object, url as string, maxItems as integer) as object
    result = []
    if url = "" then return result
    result.Push(url)
    if urls <> invalid then
        for each existing in urls
            if existing <> url and result.Count() < maxItems then result.Push(existing)
        end for
    end if
    return result
end function

function removeUrlFromList(urls as object, url as string) as object
    result = []
    if urls <> invalid then
        for each existing in urls
            if existing <> url then result.Push(existing)
        end for
    end if
    return result
end function

function createSectionNode(title as string) as object
    section = CreateObject("roSGNode", "ContentNode")
    ensureNodeField(section, "isSection", "boolean")
    section.isSection = true
    section.contenttype = "SECTION"
    section.title = cleanStr(title, "Channels")
    return section
end function

function contentMatchesFilter(item as object, sectionTitle as string, query as string, favoriteSet as object) as boolean
    if item = invalid then return false

    if query <> "" then
        title = LCase(cleanStr(item.title, ""))
        section = LCase(cleanStr(sectionTitle, ""))
        if Instr(1, title, query) = 0 and Instr(1, section, query) = 0 then return false
    end if

    if favoriteSet <> invalid then
        url = cleanStr(item.url, "")
        if not favoriteSet.DoesExist(url) then return false
    end if

    return true
end function

function filterContentByQuery(root as object, query as string, favoriteSet as object) as object
    result = CreateObject("roSGNode", "ContentNode")
    if root = invalid then return result

    q = LCase(cleanStr(query, ""))

    if hasSectionChildren(root) then
        for s = 0 to root.GetChildCount() - 1
            section = root.GetChild(s)
            newSection = invalid
            for i = 0 to section.GetChildCount() - 1
                item = section.GetChild(i)
                if contentMatchesFilter(item, section.title, q, favoriteSet) then
                    if newSection = invalid then newSection = createSectionNode(section.title)
                    newSection.AppendChild(item.clone(true))
                end if
            end for
            if newSection <> invalid then result.AppendChild(newSection)
        end for
    else
        for i = 0 to root.GetChildCount() - 1
            item = root.GetChild(i)
            if contentMatchesFilter(item, "", q, favoriteSet) then
                result.AppendChild(item.clone(true))
            end if
        end for
    end if

    return result
end function

function buildContentFromUrlList(root as object, urls as object, sectionTitle as string) as object
    result = CreateObject("roSGNode", "ContentNode")
    if root = invalid or urls = invalid then return result

    grouped = hasSectionChildren(root)
    newSection = invalid
    for each url in urls
        item = findContentByUrl(root, url)
        if item <> invalid then
            if grouped then
                if newSection = invalid then newSection = createSectionNode(sectionTitle)
                newSection.AppendChild(item.clone(true))
            else
                result.AppendChild(item.clone(true))
            end if
        end if
    end for

    if newSection <> invalid then result.AppendChild(newSection)
    return result
end function

sub applyFavoriteFlags(root as object, favoriteSet as object)
    if root = invalid or favoriteSet = invalid then return

    if hasSectionChildren(root) then
        for s = 0 to root.GetChildCount() - 1
            section = root.GetChild(s)
            for i = 0 to section.GetChildCount() - 1
                item = section.GetChild(i)
                ensureNodeField(item, "favorite", "boolean")
                item.favorite = favoriteSet.DoesExist(cleanStr(item.url, ""))
            end for
        end for
    else
        for i = 0 to root.GetChildCount() - 1
            item = root.GetChild(i)
            ensureNodeField(item, "favorite", "boolean")
            item.favorite = favoriteSet.DoesExist(cleanStr(item.url, ""))
        end for
    end if
end sub
