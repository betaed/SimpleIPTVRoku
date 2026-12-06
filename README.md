# SimpleIPTVRoku
A Basic Roku channel for watching IPTV on the Roku

This was forked from sudo97 
Added a few more containers to play mp4 mkv etc 

You need to enter developer mode on Roku to sideload the channel a detailed tutorial can be found here 
https://www.howtogeek.com/290787/how-to-enable-developer-mode-and-sideload-roku-apps/

The default playlist is the iptv-org Mexico feed (https://iptv-org.github.io/iptv/countries/mx.m3u). You can replace it with your own URL from the Options dialog. If the feed cannot be reached, the app tries alternate mirrors and, as a last resort, loads the bundled copy in `mx.m3u`.

You can switch between feeds with the **Options (★)** button:

- **OK (Main)**: loads the URL typed in the box (the main feed).
- **Movies Only**: loads just the extra movies list (https://iptv-org.github.io/iptv/categories/movies.m3u).
- **Use Mexico**: restores and loads the Mexico playlist.

The app opens the URL dialog on launch. Press the **Options (★)** button at any time to open it again and switch feeds. The URL and selected mode are saved to the registry. The code also supports a `both` mode (main + movies combined) by setting `feedmode` to `"both"` in the registry.

Channel logos are read from the `tvg-logo` attribute and shown next to each channel name. If a channel has no logo, or the image fails to load, `images/Image-not-found.png` is used instead.

Will now sort into sections


