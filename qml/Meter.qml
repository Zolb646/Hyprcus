import QtQuick
import Quickshell.Services.Pipewire

// Bars that follow what the output really plays: the newest level enters in the middle and moves outward.
// Loaded separately so a Quickshell build without peak monitoring only loses the bars.
// The bars step instead of gliding: a glide repaints at the screen's full rate for as long as music plays,
// and on a monitor wired to a second graphics card every repaint is copied between the cards.
Row {
    id: meter
    property var node
    property bool live: false
    property color tint: "white"
    property real tall: 16
    property int count: 5
    property real loudest: .1
    property var levels: []
    readonly property int middle: Math.floor(count/2)
    height: tall
    spacing: 3
    PwNodePeakMonitor {id:monitor;node:meter.node??null;enabled:meter.live}
    Timer {
        interval:70;repeat:true;running:meter.live
        onTriggered:{
            const peak=Math.max(0,...monitor.peaks)
            // Scale to the loudest recent moment, so quiet music still moves.
            meter.loudest=Math.max(.05,peak,meter.loudest*.985)
            meter.levels=[Math.pow(peak/meter.loudest,1.6),...meter.levels].slice(0,meter.middle+1)
        }
    }
    onLiveChanged:if(!live)levels=[]
    Repeater {
        model:meter.count
        Item {
            required property int index
            readonly property int away: Math.abs(index-meter.middle)
            width:3;height:meter.tall
            Rectangle {
                anchors.centerIn:parent;width:3;radius:1.5;color:meter.tint
                height:3+(meter.tall-3)*Math.min(1,(meter.levels[parent.away]??0)*(1-.4*parent.away/Math.max(1,meter.middle)))
            }
        }
    }
}
