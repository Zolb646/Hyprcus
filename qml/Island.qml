import QtQuick
import QtQuick.Controls
import QtQuick.Layouts
import Quickshell
import Quickshell.Wayland
import Quickshell.Io

PanelWindow {
    id: island
    required property var shell
    readonly property var player:shell.player
    readonly property var t:shell.t
    readonly property bool media:!!player && t.island_content!=="levels"
    readonly property bool playing:!!player?.isPlaying
    readonly property var look:shell.look
    readonly property bool motion:t.speed>0&&t.island_motion!=="off"
    property bool expanded:false
    property bool peek:false
    property string level:""
    property real amount:0
    property bool ready:false
    property bool dragging:false
    readonly property bool detail:media&&(peek||expanded)&&!level
    readonly property real factor:t.island_size/100
    readonly property bool side:["left","right"].includes(t.island)
    readonly property int span:level?254:detail?(expanded?382:332):playing?264:46
    readonly property int depth:detail?(expanded?157:77):46
    visible:!shell.notch&&t.island!=="off"&&!shell.panel&&(media||!!level)
    // Without this the compositor picks whichever monitor has the focus.
    screen:shell.main
    color:"transparent"
    exclusionMode:ExclusionMode.Ignore
    WlrLayershell.layer:WlrLayer.Overlay
    WlrLayershell.namespace:shell.ns+"-island"
    anchors {top:t.island==="top";bottom:t.island==="bottom";left:t.island==="left";right:t.island==="right"}
    margins {top:8;bottom:8;left:8;right:8}
    implicitWidth:Math.ceil(416*factor)
    implicitHeight:Math.ceil(186*factor)
    mask:Region {item:hit}
    function osd(label,n){
        if(!ready||t.island==="off"||t.island_content==="media"||shell.panel)return
        level=label;amount=n;hide.restart()
    }
    Timer {interval:1250;running:true;onTriggered:island.ready=true}
    Timer {id:hide;interval:1550;onTriggered:island.level=""}
    Timer {id:open;interval:150;onTriggered:island.peek=true}
    Timer {id:close;interval:1200;onTriggered:{if(island.dragging){restart();return}island.peek=false;island.expanded=false}}
    onVisibleChanged:if(!visible){peek=false;expanded=false;open.stop();close.stop()}
    onPlayerChanged:{peek=false;expanded=false}
    Connections {
        target:island.shell.sink?.audio??null
        function onVolumeChanged(){island.osd("Volume",Math.round(100*island.shell.sink.audio.volume))}
        function onMutedChanged(){island.osd("Volume",island.shell.sink.audio.muted?0:Math.round(100*island.shell.sink.audio.volume))}
    }
    FileView {
        path:Quickshell.env("XDG_RUNTIME_DIR")+"/hyprcus-brightness"
        watchChanges:true
        printErrors:false
        onFileChanged:reload()
        onLoaded:{
            const m=text().match(/Brightness\s+(\d+)%/)
            if(m)island.osd("Brightness",Number(m[1]))
        }
    }
    component Word:Text {
        color:island.look.ink;font.family:island.look.family;font.pixelSize:14;font.weight:600
        elide:Text.ElideRight;textFormat:Text.PlainText
    }
    component Button:Rectangle {
        id:btn
        required property string icon
        signal trigger()
        implicitWidth:34;implicitHeight:34;radius:17
        color:over.hovered?island.look.accent:island.look.wash
        Word {anchors.centerIn:parent;font.family:"Material Symbols Rounded";font.pixelSize:21;text:btn.icon;color:over.hovered?island.look.onAccent:island.look.ink}
        HoverHandler {id:over;cursorShape:Qt.PointingHandCursor}
        TapHandler {onTapped:btn.trigger()}
    }
    Item {
        id:hit
        width:island.span*island.factor;height:island.depth*island.factor
        x:island.side?(island.t.island==="left"?0:parent.width-width):(parent.width-width)/2
        y:island.side?(parent.height-height)/2:island.t.island==="top"?0:parent.height-height
        Behavior on width {NumberAnimation{duration:island.motion?255:0;easing.type:island.t.island_motion==="spring"?Easing.OutBack:Easing.OutCubic;easing.overshoot:.75}}
        Behavior on height {NumberAnimation{duration:island.motion?220:0;easing.type:Easing.OutCubic}}
        HoverHandler {onHoveredChanged:{
            if(hovered){close.stop();open.restart()}else{open.stop();close.restart()}
        }}
        Rectangle {
            width:hit.width/island.factor;height:hit.height/island.factor
            scale:island.factor;transformOrigin:Item.TopLeft
            radius:Math.min(height/2,island.look.round*1.25)
            color:island.look.bg;border.color:island.look.line
            clip:true
            MouseArea {
                anchors.fill:parent;acceptedButtons:Qt.LeftButton|Qt.RightButton|Qt.MiddleButton
                onClicked:e=>{
                    if(e.button===Qt.RightButton)island.shell.show("themes")
                    else if(e.button===Qt.MiddleButton)island.player?.togglePlaying()
                    else {island.expanded=!island.expanded;island.peek=island.expanded}
                }
            }
            RowLayout {
                anchors.fill:parent;anchors.margins:15;visible:!!island.level
                Word {text:island.level;font.pixelSize:12}
                Rectangle {Layout.fillWidth:true;height:5;radius:3;color:island.look.raised
                    Rectangle {width:parent.width*Math.min(1,island.amount/100);height:5;radius:3;color:island.look.accent}}
                Word {text:island.amount+"%";font.pixelSize:12}
            }
            RowLayout {
                visible:!island.level
                x:island.detail?13:7;y:island.detail?12:7;width:parent.width-2*x;spacing:10
                Rectangle {
                    Layout.preferredHeight:island.detail?52:32;Layout.preferredWidth:height
                    color:island.shell.t.palette[1];radius:10
                    Word {anchors.centerIn:parent;font.family:"Material Symbols Rounded";font.pixelSize:20;text:"\ue405";color:island.look.accent}
                    Image {anchors.fill:parent;sourceSize.width:128;source:island.player?.trackArtUrl??"";fillMode:Image.PreserveAspectCrop;asynchronous:true}
                }
                ColumnLayout {
                    visible:island.detail||island.playing
                    Layout.fillWidth:true;spacing:3
                    Word {Layout.fillWidth:true;text:island.shell.title}
                    Word {Layout.fillWidth:true;visible:island.detail;text:island.player?.trackArtist??"";font.pixelSize:12;color:island.look.muted}
                }
                Row {
                    visible:!island.detail&&island.playing;spacing:3
                    Repeater {model:4
                        Rectangle {
                            required property int index
                            width:3;height:16;radius:2;color:island.look.accent
                            SequentialAnimation on scale {
                                running:island.visible&&island.motion&&island.playing&&!island.detail;loops:Animation.Infinite
                                NumberAnimation {to:.35;duration:180+index*45}
                                NumberAnimation {to:1;duration:240+index*37}
                            }
                        }
                    }
                }
                Button {visible:island.detail&&!!island.player?.canGoPrevious;icon:"\ue045";onTrigger:island.player?.previous()}
                Button {visible:island.detail;icon:island.playing?"\ue034":"\ue037";onTrigger:island.player?.togglePlaying()}
                Button {visible:island.detail&&!!island.player?.canGoNext;icon:"\ue044";onTrigger:island.player?.next()}
            }
            Column {
                visible:island.expanded&&!island.level;anchors.horizontalCenter:parent.horizontalCenter;y:69;width:parent.width-36
                Slider {
                    id:seek;width:parent.width;height:35;enabled:island.shell.canScrub
                    from:0;to:Math.max(1,island.player?.length??1)
                    onPressedChanged:{
                        if(!pressed&&island.dragging&&enabled)island.player.position=value
                        island.dragging=pressed
                    }
                    handle:Rectangle {x:seek.leftPadding+seek.visualPosition*(seek.availableWidth-width);y:(seek.height-height)/2;width:12;height:12;radius:6;color:island.look.ink}
                    Timer {interval:500;running:seek.visible&&island.visible&&!seek.pressed;repeat:true;triggeredOnStart:true;onTriggered:seek.value=island.player?.position??0}
                    background:Rectangle {x:seek.leftPadding;y:seek.height/2-2;width:seek.availableWidth;height:4;radius:2;color:island.look.raised
                        Rectangle {height:4;radius:2;width:parent.width*seek.visualPosition;color:island.look.accent}}
                }
                RowLayout {
                    width:parent.width
                    Word {text:island.shell.canScrub?island.shell.stamp(seek.value)+" / "+island.shell.stamp(seek.to):island.player?.identity??"";Layout.fillWidth:true;font.pixelSize:12}
                    Button {icon:"\ue40a";onTrigger:island.shell.show("themes")}
                    Button {icon:"\ue3bc";onTrigger:island.shell.show("walls")}
                    Button {icon:"\ue429";onTrigger:island.shell.show("controls")}
                }
            }
        }
    }
}
