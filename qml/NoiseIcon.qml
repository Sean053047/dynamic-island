import QtQuick
import QtQuick.Shapes

// A listening mode of AirPods, drawn for this app: someone, and what gets through to them. A whole ring
// keeps the noise out, a dotted one lets it in, half of each adapts, and none is off.
Item {
    id: icon

    // As the AirPods number them: 1 off, 2 noise cancelling, 3 transparency, 4 adaptive.
    property int mode: 1
    property color color: palette.windowText

    implicitWidth: 20
    implicitHeight: 20

    Shape {
        width: 20
        height: 20
        scale: icon.width / 20
        transformOrigin: Item.TopLeft
        preferredRendererType: Shape.CurveRenderer
        // Head and shoulders.
        ShapePath {
            fillColor: icon.color
            strokeWidth: -1
            PathSvg { path: "M7.6 7.4 A2.4 2.4 0 0 1 12.4 7.4 A2.4 2.4 0 0 1 7.6 7.4 Z M5.8 14 C5.8 11.9 7.6 10.9 10 10.9 C12.4 10.9 14.2 11.9 14.2 14 C14.2 14.5 13.9 14.7 13.5 14.7 L6.5 14.7 C6.1 14.7 5.8 14.5 5.8 14 Z" }
        }
        // The whole ring, or its left half.
        ShapePath {
            fillColor: "transparent"
            strokeColor: icon.mode === 2 || icon.mode === 4 ? icon.color : "transparent"
            strokeWidth: 1.6
            capStyle: ShapePath.RoundCap
            PathAngleArc { centerX: 10; centerY: 10; radiusX: 8.8; radiusY: 8.8; startAngle: 90; sweepAngle: icon.mode === 4 ? 180 : 360 }
        }
    }
    // The dots.
    Repeater {
        model: icon.mode === 3 ? 12 : icon.mode === 4 ? 5 : 0
        delegate: Rectangle {
            required property int index
            readonly property real angle: (icon.mode === 3 ? index * 30 : -60 + index * 30) * Math.PI / 180
            width: icon.width * 0.09
            height: width
            radius: width / 2
            x: icon.width * (0.5 + 0.44 * Math.cos(angle)) - width / 2
            y: icon.height * (0.5 + 0.44 * Math.sin(angle)) - height / 2
            color: icon.color
        }
    }
}
