import QtQuick
import QtQuick.Layouts
import QtQuick.Controls

ColumnLayout {
    id: view
    required property var shell
    property var look: shell.look
    // The island's quieter form: sliders side by side in one neutral tone, and no boxes in boxes.
    property bool wide: false
    // The same form in one narrow column, for a side edge. The song has its own page there.
    property bool upright: false
    readonly property bool roomy: wide||upright
    // Two full accent blocks would shout over everything else on the page.
    readonly property var calm: ({
        accent:Qt.tint(look.raised,Qt.alpha(look.accent,.2)),onAccent:look.accent,
        strong:look.ink,raised:look.raised,ink:look.muted,family:look.family,symbols:look.symbols,round:look.round
    })
    readonly property bool sound: !!shell.sink?.audio
    readonly property bool screen: shell.light>0
    spacing: roomy?14:10
    component Level: Slider {
        id: level
        required property string glyph
        Layout.fillWidth:true;Layout.preferredWidth:1;implicitHeight:view.roomy?46:42;padding:0;stepSize:1;to:100
        background:Rectangle {
            radius:Math.min(view.roomy?18:16,view.look.round);color:view.look.raised
            Rectangle {
                id:fill
                width:Math.max(46,parent.width*level.visualPosition);height:parent.height;radius:parent.radius
                color:view.roomy?Qt.tint(view.look.raised,Qt.alpha(view.look.ink,.2)):view.look.second
            }
            Text {
                x:14;anchors.verticalCenter:parent.verticalCenter;text:level.glyph
                font.family:view.look.symbols;font.pixelSize:21;color:view.roomy?view.look.ink:view.look.onSecond
            }
            Text {
                id:figure
                visible:view.roomy;anchors.right:parent.right;anchors.rightMargin:16;anchors.verticalCenter:parent.verticalCenter
                text:Math.round(level.value);color:fill.width>figure.x?view.look.ink:view.look.muted
                font.family:view.look.family;font.pixelSize:13;font.weight:600
            }
        }
        handle:Item {}
        HoverHandler {cursorShape:Qt.PointingHandCursor}
    }
    // An open list of networks or devices takes the place of the rest.
    readonly property bool listing: !!radios.item?.listing
    Loader {
        id:radios
        Layout.fillWidth:true
        visible:status===Loader.Ready&&item.present
        Component.onCompleted:setSource("Radios.qml",{shell:view.shell,base:Qt.binding(()=>view.look),look:Qt.binding(()=>view.roomy?view.calm:view.look)})
    }
    GridLayout {
        visible:!view.listing&&(view.sound||view.screen)
        Layout.fillWidth:true;columns:view.wide?2:1;columnSpacing:10;rowSpacing:10
        Level {
            Accessible.name:"Volume"
            readonly property bool muted:!!view.shell.sink?.audio?.muted
            glyph:view.roomy?view.shell.speaker(muted?0:value):muted?"\ue04f":"\ue050"
            visible:view.sound
            from:0;value:Math.round(100*(view.shell.sink?.audio?.volume??0))
            onMoved:{view.shell.byHover=false;if(view.shell.sink?.audio)view.shell.sink.audio.volume=value/100}
        }
        Level {
            Accessible.name:"Brightness"
            glyph:"\ue518"
            visible:view.screen
            from:1;value:view.shell.light
            onMoved:view.shell.byHover=false
            onPressedChanged:if(!pressed)view.shell.setLight(Math.round(value))
        }
    }
    Rectangle {visible:!view.listing&&view.wide&&!!view.shell.player;Layout.fillWidth:true;implicitHeight:1;color:view.look.line}
    Rectangle {
        visible:!view.listing&&!view.upright&&!!view.shell.player
        Layout.fillWidth:true;implicitHeight:player.implicitHeight+(view.roomy?0:24)
        radius:Math.min(18,view.look.round);color:view.roomy?"transparent":view.look.raised
        Player {id:player;anchors.fill:parent;anchors.margins:view.roomy?0:12;shell:view.shell;look:view.look}
    }
}
