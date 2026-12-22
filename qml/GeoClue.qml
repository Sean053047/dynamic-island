import QtQuick
import QtPositioning

// One question at a time to GeoClue, the system's location service. In a file of its own because
// Qt's positioning module may not be installed; DeviceLocation loads it and copes without.
Item {
    id: clue

    // The accuracy is in metres, NaN if unknown; time is when it was measured.
    signal found(real lat, real lon, real accuracy, real time)
    signal failed()

    property bool asking: false
    function ask() {
        if (!source.valid) {
            failed()
            return
        }
        asking = true
        // Long enough to answer the system's permission question.
        source.update(60000)
    }

    PositionSource {
        id: source
        name: "geoclue2"
        // Wi-Fi is plenty for the weather; no need to wake a GPS.
        preferredPositioningMethods: PositionSource.NonSatellitePositioningMethods
        onPositionChanged: {
            // Loading also brings back the last place from an earlier run.
            if (!clue.asking)
                return
            clue.asking = false
            const p = position
            clue.found(p.coordinate.latitude, p.coordinate.longitude,
                       p.horizontalAccuracyValid ? p.horizontalAccuracy : NaN, p.timestamp.getTime())
        }
        onSourceErrorChanged: {
            if (sourceError === PositionSource.NoError || !clue.asking)
                return
            clue.asking = false
            clue.failed()
        }
    }
}
