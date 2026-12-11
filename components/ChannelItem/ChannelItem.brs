sub init()
    m.bg = m.top.FindNode("bg")
    m.logo = m.top.FindNode("logo")
    m.name = m.top.FindNode("name")
    m.prevContent = invalid
    m.LOGO_FALLBACK = "pkg:/images/Image-not-found.png"
    m.LOGO_SIZE = 100
    m.NORMAL_COLOR = "0xFFFFFFFF"
    m.OFFLINE_COLOR = "0x9E9D9DFF"

    onSizeChanged()
    onContentChanged()
    updateFocus()
end sub

' **********************************************

sub onSizeChanged()
    if m.bg = invalid then return

    w = m.top.width
    h = m.top.height
    if w <= 0 then w = 560
    if h <= 0 then h = 100

    m.bg.width = w
    m.bg.height = h

    'Uniform 100x100 logo. Use the full row height so a 100 px row shows a
    '100 px logo with no leftover vertical space.
    size = m.LOGO_SIZE
    if size > h then size = h
    if size > w - 16 then size = w - 16
    if size < 24 then size = 24

    m.logo.width = size
    m.logo.height = size
    m.logo.translation = [8, (h - size) / 2]

    if m.name <> invalid
        'Keep the channel name beside the logo and as wide as possible.
        m.name.width = w - size - 28
        m.name.height = h
        m.name.translation = [8 + size + 12, 0]
    end if
end sub

' **********************************************

sub onContentChanged()
    if m.name = invalid then return

    'Stop observing the previous channel (the item component is recycled)
    if m.prevContent <> invalid
        m.prevContent.unobserveFieldScoped("title")
        if m.prevContent.hasField("favorite") then
            m.prevContent.unobserveFieldScoped("favorite")
        end if
    end if

    content = m.top.itemContent
    m.prevContent = content

    if content = invalid
        m.name.text = ""
        m.name.color = m.NORMAL_COLOR
        if m.logo <> invalid then m.logo.uri = m.LOGO_FALLBACK
        return
    end if

    'Re-render automatically when markOffline/clearOffline changes the title
    'or when the favorite flag is toggled.
    content.observeFieldScoped("title", "onTitleChanged")
    if content.hasField("favorite") then
        content.observeFieldScoped("favorite", "onTitleChanged")
    end if
    updateContent()
end sub

sub onTitleChanged()
    content = m.top.itemContent
    if content = invalid then return
    m.name.text = displayTitle(content)
    applyNameColor()
end sub

sub updateContent()
    content = m.top.itemContent
    if content = invalid then return

    m.name.text = displayTitle(content)
    applyNameColor()

    'Uniform logo; fall back to the bundled placeholder.
    logo = invalid
    if content.hasField("HDListItemIconUrl") and content.HDListItemIconUrl <> invalid and content.HDListItemIconUrl <> ""
        logo = content.HDListItemIconUrl
    else if content.hasField("hdPosterUrl") and content.hdPosterUrl <> invalid and content.hdPosterUrl <> ""
        logo = content.hdPosterUrl
    end if
    if logo = invalid or logo = "" then logo = m.LOGO_FALLBACK
    m.logo.uri = logo
end sub

' **********************************************

function displayTitle(content as object) as string
    if content = invalid then return ""
    title = content.title
    if title = invalid then title = ""
    if content.hasField("favorite") then
        if content.favorite = true then return "★ " + title
    end if
    return title
end function

' **********************************************

sub applyNameColor()
    if m.name = invalid then return

    if isOfflineContent(m.top.itemContent)
        m.name.color = m.OFFLINE_COLOR
    else
        m.name.color = m.NORMAL_COLOR
    end if
end sub

function isOfflineContent(content as object) as boolean
    if content = invalid then return false

    if content.hasField("offline")
        if content.offline = true then return true
    end if

    'Fallback: markOffline also appends [OFFLINE] to the title.
    title = content.title
    if title <> invalid and Instr(1, title, "[OFFLINE]") > 0 then return true

    return false
end function

' **********************************************

sub onFocusChanged()
    updateFocus()
end sub

sub updateFocus()
    if m.bg = invalid then return

    focused = false
    if m.top.listHasFocus
        if m.top.itemHasFocus then focused = true
        if m.top.focusPercent > 0.5 then focused = true
    end if

    if focused
        m.bg.color = "0x1F6FEBFF"
    else
        m.bg.color = "0x00000000"
    end if

    'White for available channels, gray for channels marked offline.
    'Focus must not override the offline color.
    applyNameColor()
end sub
