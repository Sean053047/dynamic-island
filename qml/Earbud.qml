import QtQuick
import QtQuick.Shapes

// One earbud, drawn for this app: the left one, or its mirror image. A round head with its curved
// vent and sensor, on a short stem.
Item {
    id: bud

    property bool rightSide: false
    property color color: "#f5f5f7"
    property color detail: "#1c1c1e"
    // A thin edge, for a light body on a light card.
    property color edge: "transparent"
    // Only the shape, for the smallest sizes.
    property bool plain: false
    // Two arcs outside the head, 0 to 1 each.
    property real innerArc: 0
    property real outerArc: 0
    property color arcColor: palette.accent

    implicitWidth: 44
    implicitHeight: 60

    Shape {
        width: 44
        height: 60
        preferredRendererType: Shape.CurveRenderer
        transform: [
            Scale { xScale: bud.rightSide ? -1 : 1; origin.x: 22 },
            Scale { xScale: bud.width / 44; yScale: bud.height / 60 }
        ]
        ShapePath {
            fillColor: bud.color
            strokeColor: bud.edge
            strokeWidth: bud.edge.a > 0 ? 1 : -1
            PathSvg { path: "M21 3 C32 2.5 41 9 41 19 C41 24.5 39.2 28.5 36.8 31.5 L36.4 52 C36.2 59 25.8 59 25.6 52 L25.2 36 C23.5 36.4 21.5 36.4 19.5 36.2 C9.5 35.2 2.5 28.5 2.5 19.5 C2.5 10 10 3.6 21 3 Z" }
        }
        // The vent.
        ShapePath {
            fillColor: "transparent"
            strokeColor: bud.plain ? "transparent" : bud.detail
            strokeWidth: 4
            capStyle: ShapePath.RoundCap
            PathSvg { path: "M9.5 16 Q12 9.8 18.5 8.6" }
        }
        // The sensor.
        ShapePath {
            fillColor: bud.plain ? "transparent" : bud.detail
            strokeWidth: -1
            PathSvg { path: "M22 19.5 A3 2.6 0 0 1 28 19.5 A3 2.6 0 0 1 22 19.5 Z" }
        }
        ShapePath {
            fillColor: "transparent"
            strokeColor: Qt.alpha(bud.arcColor, bud.innerArc)
            strokeWidth: 3
            capStyle: ShapePath.RoundCap
            PathAngleArc { centerX: 21; centerY: 19.5; radiusX: 25; radiusY: 24; startAngle: 145; sweepAngle: 70 }
        }
        ShapePath {
            fillColor: "transparent"
            strokeColor: Qt.alpha(bud.arcColor, bud.outerArc * 0.5)
            strokeWidth: 3
            capStyle: ShapePath.RoundCap
            PathAngleArc { centerX: 21; centerY: 19.5; radiusX: 32; radiusY: 31; startAngle: 145; sweepAngle: 70 }
        }
    }
}
