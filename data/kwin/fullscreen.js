// Loaded into KWin by the island (src/fullscreenwatcher.cpp). Tells it, by screen, where a
// full-screen window is, where a window or a Plasma panel sits on the island's spot, and which
// screen is the primary one and which is in use. Also keeps the island above Plasma's panels.
const SERVICE = "io.github.alnyz.DynamicIsland";
const PATH = "/FullScreen";
const IFACE = "io.github.alnyz.DynamicIsland.FullScreen";

function outputOf(w) {
    return w && w.output ? w.output.name : "";
}

function onActivated(w) {
    callDBus(SERVICE, PATH, IFACE, "reportActivated", outputOf(w), w ? String(w.resourceClass) : "", w ? String(w.internalId) : "");
    reportScreens();
}

// The island and Plasma's panels share KWin's dock layer, where the last one shown sits on top.
// Panels created or shown after the island (at login, after unlocking, when Plasma restarts or a
// panel add-on reloads) would cover it until it's activated. Whenever a panel or the island
// restacks, a panel above the island in the same layer puts the island back on top. Raising the
// island restacks it again, but then nothing is above it, so this settles at once.
// With an island on each screen, only the panels on its own screen count.
function keepIslandOnTop() {
    const order = workspace.stackingOrder;
    for (let at = 0; at < order.length; ++at) {
        const island = order[at];
        if (island.resourceClass !== "dynamic-island")
            continue;
        for (let i = at + 1; i < order.length; ++i) {
            const w = order[i];
            if (w.dock && w.resourceClass !== "dynamic-island" && w.layer === island.layer && outputOf(w) === outputOf(island)) {
                workspace.raiseWindow(island);
                return;
            }
        }
    }
}

function watchStacking(w) {
    if (!w || !(w.dock || w.resourceClass === "dynamic-island"))
        return;
    w.stackingOrderChanged.connect(keepIslandOnTop);
    w.hiddenChanged.connect(keepIslandOnTop);
    keepIslandOnTop();
}

workspace.windowAdded.connect(watchStacking);
workspace.windowList().forEach(watchStacking);

// --- Windows under the island ---
// The island's spot: a strip at the top of each screen, centred. A normal window that overlaps it
// (and is on the current desktop and not minimised) means the island should fold away.
const ZONE_WIDTH = 440;
const ZONE_HEIGHT = 44;

// Whether w is on screen now: not minimised, and on the current desktop and Activity.
function shown(w) {
    if (w.minimized || w.resourceClass === "dynamic-island")
        return false;
    if (!w.onAllDesktops && w.desktops && w.desktops.length && w.desktops.indexOf(workspace.currentDesktop) < 0)
        return false;
    // An empty list means every Activity.
    return !(w.activities && w.activities.length && w.activities.indexOf(workspace.currentActivity) < 0);
}

function inZone(w, o) {
    if (!w.normalWindow || !shown(w))
        return false;
    const g = w.frameGeometry;
    const r = o.geometry;
    const zx = r.x + (r.width - ZONE_WIDTH) / 2;
    return g.x < zx + ZONE_WIDTH && g.x + g.width > zx && g.y < r.y + ZONE_HEIGHT && g.y + g.height > r.y;
}

// Plasma's panels at the top of a screen, over the island's spot; one that hides itself counts too.
function panelOnTop(w, o) {
    if (!w.dock || w.resourceClass === "dynamic-island")
        return false;
    const g = w.frameGeometry;
    const r = o.geometry;
    const middle = r.x + r.width / 2;
    return g.x < middle && g.x + g.width > middle && g.y <= r.y + 16 && g.y + g.height > r.y - 1 && g.height < r.height / 3;
}

// The window in front on this screen is full screen. Not only the active one: a film on one screen
// goes on while you work on another.
function fullScreenOn(o) {
    const order = workspace.stackingOrder;
    for (let i = order.length - 1; i >= 0; --i) {
        const w = order[i];
        // A small window kept above a film doesn't end it.
        if ((w.fullScreen || (w.normalWindow && !w.keepAbove)) && shown(w) && outputOf(w) === o.name)
            return w.fullScreen;
    }
    return false;
}

const last = {};
// force: send even when unchanged (the island may have missed or dropped the last answer).
function report(method, value, force) {
    if (last[method] === value && !force)
        return;
    last[method] = value;
    callDBus(SERVICE, PATH, IFACE, method, value);
}
function reportScreens(force) {
    const again = force === true;
    const names = test => workspace.screens.filter(test).map(o => o.name).join(",");
    const windows = workspace.windowList();
    // A window taken to another screen takes the focus there.
    const w = workspace.activeWindow;
    if (w && w.resourceClass !== "dynamic-island" && w.output)
        report("reportCurrent", outputOf(w), again);
    report("reportPrimary", workspace.screenOrder.length ? workspace.screenOrder[0].name : "", again);
    report("reportFullScreens", names(fullScreenOn), again);
    report("reportCovered", names(o => windows.some(w => inZone(w, o))), again);
    report("reportPanels", names(o => windows.some(w => panelOnTop(w, o))), again);
}
// As a signal's handler: the signal's own arguments aren't "force".
function changed() {
    reportScreens();
}

const tracked = new Set();
function track(w) {
    if (tracked.has(w))
        return;
    tracked.add(w);
    w.frameGeometryChanged.connect(changed);
    w.minimizedChanged.connect(changed);
    w.fullScreenChanged.connect(changed);
    w.outputChanged.connect(changed);
    if (w.desktopsChanged)
        w.desktopsChanged.connect(changed);
    if (w.activitiesChanged)
        w.activitiesChanged.connect(changed);
}

workspace.windowList().forEach(track);
workspace.windowAdded.connect(w => {
    track(w);
    reportScreens();
});
workspace.windowRemoved.connect(w => {
    tracked.delete(w);
    reportScreens();
});
workspace.currentDesktopChanged.connect(changed);
workspace.currentActivityChanged.connect(changed);
workspace.screensChanged.connect(changed);
workspace.screenOrderChanged.connect(changed);
workspace.windowActivated.connect(onActivated);
onActivated(workspace.activeWindow);

// A safety net: a state KWin passes through without a signal for us (the screen locking and
// unlocking, an Activity seen as none meanwhile) could leave a stale answer, here or in the island.
// Every few seconds the answer is worked out and sent again; the island acts only on a change.
const recheck = new QTimer();
recheck.interval = 3000;
recheck.timeout.connect(() => reportScreens(true));
recheck.start();
