import QtQuick 2.0
import SddmComponents 2.0

Rectangle {
    id: root

    width: 640
    height: 480

    // Dark fallback visible when no background image is configured
    // (system-modules.sddm.background = null) — keeps the light text and
    // login card readable. Fully covered by the Background image when one
    // is set, so this only shows on the wallpaper-less build.
    color: "#140f1e"

    property int sessionIndex: sessionBox.index

    TextConstants { id: textConstants }

    // Lavender palette
    readonly property color accent: "#b39ddb"
    readonly property color accentHover: "#d1c4e9"
    readonly property color cardBg: "#cc241f33"
    readonly property color fieldBg: "#00000000"
    readonly property color fieldBorder: "#66b39ddb"
    readonly property color textPrimary: "#f5f2fa"
    readonly property color textMuted: "#b8b0c8"
    readonly property color errorColor: "#ef9a9a"

    LayoutMirroring.enabled: Qt.locale().textDirection == Qt.RightToLeft
    LayoutMirroring.childrenInherit: true

    function doLogin() {
        errorText.visible = false
        sddm.login(userEntry.text, passwordEntry.text, sessionIndex)
    }

    Connections {
        target: sddm

        onLoginFailed: {
            passwordEntry.text = ""
            errorText.visible = true
        }
    }

    Background {
        anchors.fill: parent
        // Runtime override first (config.backgroundOverride — the file may not
        // exist); fall back to the store-baked config.background on load error.
        source: config.backgroundOverride ? config.backgroundOverride : config.background
        fillMode: Image.PreserveAspectCrop
        onStatusChanged: {
            if (status == Image.Error && source != config.background)
                source = config.background
        }
    }

    // Scrim for readability over any background
    Rectangle {
        anchors.fill: parent
        color: "#59140f1e"
    }

    // Clock (top center)
    Column {
        id: clockColumn
        anchors.top: parent.top
        anchors.topMargin: 44
        anchors.horizontalCenter: parent.horizontalCenter
        spacing: 2

        Text {
            id: clockTime
            anchors.horizontalCenter: parent.horizontalCenter
            color: root.textPrimary
            font.pixelSize: 56
            font.weight: Font.Light
        }

        Text {
            id: clockDate
            anchors.horizontalCenter: parent.horizontalCenter
            color: root.textMuted
            font.pixelSize: 14
        }
    }

    Timer {
        interval: 1000
        running: true
        repeat: true
        triggeredOnStart: true
        onTriggered: {
            clockTime.text = Qt.formatDateTime(new Date(), "HH:mm")
            clockDate.text = Qt.formatDateTime(new Date(), "dddd, dd MMMM")
        }
    }

    // Login card (center)
    Rectangle {
        id: card
        anchors.centerIn: parent
        width: 380
        height: cardColumn.height + 88
        radius: 14
        color: root.cardBg

        Column {
            id: cardColumn
            anchors.centerIn: parent
            width: parent.width - 72
            spacing: 14

            Text {
                width: parent.width
                text: sddm.hostName
                color: root.textMuted
                font.pixelSize: 13
                horizontalAlignment: Text.AlignHCenter
            }

            TextBox {
                id: userEntry
                width: parent.width
                height: 42
                text: userModel.lastUser
                font.pixelSize: 15
                color: root.fieldBg
                textColor: root.textPrimary
                borderColor: root.fieldBorder
                focusColor: root.accent
                hoverColor: root.accentHover
                KeyNavigation.tab: passwordEntry
                KeyNavigation.backtab: loginButton
            }

            PasswordBox {
                id: passwordEntry
                width: parent.width
                height: 42
                font.pixelSize: 15
                color: root.fieldBg
                textColor: root.textPrimary
                borderColor: root.fieldBorder
                focusColor: root.accent
                hoverColor: root.accentHover
                Keys.onPressed: {
                    if (event.key === Qt.Key_Return || event.key === Qt.Key_Enter) {
                        doLogin()
                        event.accepted = true
                    }
                }
                KeyNavigation.tab: sessionBox
                KeyNavigation.backtab: userEntry
            }

            Text {
                id: errorText
                width: parent.width
                visible: false
                text: textConstants.loginFailed
                color: root.errorColor
                font.pixelSize: 12
                horizontalAlignment: Text.AlignHCenter
            }

            ComboBox {
                id: sessionBox
                width: parent.width
                height: 36
                model: sessionModel
                index: sessionModel.lastIndex
                font.pixelSize: 13
                color: root.fieldBg
                textColor: root.textPrimary
                borderColor: root.fieldBorder
                focusColor: root.accent
                hoverColor: root.accentHover
                menuColor: "#2a2439"
                arrowColor: "#00000000"
                KeyNavigation.tab: loginButton
                KeyNavigation.backtab: passwordEntry
            }

            Rectangle {
                id: loginButton
                width: parent.width
                height: 42
                radius: 8
                color: loginArea.containsMouse ? root.accentHover : root.accent
                focus: true

                Text {
                    anchors.centerIn: parent
                    text: textConstants.login
                    color: "#241f33"
                    font.pixelSize: 14
                    font.bold: true
                }

                MouseArea {
                    id: loginArea
                    anchors.fill: parent
                    hoverEnabled: true
                    cursorShape: Qt.PointingHandCursor
                    onClicked: doLogin()
                }

                Keys.onReturnPressed: doLogin()
                Keys.onEnterPressed: doLogin()

                KeyNavigation.tab: userEntry
                KeyNavigation.backtab: sessionBox
            }
        }
    }

    // Power buttons (bottom center)
    Row {
        anchors.bottom: parent.bottom
        anchors.bottomMargin: 22
        anchors.horizontalCenter: parent.horizontalCenter
        spacing: 36

        Text {
            id: rebootButton
            visible: sddm.canReboot
            text: textConstants.reboot
            color: rebootArea.containsMouse ? root.textPrimary : root.textMuted
            font.pixelSize: 13

            MouseArea {
                id: rebootArea
                anchors.fill: parent
                hoverEnabled: true
                cursorShape: Qt.PointingHandCursor
                onClicked: sddm.reboot()
            }
        }

        Text {
            id: shutdownButton
            text: textConstants.shutdown
            color: shutdownArea.containsMouse ? root.textPrimary : root.textMuted
            font.pixelSize: 13

            MouseArea {
                id: shutdownArea
                anchors.fill: parent
                hoverEnabled: true
                cursorShape: Qt.PointingHandCursor
                onClicked: sddm.powerOff()
            }
        }
    }

    Component.onCompleted: {
        if (userEntry.text === "")
            userEntry.focus = true
        else
            passwordEntry.focus = true
    }
}
