pragma Singleton
import QtQuick
import Quickshell
import Quickshell.Services.Mpris

// The player the bar controls: the one the user picked, else a playing one, else the first.
Singleton {
    id: root

    property string pinned: ""      // dbusName of the player picked in the media card

    readonly property var players: Mpris.players.values
    readonly property var active: {
        const ps = players;
        for (let i = 0; i < ps.length; i++) if (ps[i].dbusName === pinned) return ps[i];
        for (let i = 0; i < ps.length; i++) if (ps[i].isPlaying) return ps[i];
        return ps.length > 0 ? ps[0] : null;
    }
    readonly property bool playing: active ? active.isPlaying : false
    // any player at all is playing (music, or a video in a browser): drives the music bar animation
    readonly property bool anyPlaying: players.some(p => p.isPlaying)

    function cycle() {
        const ps = players;
        if (ps.length < 2) return;
        let i = 0;
        for (let k = 0; k < ps.length; k++) if (ps[k] === active) i = k;
        pinned = ps[(i + 1) % ps.length].dbusName;
    }
    function toggle() { if (active && active.canTogglePlaying) active.togglePlaying(); }
    function next()   { if (active && active.canGoNext) active.next(); }
    function prev()   { if (active && active.canGoPrevious) active.previous(); }
}
