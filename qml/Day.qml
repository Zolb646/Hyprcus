import QtQuick
import Quickshell
import Quickshell.Io

// Tasks, the timer and the lyrics choice. Kept in a file, because every theme switch starts a new shell.
Scope {
    id: day
    property bool ready: false
    property var tasks: []
    property bool lyrics: false
    // Milliseconds. `until` is a moment while the timer runs and 0 while it is paused.
    property real span: 0
    property real left: 0
    property real until: 0
    readonly property bool timing: span>0
    readonly property bool ticking: until>0
    readonly property string clock: {
        const s=Math.ceil(left/1000),two=n=>String(n).padStart(2,"0")
        return (s>=3600?Math.floor(s/3600)+":"+two(Math.floor(s%3600/60)):Math.floor(s/60))+":"+two(s%60)
    }
    function begin(minutes) {span=left=minutes*60000;until=Date.now()+left;save()}
    function hold() {
        if(ticking){tick();if(!timing)return;until=0}
        else until=Date.now()+left
        save()
    }
    function drop() {span=left=until=0;save()}
    function tick() {
        left=Math.max(0,until-Date.now())
        if(left>0)return
        // A timer that ended while the computer was off is old news.
        if(Date.now()-until<600000)Quickshell.execDetached(["notify-send","-a","Hyprcus","Time is up",Math.round(span/60000)+" min timer finished"])
        drop()
    }
    function add(text) {if(text.trim()){tasks=[{text:text.trim(),done:false},...tasks];save()}}
    function toggle(i) {tasks=tasks.map((v,n)=>n===i?{text:v.text,done:!v.done}:v);save()}
    function remove(i) {tasks=tasks.filter((v,n)=>n!==i);save()}
    function setLyrics(on) {lyrics=on;save()}
    function save() {if(ready)file.setText(JSON.stringify({tasks,lyrics,span,left,until}))}
    Timer {interval:250;repeat:true;running:day.ticking;onTriggered:day.tick()}
    FileView {
        id: file
        path:(Quickshell.env("HYTHEME_HOME")||Quickshell.env("HOME")+"/.local/share/hytheme")+"/day.json"
        blockWrites:true;printErrors:false
        onLoaded:{
            if(day.ready)return
            try {
                const v=JSON.parse(text())
                day.tasks=(Array.isArray(v.tasks)?v.tasks:[]).filter(k=>typeof k?.text==="string").map(k=>({text:k.text,done:!!k.done}))
                day.lyrics=v.lyrics===true
                day.span=Number(v.span)||0;day.left=Number(v.left)||0;day.until=Number(v.until)||0
            } catch(e) {console.warn("day.json is not readable, starting empty")}
            day.ready=true
            if(day.ticking)day.tick()
        }
        onLoadFailed:day.ready=true
    }
}
