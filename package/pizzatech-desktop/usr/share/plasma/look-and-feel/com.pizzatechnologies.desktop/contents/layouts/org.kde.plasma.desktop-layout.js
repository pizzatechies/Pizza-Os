// Pizza Technologies default desktop, built the first time each user logs in:
// KDE's standard bottom panel with the pizza as the menu button, the company
// apps pinned, the company wallpaper, and the desktop locked. The kiosk rules
// in /etc/xdg/kdeglobals stop it being unlocked again.

loadTemplate("org.kde.plasma.desktop.defaultPanel")

var allPanels = panels();
for (var i = 0; i < allPanels.length; i++) {
    var widgets = allPanels[i].widgets();
    for (var j = 0; j < widgets.length; j++) {
        var w = widgets[j];
        if (w.type === "org.kde.plasma.kickoff") {
            w.currentConfigGroup = ["General"];
            w.writeConfig("icon", "pizzatech-emblem");
        } else if (w.type === "org.kde.plasma.icontasks") {
            w.currentConfigGroup = ["General"];
            w.writeConfig("launchers", [
                "preferred://filemanager",
                "preferred://browser",
                "applications:org.kde.konsole.desktop",
                "applications:pizzatech-help.desktop"
            ]);
        }
    }
}

var desktopsArray = desktopsForActivity(currentActivity());
for (var k = 0; k < desktopsArray.length; k++) {
    var d = desktopsArray[k];
    d.wallpaperPlugin = "org.kde.image";
    d.currentConfigGroup = ["Wallpaper", "org.kde.image", "General"];
    d.writeConfig("Image", "file:///usr/share/wallpapers/PizzaTechnologies/");
}

locked = true;
