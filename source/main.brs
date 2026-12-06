' ********** Copyright 2016 Roku Corp.  All Rights Reserved. ********** 

sub Main()

    reg = CreateObject("roRegistrySection", "profile")
    defaultUrl = "https://iptv-org.github.io/iptv/countries/mx.m3u"
    oldDefaultUrl = "https://raw.githubusercontent.com/olumalia/SimpleIPTVRoku/master/1.m3u"
    tinyUrl = "https://tinyurl.com/yaoc6zpo"

    if reg.Exists("primaryfeed") then
        url = reg.Read("primaryfeed")
        'Migrate known old defaults to the new Mexico feed.
        'Custom URLs saved by the user are left untouched.
        if url = "" or url = oldDefaultUrl or url = tinyUrl then
            url = defaultUrl
            reg.Write("primaryfeed", url)
            reg.Flush()
        end if
    else
        url = defaultUrl
    end if

    if reg.Exists("feedmode") then
        mode = reg.Read("feedmode")
    else
        mode = "main"
    end if

    screen = CreateObject("roSGScreen")
    m.port = CreateObject("roMessagePort")
    screen.setMessagePort(m.port)
    m.global = screen.getGlobalNode()
    m.global.addFields({
        feedurl: url,
        extrafeedurl: "https://iptv-org.github.io/iptv/categories/movies.m3u",
        feedmode: mode
    })
    scene = screen.CreateScene("MainScene")
    screen.show()

    while(true) 
        msg = wait(0, m.port)
        msgType = type(msg)
        print "msgTYPE >>>>>>>>"; type(msg)
        if msgType = "roSGScreenEvent"
            if msg.isScreenClosed() then return
        end if
    end while
    
end sub
