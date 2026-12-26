pragma Singleton
import QtQuick
import Quickshell
import Quickshell.Services.Notifications
import "../core"

// Desktop notification daemon + history (org.freedesktop.Notifications).
//
// NOTE: only one program can own that D-Bus name. Stop mako / dunst / swaync / kded's notifier
// before using this, or delete the NotificationServer below to keep the old daemon (the center
// then only shows the phone's notifications).
//
// History, do-not-disturb and the muted apps survive a restart (state folder, notifications.json).
// Buttons ("Reply", "Open"...) and icons sent by the apps are shown; clicking a toast runs its default action.
// Middle click on a toast / entry = mute that app's popups (qs ipc call notifs unmute <app> to undo).
Singleton {
    id: root

    property bool dnd: false          // do-not-disturb: no toasts (critical ones still show), history still fills
    // do-not-disturb on a schedule (Settings > Notifications); a window that crosses midnight (22:00 - 07:00) works
    SystemClock { id: clk; precision: SystemClock.Minutes }
    function _min(hhmm) { const p = String(hhmm).split(":"); return (parseInt(p[0]) || 0) * 60 + (parseInt(p[1]) || 0); }
    readonly property bool scheduledDnd: {
        if (!Settings.dndSchedule) return false;
        const d = clk.date, m = d.getHours() * 60 + d.getMinutes();
        const a = _min(Settings.dndFrom), b = _min(Settings.dndTo);
        if (a === b) return false;
        return a < b ? (m >= a && m < b) : (m >= a || m < b);
    }
    readonly property bool quiet: dnd || scheduledDnd      // what decides whether a popup shows
    property var mutedApps: []        // lower-case app names whose toasts are hidden (history still fills)
    property int toastMs: Config.toastMs   // how long a toast stays; critical ones stay until clicked
    property int maxItems: Config.notifHistory
    property int maxToasts: Settings.maxToasts
    property bool hovered: false      // the pointer is over a toast: freeze the expiry timers
    property var bumps: ({})          // key -> extra ms a toast stays because it was being read (not part of `items` on purpose)

    // newest first: {key, id, app, summary, body, urgency, ts, until, toast, read, icon, actions:[{idx,id,text}]}
    property var items: []
    property int _seq: 0
    property var live: ({})           // key -> the Notification object (only while the app's notification is alive)

    readonly property var toasts: items.filter(i => i.toast).slice(0, maxToasts)
    readonly property int unread: items.filter(i => !i.read).length

    // ---------------------------------------------------------------- actions
    function markRead() {
        if (unread > 0) items = items.map(i => i.read ? i : Object.assign({}, i, { read: true }));
    }
    // What the user just closed / clicked away. Many apps (chat clients, browsers) post the same notification
    // again a moment after it was clicked (focus changed, "activated"...): that copy must not pop up a second time.
    property var handled: ({})          // "app|summary|body" -> ms when the user dealt with it
    function sig(app, summary, body) { return (app || "") + "|" + (summary || "") + "|" + (body || ""); }
    function markHandled(key) {
        const i = items.find(x => x.key === key);
        if (!i) return;
        const h = {}, now = Date.now();
        for (const k in handled) if (now - handled[k] < 10000) h[k] = handled[k];     // forget old ones
        h[sig(i.app, i.summary, i.body)] = now;
        handled = h;
    }
    function justHandled(app, summary, body) {
        const t = handled[sig(app, summary, body)];
        return t !== undefined && Date.now() - t < 5000;
    }
    function dismissToast(key) {
        markHandled(key);
        items = items.map(i => i.key === key && i.toast ? Object.assign({}, i, { toast: false }) : i);
    }
    function forget(key) {
        const n = live[key];
        if (n) { try { n.dismiss(); } catch (e) { } delete live[key]; }
    }
    function remove(key)  { markHandled(key); forget(key); items = items.filter(i => i.key !== key); }
    function clear()      { for (const i of items) forget(i.key); items = []; }
    function toggleDnd()  { dnd = !dnd; }

    // inline reply (apps such as chat clients that accept a typed answer); false if the app's notification is gone
    function reply(key, text) {
        const n = live[key];
        if (!n || !n.hasInlineReply || text.trim() === "") return false;
        try { n.sendInlineReply(text); } catch (e) { return false; }
        return true;
    }

    // run one of the buttons of a notification; false if the app's notification is gone
    function invoke(key, idx) {
        const n = live[key];
        if (!n || !n.actions || idx < 0 || idx >= n.actions.length) return false;
        try { n.actions[idx].invoke(); } catch (e) { return false; }
        return true;
    }
    // index of the "default" action (what clicking the notification itself should do), or -1
    function defaultIdx(item) {
        for (const a of (item.actions || [])) if (a.id === "default") return a.idx;
        return -1;
    }
    // left click on a notification: its default action, else just hide the toast
    function activate(item) {
        const d = defaultIdx(item);
        if (d >= 0 && invoke(item.key, d)) remove(item.key);
        else dismissToast(item.key);
    }

    function muteApp(app) {
        const a = (app || "").toLowerCase();
        if (a !== "" && mutedApps.indexOf(a) < 0) mutedApps = mutedApps.concat([a]);
        items = items.map(i => (i.app || "").toLowerCase() === a && i.toast ? Object.assign({}, i, { toast: false }) : i);
    }
    function unmuteApp(app) { const a = (app || "").toLowerCase(); mutedApps = mutedApps.filter(m => m !== a); }

    // ------------------------------------------------------------------ intake
    function push(n) {
        const critical = n.urgency === NotificationUrgency.Critical;
        const app = n.appName || "";
        const muted = mutedApps.indexOf(app.toLowerCase()) >= 0;
        // no second popup for what the user has just clicked away (critical ones still show)
        const showToast = ((!quiet && !muted) || critical) && (critical || !justHandled(app, n.summary, n.body));
        const now = Date.now();
        // the app may choose how long the popup stays: seconds, 0 = until clicked, <0 = default
        let ms = toastMs;
        const et = (typeof n.expireTimeout === "number") ? n.expireTimeout : -1;
        if (et > 0) ms = Math.round(et * 1000);
        else if (et === 0) ms = 0;
        if (n.urgency === NotificationUrgency.Low && et < 0) ms = Math.min(ms, 3000);
        const key = ++_seq;
        // progress hint (volume / download style notifications): 0..100, -1 = none
        let prog = -1;
        try { if (n.hints && n.hints.value !== undefined) prog = Math.max(0, Math.min(100, parseInt(n.hints.value))); } catch (e) { }
        const trans = !!n.transient;
        // the same message again right away: count it instead of stacking copies
        const top = items.length > 0 ? items[0] : null;
        if (top && top.id !== n.id && top.app === app && top.summary === (n.summary || "")
            && top.body === (n.body || "") && now - top.ts < 60000) {
            delete live[top.key];
            live[top.key] = n;
            items = [Object.assign({}, top, { count: (top.count || 1) + 1, ts: now, read: false, toast: showToast,
                                              until: (critical || ms === 0) ? 0 : now + ms, id: n.id })].concat(items.slice(1));
            return;
        }
        const acts = [];
        for (let i = 0; i < (n.actions ? n.actions.length : 0); i++)
            acts.push({ idx: i, id: n.actions[i].identifier, text: n.actions[i].text });
        const it = {
            key: key, id: n.id, app: app, summary: n.summary || "", body: n.body || "",
            urgency: n.urgency, ts: now, toast: showToast,
            until: (critical || ms === 0) ? 0 : now + ms,   // 0 = sticky
            count: 1, progress: prog, transient: trans,
            canReply: !!n.hasInlineReply, replyHint: n.inlineReplyPlaceholder || "",
            read: false,
            icon: n.image || n.appIcon || "",
            actions: acts
        };
        live[key] = n;
        // a replacement (same id) updates the existing entry instead of piling up
        // (the old object is just let go: dismissing it would close the app's updated notification too)
        for (const old of items) if (old.id === n.id) delete live[old.key];
        const rest = items.filter(i => i.id !== n.id);
        const next = [it].concat(rest);
        for (const dropped of next.slice(maxItems)) forget(dropped.key);
        items = next.slice(0, maxItems);
    }

    function hintProgress(n, old) {
        try { if (n.hints && n.hints.value !== undefined) return Math.max(0, Math.min(100, parseInt(n.hints.value))); } catch (e) { }
        return old;
    }
    function update(n) {
        items = items.map(i => i.id === n.id
            ? Object.assign({}, i, { summary: n.summary || "", body: n.body || "", progress: root.hintProgress(n, i.progress) }) : i);
    }

    NotificationServer {
        bodySupported: true
        bodyMarkupSupported: false
        actionsSupported: true
        inlineReplySupported: true
        imageSupported: true
        keepOnReload: false

        onNotification: n => {
            n.tracked = true;                       // keep it alive so in-place updates reach us
            n.summaryChanged.connect(() => root.update(n));
            n.bodyChanged.connect(() => root.update(n));
            try { n.hintsChanged.connect(() => root.update(n)); } catch (e) { }
            root.push(n);
        }
    }

    // toast expiry
    Timer {
        interval: 1000
        repeat: true
        running: root.toasts.length > 0
        onTriggered: {
            if (root.hovered) {                          // reading a toast: push every deadline back
                // (kept outside `items`: rewriting items every second rebuilt the toast under the pointer,
                // so it flickered and a click that straddled the rebuild was lost)
                for (const i of root.items) if (i.toast && i.until > 0) root.bumps[i.key] = (root.bumps[i.key] || 0) + 1000;
                return;
            }
            const now = Date.now();
            let changed = false;
            const gone = [];
            let next = root.items.map(i => {
                if (i.toast && i.until > 0 && now > i.until + (root.bumps[i.key] || 0)) {
                    changed = true;
                    if (i.transient) gone.push(i.key);
                    return Object.assign({}, i, { toast: false });
                }
                return i;
            });
            if (gone.length > 0) { for (const k of gone) root.forget(k); next = next.filter(i => gone.indexOf(i.key) < 0); }
            if (changed) root.items = next;
        }
    }

    // ------------------------------------------------------------ persistence
    property bool loaded: false
    onItemsChanged: if (loaded) saveTimer.restart()
    onDndChanged: if (loaded) saveTimer.restart()
    onMutedAppsChanged: if (loaded) saveTimer.restart()
    Timer {
        id: saveTimer
        interval: 1500
        onTriggered: file.save({
            dnd: root.dnd,
            muted: root.mutedApps,
            items: root.items.map(i => Object.assign({}, i, { toast: false, actions: [] }))
        })
    }
    StateFile {
        id: file
        name: "notifications.json"
        onLoaded: {
            try {
                const o = JSON.parse(text());
                root.dnd = !!o.dnd;
                root.mutedApps = Array.isArray(o.muted) ? o.muted : [];
                // old entries: no popups, no buttons (their apps are gone), ids that can never match a new notification
                const old = (Array.isArray(o.items) ? o.items : []).filter(i => i && typeof i.key === "number")
                    .map(i => Object.assign({}, i, { id: -1, toast: false, actions: [], canReply: false }));
                root.items = root.items.concat(old).slice(0, root.maxItems);
                for (const i of old) if (i.key > root._seq) root._seq = i.key;
            } catch (e) { }
            root.loaded = true;
        }
        onLoadFailed: root.loaded = true
    }
}
