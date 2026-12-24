import QtQuick
import QtQuick.Shapes

// A concave corner that lets the notch flow out of the screen edge.
Shape {
    id: ear
    property color fill
    property bool flip: false
    width: 14; height: 14
    preferredRendererType: Shape.CurveRenderer
    transform: Scale {origin.x: 7; xScale: ear.flip ? -1 : 1}
    ShapePath {
        strokeWidth: -1; fillColor: ear.fill
        PathMove {x: 0; y: 0}
        PathLine {x: 14; y: 0}
        PathLine {x: 14; y: 14}
        PathArc {x: 0; y: 0; radiusX: 14; radiusY: 14; direction: PathArc.Counterclockwise}
    }
}
