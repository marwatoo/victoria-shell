import QtQuick
import QtQuick.Layouts
import "../../core"

// title ........ ----o---- 42%
MwRow {
    id: row

    property real from: 0
    property real to: 100
    property real step: 1
    property real value: 0
    property int decimals: 0
    property string unit: ""
    property int sliderWidth: 200
    signal moved(real v)

    MwSlider {
        Layout.preferredWidth: row.sliderWidth
        from: row.from; to: row.to; step: row.step; value: row.value
        onMoved: v => row.moved(v)
    }
    Text {
        Layout.preferredWidth: 58
        horizontalAlignment: Text.AlignRight
        text: row.value.toFixed(row.decimals) + row.unit
        color: Theme.accentLight
        font.family: Theme.font; font.pixelSize: Theme.fontSize - 1; font.bold: true
    }
}
