sub init()
    m.bg = m.top.FindNode("bg")
    m.name = m.top.FindNode("name")
    m.selected = false
    onSizeChanged()
end sub

sub onSizeChanged()
    w = m.top.width
    h = m.top.height
    if w <= 0 then w = 220
    if h <= 0 then h = 52
    if m.bg <> invalid then
        m.bg.width = w
        m.bg.height = h
    end if
    if m.name <> invalid then
        m.name.width = w
        m.name.height = h
    end if
end sub

sub onContentChanged()
    c = m.top.itemContent
    if c = invalid then return
    if m.name <> invalid then m.name.text = c.title
    if c.hasField("isSelected") then
        c.observeFieldScoped("isSelected", "onSelectedChanged")
        m.selected = c.isSelected
    else
        m.selected = false
    end if
    updateStyle()
end sub

sub onSelectedChanged()
    c = m.top.itemContent
    if c <> invalid and c.hasField("isSelected") then
        m.selected = c.isSelected
    end if
    updateStyle()
end sub

sub onFocusChanged()
    updateStyle()
end sub

sub updateStyle()
    focused = false
    if m.top.listHasFocus and (m.top.itemHasFocus or m.top.focusPercent > 0.5) then focused = true

    selected = false
    c = m.top.itemContent
    if c <> invalid and c.hasField("isSelected") then selected = c.isSelected

    if selected then
        m.bg.color = "0x0878FFFF"
        m.name.color = "0xFFFFFFFF"
        m.name.font = "font:MediumBoldSystemFont"
    else if focused then
        m.bg.color = "0x2F5F9FFF"
        m.name.color = "0xFFFFFFFF"
        m.name.font = "font:MediumSystemFont"
    else
        m.bg.color = "0x2A2D36FF"
        m.name.color = "0xD0D3DCFF"
        m.name.font = "font:MediumSystemFont"
    end if
end sub
