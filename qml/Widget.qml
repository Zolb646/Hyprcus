import QtQuick
import Quickshell.Hyprland
import Quickshell.Io

// The desktop widget. It looks for widgets other programs drew and takes a free spot, or hides.
Column {
    id: widget
    required property var shell
    required property date now
    required property string output
    // False on the monitors that only carry the wallpaper.
    property bool here: true
    readonly property string kind: shell.t.desktop
    readonly property bool wanted: here&&kind!=="none"&&(kind!=="media"||!!shell.player)
    onWantedChanged:if(wanted)look.running=true
    // Null until the first look, so it never flashes over another widget.
    property var others: null
    readonly property var spot: {
        if(!others||!parent)return null
        const gap=24,side=110,w=width,h=height,right=parent.width-w-side,low=parent.height-h-side
        const spots=[[right,(parent.height-h)/2],[side,(parent.height-h)/2],[right,side],[side,side],[right,low],[side,low]]
        return spots.find(([x,y])=>!others.some(o=>x<o.x+o.w+gap&&x+w+gap>o.x&&y<o.y+o.h+gap&&y+h+gap>o.y))??null
    }
    // Hidden by opacity, because an invisible column has no size to place.
    visible:wanted
    opacity:spot?1:0
    x:spot?spot[0]:0
    y:spot?spot[1]:0
    function read(text) {
        try {
            const screen=JSON.parse(text)[output],at=Hyprland.monitors.values.find(m=>m.name===output)
            const layers=[...(screen?.levels["0"]??[]),...(screen?.levels["1"]??[])]
            // Layers that fill the screen are wallpapers.
            others=layers.filter(o=>!o.namespace.startsWith("hyprcus-")&&!(o.w>=parent.width*.9&&o.h>=parent.height*.9))
                .map(o=>({x:o.x-(at?.x??0),y:o.y-(at?.y??0),w:o.w,h:o.h}))
        } catch(e) {others=others??[]}
    }
    Process {
        id:look
        command:["hyprctl","layers","-j"]
        running:widget.wanted
        stdout:StdioCollector {onStreamFinished:widget.read(text)}
    }
    // A new layer gets its size a moment after it opens, and a closed one stays listed while it fades.
    Timer {id:settle;interval:400;onTriggered:look.running=true}
    Timer {id:recheck;interval:2000;onTriggered:look.running=true}
    Connections {
        target:Hyprland
        enabled:widget.wanted
        function onRawEvent(event) {if(["openlayer","closelayer"].includes(event.name)&&!event.data.startsWith("hyprcus-")) {settle.restart();recheck.restart()}}
    }
    Text {text:Qt.formatDateTime(widget.now,"dddd   d MMMM").toUpperCase();font.letterSpacing:2;color:widget.shell.fg}
    Text {
        text:widget.kind==="stats"?"RAM   "+widget.shell.ram:widget.kind==="media"?widget.shell.title.slice(0,22):Qt.formatDateTime(widget.now,"HH:mm")
        font.pixelSize:widget.kind==="clock"?72:32;color:widget.shell.fg;font.weight:300;textFormat:Text.PlainText
    }
}
