import QtQuick
import QtQuick.Layouts
import "../core"
import "../services"

// Pending package updates (bar module "updates"). Keys: R check again, U update now (runs in your terminal).
Rectangle {
    id: card

    width: 380
    height: col.implicitHeight + 24
    radius: Theme.radius + 2
    color: Theme.cardBg
    border.width: 1
    border.color: Theme.cardBorder

    MouseArea { anchors.fill: parent }   // swallow clicks inside the card

    ColumnLayout {
        id: col
        anchors.fill: parent
        anchors.margins: 12
        spacing: 8

        RowLayout {
            Layout.fillWidth: true
            Text {
                Layout.fillWidth: true
                elide: Text.ElideRight
                text: Theme.icDownload + "  " + (Updates.count > 0 ? Updates.count + " update" + (Updates.count === 1 ? "" : "s") : "Updates")
                color: Theme.accent
                font.family: Theme.font; font.pixelSize: Theme.fontSize + 2; font.bold: true
            }
            MouseArea {
                Layout.preferredWidth: 28; Layout.preferredHeight: 28
                hoverEnabled: true
                onClicked: Updates.check()
                Rectangle { anchors.fill: parent; radius: Theme.radius; color: parent.containsMouse ? Theme.alt : "transparent" }
                Text {
                    anchors.centerIn: parent
                    text: Theme.icRefresh
                    color: Updates.checking ? Theme.yellow : Theme.accentLight
                    font.family: Theme.font; font.pixelSize: Theme.iconSize
                    RotationAnimator on rotation { running: Updates.checking; from: 0; to: 360; duration: 900; loops: Animation.Infinite }
                }
            }
        }

        Text {
            Layout.fillWidth: true
            wrapMode: Text.Wrap
            text: Updates.checking ? "Checking…"
                : Updates.unsupported ? "No supported package manager found. Set Config.updateCmd (a command that prints one package per line)."
                : Updates.lastChecked === 0 ? "Not checked yet"
                : Updates.count === 0 ? "Everything is up to date (" + Updates.manager + ", checked " + Qt.formatDateTime(new Date(Updates.lastChecked), "HH:mm") + ")"
                : Updates.manager + ", checked " + Qt.formatDateTime(new Date(Updates.lastChecked), "HH:mm")
            color: Theme.dim
            font.family: Theme.font; font.pixelSize: Theme.fontSize - 2
        }

        ListView {
            Layout.fillWidth: true
            Layout.preferredHeight: Math.min(contentHeight, 300)
            visible: Updates.count > 0
            clip: true
            spacing: 2
            model: Updates.packages
            boundsBehavior: Flickable.StopAtBounds
            delegate: Text {
                required property string modelData
                width: ListView.view.width
                elide: Text.ElideRight
                text: modelData
                color: Theme.fg
                font.family: Theme.font; font.pixelSize: Theme.fontSize - 2
            }
        }

        MouseArea {
            visible: Updates.count > 0 && Updates.runCmd !== ""
            Layout.fillWidth: true
            Layout.preferredHeight: 34
            hoverEnabled: true
            onClicked: { Updates.upgrade(); Ui.close(); }
            Rectangle { anchors.fill: parent; radius: Theme.radius; color: parent.containsMouse ? Theme.accentLight : Theme.accent }
            Text {
                anchors.centerIn: parent
                text: "Update now  (" + Updates.runCmd + ")"
                elide: Text.ElideRight
                width: parent.width - 16
                horizontalAlignment: Text.AlignHCenter
                color: Theme.accentText
                font.family: Theme.font; font.pixelSize: Theme.fontSize - 1; font.bold: true
            }
        }

        Text {
            Layout.fillWidth: true
            text: "keys: R check again  ·  U update now (in a terminal)"
            color: Theme.border
            font.family: Theme.font; font.pixelSize: Theme.fontSize - 3
        }
    }
}
