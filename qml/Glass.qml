import QtQuick
import QtQuick.Shapes

// The skin of the island: one outline with a fill, a pale edge and a soft glow. Everything is a
// single path, so translucent parts never overlap and the edge runs on without a seam.
Shape {
    id: glass
    // The open outline that faces the desktop, and what closes it along the screen edge.
    required property string rim
    property string close: "Z"
    required property color fill
    required property color ink
    required property color tint
    property string surface: "glass"
    // The blurred wallpaper, as large as the screen, and where this item sits on it.
    property Item frost: null
    property point origin: Qt.point(0,0)
    readonly property real grain: frost&&frost.layer.textureSize.width>0?frost.width/frost.layer.textureSize.width:1
    readonly property bool lit: surface!=="black"
    component Halo: ShapePath {
        property real strength
        fillColor: "transparent"; capStyle: ShapePath.FlatCap; joinStyle: ShapePath.RoundJoin
        strokeColor: Qt.alpha(glass.tint,glass.lit?strength:0)
        PathSvg {path: glass.rim}
    }
    preferredRendererType: Shape.CurveRenderer
    Halo {strokeWidth: 18; strength: .06}
    Halo {strokeWidth: 11; strength: .09}
    Halo {strokeWidth: 5; strength: .14}
    ShapePath {
        strokeWidth: -1
        fillColor: glass.lit?"white":"transparent"
        fillItem: glass.lit?glass.frost:null
        // The fill is laid out in texture pixels, so it is stretched back to the size of the screen.
        fillTransform: PlanarTransform.fromAffineMatrix(glass.grain,0,0,glass.grain,-glass.origin.x,-glass.origin.y)
        PathSvg {path: glass.rim+glass.close}
    }
    ShapePath {
        strokeWidth: -1
        fillColor: Qt.alpha(glass.fill,({glass:.78,clear:.64})[glass.surface]??1)
        PathSvg {path: glass.rim+glass.close}
    }
    ShapePath {
        strokeWidth: 1; fillColor: "transparent"; capStyle: ShapePath.FlatCap
        strokeColor: Qt.alpha(glass.ink,glass.lit?.42:0)
        PathSvg {path: glass.rim}
    }
}
