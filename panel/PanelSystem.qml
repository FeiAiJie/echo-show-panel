import QtQuick
import QtQuick.Layouts

Item {
    id: sysRoot
    required property bool active
    required property color bgColor
    required property color fgColor
    required property color accentColor
    required property string fontBody
    required property string fontHeading

    property int currentSubTab: 0

    readonly property var subTabs: [
        { icon: "monitoring",         label: "Usage" },
        { icon: "workspaces",         label: "Spaces" },
        { icon: "palette",            label: "Themes" },
        { icon: "volume_up",          label: "Audio" },
        { icon: "wifi",               label: "Net & BT" },
        { icon: "schedule",           label: "Time" },
        { icon: "power_settings_new", label: "Power" }
    ]

    onActiveChanged: backend.setSystemView(active, currentSubTab)
    onCurrentSubTabChanged: backend.setSystemView(active, currentSubTab)
    Component.onCompleted: backend.setSystemView(active, currentSubTab)

    RowLayout {
        anchors {
            fill: parent
            leftMargin: 12
            rightMargin: 12
            topMargin: 4
            bottomMargin: 10
        }
        spacing: 10

        // Left vertical sub-tab navigation rail
        Rectangle {
            Layout.preferredWidth: 138
            Layout.fillHeight: true
            radius: 16
            color: Qt.rgba(sysRoot.bgColor.r, sysRoot.bgColor.g, sysRoot.bgColor.b, 0.72)
            border.width: 1
            border.color: Qt.rgba(sysRoot.fgColor.r, sysRoot.fgColor.g, sysRoot.fgColor.b, 0.14)

            ColumnLayout {
                anchors.fill: parent
                anchors.margins: 6
                spacing: 5

                Repeater {
                    model: sysRoot.subTabs
                    delegate: Rectangle {
                        id: navBtn
                        required property int index
                        required property var modelData
                        readonly property bool selected: sysRoot.currentSubTab === index

                        Layout.fillWidth: true
                        Layout.fillHeight: true
                        radius: 11
                        color: selected
                            ? Qt.rgba(sysRoot.accentColor.r, sysRoot.accentColor.g, sysRoot.accentColor.b, 0.30)
                            : (navTap.pressed ? Qt.rgba(sysRoot.fgColor.r, sysRoot.fgColor.g, sysRoot.fgColor.b, 0.12) : "transparent")
                        border.width: selected ? 1.5 : 0
                        border.color: Qt.rgba(sysRoot.accentColor.r, sysRoot.accentColor.g, sysRoot.accentColor.b, 0.85)
                        scale: navTap.pressed ? 0.96 : 1.0
                        Behavior on scale { NumberAnimation { duration: 80 } }
                        Behavior on color { ColorAnimation { duration: 120 } }

                        RowLayout {
                            anchors {
                                fill: parent
                                leftMargin: 12
                                rightMargin: 8
                            }
                            spacing: 9

                            MatIcon {
                                icon: navBtn.modelData.icon
                                font.pixelSize: 19
                                color: navBtn.selected
                                    ? sysRoot.accentColor
                                    : Qt.rgba(sysRoot.fgColor.r, sysRoot.fgColor.g, sysRoot.fgColor.b, 0.72)
                            }
                            Text {
                                Layout.fillWidth: true
                                text: navBtn.modelData.label
                                font.family: sysRoot.fontHeading
                                font.pixelSize: 13
                                font.weight: navBtn.selected ? Font.DemiBold : Font.Medium
                                color: navBtn.selected
                                    ? sysRoot.fgColor
                                    : Qt.rgba(sysRoot.fgColor.r, sysRoot.fgColor.g, sysRoot.fgColor.b, 0.72)
                                elide: Text.ElideRight
                            }
                        }

                        TapHandler {
                            id: navTap
                            acceptedDevices: PointerDevice.AllDevices
                            onTapped: sysRoot.currentSubTab = navBtn.index
                        }
                    }
                }
            }
        }

        // Right content area hosting the 6 system sub-panels
        StackLayout {
            Layout.fillWidth: true
            Layout.fillHeight: true
            currentIndex: sysRoot.currentSubTab

            SysUsage {
                bgColor: sysRoot.bgColor
                fgColor: sysRoot.fgColor
                accentColor: sysRoot.accentColor
                fontBody: sysRoot.fontBody
                fontHeading: sysRoot.fontHeading
            }

            SysWorkspaces {
                bgColor: sysRoot.bgColor
                fgColor: sysRoot.fgColor
                accentColor: sysRoot.accentColor
                fontBody: sysRoot.fontBody
                fontHeading: sysRoot.fontHeading
            }

            SysThemes {
                bgColor: sysRoot.bgColor
                fgColor: sysRoot.fgColor
                accentColor: sysRoot.accentColor
                fontBody: sysRoot.fontBody
                fontHeading: sysRoot.fontHeading
            }

            SysAudio {
                bgColor: sysRoot.bgColor
                fgColor: sysRoot.fgColor
                accentColor: sysRoot.accentColor
                fontBody: sysRoot.fontBody
                fontHeading: sysRoot.fontHeading
            }

            SysNetBt {
                bgColor: sysRoot.bgColor
                fgColor: sysRoot.fgColor
                accentColor: sysRoot.accentColor
                fontBody: sysRoot.fontBody
                fontHeading: sysRoot.fontHeading
            }

            SysTime {
                bgColor: sysRoot.bgColor
                fgColor: sysRoot.fgColor
                accentColor: sysRoot.accentColor
                fontBody: sysRoot.fontBody
                fontHeading: sysRoot.fontHeading
            }

            SysPower {
                bgColor: sysRoot.bgColor
                fgColor: sysRoot.fgColor
                accentColor: sysRoot.accentColor
                fontBody: sysRoot.fontBody
                fontHeading: sysRoot.fontHeading
            }
        }
    }
}
