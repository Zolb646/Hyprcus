import QtQuick
import QtQuick.Layouts
import QtQuick.Controls
import Quickshell
import Quickshell.Io

FloatingWindow {
    id: win
    title: "Hyprcus"
    implicitWidth: 1240
    implicitHeight: 780
    color: "#101115"
    visible: true
    onClosed: Qt.quit()
    readonly property string bin: Quickshell.env("HC_BIN")
    property var rows: []
    property int index: 0
    property var theme: null
    property var edits: ({})
    property string status: "Loading collection…"
    property string current: Quickshell.env("HC_KEY")
    property int tab: 0
    property bool slim: width < 1100
    readonly property color ink: "#efeff6"
    readonly property color muted: "#a09fad"
    readonly property color accent: theme ? theme.palette[3] : "#bfbcff"
    readonly property color highlight: accent.hslLightness<.48 ? Qt.lighter(accent,2.8) : accent
    function select(i) {
        if (i<0 || i>=rows.length) return
        index=i; theme=rows[i].theme; edits={}
        status=theme.description || theme.name
    }
    function setField(k,v) {
        const doc=Object.assign({},theme); doc[k]=v; theme=doc
        edits[k]=v
    }
    function run(args) {
        if(job.running || (!theme && !["create","import","reset"].includes(args[0]))) return
        if(["apply","preview","edit"].includes(args[0]))
            for(const k in edits) args.push("--set",k+"="+JSON.stringify(edits[k]))
        status=args[0]==="preview"?"Live preview   ·   Restoring in 10 seconds…":"Working…"
        job.command=[bin,...args]; job.running=true
    }
    Process {
        id:catalog; command:[win.bin,"catalog"]; running:true
        stdout: StdioCollector { onStreamFinished:{
            if(!text) return
            win.rows=JSON.parse(text)
            const i=win.rows.findIndex(row=>row.key===win.current)
            win.select(i>=0?i:0)
            if(!win.rows.length)win.status="Create a theme or import a package."
            const initial=JSON.parse(Quickshell.env("HC_EDIT")||"null")
            if(initial && !catalog.loaded) {win.theme=initial; win.edits=Object.assign({},initial)}
            catalog.loaded=true
        }}
        property bool loaded:false
        stderr: StdioCollector {onStreamFinished:if(text)win.status=text}
    }
    Process {
        id:job
        stderr: StdioCollector {id:failure}
        onExited: (code,state)=>{
            if(code!==0){win.status=failure.text||"Operation failed";return}
            const op=command[1]
            if(op==="apply")win.current=command[2]
            if(op==="reset")win.current="default"
            if(op==="rollback")readCurrent.running=true
            if(op==="create"||op==="edit"||op==="import"){catalog.running=true;saveName.text=""}
            win.status=op==="preview"?"Preview finished":"Completed   ·   "+op
        }
    }
    Process { id:readCurrent;command:[win.bin,"current"];stdout:StdioCollector{onStreamFinished:win.current=text.trim()} }
    Process {
        id:extract
        property string image
        stdout:StdioCollector {onStreamFinished:if(text && win.theme.color_mode==="automatic" && extract.image===win.theme.wallpaper)win.setField("palette",JSON.parse(text))}
        stderr:StdioCollector {onStreamFinished:if(text)win.status=text}
    }
    Process {
        id:chooser
        property string mode
        function choose(m,args){mode=m;command=["zenity",...args];running=true}
        stdout: StdioCollector {onStreamFinished:{
            if(!text.trim())return
            if(chooser.mode==="wall")win.setField("wallpaper",text.trim())
            if(chooser.mode==="import")win.run(["import",text.trim()])
            if(chooser.mode==="export")win.run(["export",win.rows[win.index].key,text.trim()])
            if(chooser.mode==="color"){
                const rgb=text.match(/[0-9]+/g)
                if(!rgb||rgb.length<3)return
                const colors=win.theme.palette.slice()
                colors[chooser.slot]="#"+rgb.slice(0,3).map(n=>Number(n).toString(16).padStart(2,"0")).join("")
                win.setField("color_mode","custom");win.setField("palette",colors)
            }
        }}
        property int slot:0
    }
    component Copy: Text {
        color:win.ink; font.family:"Sans";font.pixelSize:14;elide:Text.ElideRight;textFormat:Text.PlainText
    }
    component Action: Rectangle {
        id:act
        property string caption
        property bool primary:false
        signal fired()
        implicitHeight:40;implicitWidth:word.implicitWidth+30;radius:10
        color:primary?win.highlight:hover.hovered?"#383845":"#23242d"
        opacity:enabled?1:.5
        Copy {id:word; anchors.centerIn:parent; text:act.caption;color:act.primary?"#101115":win.ink;font.weight:600;font.pixelSize:13}
        TapHandler {onTapped:act.fired()}
        HoverHandler {id:hover;cursorShape:Qt.PointingHandCursor}
        Behavior on color { ColorAnimation {duration:140} }
    }
    Shortcut {enabled:!!win.theme;sequence:"Ctrl+Return";onActivated:win.run(["apply",win.rows[win.index].key])}
    Shortcut {enabled:!!win.theme;sequence:"Ctrl+P";onActivated:win.run(["preview",win.rows[win.index].key,"--live","10"])}
    Shortcut {enabled:!!win.theme;sequence:"Ctrl+Z";onActivated:win.run(["rollback"])}
    ColumnLayout {
        anchors.centerIn:parent
        visible:catalog.loaded && !win.rows.length
        spacing:18
        Copy {text:"New collection";font.pixelSize:32;font.weight:600}
        Copy {text:win.status;color:win.muted;Layout.maximumWidth:440}
        RowLayout {
            Action {caption:"Create theme";primary:true;onFired:saveDialog.open()}
            Action {caption:"Import folder…";onFired:chooser.choose("import",["--file-selection","--directory"])}
        }
    }
    RowLayout {
        visible:!!win.theme
        anchors.fill:parent;spacing:0
        Rectangle {
            color:"#0a0b0f";Layout.fillHeight:true;Layout.preferredWidth:win.width<850?150:225
            ColumnLayout {
                anchors.fill:parent;anchors.margins:16;spacing:14
                Copy {text:"◈  Hyprcus";font.pixelSize:win.width<850?18:24;font.bold:true;color:win.highlight;Layout.topMargin:12}
                Copy {text:"COLLECTION";font.letterSpacing:2;font.pixelSize:10;color:win.muted;Layout.topMargin:18}
                ListView {
                    id:list;Layout.fillWidth:true;Layout.fillHeight:true;clip:true;spacing:6;model:win.rows;currentIndex:win.index
                    focus:true;Keys.onUpPressed:win.select(win.index-1);Keys.onDownPressed:win.select(win.index+1)
                    delegate:Rectangle {
                        id:tile
                        required property var modelData
                        required property int index
                        width:list.width;height:60;radius:12
                        color:win.index===index?Qt.alpha(win.highlight,.14):over.hovered?"#20222a":"transparent"
                        RowLayout {
                            anchors.fill:parent;anchors.margins:9;spacing:10
                            Image {visible:win.width>=850;source:"file://"+tile.modelData.image;sourceSize.width:160;Layout.preferredWidth:67;Layout.preferredHeight:39;fillMode:Image.PreserveAspectCrop}
                            Copy {text:tile.modelData.theme.name;Layout.fillWidth:true;font.pixelSize:13;font.weight:600}
                            Rectangle {width:6;height:6;radius:3;color:win.highlight;visible:win.current===tile.modelData.key}
                        }
                        HoverHandler {id:over;cursorShape:Qt.PointingHandCursor}
                        TapHandler {onTapped:win.select(tile.index)}
                    }
                }
                Action {caption:"Chrome";Layout.fillWidth:true;onFired:{
                    if(win.current==="default")win.status="Apply a theme before connecting Chrome."
                    else Quickshell.execDetached([win.bin,"chrome"])
                }}
                Action {caption:"Import…";Layout.fillWidth:true;onFired:chooser.choose("import",["--file-selection","--directory"])}
                Action {caption:"Reset";Layout.fillWidth:true;onFired:win.run(["reset"])}
            }
        }
        ColumnLayout {
            Layout.fillWidth:true;Layout.fillHeight:true;Layout.margins:win.slim?16:32;spacing:17
            RowLayout {
                Copy {text:win.theme?.name??"Hyprcus";font.pixelSize:34;font.bold:true;Layout.fillWidth:true}
                Action {caption:"Export…";onFired:chooser.choose("export",["--file-selection","--save"])}
                Action {caption:"Save as…";onFired:saveDialog.open()}
            }
            GridLayout {
                columns:win.slim?1:2;columnSpacing:28;rowSpacing:12;Layout.fillWidth:true;Layout.fillHeight:true
                ColumnLayout {
                    Layout.fillWidth:true;Layout.fillHeight:true;Layout.preferredWidth:740;spacing:12
                    Image {
                        id:previewImage;Layout.fillWidth:true;Layout.fillHeight:true;Layout.minimumHeight:70;Layout.preferredHeight:win.slim?140:410
                        source:win.theme?"file://"+(win.theme.wallpaper||win.rows[win.index].image):""
                        fillMode:Image.PreserveAspectFit;asynchronous:true;sourceSize.width:1600
                        onStatusChanged:if(status===Image.Ready)fade.restart()
                        NumberAnimation {id:fade;target:previewImage;property:"opacity";from:.3;to:1;duration:200}
                    }
                    Copy {text:"PALETTE";font.pixelSize:11;font.letterSpacing:2;color:win.muted}
                    RowLayout {
                        spacing:9
                        Repeater {
                            model:win.theme?.palette??[]
                            Rectangle {
                                required property string modelData
                                required property int index
                                Layout.fillWidth:true;implicitHeight:win.slim?34:56;radius:10;color:modelData;border.color:"#30ffffff"
                                HoverHandler {id:sw;cursorShape:Qt.PointingHandCursor}
                                TapHandler {onTapped:{chooser.slot=index;chooser.choose("color",["--color-selection","--color="+modelData])}}
                                ToolTip.visible:sw.hovered;ToolTip.text:modelData
                            }
                        }
                    }
                    RowLayout {
                        Action {caption:"Custom";primary:win.theme?.color_mode==="custom";onFired:win.setField("color_mode","custom")}
                        Action {caption:"Wallpaper…";onFired:chooser.choose("wall",["--file-selection","--file-filter=Images | *.png *.jpg *.jpeg *.webp"])}
                        Action {caption:"Automatic";primary:win.theme?.color_mode==="automatic";visible:!!win.theme?.wallpaper;enabled:!extract.running;onFired:{
                            win.setField("color_mode","automatic")
                            extract.image=win.theme.wallpaper
                            extract.command=[win.bin,"palette",win.rows[win.index].key,"--wallpaper",extract.image]
                            extract.running=true
                        }}
                        Action {caption:"Original";primary:win.theme?.color_mode==="original";onFired:{win.setField("color_mode","original");win.setField("palette",win.rows[win.index].theme.palette)}}
                        Copy {visible:win.width>1000;Layout.fillWidth:true; horizontalAlignment:Text.AlignRight;text:(win.theme?.layout??"")+"   /   "+(win.theme?.edge??"");color:win.muted}
                    }
                }
                Rectangle {
                    Layout.fillWidth:win.slim;Layout.fillHeight:true;Layout.preferredWidth:win.slim?300:350;Layout.preferredHeight:win.slim?180:400
                    color:"#191a20";radius:18
                    ColumnLayout {
                        anchors.fill:parent;anchors.margins:16;spacing:14
                        RowLayout {
                            Repeater {
                                model:["Windows","Shell","Details"]
                                Action {required property int index;required property string modelData;caption:modelData;primary:win.tab===index;onFired:win.tab=index}
                            }
                        }
                        Flickable {
                            Layout.fillWidth:true;Layout.fillHeight:true;clip:true;contentHeight:fields.height;boundsBehavior:Flickable.StopAtBounds
                            Column {
                                id:fields;width:parent.width;spacing:10
                                Repeater {
                                    model:win.tab===0?[["active",.5,1],["inactive",.4,1],["rounding",0,44],["border",0,10],["gap",0,32],["outer",0,60],["blur",0,16],["shadow",0,48],["speed",0,12],["angle",0,360]]:win.tab===1?[["island_size",75,125],["alpha",.35,1],["margin",0,35],["height",26,68],["radius",0,36],["workspace_count",1,10]]:[]
                                    delegate:RowLayout {
                                        required property var modelData
                                        width:fields.width;height:36
                                        Copy {text:modelData[0].replace("_"," ");Layout.preferredWidth:105;color:"#cfceda";font.capitalization:Font.Capitalize}
                                        Slider {
                                            id:slider;Layout.fillWidth:true;from:modelData[1];to:modelData[2];stepSize:to===1?.01:1
                                            value:win.theme?win.theme[modelData[0]]:from
                                            onMoved:win.setField(modelData[0],Number(value.toFixed(2)))
                                            background:Rectangle {x:slider.leftPadding;y:slider.height/2-2;width:slider.availableWidth;height:4;radius:2;color:"#383943"
                                                Rectangle {width:slider.visualPosition*parent.width;height:4;radius:2;color:win.highlight}}
                                            handle:Rectangle {width:14;height:14;radius:7;color:win.highlight;x:slider.leftPadding+slider.visualPosition*(slider.availableWidth-width);y:(slider.height-height)/2}
                                        }
                                        Copy {text:slider.value.toFixed(slider.to===1?2:0);color:win.highlight;Layout.preferredWidth:38;horizontalAlignment:Text.AlignRight}
                                    }
                                }
                                Repeater {
                                    model:win.tab===1?[["island","top","left","right","bottom","off"],["island_motion","spring","smooth","off"],["island_content","all","media","levels"],["edge","top","left","right","bottom"],["dock","off","bottom","left","right"],["layout","master","dwindle"],["motion","slide","slidevert","fade","slidefade"],["indicator","dots","numbers","lines"],["desktop","none","media","stats","clock"]]:[]
                                    RowLayout {
                                        required property var modelData
                                        width:fields.width
                                        Copy {text:modelData[0];Layout.fillWidth:true}
                                        Action {caption:win.theme?.[modelData[0]]??"";onFired:win.setField(modelData[0],modelData[modelData.indexOf(caption)%(modelData.length-1)+1])}
                                    }
                                }
                                Repeater {
                                    model:win.tab===2?["font","icons","cursor","modules","pins","quick","curve","components"]:[]
                                    Column {
                                        required property string modelData
                                        width:fields.width;spacing:6
                                        Copy {text:modelData;color:win.muted}
                                        TextField {
                                            width:parent.width;color:win.ink;selectByMouse:true
                                            background:Rectangle {color:"#252631";radius:8}
                                            text:win.theme?typeof win.theme[modelData]==="string"?win.theme[modelData]:JSON.stringify(win.theme[modelData]):""
                                            onEditingFinished:{try{win.setField(modelData,typeof win.theme[modelData]==="string"?text:JSON.parse(text))}catch(e){win.status=e.toString()}}
                                        }
                                    }
                                }
                            }
                        }
                    }
                }
            }
            Copy {text:win.status;Layout.fillWidth:true;color:win.muted;font.pixelSize:13}
            RowLayout {
                enabled:!job.running&&win.theme!==null
                Action {caption:"Undo";onFired:win.run(["rollback"])}
                Item {Layout.fillWidth:true}
                Action {caption:"Try for 10s";onFired:win.run(["preview",win.rows[win.index].key,"--live","10"])}
                Action {caption:"Apply theme";primary:true;onFired:win.run(["apply",win.rows[win.index].key])}
            }
        }
    }
    Popup {
        id:saveDialog;anchors.centerIn:parent;modal:true;padding:24
        background:Rectangle {color:"#24252f";radius:16}
        ColumnLayout {
            Copy {text:"New preset ID"}
            TextField {id:saveName;placeholderText:"my-theme";selectByMouse:true}
            Action {caption:"Save preset";primary:true;onFired:{win.run(!win.theme?["create",saveName.text]:["edit",win.rows[win.index].key,"--save-as",saveName.text]);saveDialog.close()}}
        }
    }
}
