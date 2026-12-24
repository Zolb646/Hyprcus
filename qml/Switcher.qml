import QtQuick
import QtQuick.Controls
import QtQuick.Layouts
import Quickshell
import Quickshell.Io

Rectangle {
    id: view
    required property var shell
    readonly property bool walls: shell.panel==="walls"
    readonly property bool full: shell.panel==="overview"
    readonly property string current: Quickshell.env("HC_KEY")
    property var items: []
    property var results: items.filter(x=>x.name.toLowerCase().includes(query.text.trim().toLowerCase()))
    readonly property var selection: results[grid.currentIndex]
    readonly property color tint: selection?.theme?.palette[3] ?? shell.tint
    property string mode: shell.t.color_mode
    property string error: ""
    color:full?"#fa0b0d11":"#fc101217"
    radius:full?0:23
    border.color:full?"transparent":"#34363e"
    width:full?parent.width:Math.min(parent.width-24,walls?884:428)
    height:full?parent.height:Math.min(parent.height-24,walls?326:193+Math.min(5,results.length)*62)
    anchors.horizontalCenter:parent.horizontalCenter
    anchors.bottom:parent.bottom
    anchors.bottomMargin:full?0:walls?32:Math.max(12,(parent.height-height)/2)
    property bool pending:false
    function open(){
        if(request.running){pending=true;return}
        query.clear()
        error=""
        items=[]
        query.forceActiveFocus()
        request.command=[shell.bin,walls?"pictures":"catalog"]
        request.running=true
    }
    function apply(){
        if(!selection || job.running)return
        let args=[shell.bin,"apply",walls?current:selection.key]
        if(walls){
            const settings=Object.assign({},shell.t)
            for(const k of ["wallpaper","screenshot","color_mode"])delete settings[k]
            if(mode==="original")delete settings.palette
            for(const k in settings)args.push("--set",k+"="+JSON.stringify(settings[k]))
            args.push("--wallpaper",selection.image,"--set","color_mode="+mode)
        }
        job.command=args
        job.running=true
    }
    Process {
        id:request
        onExited:if(view.pending){view.pending=false;Qt.callLater(()=>view.open())}
        stdout:StdioCollector {onStreamFinished:{
            if(!text||view.pending)return
            view.items=JSON.parse(text).map(x=>typeof x==="string"?
                {image:x,name:x.split("/").pop(),key:x}:
                Object.assign({},x,{name:x.theme.name}))
            grid.currentIndex=Math.max(0,view.results.findIndex(x=>view.walls?x.image===view.shell.t.wallpaper:x.key===view.current))
            grid.positionViewAtIndex(grid.currentIndex,GridView.Contain)
        }}
        stderr:StdioCollector {onStreamFinished:if(text)view.error=text}
    }
    Process {
        id:job
        stderr:StdioCollector {onStreamFinished:if(text)view.error=text}
    }
    MouseArea {anchors.fill:parent;onClicked:query.forceActiveFocus()}
    component LabelText: Text {
        color:"#f3f4f9";font.pixelSize:14;elide:Text.ElideRight;textFormat:Text.PlainText
    }
    component Link: Rectangle {
        id:link
        required property string label
        property bool active:false
        signal picked()
        implicitWidth:word.width+24;implicitHeight:34;radius:10
        color:active?view.tint:over.hovered?"#383b44":"#20232b"
        LabelText {id:word;anchors.centerIn:parent;text:link.label;font.pixelSize:13;font.weight:600;color:link.active?"#08090d":"#eceef5"}
        HoverHandler {id:over;cursorShape:Qt.PointingHandCursor}
        TapHandler {onTapped:link.picked()}
    }
    ColumnLayout {
        anchors.fill:parent;anchors.margins:view.full?Math.max(30,view.width*.055):20;spacing:14
        RowLayout {
            Layout.fillWidth:true
            LabelText {text:view.walls?"Wallpapers":view.full?"Appearance":"Themes";font.pixelSize:view.full?32:21;font.weight:600;Layout.fillWidth:true}
            Link {visible:view.full;label:"Chrome";onPicked:{
                view.shell.run([view.shell.bin,"chrome"])
                view.shell.panel=""
            }}
            Link {label:view.walls?"Themes":"Wallpapers";onPicked:view.shell.show(view.walls?"themes":"walls")}
            Link {label:view.full||view.walls?"Customize":"Gallery";onPicked:{
                if(view.full||view.walls){
                    view.shell.run([view.shell.bin,"edit",view.walls?view.current:(view.selection?.key??view.current)])
                    view.shell.panel=""
                }else view.shell.show("overview")
            }}
        }
        TextField {
            id:query;Layout.fillWidth:true;Layout.preferredHeight:40
            placeholderText:view.walls?"Find a wallpaper…":"Find a theme…"
            placeholderTextColor:"#989eaf";color:"white";leftPadding:14
            background:Rectangle{color:"#1c1f27";radius:11}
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
            model:view.results;cellWidth:Math.floor(width/cols)
            cellHeight:view.full?Math.min(height,cellWidth*.5625+66):view.walls?134:62
            boundsBehavior:Flickable.StopAtBounds
            LabelText {anchors.centerIn:parent;visible:!grid.count;text:request.running?"Loading…":"No matches";color:"#a3aab8"}
            delegate:Rectangle {
                id:tile
                required property var modelData
                required property int index
                readonly property bool large:view.full||view.walls
                width:grid.cellWidth-6;height:grid.cellHeight-6;radius:12
                color:GridView.isCurrentItem?Qt.alpha(view.tint,.13):hover.hovered?"#232630":"#15181e"
                border.color:GridView.isCurrentItem?view.tint:"transparent"
                Image {
                    id:picture;x:7;y:7
                    width:tile.large?parent.width-14:74;height:tile.large?parent.height-(view.full?62:40):42
                    source:"file://"+encodeURIComponent(tile.modelData.image).replace(/%2F/g,"/")
                    sourceSize.width:view.full?1400:390
                    asynchronous:true;fillMode:Image.PreserveAspectCrop
                }
                LabelText {
                    x:tile.large?13:96
                    y:tile.large?picture.height+13:(parent.height-height)/2
                    width:parent.width-x-(view.walls?12:116)
                    text:tile.modelData.name;font.weight:600;font.pixelSize:view.full?20:14
                }
                Row {
                    visible:!view.walls;spacing:4;anchors.right:parent.right;anchors.rightMargin:14
                    y:view.full?parent.height-33:22
                    Repeater {model:tile.modelData.theme?.palette??[]
                        Rectangle{required property string modelData;width:12;height:12;radius:6;color:modelData;border.color:"#35ffffff"}}
                }
                HoverHandler {id:hover;cursorShape:Qt.PointingHandCursor}
                TapHandler {onTapped:{grid.currentIndex=tile.index;view.apply()}}
            }
        }
        RowLayout {
            Layout.fillWidth:true
            Repeater {
                model:view.walls?["original","automatic","custom"]:[]
                Link {required property string modelData;label:modelData;active:view.mode===modelData;onPicked:view.mode=modelData}
            }
            LabelText {Layout.fillWidth:true;color:view.error?"#ff9181":"#a1a7b5";text:view.error||(job.running?"Applying…":view.walls?(view.mode==="custom"?"Keeps the current palette":""):"↑ ↓   Browse      Enter   Apply      Esc   Close");font.pixelSize:12}
            Link {visible:view.full;label:"Apply theme";active:true;onPicked:view.apply()}
        }
    }
}
