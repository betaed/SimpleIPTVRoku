sub init()
    m.bg = m.top.FindNode("bg")
    m.logo = m.top.FindNode("logo")
    m.name = m.top.FindNode("name")
    m.prevContent = invalid
    m.LOGO_FALLBACK = "pkg:/images/Image-not-found.png"
    m.LOGO_SIZE = 200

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
    if h <= 0 then h = 220

    m.bg.width = w
    m.bg.height = h

    'Uniform 200x200 logo (or smaller if the row itself is tiny)
    size = m.LOGO_SIZE
    if size > h - 16 then size = h - 16
    if size > w - 16 then size = w - 16
    if size < 24 then size = 24

    m.logo.width = size
    m.logo.height = size
    m.logo.translation = [8, (h - size) / 2]

    if m.name <> invalid
        m.name.width = w - size - 32
        m.name.height = h
        m.name.translation = [8 + size + 16, 0]
    end if
end sub

' **********************************************

sub onContentChanged()
    if m.name = invalid then return

    'Stop observing the previous channel (the item component is recycled)
    if m.prevContent <> invalid
        m.prevContent.unobserveFieldScoped("title")
    end if

    content = m.top.itemContent
    m.prevContent = content

    if content = invalid
        m.name.text = ""
        if m.logo <> invalid then m.logo.uri = m.LOGO_FALLBACK
        return
    end if

    'Re-render automatically when markOffline/clearOffline changes the title
    content.observeFieldScoped("title", "onTitleChanged")
    updateContent()
end sub

sub onTitleChanged()
    content = m.top.itemContent
    if content = invalid then return
    m.name.text = content.title
end sub

sub updateContent()
    content = m.top.itemContent
    if content = invalid then return

    m.name.text = content.title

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
        m.name.color = "0xFFFFFFFF"
    else
        m.bg.color = "0x00000000"
        m.name.color = "0xDDDDDDFF"
    end if
end sub
