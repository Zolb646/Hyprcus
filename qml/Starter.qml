import QtQuick
import Quickshell

// Starts an application. Terminals go through Hyprcus, which gives them the theme's colors.
QtObject {
    readonly property var terminals: ({"foot":"foot","kitty":"kitty","com.mitchellh.ghostty":"ghostty","alacritty":"alacritty"})
    function open(entry) {
        if(!entry)return
        const terminal=terminals[entry.id.toLowerCase().replace(/\.desktop$/,"")]
        if(terminal)Quickshell.execDetached([Quickshell.env("HC_BIN"),"launch",terminal])
        else entry.execute()
    }
}
