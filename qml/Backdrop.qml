import QtQuick
import QtQuick.Effects
import Quickshell

Item {
    id: wall
    required property bool animate
    readonly property string previous: Quickshell.env("HC_PREVIOUS") || ""
    readonly property bool diagonal: Quickshell.env("HC_SAME")==="1"
    // Set when the new picture is drawn over the old one: the color of its outlines.
    readonly property string ink: animate && previous ? Quickshell.env("HC_INK") || "" : ""
    readonly property string maps: "file://"+(Quickshell.env("HC_WALL")||"").replace(/wall\.png$/,"")
    property real progress: animate && previous ? 0 : 1
    // The outlines are drawn first. Then the color spreads out from them.
    readonly property real drawn: Math.min(1,progress/.34)
    readonly property real spread: Math.max(0,(progress-.28)/.72)
    readonly property real filled: spread*spread*(3-2*spread)
    Image {
        anchors.fill: parent
        visible: wall.progress<1
        source: visible ? "file://"+wall.previous : ""
        fillMode: Image.PreserveAspectCrop
    }
    Item {
        anchors.fill:parent
        visible:!!wall.ink&&wall.progress<1
        layer.enabled:visible
        layer.effect: MultiEffect {maskEnabled:true;maskSource:lines}
        Rectangle {
            anchors.fill:parent
            color:wall.ink||"transparent"
            layer.enabled:parent.visible
            layer.effect: MultiEffect {maskEnabled:true;maskSource:pace;maskThresholdMin:1-wall.drawn;maskSpreadAtMin:.04}
        }
    }
    Image {
        id: picture
        anchors.fill:parent
        source:"file://"+Quickshell.env("HC_WALL")
        fillMode:Image.PreserveAspectCrop
        layer.enabled:wall.progress<1
        layer.effect: MultiEffect {
            maskEnabled:true
            maskSource:wall.ink?order:stencil
            maskThresholdMin:wall.ink?1-wall.filled:0
            maskSpreadAtMin:wall.ink?.02:0
        }
    }
    Item {
        id:stencil
        anchors.fill:parent
        visible:false
        layer.enabled:!wall.ink&&wall.progress<1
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
    // The maps Hyprcus made of the new picture: where its outlines are, when each is drawn
    // and when each part gets its color. A mask shows the spots whose alpha is above its threshold.
    component Map: Item {
        property string name
        anchors.fill:parent
        visible:false
        layer.enabled:!!wall.ink&&wall.progress<1
        Image {anchors.fill:parent;fillMode:Image.PreserveAspectCrop;source:parent.layer.enabled?wall.maps+parent.name+".png":""}
    }
    Map {id:lines;name:"lines"}
    Map {id:pace;name:"drawn"}
    Map {id:order;name:"filled"}
    // src/session.rs waits for this line before it stops the old shell.
    property bool shown: false
    Connections {
        target:wall.shown?null:wall.Window.window
        // Several frames can be queued before the first one is handled, so count only that one.
        function onFrameSwapped() {
            if(wall.shown)return
            wall.shown=true
            console.info("wallpaper drawn")
        }
    }
    Component.onCompleted:if(progress===0)reveal.start()
    NumberAnimation {
        id:reveal;target:wall;property:"progress";to:1
        duration:wall.ink?1800:720;easing.type:wall.ink?Easing.Linear:Easing.InOutCubic
    }
}
