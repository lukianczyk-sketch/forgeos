// ForgeOS Power Outage Saver (Job 25): tell forgeos-outage which windows are open (title + app id only).
// Loaded for a moment every minute by forgeos-outage tick, then unloaded again.
var list = workspace.windowList ? workspace.windowList() : workspace.clientList();
var out = [];
for (var i = 0; i < list.length; i++) {
    var w = list[i];
    if (!w.normalWindow || w.skipTaskbar) {
        continue;
    }
    out.push({caption: String(w.caption), app: String(w.desktopFileName || ""), cls: String(w.resourceClass || "")});
}
callDBus("org.forgeos.Outage", "/org/forgeos/Outage", "org.forgeos.Outage", "Windows", JSON.stringify(out));
