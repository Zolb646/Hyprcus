import QtQuick
import QtQuick.Controls
import QtQuick.Layouts
import Quickshell.Widgets

// Pictures side by side like a strip of film. The selected one opens up, the rest stay slices.
Item {
    id: strip
    required property var view
    property alias text: query.text
    property int index: 0
    readonly property var look: view.look
    readonly property int count: view.results.length
    readonly property int slice: 76
    readonly property int wide: 352
    readonly property int gap: 8
    readonly property int tall: 198
    readonly property real total: count ? wide+(count-1)*(slice+gap) : wide
    readonly property real origin: total<=film.width ? (film.width-total)/2
        : Math.max(film.width-total,Math.min(0,film.width/2-wide/2-index*(slice+gap)))
    readonly property real wantedWidth: Math.max(620,Math.min(920,wide+(view.items.length-1)*(slice+gap)+40))
    readonly property real wantedHeight: 20+tall+66+(view.walls?38:0)
    function open() { query.clear(); index=0; query.forceActiveFocus() }
    function step(n) { if(count)index=Math.max(0,Math.min(count-1,index+n)) }
    onCountChanged: index=Math.max(0,Math.min(index,count-1))

    Item {
        id: film
        x:20;y:20;width:parent.width-40;height:strip.tall;clip:true
        Repeater {
            model:strip.view.results
            ClippingRectangle {
                id:frame
                required property var modelData
                required property int index
                readonly property int away: index-strip.index
                readonly property bool near: Math.abs(away)<8
                x:strip.origin+index*(strip.slice+strip.gap)+(away>0?strip.wide-strip.slice:0)
                width:away?strip.slice:strip.wide;height:strip.tall
                radius:Math.min(18,Math.max(4,strip.look.round))
                color:strip.look.raised
                visible:near
                Behavior on x {NumberAnimation {duration:strip.look.pace;easing.type:Easing.OutCubic}}
                Behavior on width {NumberAnimation {duration:strip.look.pace;easing.type:Easing.OutCubic}}
                Photo {
                    // Fixed width, so a slice uncovers its picture instead of rescaling it.
                    property bool seen:false
                    width:strip.wide;height:parent.height;anchors.horizontalCenter:parent.horizontalCenter
                    bin:strip.view.shell.bin;file:seen||frame.near?frame.modelData.image:"";sourceSize.width:720
                    onStatusChanged:if(status===Image.Ready)seen=true
                    opacity:status===Image.Ready?1:0
                    Behavior on opacity {NumberAnimation {duration:strip.look.pace*.5}}
                }
                Rectangle {
                    anchors.fill:parent;color:strip.look.bg
                    opacity:!frame.away||over.hovered?0:Math.min(.7,.28+Math.abs(frame.away)*.09)
                    Behavior on opacity {NumberAnimation {duration:strip.look.pace*.6}}
                }
                HoverHandler {id:over;cursorShape:Qt.PointingHandCursor}
                TapHandler {onTapped:{if(frame.away)strip.index=frame.index;else strip.view.apply()}}
            }
        }
        Text {
            anchors.centerIn:parent;visible:!strip.count
            text:strip.view.loading?"Loading…":"Nothing matches “"+query.text+"”"
            textFormat:Text.PlainText;color:strip.look.muted;font.family:strip.look.family;font.pixelSize:14
        }
        WheelHandler {
            acceptedDevices:PointerDevice.Mouse|PointerDevice.TouchPad
            property real travel:0
            onWheel:e=>{
                travel+=e.angleDelta.y||e.angleDelta.x
                if(Math.abs(travel)>=120){strip.step(travel>0?-1:1);travel=0}
            }
        }
    }
    component Link: Text {
        id:link
        property bool active:false
        signal picked()
        color:active||over.hovered?strip.look.accent:strip.look.muted
        font.family:strip.look.family;font.pixelSize:13;font.weight:500
        HoverHandler {id:over;cursorShape:Qt.PointingHandCursor}
        TapHandler {onTapped:link.picked()}
    }
    RowLayout {
        x:24;y:film.y+film.height+8;width:parent.width-48;height:44;spacing:20
        Text {
            text:strip.view.error||(strip.view.busy?"Applying…":strip.view.selection?.name??"")
            textFormat:Text.PlainText;elide:Text.ElideRight;Layout.maximumWidth:parent.width*.5
            color:strip.look.ink;font.family:strip.look.family;font.pixelSize:strip.view.error?13:20;font.weight:600
        }
        TextField {
            id:query
            Layout.fillWidth:true;leftPadding:0;background:null
            placeholderText:"Type to search";placeholderTextColor:Qt.alpha(strip.look.ink,.42)
            color:strip.look.accent;font.family:strip.look.family;font.pixelSize:13
            onTextChanged:strip.index=0
            Keys.onPressed:e=>{
                if(e.key===Qt.Key_Escape)strip.view.shell.panel=""
                else if(e.key===Qt.Key_Return||e.key===Qt.Key_Enter)strip.view.apply()
                else if([Qt.Key_Left,Qt.Key_Up,Qt.Key_Backtab].includes(e.key))strip.step(-1)
                else if([Qt.Key_Right,Qt.Key_Down,Qt.Key_Tab].includes(e.key))strip.step(1)
                else return
                e.accepted=true
            }
        }
        Link {text:strip.view.walls?"Themes":"Wallpapers";onPicked:strip.view.shell.show(strip.view.walls?"themes":"walls")}
        Link {text:"Customize";onPicked:strip.view.customize()}
        Link {visible:!strip.view.walls;text:"Chrome";onPicked:strip.view.chrome()}
    }
    Row {
        visible:strip.view.walls;x:24;y:film.y+film.height+56;spacing:20
        Text {text:"Colors";color:strip.look.ink;font.family:strip.look.family;font.pixelSize:13;font.weight:500}
        Repeater {
            model:[["automatic","From wallpaper"],["original","From theme"],["custom","Keep current"]]
            Link {required property var modelData;text:modelData[1];active:strip.view.mode===modelData[0];onPicked:strip.view.mode=modelData[0]}
        }
    }
}
