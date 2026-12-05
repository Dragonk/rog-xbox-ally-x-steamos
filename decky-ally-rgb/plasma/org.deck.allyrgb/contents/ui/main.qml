pragma ComponentBehavior: Bound

import QtQuick
import QtQuick.Controls as QQC2
import QtQuick.Layouts
import org.kde.plasma.plasmoid
import org.kde.plasma.core as PlasmaCore
import org.kde.plasma.plasma5support as P5Support
import org.kde.kirigami as Kirigami

PlasmoidItem {
    id: root
    preferredRepresentation: compactRepresentation

    readonly property string backend: {
        var url = Qt.resolvedUrl(".").toString();
        var match = url.match(/^file:\/\/(.*)\/\.local\/share\/plasma\/plasmoids\//);
        return match ? decodeURIComponent(match[1]) + "/.local/bin/ally-rgb" : "/home/deck/.local/bin/ally-rgb";
    }
    readonly property var modeIds: ["solid", "breathing", "color_cycle", "rainbow", "strobing", "zones", "battery", "disabled"]

    property bool enabled: true
    property string mode: "solid"
    property int brightness: 80
    property string speed: "medium"
    property string direction: "right"
    property int colorR: 0
    property int colorG: 174
    property int colorB: 255
    property int color2R: 255
    property int color2G: 0
    property int color2B: 128
    property bool sleepAnimation: false
    property bool bootAnimation: false
    property bool chargingAnimation: false
    property bool hidReady: false
    property string statusText: "—"

    function t(pl, en) {
        return Qt.locale().name.indexOf("pl") === 0 ? pl : en;
    }
    function modeName(id) {
        var pl = {
            solid: "Stały",
            breathing: "Oddychanie",
            color_cycle: "Cykl kolorów",
            rainbow: "Tęcza",
            strobing: "Stroboskop",
            zones: "4 strefy",
            battery: "Bateria",
            disabled: "Wyłączony"
        };
        var en = {
            solid: "Static",
            breathing: "Breathing",
            color_cycle: "Color cycle",
            rainbow: "Rainbow",
            strobing: "Strobing",
            zones: "4 zones",
            battery: "Battery",
            disabled: "Off"
        };
        return t(pl[id] || id, en[id] || id);
    }
    function hex(n) {
        var s = Math.max(0, Math.min(255, Math.round(n))).toString(16).toUpperCase();
        return s.length < 2 ? "0" + s : s;
    }
    function colorHex(r, g, b) {
        return "#" + hex(r) + hex(g) + hex(b);
    }
    function currentColorHex() {
        return colorHex(colorR, colorG, colorB);
    }
    function speedName(id) {
        var pl = {
            low: "Niska",
            medium: "Średnia",
            high: "Wysoka"
        };
        var en = {
            low: "Low",
            medium: "Medium",
            high: "High"
        };
        return t(pl[id] || id, en[id] || id);
    }
    function directionName(id) {
        return t(id === "left" ? "Lewo" : "Prawo", id === "left" ? "Left" : "Right");
    }

    P5Support.DataSource {
        id: exec
        engine: "executable"
        connectedSources: []
        onNewData: function (sourceName, data) {
            var out = (data["stdout"] || "").trim();
            try {
                root.applyState(JSON.parse(out));
            } catch (e) {
                root.statusText = root.t("Błąd backendu", "Backend error");
            }
            exec.disconnectSource(sourceName);
        }
        function run(cmd) {
            connectSource(cmd);
        }
    }

    function applyState(j) {
        if (j.settings) {
            var s = j.settings;
            root.enabled = s.enabled === true;
            root.mode = s.mode || "solid";
            root.brightness = Number(s.brightness || 0);
            root.speed = s.speed || "medium";
            root.direction = s.direction || "right";
            if (s.color) {
                root.colorR = Number(s.color[0] || 0);
                root.colorG = Number(s.color[1] || 0);
                root.colorB = Number(s.color[2] || 0);
            }
            if (s.color2) {
                root.color2R = Number(s.color2[0] || 0);
                root.color2G = Number(s.color2[1] || 0);
                root.color2B = Number(s.color2[2] || 0);
            }
            root.sleepAnimation = s.sleep_animation === true;
            root.bootAnimation = s.boot_animation === true;
            root.chargingAnimation = s.charging_animation === true;
        }
        if (j.hardware) {
            root.hidReady = j.hardware.hid_ready === true;
        }
        root.statusText = j.ok === false ? root.t("Błąd zapisu", "Apply failed") : (root.hidReady ? "HID OK" : root.t("Brak HID", "No HID"));
    }

    function refresh() {
        exec.run(root.backend + " json");
    }
    function run(cmd) {
        exec.run(root.backend + " " + cmd);
        later.restart();
    }
    function setMode(id) {
        root.run("set mode " + id);
    }
    function setColor(which, r, g, b) {
        root.run("set " + which + " " + colorHex(r, g, b));
    }
    function colorChannel(which, channel) {
        if (which === "color2") {
            return channel === "r" ? color2R : (channel === "g" ? color2G : color2B);
        }
        return channel === "r" ? colorR : (channel === "g" ? colorG : colorB);
    }
    function setColorChannel(which, channel, value) {
        if (which === "color2") {
            if (channel === "r")
                color2R = value;
            else if (channel === "g")
                color2G = value;
            else
                color2B = value;
            root.setColor(which, color2R, color2G, color2B);
        } else {
            if (channel === "r")
                colorR = value;
            else if (channel === "g")
                colorG = value;
            else
                colorB = value;
            root.setColor(which, colorR, colorG, colorB);
        }
    }
    function toggleEnabled(on) {
        root.run("set enabled " + (on ? "true" : "false"));
    }

    Timer {
        interval: 5000
        repeat: true
        running: true
        triggeredOnStart: true
        onTriggered: root.refresh()
    }
    Timer {
        id: later
        interval: 1500
        repeat: false
        onTriggered: root.refresh()
    }

    Plasmoid.contextualActions: [
        PlasmaCore.Action {
            text: root.enabled ? root.t("Wyłącz podświetlenie", "Turn lighting off") : root.t("Włącz podświetlenie", "Turn lighting on")
            icon.name: "preferences-desktop-display"
            onTriggered: root.toggleEnabled(!root.enabled)
        },
        PlasmaCore.Action {
            text: root.t("Tryb", "Mode")
            enabled: false
        },
        PlasmaCore.Action {
            text: root.modeName("solid")
            checkable: true
            checked: root.mode === "solid"
            onTriggered: root.setMode("solid")
        },
        PlasmaCore.Action {
            text: root.modeName("color_cycle")
            checkable: true
            checked: root.mode === "color_cycle"
            onTriggered: root.setMode("color_cycle")
        },
        PlasmaCore.Action {
            text: root.modeName("rainbow")
            checkable: true
            checked: root.mode === "rainbow"
            onTriggered: root.setMode("rainbow")
        },
        PlasmaCore.Action {
            text: root.modeName("disabled")
            checkable: true
            checked: root.mode === "disabled"
            onTriggered: root.setMode("disabled")
        },
        PlasmaCore.Action {
            text: root.t("Panel sterowania", "Control panel")
            icon.name: "configure"
            onTriggered: root.expanded = true
        },
        PlasmaCore.Action {
            text: root.t("Reinicjalizuj", "Reinitialize")
            icon.name: "view-refresh"
            onTriggered: root.run("reinit")
        }
    ]

    compactRepresentation: MouseArea {
        id: compact
        Layout.minimumWidth: Kirigami.Units.iconSizes.smallMedium
        Layout.minimumHeight: Kirigami.Units.iconSizes.smallMedium
        onClicked: root.expanded = !root.expanded

        Kirigami.Icon {
            anchors.fill: parent
            source: "preferences-desktop-display"
            opacity: root.enabled ? 1.0 : 0.4
            active: compact.containsMouse
        }
        Rectangle {
            width: Math.max(6, Math.round(parent.width * 0.28))
            height: width
            radius: width / 2
            color: root.currentColorHex()
            border.width: 1
            border.color: Kirigami.Theme.textColor
            anchors.right: parent.right
            anchors.bottom: parent.bottom
            visible: root.enabled
        }
    }

    fullRepresentation: ColumnLayout {
        Layout.preferredWidth: Kirigami.Units.gridUnit * 20
        Layout.preferredHeight: Kirigami.Units.gridUnit * 30
        spacing: 0

        QQC2.ScrollView {
            id: scroll
            Layout.fillWidth: true
            Layout.fillHeight: true
            contentWidth: availableWidth

            ColumnLayout {
                width: scroll.availableWidth
                spacing: Kirigami.Units.smallSpacing

                RowLayout {
                    Layout.fillWidth: true
                    QQC2.Label {
                        text: "Ally RGB"
                        font.bold: true
                    }
                    Item {
                        Layout.fillWidth: true
                    }
                    QQC2.Label {
                        text: root.statusText
                        opacity: 0.65
                    }
                }

                RowLayout {
                    Layout.fillWidth: true
                    QQC2.Switch {
                        checked: root.enabled
                        onClicked: root.toggleEnabled(checked)
                    }
                    QQC2.Label {
                        text: root.t("Podświetlenie włączone", "Lighting enabled")
                        Layout.fillWidth: true
                    }
                }

                QQC2.Label {
                    text: root.t("Tryb", "Mode")
                    font.bold: true
                }
                GridLayout {
                    columns: 2
                    Layout.fillWidth: true
                    Repeater {
                        model: root.modeIds
                        QQC2.Button {
                            required property string modelData
                            Layout.fillWidth: true
                            text: root.modeName(modelData)
                            checkable: true
                            checked: root.mode === modelData
                            onClicked: root.setMode(modelData)
                        }
                    }
                }

                RowLayout {
                    Layout.fillWidth: true
                    QQC2.Label {
                        text: root.t("Jasność", "Brightness")
                    }
                    QQC2.Slider {
                        Layout.fillWidth: true
                        from: 0
                        to: 100
                        stepSize: 1
                        value: root.brightness
                        onMoved: root.brightness = Math.round(value)
                        onPressedChanged: {
                            if (!pressed)
                                root.run("set brightness " + root.brightness);
                        }
                    }
                    QQC2.Label {
                        text: root.brightness + "%"
                    }
                }

                QQC2.Label {
                    text: root.t("Prędkość", "Speed")
                    font.bold: true
                }
                RowLayout {
                    Layout.fillWidth: true
                    Repeater {
                        model: ["low", "medium", "high"]
                        QQC2.Button {
                            required property string modelData
                            Layout.fillWidth: true
                            text: root.speedName(modelData)
                            checkable: true
                            checked: root.speed === modelData
                            onClicked: root.run("set speed " + modelData)
                        }
                    }
                }

                QQC2.Label {
                    text: root.t("Kierunek", "Direction")
                    font.bold: true
                }
                RowLayout {
                    Layout.fillWidth: true
                    Repeater {
                        model: ["left", "right"]
                        QQC2.Button {
                            required property string modelData
                            Layout.fillWidth: true
                            text: root.directionName(modelData)
                            checkable: true
                            checked: root.direction === modelData
                            onClicked: root.run("set direction " + modelData)
                        }
                    }
                }

                QQC2.Label {
                    text: root.t("Kolor", "Colour")
                    font.bold: true
                }
                QQC2.TabBar {
                    id: colorTabs
                    Layout.fillWidth: true
                    QQC2.TabButton {
                        text: root.t("Kolor 1", "Colour 1")
                    }
                    QQC2.TabButton {
                        text: root.t("Kolor 2", "Colour 2")
                    }
                }
                StackLayout {
                    Layout.fillWidth: true
                    currentIndex: colorTabs.currentIndex

                    ColumnLayout {
                        Layout.fillWidth: true
                        RowLayout {
                            Layout.fillWidth: true
                            Rectangle {
                                Layout.preferredWidth: Kirigami.Units.gridUnit * 2
                                Layout.preferredHeight: Kirigami.Units.gridUnit * 1.4
                                radius: Kirigami.Units.smallSpacing
                                color: root.colorHex(root.colorR, root.colorG, root.colorB)
                                border.width: 1
                                border.color: Kirigami.Theme.textColor
                            }
                            QQC2.Label {
                                text: root.colorHex(root.colorR, root.colorG, root.colorB)
                                Layout.fillWidth: true
                            }
                        }
                        RowLayout {
                            Layout.fillWidth: true
                            QQC2.Label {
                                text: "R"
                                Layout.preferredWidth: Kirigami.Units.gridUnit
                            }
                            QQC2.Slider {
                                Layout.fillWidth: true
                                from: 0
                                to: 255
                                stepSize: 1
                                value: root.colorR
                                onMoved: root.colorR = Math.round(value)
                                onPressedChanged: {
                                    if (!pressed)
                                        root.setColor("color", root.colorR, root.colorG, root.colorB);
                                }
                            }
                            QQC2.Label {
                                text: root.colorR
                                Layout.preferredWidth: Kirigami.Units.gridUnit * 2
                            }
                        }
                        RowLayout {
                            Layout.fillWidth: true
                            QQC2.Label {
                                text: "G"
                                Layout.preferredWidth: Kirigami.Units.gridUnit
                            }
                            QQC2.Slider {
                                Layout.fillWidth: true
                                from: 0
                                to: 255
                                stepSize: 1
                                value: root.colorG
                                onMoved: root.colorG = Math.round(value)
                                onPressedChanged: {
                                    if (!pressed)
                                        root.setColor("color", root.colorR, root.colorG, root.colorB);
                                }
                            }
                            QQC2.Label {
                                text: root.colorG
                                Layout.preferredWidth: Kirigami.Units.gridUnit * 2
                            }
                        }
                        RowLayout {
                            Layout.fillWidth: true
                            QQC2.Label {
                                text: "B"
                                Layout.preferredWidth: Kirigami.Units.gridUnit
                            }
                            QQC2.Slider {
                                Layout.fillWidth: true
                                from: 0
                                to: 255
                                stepSize: 1
                                value: root.colorB
                                onMoved: root.colorB = Math.round(value)
                                onPressedChanged: {
                                    if (!pressed)
                                        root.setColor("color", root.colorR, root.colorG, root.colorB);
                                }
                            }
                            QQC2.Label {
                                text: root.colorB
                                Layout.preferredWidth: Kirigami.Units.gridUnit * 2
                            }
                        }
                    }

                    ColumnLayout {
                        Layout.fillWidth: true
                        RowLayout {
                            Layout.fillWidth: true
                            Rectangle {
                                Layout.preferredWidth: Kirigami.Units.gridUnit * 2
                                Layout.preferredHeight: Kirigami.Units.gridUnit * 1.4
                                radius: Kirigami.Units.smallSpacing
                                color: root.colorHex(root.color2R, root.color2G, root.color2B)
                                border.width: 1
                                border.color: Kirigami.Theme.textColor
                            }
                            QQC2.Label {
                                text: root.colorHex(root.color2R, root.color2G, root.color2B)
                                Layout.fillWidth: true
                            }
                        }
                        RowLayout {
                            Layout.fillWidth: true
                            QQC2.Label {
                                text: "R"
                                Layout.preferredWidth: Kirigami.Units.gridUnit
                            }
                            QQC2.Slider {
                                Layout.fillWidth: true
                                from: 0
                                to: 255
                                stepSize: 1
                                value: root.color2R
                                onMoved: root.color2R = Math.round(value)
                                onPressedChanged: {
                                    if (!pressed)
                                        root.setColor("color2", root.color2R, root.color2G, root.color2B);
                                }
                            }
                            QQC2.Label {
                                text: root.color2R
                                Layout.preferredWidth: Kirigami.Units.gridUnit * 2
                            }
                        }
                        RowLayout {
                            Layout.fillWidth: true
                            QQC2.Label {
                                text: "G"
                                Layout.preferredWidth: Kirigami.Units.gridUnit
                            }
                            QQC2.Slider {
                                Layout.fillWidth: true
                                from: 0
                                to: 255
                                stepSize: 1
                                value: root.color2G
                                onMoved: root.color2G = Math.round(value)
                                onPressedChanged: {
                                    if (!pressed)
                                        root.setColor("color2", root.color2R, root.color2G, root.color2B);
                                }
                            }
                            QQC2.Label {
                                text: root.color2G
                                Layout.preferredWidth: Kirigami.Units.gridUnit * 2
                            }
                        }
                        RowLayout {
                            Layout.fillWidth: true
                            QQC2.Label {
                                text: "B"
                                Layout.preferredWidth: Kirigami.Units.gridUnit
                            }
                            QQC2.Slider {
                                Layout.fillWidth: true
                                from: 0
                                to: 255
                                stepSize: 1
                                value: root.color2B
                                onMoved: root.color2B = Math.round(value)
                                onPressedChanged: {
                                    if (!pressed)
                                        root.setColor("color2", root.color2R, root.color2G, root.color2B);
                                }
                            }
                            QQC2.Label {
                                text: root.color2B
                                Layout.preferredWidth: Kirigami.Units.gridUnit * 2
                            }
                        }
                    }
                }

                QQC2.Label {
                    text: root.t("Sen i zasilanie", "Sleep & power")
                    font.bold: true
                }
                QQC2.Switch {
                    text: root.t("Animacja podczas snu", "Sleep animation")
                    checked: root.sleepAnimation
                    onClicked: root.run("set sleep_animation " + checked)
                }
                QQC2.Switch {
                    text: root.t("Animacja boot/shutdown", "Boot / shutdown animation")
                    checked: root.bootAnimation
                    onClicked: root.run("set boot_animation " + checked)
                }
                QQC2.Switch {
                    text: root.t("Animacja podczas ładowania", "Charging animation while asleep")
                    checked: root.chargingAnimation
                    onClicked: root.run("set charging_animation " + checked)
                }

                RowLayout {
                    Layout.fillWidth: true
                    QQC2.Button {
                        Layout.fillWidth: true
                        text: root.t("Reinicjalizuj", "Reinitialize")
                        onClicked: root.run("reinit")
                    }
                    QQC2.Button {
                        Layout.fillWidth: true
                        text: root.t("Odśwież", "Refresh")
                        onClicked: root.refresh()
                    }
                }
            }
        }
    }
}
