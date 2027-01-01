import QtQuick
import QtQuick.Layouts
import Quickshell
import Quickshell.Io
import "../../core"
import "../../services"
import "../components"
import "../../wm"

MwPage {
    id: page

    property var info: ({})
    readonly property string report: [
        Marwatu.title,
        "OS: " + (info.os || ""), "Kernel: " + (info.kernel || ""), "Host: " + (info.host || ""),
        (Wm.isDwm ? "dwm: " + (info.dwm || "") : (Wm.isLabwc ? "labwc" : "mango: " + (info.mango || ""))), "Quickshell: " + (info.qs || ""),
        "CPU: " + (info.cpu || ""), "Memory: " + (info.mem || ""), "Session: " + (info.session || "")
    ].join("\n")

    Process {
        running: true
        command: ["bash", Quickshell.shellPath("scripts/marwatu-sysinfo.sh")]
        stdout: StdioCollector {
            onStreamFinished: {
                const o = {};
                for (const l of text.split("\n")) {
                    const i = l.indexOf("=");
                    if (i > 0) o[l.slice(0, i)] = l.slice(i + 1).trim();
                }
                page.info = o;
            }
        }
    }

    // logo + name
    Rectangle {
        Layout.fillWidth: true
        implicitHeight: 190
        radius: Marwatu.cardRadius
        color: Theme.alt
        border.width: 1; border.color: Theme.border

        Column {
            anchors.centerIn: parent
            spacing: 8
            // account picture as a circle inside a ring: ~/.face.icon, then ~/.face, then the one AccountsService keeps
            // (same lookup as the lock screen); the first letter of the user name when there is none
            Item {
                id: avatar
                anchors.horizontalCenter: parent.horizontalCenter
                width: 76; height: 76

                readonly property string home: Quickshell.env("HOME") || ""
                readonly property string user: Quickshell.env("USER") || "user"
                readonly property var faceFiles: [home + "/.face.icon", home + "/.face", "/var/lib/AccountsService/icons/" + user]
                property int faceTry: 0
                readonly property string faceSource: faceTry < faceFiles.length ? Store.fileUrl(faceFiles[faceTry]) : ""
                readonly property bool hasFace: faceLoader.status === Loader.Ready && faceLoader.item !== null
                                                && faceLoader.item.status === Image.Ready

                // the ring
                Rectangle {
                    anchors.fill: parent
                    radius: width / 2
                    color: "transparent"
                    border.width: 3
                    border.color: Theme.accent
                }
                // the disc inside it, with a small gap so the ring reads as a ring
                Item {
                    anchors.fill: parent
                    anchors.margins: 7
                    Rectangle {
                        anchors.fill: parent
                        radius: width / 2
                        color: Theme.accent
                        visible: !avatar.hasFace
                        Text {
                            anchors.centerIn: parent
                            text: avatar.user.charAt(0).toUpperCase()
                            color: Theme.accentText
                            font.family: Theme.font; font.pixelSize: Math.round(parent.height * 0.48); font.bold: true
                        }
                    }
                    Loader {
                        id: faceLoader
                        anchors.fill: parent
                        active: avatar.faceSource !== ""
                        source: "../../widgets/RoundImage.qml"
                        onLoaded: {
                            item.source = Qt.binding(() => avatar.faceSource);
                            item.failed.connect(() => { avatar.faceTry++; });      // not there: try the next place
                        }
                    }
                }
            }
            Text {
                anchors.horizontalCenter: parent.horizontalCenter
                text: Marwatu.name
                color: Theme.white
                font.family: Theme.font; font.pixelSize: 26; font.bold: true
                font.letterSpacing: 3
            }
            Text {
                anchors.horizontalCenter: parent.horizontalCenter
                text: Marwatu.tagline
                color: Theme.dim
                font.family: Theme.font; font.pixelSize: Theme.fontSize - 2
            }
        }
    }

    MwGroup {
        title: "This computer"

        MwInfoRow { title: "Device name"; value: page.info.host || "…" }
        MwInfoRow { title: "Operating system"; value: page.info.os || "…" }
        MwInfoRow { title: "Kernel"; value: page.info.kernel || "…" }
        MwInfoRow { title: "Processor"; value: page.info.cpu || "…" }
        MwInfoRow { title: "Memory"; value: page.info.mem || "…" }
        MwInfoRow { title: "Uptime"; value: page.info.uptime || "…" }
    }

    MwGroup {
        title: "Shell"

        MwInfoRow { title: "Victoria Shell"; value: Marwatu.edition !== "" ? Marwatu.edition : Marwatu.version }
        MwInfoRow { title: "Window manager"; value: Wm.isDwm ? (page.info.dwm ? page.info.dwm + " (X11)" : "dwm (X11)") : Wm.isLabwc ? "labwc (Wayland)" : (page.info.mango || "…") }
        MwInfoRow { title: "Quickshell"; value: page.info.qs || "…" }
        MwInfoRow { title: "Session"; value: page.info.session || "…" }
        MwInfoRow { title: "Theme"; value: Theme.pal.name }
        MwRow {
            title: "System information"
            subtitle: "Copy it to share it, for example in a bug report"
            MwButton { text: "Copy"; onClicked: Clip.copy(page.report) }
        }
    }
}
