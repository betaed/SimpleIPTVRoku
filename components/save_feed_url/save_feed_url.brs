sub init()
    m.top.functionName = "saveurl"
end sub

' ****************************************

sub saveurl()
    reg = CreateObject("roRegistrySection",  "profile")

    'Explicit fields win; m.global reads on a task thread are rendezvous/stale.
    feedUrl = m.top.feedUrl
    if feedUrl = invalid or type(feedUrl) <> "String"
        if m.global <> invalid
            feedUrl = m.global.feedurl
        end if
    end if
    if feedUrl = invalid or type(feedUrl) <> "String" then feedUrl = ""
    reg.Write("primaryfeed", feedUrl)

    extraUrl = m.top.feedExtraUrl
    if extraUrl = invalid or type(extraUrl) <> "String"
        if m.global <> invalid
            extraUrl = m.global.extrafeedurl
        end if
    end if
    if extraUrl = invalid or type(extraUrl) <> "String" then extraUrl = ""
    reg.Write("extrafeed", extraUrl)

    mode = m.top.feedMode
    if mode = invalid
        if m.global <> invalid then mode = m.global.feedmode
    else if type(mode) <> "String"
        if m.global <> invalid then mode = m.global.feedmode
    else if mode.Trim() = ""
        if m.global <> invalid then mode = m.global.feedmode
    end if
    if mode = invalid then mode = "main"
    if type(mode) <> "String" then mode = "main"
    if mode.Trim() = "" then mode = "main"
    mode = mode.Trim()
    if mode <> "movies" and mode <> "both" then mode = "main"
    reg.Write("feedmode", mode)

    reg.Flush()
End sub
