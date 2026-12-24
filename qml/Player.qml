import QtQuick
import QtQuick.Layouts
import QtQuick.Controls
import Quickshell.Widgets

ColumnLayout {
    id: view
    required property var shell
    property bool full: false
    readonly property var look: shell.look
    readonly property var player: shell.player
    property bool dragging: false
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
        implicitWidth:main?44:36;implicitHeight:implicitWidth;radius:width/2
        color:main?view.look.accent:over.hovered?view.look.wash:"transparent"
        Text {
            anchors.centerIn:parent;text:key.glyph;font.family:view.look.symbols;font.pixelSize:24
            color:key.main?view.look.onAccent:view.look.ink
        }
        HoverHandler {id:over;cursorShape:Qt.PointingHandCursor}
        TapHandler {onTapped:key.pressed()}
    }
    RowLayout {
        Layout.fillWidth:true;spacing:14
        ClippingRectangle {
            Layout.preferredWidth:view.full?92:60;Layout.preferredHeight:Layout.preferredWidth
            radius:Math.min(14,view.look.round);color:view.look.raised
            Text {anchors.centerIn:parent;text:"\ue405";font.family:view.look.symbols;font.pixelSize:28;color:view.look.accent}
            Image {anchors.fill:parent;source:view.player?.trackArtUrl??"";sourceSize.width:200;fillMode:Image.PreserveAspectCrop;asynchronous:true}
        }
        ColumnLayout {
            Layout.fillWidth:true;spacing:3
            Word {Layout.fillWidth:true;text:view.shell.title;font.pixelSize:view.full?18:15;font.weight:600}
            Word {Layout.fillWidth:true;text:view.player?.trackArtist||view.player?.identity||"";font.pixelSize:13;color:view.look.muted}
        }
        RowLayout {
            spacing:4
            Key {glyph:"\ue045";visible:!!view.player?.canGoPrevious;onPressed:view.player?.previous()}
            Key {glyph:view.player?.isPlaying?"\ue034":"\ue037";main:true;visible:!!view.player?.canPause||!!view.player?.canPlay;onPressed:view.player?.togglePlaying()}
            Key {glyph:"\ue044";visible:!!view.player?.canGoNext;onPressed:view.player?.next()}
        }
    }
    RowLayout {
        visible:view.full&&view.shell.canScrub
        Layout.fillWidth:true;spacing:10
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
                x:seek.leftPadding;y:seek.height/2-3;width:seek.availableWidth;height:6;radius:3;color:view.look.raised
                Rectangle {width:parent.width*seek.visualPosition;height:6;radius:3;color:view.look.accent}
            }
            handle:Rectangle {width:14;height:14;radius:7;color:view.look.ink;x:seek.leftPadding+seek.visualPosition*(seek.availableWidth-width);y:(seek.height-height)/2}
        }
        Word {text:view.shell.stamp(view.player?.length);color:view.look.muted;font.pixelSize:12}
    }
}
