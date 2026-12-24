import QtQuick
import QtQuick.Effects
import Quickshell

Item {
    id: wall
    required property bool animate
    readonly property string previous: Quickshell.env("HC_PREVIOUS") || ""
    readonly property bool diagonal: Quickshell.env("HC_SAME")==="1"
    property real progress: animate && previous ? 0 : 1
    Image {
        anchors.fill: parent
        visible: wall.progress<1
        source: visible ? "file://"+wall.previous : ""
        fillMode: Image.PreserveAspectCrop
    }
    Image {
        id: picture
        anchors.fill:parent
        source:"file://"+Quickshell.env("HC_WALL")
        fillMode:Image.PreserveAspectCrop
        layer.enabled:wall.progress<1
        layer.effect: MultiEffect {maskEnabled:true;maskSource:stencil}
    }
    Item {
        id:stencil
        anchors.fill:parent
        visible:false
        layer.enabled:wall.progress<1
        Rectangle {
            readonly property real span:Math.hypot(wall.width,wall.height)
            width:wall.diagonal?span*2:span*wall.progress
            height:width
            radius:wall.diagonal?0:width/2
            rotation:wall.diagonal?45:0
            x: (wall.width-width)/2+(wall.diagonal?span/Math.SQRT2+(.5-wall.progress)*(wall.width+wall.height)/2:0)
            y: (wall.height-height)/2+(wall.diagonal?span/Math.SQRT2+(.5-wall.progress)*(wall.width+wall.height)/2:0)
        }
    }
    Component.onCompleted:if(progress===0)reveal.start()
    NumberAnimation {id:reveal;target:wall;property:"progress";to:1;duration:720;easing.type:Easing.InOutCubic}
}
