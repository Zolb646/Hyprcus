import QtQuick
import Quickshell.Io

// A local picture. Qt reads WebP only with an optional plugin, so those load from a cached PNG.
Image {
    id: photo
    property string file: ""
    property string bin: ""
    property string ready: ""
    asynchronous: true
    fillMode: Image.PreserveAspectCrop
    source: ready ? "file://"+encodeURIComponent(ready).replace(/%2F/g,"/") : ""
    onFileChanged: load()
    Component.onCompleted: load()
    function load() {
        if(!/\.webp$/i.test(file)){ready=file;return}
        if(convert.running)return
        ready=""
        convert.wanted=file
        convert.command=[bin,"picture",file]
        convert.running=true
    }
    property Process job: Process {
        id: convert
        property string wanted
        stdout: StdioCollector {onStreamFinished:if(convert.wanted===photo.file)photo.ready=text.trim()}
        onExited: if(wanted!==photo.file)Qt.callLater(photo.load)
    }
}
