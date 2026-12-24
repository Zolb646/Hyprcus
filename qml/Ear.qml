import QtQuick
import QtQuick.Shapes

// A concave corner that lets the island flow out of its screen edge.
Shape {
    id: ear
    property color fill
    property string edge: "top"
    // The ear before the island is its left or upper one, the other comes after it.
    property bool after: false
    readonly property bool upright: ["left","right"].includes(edge)
    width: 14; height: 14
    preferredRendererType: Shape.CurveRenderer
    // Drawn for the left side of a top island; every other place is a mirror of it.
    transform: Scale {
        origin.x: 7; origin.y: 7
        xScale: (ear.upright ? ear.edge==="left" : ear.after) ? -1 : 1
        yScale: (ear.upright ? !ear.after : ear.edge==="bottom") ? -1 : 1
    }
    ShapePath {
        strokeWidth: -1; fillColor: ear.fill
        // One pixel reaches under the island: on fractional scales the two would show a gap.
        // Which side that is depends on the edge; on the other one it falls off the screen.
        PathMove {x: 0; y: 0}
        PathLine {x: 0; y: -1}
        PathLine {x: 15; y: -1}
        PathLine {x: 15; y: 14}
        PathLine {x: 14; y: 14}
        PathArc {x: 0; y: 0; radiusX: 14; radiusY: 14; direction: PathArc.Counterclockwise}
    }
}
