import QtQuick
import QtQuick.Controls
import QtQuick.Layouts
import Quickshell
import Quickshell.Io

Rectangle {
    id: view
    required property var shell
    property bool embedded: false
    // In the notch the panel wears the colors and font of the theme under the selection.
    readonly property var look: embedded&&!walls&&selection?.theme?trial:home
    property var home: shell.look
    readonly property bool loading: request.running
    readonly property bool busy: shell.applying
    property Look trial: Look {theme:view.shell.look.island(view.selection?.theme??view.shell.t)}
    readonly property var wanted: [strip.wantedWidth,strip.wantedHeight]
    readonly property bool walls: shell.panel==="walls"
    readonly property bool full: shell.panel==="overview"
    readonly property string current: Quickshell.env("HC_KEY")
    property var items: []
    property var results: items.filter(x=>x.name.toLowerCase().includes((embedded?strip.text:query.text).trim().toLowerCase()))
    readonly property var selection: results[embedded?strip.index:grid.currentIndex]
    readonly property color tint: look.accent
    property string mode: shell.t.color_mode
    property string error: ""
    color:embedded?"transparent":look.bg
    radius:full?0:look.round
    border.width:full||embedded?0:1
    border.color:look.line
    width:embedded||full?parent.width:Math.min(parent.width-24,walls?884:428)
    height:embedded||full?parent.height:Math.min(parent.height-24,walls?326:193+Math.min(5,results.length)*62)
    anchors.horizontalCenter:parent.horizontalCenter
    anchors.bottom:parent.bottom
    anchors.bottomMargin:full||embedded?0:walls?32:Math.max(12,(parent.height-height)/2)
    property bool pending:false
    readonly property bool resting:strip.resting
    readonly property bool browsed:strip.browsed&&resting
    // Owned by the picker, so a delayed open cannot outlive it.
    Timer {id:soon;interval:0;running:view.embedded;onTriggered:view.open()}
    function open(){
        if(request.running){pending=true;return}
        if(embedded)strip.open()
        else {query.clear();query.forceActiveFocus()}
        error=""
        items=[]
        request.command=[shell.bin,walls?"pictures":"catalog"]
        request.running=true
    }
    function browse(wheel){strip.browse(wheel)}
    function swap(){strip.swap()}
    function customize(){
        shell.run([shell.bin,"edit",walls?current:(selection?.key??current)])
        shell.panel=""
    }
    function chrome(){
        shell.run([shell.bin,"chrome"])
        shell.panel=""
    }
    function apply(){
        if(!selection || busy)return
        let args=[shell.bin,"apply",walls?current:selection.key]
        if(walls){
            const settings=Object.assign({},shell.t)
            for(const k of ["wallpaper","screenshot","color_mode"])delete settings[k]
            if(mode==="original")delete settings.palette
            for(const k in settings)args.push("--set",k+"="+JSON.stringify(settings[k]))
            args.push("--wallpaper",selection.image,"--set","color_mode="+mode)
        }
        error=""
        shell.apply(args)
    }
    Process {
        id:request
        onExited:if(view.pending){view.pending=false;soon.start()}
        stdout:StdioCollector {onStreamFinished:{
            if(!text||view.pending)return
            view.items=JSON.parse(text).map(x=>typeof x==="string"?
                {image:x,name:(x.match(/\/themes\/([^/]+)\/wallpaper\.[^/]+$/)?.[1]??x.split("/").pop()).replace(/\.[^.]+$/,"").replace(/[_-]+/g," "),key:x}:
                Object.assign({},x,{name:x.theme.name}))
            const at=Math.max(0,view.results.findIndex(x=>view.walls?x.image===view.shell.t.wallpaper:x.key===view.current))
            strip.index=at
            grid.currentIndex=at
            grid.positionViewAtIndex(grid.currentIndex,GridView.Contain)
        }}
        stderr:StdioCollector {onStreamFinished:if(text)view.error=text}
    }
    Connections {
        target:view.shell
        function onApplyErrorChanged(){if(view.shell.applyError)view.error=view.shell.applyError}
    }
    Filmstrip {id:strip;anchors.fill:parent;view:view;visible:view.embedded}
    MouseArea {anchors.fill:parent;visible:!view.embedded;onClicked:query.forceActiveFocus()}
    component LabelText: Text {
        color:view.look.ink;font.family:view.look.family;font.pixelSize:14;elide:Text.ElideRight;textFormat:Text.PlainText
    }
    component Link: Rectangle {
        id:link
        required property string label
        property bool active:false
        signal picked()
        implicitWidth:word.width+24;implicitHeight:34;radius:Math.min(10,view.look.round)
        color:active?view.tint:over.hovered?view.look.raised:"transparent"
        LabelText {id:word;anchors.centerIn:parent;text:link.label;font.pixelSize:13;font.weight:600;color:link.active?view.look.onAccent:over.hovered?view.look.ink:view.look.muted}
        HoverHandler {id:over;cursorShape:Qt.PointingHandCursor}
        TapHandler {onTapped:link.picked()}
    }
    ColumnLayout {
        visible:!view.embedded
        anchors.fill:parent;anchors.margins:view.full?Math.max(30,view.width*.055):20;spacing:14
        RowLayout {
            Layout.fillWidth:true
            LabelText {text:view.walls?"Wallpapers":view.full?"Appearance":"Themes";font.pixelSize:view.full?32:21;font.weight:600;Layout.fillWidth:true}
            Link {visible:view.full;label:"Chrome";onPicked:view.chrome()}
            Link {label:view.walls?"Themes":"Wallpapers";onPicked:view.shell.show(view.walls?"themes":"walls")}
            Link {label:view.full||view.walls?"Customize":"Gallery";onPicked:{
                if(view.full||view.walls)view.customize()
                else view.shell.show("overview")
            }}
        }
        TextField {
            id:query;Layout.fillWidth:true;Layout.preferredHeight:40
            placeholderText:view.walls?"Find a wallpaper…":"Find a theme…"
            placeholderTextColor:view.look.muted;color:view.look.ink;font.family:view.look.family;font.pixelSize:14;leftPadding:14
            background:Rectangle{color:view.look.raised;radius:Math.min(11,view.look.round)}
            onTextChanged:grid.currentIndex=0
            Keys.onPressed:e=>{
                if(e.key===Qt.Key_Escape){view.shell.panel="";e.accepted=true;return}
                if(e.key===Qt.Key_Return||e.key===Qt.Key_Enter){view.apply();e.accepted=true;return}
                const step=({[Qt.Key_Left]:-1,[Qt.Key_Right]:1,[Qt.Key_Up]:-grid.cols,[Qt.Key_Down]:grid.cols})[e.key]
                if(step!==undefined && view.results.length){
                    grid.currentIndex=Math.max(0,Math.min(view.results.length-1,grid.currentIndex+step))
                    grid.positionViewAtIndex(grid.currentIndex,GridView.Contain)
                    e.accepted=true
                }
            }
        }
        GridView {
            id:grid
            Layout.fillWidth:true;Layout.fillHeight:true;clip:true
            readonly property int cols:view.full?Math.max(1,Math.min(3,Math.floor(width/420),view.results.length)):view.walls?Math.max(1,Math.floor(width/195)):1
            model:view.embedded?[]:view.results;cellWidth:Math.floor(width/cols)
            cellHeight:view.full?Math.min(height,cellWidth*.5625+66):view.walls?134:62
            boundsBehavior:Flickable.StopAtBounds
            LabelText {anchors.centerIn:parent;visible:!grid.count;text:request.running?"Loading…":"No matches";color:view.look.muted}
            delegate:Rectangle {
                id:tile
                required property var modelData
                required property int index
                readonly property bool large:view.full||view.walls
                width:grid.cellWidth-6;height:grid.cellHeight-6;radius:Math.min(16,view.look.round)
                color:GridView.isCurrentItem?view.look.raised:hover.hovered?view.look.wash:"transparent"
                border.width:2;border.color:GridView.isCurrentItem?view.tint:"transparent"
                Photo {
                    id:picture;x:7;y:7
                    width:tile.large?parent.width-14:74;height:tile.large?parent.height-(view.full?62:40):42
                    bin:view.shell.bin;file:tile.modelData.image
                    sourceSize.width:view.full?1400:390
                }
                LabelText {
                    x:tile.large?13:96
                    y:tile.large?picture.height+13:(parent.height-height)/2
                    width:parent.width-x-(view.walls?12:116)
                    text:tile.modelData.name;font.weight:600;font.pixelSize:view.full?20:14
                }
                Row {
                    visible:!view.walls;spacing:4;anchors.right:parent.right;anchors.rightMargin:14
                    y:tile.large?parent.height-33:22
                    Repeater {model:tile.modelData.theme?.palette??[]
                        Rectangle{required property string modelData;width:12;height:12;radius:6;color:modelData;border.color:view.look.line}}
                }
                HoverHandler {id:hover;cursorShape:Qt.PointingHandCursor}
                TapHandler {onTapped:{grid.currentIndex=tile.index;view.apply()}}
            }
        }
        RowLayout {
            Layout.fillWidth:true
            Repeater {
                model:view.walls?["original","automatic","custom"]:[]
                Link {required property string modelData;label:({original:"Theme colors",automatic:"From wallpaper",custom:"Keep current"})[modelData];active:view.mode===modelData;onPicked:view.mode=modelData}
            }
            LabelText {Layout.fillWidth:true;color:view.error?view.look.accent:view.look.muted;text:view.error||(view.busy?"Applying…":view.walls?"":"↑ ↓   Browse      Enter   Apply      Esc   Close");font.pixelSize:12}
            Link {visible:view.full;label:"Apply theme";active:true;onPicked:view.apply()}
        }
    }
}
