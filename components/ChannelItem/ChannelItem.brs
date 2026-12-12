sub init()
    m.bg = m.top.FindNode("bg")
    m.focusBorder = m.top.FindNode("focusBorder")
    m.logo = m.top.FindNode("logo")
    m.name = m.top.FindNode("name")
    m.statusBadge = m.top.FindNode("statusBadge")
    m.prevContent = invalid
    m.LOGO_FALLBACK = "pkg:/images/Image-not-found.png"
    m.LOGO_SIZE = 64
    m.NORMAL_COLOR = "0xFFFFFFFF"
    m.OFFLINE_COLOR = "0x9297A3FF"
    m.SELECTED_BG = "0x103B78FF"
    m.NORMAL_BG = "0x191A21FF"

    onSizeChanged()
    onContentChanged()
    updateFocus()
end sub

sub onSizeChanged()
    if m.bg = invalid then return

    w = m.top.width
    h = m.top.height
    if w <= 0 then w = 1140
    if h <= 0 then h = 90

    m.bg.width = w
    m.bg.height = h
    if m.focusBorder <> invalid then
        m.focusBorder.width = w
        m.focusBorder.height = h
    end if

    size = m.LOGO_SIZE
    if size > h - 16 then size = h - 16
    if size < 24 then size = 24

    if m.logo <> invalid then
        m.logo.width = size
        m.logo.height = size
        m.logo.translation = [14, (h - size) / 2]
    end if

    if m.name <> invalid then
        m.name.width = w - size - 180
        m.name.height = h
        m.name.translation = [14 + size + 18, 0]
    end if

    if m.statusBadge <> invalid then
        m.statusBadge.width = 120
        m.statusBadge.height = h
        m.statusBadge.translation = [w - 140, 0]
    end if
end sub

sub onContentChanged()
    if m.name = invalid then return

    if m.prevContent <> invalid
        m.prevContent.unobserveFieldScoped("title")
        if m.prevContent.hasField("favorite") then
            m.prevContent.unobserveFieldScoped("favorite")
        end if
        if m.prevContent.hasField("offline") then
            m.prevContent.unobserveFieldScoped("offline")
        end if
    end if

    content = m.top.itemContent
    m.prevContent = content

    if content = invalid
        m.name.text = ""
        m.name.color = m.NORMAL_COLOR
        if m.statusBadge <> invalid then m.statusBadge.text = ""
        if m.logo <> invalid then m.logo.uri = m.LOGO_FALLBACK
        return
    end if

    content.observeFieldScoped("title", "onTitleChanged")
    if content.hasField("favorite") then
        content.observeFieldScoped("favorite", "onTitleChanged")
    end if
    if content.hasField("offline") then
        content.observeFieldScoped("offline", "onTitleChanged")
    end if
    updateContent()
end sub

sub onTitleChanged()
    content = m.top.itemContent
    if content = invalid then return
    m.name.text = displayTitle(content)
    applyNameColor()
    updateStatusBadge()
end sub

sub updateContent()
    content = m.top.itemContent
    if content = invalid then return

    m.name.text = displayTitle(content)
    applyNameColor()
    updateStatusBadge()

    logo = invalid
    if content.hasField("HDListItemIconUrl") and content.HDListItemIconUrl <> invalid and content.HDListItemIconUrl <> ""
        logo = content.HDListItemIconUrl
    else if content.hasField("hdPosterUrl") and content.hdPosterUrl <> invalid and content.hdPosterUrl <> ""
        logo = content.hdPosterUrl
    end if
    if logo = invalid or logo = "" then logo = m.LOGO_FALLBACK
    if m.logo <> invalid then m.logo.uri = logo
end sub

function displayTitle(content as object) as string
    if content = invalid then return ""
    title = content.title
    if title = invalid then title = ""
    'Strip [OFFLINE] suffix from visible name; badge shows status.
    title = title.Replace(" [OFFLINE]", "")
    if content.hasField("favorite") then
        if content.favorite = true then return chr(9733) + " " + title
    end if
    return title
end function

sub applyNameColor()
    if m.name = invalid then return
    if isOfflineContent(m.top.itemContent)
        m.name.color = m.OFFLINE_COLOR
    else
        m.name.color = m.NORMAL_COLOR
    end if
end sub

sub updateStatusBadge()
    if m.statusBadge = invalid then return
    if isOfflineContent(m.top.itemContent)
        m.statusBadge.text = "OFFLINE"
        m.statusBadge.color = "0xF04444FF"
    else
        m.statusBadge.text = ""
    end if
end sub

function isOfflineContent(content as object) as boolean
    if content = invalid then return false
    if content.hasField("offline")
        if content.offline = true then return true
    end if
    title = content.title
    if title <> invalid and Instr(1, title, "[OFFLINE]") > 0 then return true
    return false
end function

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
        m.bg.color = m.SELECTED_BG
        if m.focusBorder <> invalid then m.focusBorder.color = "0x1685FFFF"
        if m.name <> invalid then
            m.name.font = "font:MediumBoldSystemFont"
        end if
    else
        m.bg.color = m.NORMAL_BG
        if m.focusBorder <> invalid then m.focusBorder.color = "0x00000000"
        if m.name <> invalid then
            m.name.font = "font:MediumSystemFont"
        end if
    end if

    applyNameColor()
end sub
