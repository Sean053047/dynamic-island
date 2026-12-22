import QtQuick
import "weather.js" as W

// Where this computer is, from the system's location service, for the weather.
Item {
    id: device

    property bool active: false
    property url backend: "GeoClue.qml"
    // { latitude, longitude }, or null when it isn't known well enough.
    property var position: null
    // The first answer is still awaited; the weather waits for it before trying the IP address.
    readonly property bool locating: active && !settled
    property bool settled: false

    onActiveChanged: {
        settled = false
        position = null
    }

    function found(lat, lon, accuracy, time) {
        const p = W.devicePosition(lat, lon, accuracy, time, Date.now())
        // The same place again must not reload the weather.
        if (JSON.stringify(p) !== JSON.stringify(position))
            position = p
        settled = true
    }
    function failed() {
        position = null
        settled = true
    }

    // The settings load one by one at startup: a switch that's off must not ask before it's read.
    property bool started: false
    Timer {
        interval: 500
        running: device.active
        onRunningChanged: if (!device.active) device.started = false
        onTriggered: device.started = true
    }
    // A permission question can stay open for long. The IP address does until it's answered.
    Timer {
        interval: 8000
        running: device.locating
        onTriggered: device.settled = true
    }
    // Not often: the system may ask for permission each time.
    Timer {
        interval: 3 * 3600000
        repeat: true
        running: loader.item !== null
        onTriggered: loader.item.ask()
    }
    Loader {
        id: loader
        active: device.active && device.started
        source: device.backend
        onLoaded: {
            item.found.connect(device.found)
            item.failed.connect(device.failed)
            item.ask()
        }
        onStatusChanged: if (status === Loader.Error) device.failed()
    }
}
