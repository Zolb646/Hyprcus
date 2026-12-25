import QtQuick
import Quickshell

// Timed lyrics from lrclib.net. Nothing is sent until lyrics are turned on and looked at.
Scope {
    id: lyrics
    required property var shell
    property bool wanted: false
    property var lines: []
    property string note: ""
    readonly property var player: shell.player
    readonly property string song: wanted&&player?JSON.stringify([shell.title,player.trackArtist||""]):""
    property string held: ""
    onSongChanged:if(song&&song!==held)wait.restart()
    // Players report the title, artist and length one after another.
    Timer {id:wait;interval:400;onTriggered:lyrics.find()}
    function clean(s) {
        return s.replace(/\s*[(\[][^)\]]*(official|video|audio|lyric|visuali[sz]er|remaster|\bhd\b|\b4k\b)[^)\]]*[)\]]/gi,"").trim()
    }
    function find() {
        if(!song)return
        const key=song,[title,by]=JSON.parse(key)
        const artist=by.replace(/ - Topic$|VEVO$/,"").trim()
        held=key;lines=[];note="Looking for lyrics"
        const tries=[]
        if(artist)tries.push("track_name="+encodeURIComponent(clean(title))+"&artist_name="+encodeURIComponent(artist))
        // Browsers often put the artist into the title.
        tries.push("q="+encodeURIComponent(clean(title)))
        ask(key,tries)
    }
    function ask(key,tries) {
        const web=new XMLHttpRequest()
        web.onreadystatechange=()=>{
            if(web.readyState!==XMLHttpRequest.DONE||key!==lyrics.held)return
            if(web.status!==200){
                lyrics.note="Lyrics are unavailable";lyrics.held="";return
            }
            const found=lyrics.pick(web.responseText)
            if(found.length){lyrics.lines=found;lyrics.note=""}
            else if(tries.length>1)lyrics.ask(key,tries.slice(1))
            else lyrics.note="No lyrics for this song"
        }
        web.open("GET","https://lrclib.net/api/search?"+tries[0])
        web.send()
    }
    function pick(text) {
        let all
        try {all=JSON.parse(text)} catch(e) {return []}
        const length=player?.lengthSupported?player.length:0
        const off=v=>Math.abs(v.duration-length)
        // Another recording of the same song would run out of step.
        const fit=all.filter(v=>v.syncedLyrics&&(!length||off(v)<=4))
        if(length)fit.sort((a,b)=>off(a)-off(b))
        return fit.length?parse(fit[0].syncedLyrics):[]
    }
    function parse(text) {
        const out=[]
        for(const row of text.split("\n")) {
            const m=row.match(/^\[(\d+):(\d+(?:\.\d+)?)\]\s*(.*)$/)
            if(m)out.push({at:Number(m[1])*60+Number(m[2]),text:m[3]||"\u266a"})
        }
        return out
    }
    function lineAt(position) {
        let i=lines.length-1
        while(i>0&&lines[i].at>position+.15)i--
        return i
    }
}
