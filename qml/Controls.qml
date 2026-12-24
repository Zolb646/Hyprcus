import QtQuick
import QtQuick.Layouts
import QtQuick.Controls

ColumnLayout {
    id: view
    required property var shell
    property var look: shell.look
    spacing: 10
    component Level: Slider {
        id: level
        required property string glyph
        Layout.fillWidth:true;implicitHeight:42;padding:0;stepSize:1;to:100
        background:Rectangle {
            radius:Math.min(16,view.look.round);color:view.look.raised
            Rectangle {
                width:Math.max(46,parent.width*level.visualPosition);height:parent.height;radius:parent.radius
                color:level.enabled?view.look.second:"transparent"
            }
            Text {
                x:14;anchors.verticalCenter:parent.verticalCenter;text:level.glyph
                font.family:view.look.symbols;font.pixelSize:21;color:level.enabled?view.look.onSecond:view.look.muted
            }
        }
        handle:Item {}
        HoverHandler {cursorShape:Qt.PointingHandCursor}
    }
    Loader {
        Layout.fillWidth:true
        visible:status===Loader.Ready&&item.present
        Component.onCompleted:setSource("Radios.qml",{look:Qt.binding(()=>view.look)})
    }
    Level {
        Accessible.name:"Volume"
        glyph:view.shell.sink?.audio?.muted?"\ue04f":"\ue050"
        visible:!!view.shell.sink?.audio
        from:0;value:Math.round(100*(view.shell.sink?.audio?.volume??0))
        onMoved:{view.shell.byHover=false;if(view.shell.sink?.audio)view.shell.sink.audio.volume=value/100}
    }
    Level {
        Accessible.name:"Brightness"
        glyph:"\ue518"
        visible:view.shell.light>0
        from:1;value:view.shell.light
        onMoved:view.shell.byHover=false
        onPressedChanged:if(!pressed)view.shell.setLight(Math.round(value))
    }
    Rectangle {
        visible:!!view.shell.player
        Layout.fillWidth:true;implicitHeight:player.implicitHeight+24
        radius:Math.min(18,view.look.round);color:view.look.raised
        Player {id:player;anchors.fill:parent;anchors.margins:12;shell:view.shell;look:view.look}
    }
}
