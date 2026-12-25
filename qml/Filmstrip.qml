import QtQuick
import QtQuick.Controls
import QtQuick.Layouts
import Quickshell.Widgets

// Pictures in a strip of film. The selected one opens up, the rest stay slices.
// On a side edge the strip runs down instead of across.
Item {
    id: strip
    required property var view
    property alias text: query.text
    property int index: 0
    readonly property var look: view.look
    readonly property int count: view.results.length
    readonly property bool upright: view.shell.vertical
    // Sizes along the strip, and across it.
    readonly property int slice: upright?44:76
    readonly property int wide: upright?158:352
    readonly property int gap: 8
    readonly property int tall: upright?280:198
    readonly property int captions: upright?104+(view.walls?76:0):66+(view.walls?38:0)
    readonly property real length: upright?film.height:film.width
    // At the bottom edge the pictures move down, so they stay where the pointer rests.
    readonly property bool low: view.shell.edge==="bottom"
    readonly property real words: low&&!upright?12:film.y+film.height+8
    readonly property real total: count ? wide+(count-1)*(slice+gap) : wide
    readonly property real origin: total<=length ? (length-total)/2
        : Math.max(length-total,Math.min(0,length/2-wide/2-index*(slice+gap)))
    readonly property real wantedWidth: upright?320:Math.max(640,Math.min(920,wide+(view.items.length-1)*(slice+gap)+40))
    readonly property real wantedHeight: upright?Math.min(Screen.height-80,20+wide+(Math.max(3,Math.min(8,view.items.length))-1)*(slice+gap)+captions):20+tall+captions
    // Where the pointer rested when the strip opened or was last browsed. While it stays there a click
    // means the selected picture, even when a slice has slid under it, as on the side edges.
    property var rest: null
    readonly property bool resting: {
        const p=pointer.point.scenePosition
        return !pointer.hovered||!rest||Math.hypot(p.x-rest.x,p.y-rest.y)<8
    }
    HoverHandler {id:pointer;onHoveredChanged:if(hovered&&!strip.rest)strip.settle()}
    function settle() { rest=pointer.hovered?Qt.point(pointer.point.scenePosition.x,pointer.point.scenePosition.y):null }
    property bool browsed: false
    function open() { settle(); browsed=false; query.clear(); index=0; query.forceActiveFocus() }
    function step(n) { if(count)index=Math.max(0,Math.min(count-1,index+n)) }
    property real travel: 0
    function browse(wheel) {
        settle()
        browsed=true
        travel+=wheel.angleDelta.y||wheel.angleDelta.x
        if(Math.abs(travel)>=120){step(travel>0?-1:1);travel=0}
    }
    function swap() { view.shell.show(view.walls?"themes":"walls") }
    onCountChanged: index=Math.max(0,Math.min(index,count-1))

    // The strip opens under a pointer that rests at the screen edge, above the pictures.
    // Browsing, applying and swapping all work from there, without moving it.
    MouseArea {
        anchors.fill:parent;acceptedButtons:Qt.LeftButton|Qt.RightButton
        onWheel:e=>strip.browse(e)
        onClicked:e=>{
            if(e.button===Qt.RightButton)strip.swap()
            else if(strip.resting||e.y>=film.y&&e.y<film.y+film.height)strip.view.apply()
        }
    }
    Item {
        id: film
        x:20;y:strip.low?parent.height-20-height:20;width:parent.width-40;height:strip.upright?Math.max(strip.wide,parent.height-20-strip.captions):strip.tall;clip:true
        Repeater {
            model:strip.view.results
            ClippingRectangle {
                id:frame
                required property var modelData
                required property int index
                readonly property int away: index-strip.index
                readonly property bool near: Math.abs(away)<8
                readonly property real start: strip.origin+index*(strip.slice+strip.gap)+(away>0?strip.wide-strip.slice:0)
                readonly property real extent: away?strip.slice:strip.wide
                x:strip.upright?0:start;y:strip.upright?start:0
                width:strip.upright?film.width:extent;height:strip.upright?extent:strip.tall
                radius:Math.min(18,Math.max(4,strip.look.round))
                color:strip.look.raised
                visible:near
                Behavior on x {NumberAnimation {duration:strip.look.pace;easing.type:Easing.OutCubic}}
                Behavior on y {NumberAnimation {duration:strip.look.pace;easing.type:Easing.OutCubic}}
                Behavior on width {enabled:!strip.upright;NumberAnimation {duration:strip.look.pace;easing.type:Easing.OutCubic}}
                Behavior on height {enabled:strip.upright;NumberAnimation {duration:strip.look.pace;easing.type:Easing.OutCubic}}
                Photo {
                    // A picture passed before it could load is dropped; a loaded one stays.
                    readonly property bool near:frame.near
                    onNearChanged:if(near)file=frame.modelData.image;else if(status!==Image.Ready)file=""
                    // Fixed width, so a slice uncovers its picture instead of rescaling it.
                    width:strip.upright?parent.width:strip.wide;height:strip.upright?strip.wide:parent.height;anchors.centerIn:parent
                    bin:strip.view.shell.bin;sourceSize.width:720
                    opacity:status===Image.Ready?1:0
                    Behavior on opacity {NumberAnimation {duration:strip.look.pace*.5}}
                }
                Rectangle {
                    anchors.fill:parent;color:strip.look.bg
                    opacity:!frame.away||over.hovered&&!strip.resting?0:Math.min(.7,.28+Math.abs(frame.away)*.09)
                    Behavior on opacity {NumberAnimation {duration:strip.look.pace*.6}}
                }
                HoverHandler {id:over;cursorShape:Qt.PointingHandCursor}
                MouseArea {anchors.fill:parent;onClicked:{if(!strip.resting)strip.index=frame.index;strip.view.apply()}}
            }
        }
        Text {
            anchors.centerIn:parent;visible:!strip.count
            text:strip.view.loading?"Loading…":"Nothing matches “"+query.text+"”"
            textFormat:Text.PlainText;color:strip.look.muted;font.family:strip.look.family;font.pixelSize:14
        }
    }
    component Link: Text {
        id:link
        property bool active:false
        signal picked()
        color:active||over.hovered?strip.look.accent:strip.look.muted
        font.family:strip.look.family;font.pixelSize:13;font.weight:500
        HoverHandler {id:over;cursorShape:Qt.PointingHandCursor}
        MouseArea {anchors.fill:parent;onClicked:link.picked()}
    }
    GridLayout {
        x:24;y:strip.words;width:parent.width-48;height:strip.upright?88:44
        columns:strip.upright?1:3;columnSpacing:20;rowSpacing:0
        Text {
            text:strip.view.error||(strip.view.busy?"Applying…":strip.view.selection?.name??"")
            textFormat:Text.PlainText;elide:Text.ElideRight;Layout.maximumWidth:parent.width*(strip.upright?1:.5)
            color:strip.look.ink;font.family:strip.look.family;font.pixelSize:strip.view.error?13:20;font.weight:600
        }
        TextField {
            id:query
            Layout.fillWidth:true;leftPadding:0;background:null
            placeholderText:"Scroll and click, or type";placeholderTextColor:strip.look.muted
            color:strip.look.accent;font.family:strip.look.family;font.pixelSize:13
            onTextChanged:strip.index=0
            Keys.onPressed:e=>{
                if(e.key===Qt.Key_Escape)strip.view.shell.panel=""
                else if(e.key===Qt.Key_Return||e.key===Qt.Key_Enter)strip.view.apply()
                else if([Qt.Key_Tab,Qt.Key_Backtab].includes(e.key))strip.swap()
                else if(strip.view.walls&&[Qt.Key_Up,Qt.Key_Down].includes(e.key))colors.step(e.key===Qt.Key_Up?-1:1)
                else if([Qt.Key_Left,Qt.Key_Up].includes(e.key))strip.step(-1)
                else if([Qt.Key_Right,Qt.Key_Down].includes(e.key))strip.step(1)
                else return
                e.accepted=true
            }
        }
        Row {
            spacing:20
            Link {text:"Customize";onPicked:strip.view.customize()}
            Link {visible:!strip.view.walls;text:"Chrome";onPicked:strip.view.chrome()}
        }
    }
    Flow {
        id:colors
        readonly property var modes: [["automatic","From wallpaper"],["original","From theme"],["custom","Keep current"]]
        function step(n) {
            const at=modes.findIndex(m=>m[0]===strip.view.mode)
            strip.view.mode=modes[(at+n+modes.length)%modes.length][0]
        }
        visible:strip.view.walls;x:24;y:strip.words+(strip.upright?94:48);width:parent.width-48;spacing:strip.upright?8:20
        Text {text:"Colors";color:strip.look.ink;font.family:strip.look.family;font.pixelSize:13;font.weight:500}
        Repeater {
            model:colors.modes
            Link {required property var modelData;text:modelData[1];active:strip.view.mode===modelData[0];onPicked:strip.view.mode=modelData[0]}
        }
    }
}
