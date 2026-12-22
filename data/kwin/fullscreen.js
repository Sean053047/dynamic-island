// Loaded into KWin by the island (src/fullscreenwatcher.cpp). Reports the active window's
// screen and full-screen state, so the island knows when a game or film covers it, and keeps the
// island above Plasma's panels.
const SERVICE = "io.github.alnyz.DynamicIsland";
const PATH = "/FullScreen";
const IFACE = "io.github.alnyz.DynamicIsland.FullScreen";

let watched = null;

function outputOf(w) {
    return w && w.output ? w.output.name : "";
}

function reportFullScreen() {
    if (watched)
        callDBus(SERVICE, PATH, IFACE, "reportFullScreen", outputOf(watched), !!watched.fullScreen);
}

// A full-screen game that closes may leave no window active, so its closing clears the state.
function onClosed() {
    watched = null;
    callDBus(SERVICE, PATH, IFACE, "reportFullScreen", "", false);
}

function onActivated(w) {
    if (watched) {
        watched.fullScreenChanged.disconnect(reportFullScreen);
        watched.outputChanged.disconnect(reportFullScreen);
        watched.closed.disconnect(onClosed);
    }
    watched = w;
    if (w) {
        w.fullScreenChanged.connect(reportFullScreen);
        w.outputChanged.connect(reportFullScreen);
        w.closed.connect(onClosed);
    }
    callDBus(SERVICE, PATH, IFACE, "reportActivated", outputOf(w), !!(w && w.fullScreen), w ? String(w.resourceClass) : "");
}

workspace.windowActivated.connect(onActivated);
onActivated(workspace.activeWindow);

// The island and Plasma's panels share KWin's dock layer, where the last one shown sits on top.
// Panels created or shown after the island (at login, after unlocking, when Plasma restarts or a
// panel add-on reloads) would cover it until it's activated. Whenever a panel or the island
// restacks, a panel above the island in the same layer puts the island back on top. Raising the
// island restacks it again, but then nothing is above it, so this settles at once.
function keepIslandOnTop() {
    const order = workspace.stackingOrder;
    let at = -1;
    for (let i = 0; i < order.length; ++i) {
        if (order[i].resourceClass === "dynamic-island")
            at = i;
    }
    if (at < 0)
        return;
    const island = order[at];
    for (let i = at + 1; i < order.length; ++i) {
        if (order[i].dock && order[i].resourceClass !== "dynamic-island" && order[i].layer === island.layer) {
            workspace.raiseWindow(island);
            return;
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

let lastCovered = null;
const tracked = new Set();

function inZone(w, o) {
    if (!w.normalWindow || w.minimized || w.resourceClass === "dynamic-island")
        return false;
    if (!w.onAllDesktops && w.desktops && w.desktops.length && w.desktops.indexOf(workspace.currentDesktop) < 0)
        return false;
    // Windows of another Activity aren't on screen either; an empty list means every Activity.
    if (w.activities && w.activities.length && w.activities.indexOf(workspace.currentActivity) < 0)
        return false;
    const g = w.frameGeometry;
    const r = o.geometry;
    const zx = r.x + (r.width - ZONE_WIDTH) / 2;
    return g.x < zx + ZONE_WIDTH && g.x + g.width > zx && g.y < r.y + ZONE_HEIGHT && g.y + g.height > r.y;
}

// force: send even when unchanged (the island may have missed or dropped the last answer).
function reportCovered(force) {
    const names = [];
    for (const o of workspace.screens) {
        if (workspace.windowList().some(w => inZone(w, o)))
            names.push(o.name);
    }
    const joined = names.join(",");
    if (joined === lastCovered && force !== true)
        return;
    lastCovered = joined;
    callDBus(SERVICE, PATH, IFACE, "reportCovered", joined);
}

function track(w) {
    if (tracked.has(w))
        return;
    tracked.add(w);
    w.frameGeometryChanged.connect(reportCovered);
    w.minimizedChanged.connect(reportCovered);
    if (w.desktopsChanged)
        w.desktopsChanged.connect(reportCovered);
    if (w.activitiesChanged)
        w.activitiesChanged.connect(reportCovered);
}

function onAdded(w) {
    track(w);
    reportCovered();
}

function onRemoved(w) {
    tracked.delete(w);
    reportCovered();
}

workspace.windowList().forEach(track);
workspace.windowAdded.connect(onAdded);
workspace.windowRemoved.connect(onRemoved);
workspace.currentDesktopChanged.connect(reportCovered);
workspace.currentActivityChanged.connect(reportCovered);
reportCovered();

// A safety net: a state KWin passes through without a signal for us (the screen locking and
// unlocking, an Activity seen as none meanwhile) could leave a stale answer, here or in the island.
// Every few seconds the answer is worked out and sent again; the island acts only on a change.
const recheck = new QTimer();
recheck.interval = 3000;
recheck.timeout.connect(() => reportCovered(true));
recheck.start();
