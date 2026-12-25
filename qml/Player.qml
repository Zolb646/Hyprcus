import QtQuick
import QtQuick.Layouts
import QtQuick.Controls
import Quickshell.Widgets

ColumnLayout {
    id: view
    required property var shell
    property bool full: false
    // The island's page: a large cover with everything else beside it.
    property bool wide: false
    // The same page for a side edge: the cover on top, everything else under it.
    property bool upright: false
    readonly property bool roomy: wide||upright
    // Lets the bars listen to the output; only a visible page should.
    property bool live: false
    property var look: shell.look
    readonly property var player: shell.player
    property bool dragging: false
    readonly property bool sung: roomy&&shell.day.lyrics
    Binding {target:view.shell.lyrics;property:"wanted";value:view.sung&&view.live;when:view.roomy}
    spacing: 8
    component Word: Text {
        color:view.look.ink;font.family:view.look.family;font.pixelSize:14
        elide:Text.ElideRight;textFormat:Text.PlainText
    }
    component Key: Rectangle {
        id:key
        required property string glyph
        property bool main:false
        signal pressed()
        implicitWidth:view.roomy?(main?48:42):main?44:36;implicitHeight:implicitWidth;radius:width/2
        Accessible.role:Accessible.Button
        color:main?view.look.accent:over.hovered?view.look.wash:"transparent"
        Text {
            anchors.centerIn:parent;text:key.glyph;font.family:view.look.symbols;font.pixelSize:view.roomy?28:24
            color:key.main?view.look.onAccent:view.look.ink
        }
        HoverHandler {id:over;cursorShape:Qt.PointingHandCursor}
        TapHandler {onTapped:key.pressed()}
    }
    component Transport: RowLayout {
        spacing:view.roomy?14:4
        Key {glyph:"\ue045";Accessible.name:"Previous";visible:!!view.player?.canGoPrevious;onPressed:view.player?.previous()}
        Key {glyph:view.player?.isPlaying?"\ue034":"\ue037";Accessible.name:"Play or pause";main:true;visible:!!view.player?.canPause||!!view.player?.canPlay;onPressed:view.player?.togglePlaying()}
        Key {glyph:"\ue044";Accessible.name:"Next";visible:!!view.player?.canGoNext;onPressed:view.player?.next()}
    }
    component Scrub: RowLayout {
        id:scrub
        readonly property int thick:view.roomy?4:6
        spacing:10
        Word {text:view.shell.stamp(seek.value);color:view.look.muted;font.pixelSize:12}
        Slider {
            id:seek
            Layout.fillWidth:true;from:0;to:Math.max(1,view.player?.length??1)
            onPressedChanged:{
                if(!pressed&&view.dragging&&view.shell.canScrub)view.player.position=value
                view.dragging=pressed
            }
            Timer {interval:500;repeat:true;triggeredOnStart:true;running:seek.visible&&!seek.pressed;onTriggered:seek.value=view.player?.position??0}
            background:Rectangle {
                x:seek.leftPadding;y:(seek.height-height)/2;width:seek.availableWidth;height:scrub.thick;radius:height/2;color:view.roomy?view.look.line:view.look.raised
                Rectangle {width:parent.width*seek.visualPosition;height:parent.height;radius:height/2;color:view.look.accent}
            }
            handle:Rectangle {
                width:view.roomy?12:14;height:width;radius:width/2;color:view.look.ink
                x:seek.leftPadding+seek.visualPosition*(seek.availableWidth-width);y:(seek.height-height)/2
                opacity:!view.roomy||seek.pressed||grip.hovered?1:0
                Behavior on opacity {NumberAnimation {duration:view.look.pace*.3}}
            }
            HoverHandler {id:grip;enabled:view.roomy;cursorShape:Qt.PointingHandCursor}
        }
        Word {
            text:view.roomy?"\u2212"+view.shell.stamp((view.player?.length??0)-seek.value):view.shell.stamp(view.player?.length)
            color:view.look.muted;font.pixelSize:12
        }
    }
    GridLayout {
        Layout.fillWidth:true;columns:view.upright?1:3
        columnSpacing:view.wide?22:14;rowSpacing:14
        ClippingRectangle {
            Layout.alignment:Qt.AlignHCenter
            Layout.preferredWidth:view.upright?(view.sung?132:view.width):view.wide?136:view.full?92:60;Layout.preferredHeight:Layout.preferredWidth
            radius:Math.min(view.roomy?20:14,view.look.round);color:view.look.raised
            Text {anchors.centerIn:parent;text:"\ue405";font.family:view.look.symbols;font.pixelSize:view.roomy?44:28;color:view.look.accent}
            Image {anchors.fill:parent;source:view.player?.trackArtUrl??"";sourceSize.width:view.upright?600:view.wide?300:200;fillMode:Image.PreserveAspectCrop;asynchronous:true}
        }
        ColumnLayout {
            Layout.fillWidth:true;spacing:view.roomy?8:3
            RowLayout {
                Layout.fillWidth:true;spacing:18
                ColumnLayout {
                    Layout.fillWidth:true;spacing:3
                    Word {Layout.fillWidth:true;text:view.shell.title;font.pixelSize:view.roomy?20:view.full?18:15;font.weight:600}
                    Word {Layout.fillWidth:true;text:view.player?.trackArtist||view.player?.identity||"";font.pixelSize:view.roomy?14:13;color:view.look.muted}
                }
                Key {
                    visible:view.roomy;glyph:"\uec0b";Accessible.name:"Lyrics"
                    color:view.sung?Qt.alpha(view.look.ink,.18):"transparent"
                    onPressed:view.shell.day.setLyrics(!view.sung)
                }
                Loader {
                    visible:view.wide
                    Component.onCompleted:if(view.wide)setSource("Meter.qml",{
                        node:Qt.binding(()=>view.shell.sink),live:Qt.binding(()=>view.live&&!!view.shell.playing),
                        tint:Qt.binding(()=>view.look.accent),tall:30,count:9
                    })
                }
            }
            Scrub {visible:view.roomy&&view.shell.canScrub;Layout.fillWidth:true}
            Transport {visible:view.roomy;Layout.alignment:Qt.AlignHCenter}
        }
        Transport {visible:!view.roomy}
    }
    ListView {
        id:words
        visible:view.sung;Layout.fillWidth:true;Layout.topMargin:6
        Layout.preferredHeight:count?view.upright?132:104:28
        clip:true;interactive:false;spacing:8
        model:view.shell.lyrics.lines
        preferredHighlightBegin:height/2-14;preferredHighlightEnd:height/2+14
        highlightRangeMode:ListView.StrictlyEnforceRange;highlightMoveDuration:view.look.pace*.8
        Timer {
            interval:200;repeat:true;triggeredOnStart:true;running:view.sung&&view.live&&words.count>0
            onTriggered:words.currentIndex=view.shell.lyrics.lineAt(view.player?.position??0)
        }
        Word {
            visible:!words.count;width:words.width;horizontalAlignment:Text.AlignHCenter
            text:view.shell.lyrics.note;color:view.look.muted;font.pixelSize:13
        }
        delegate:Word {
            id:line
            required property var modelData
            readonly property bool here:ListView.isCurrentItem
            width:ListView.view.width;horizontalAlignment:Text.AlignHCenter
            wrapMode:Text.Wrap;maximumLineCount:2
            text:modelData.text;font.pixelSize:17;font.weight:600
            color:here?view.look.ink:view.look.muted;opacity:here?1:.5
            Behavior on opacity {NumberAnimation {duration:view.look.pace*.5}}
            TapHandler {enabled:view.shell.canScrub;onTapped:view.player.position=line.modelData.at}
        }
    }
    Scrub {visible:view.full&&!view.roomy&&view.shell.canScrub;Layout.fillWidth:true}
}
