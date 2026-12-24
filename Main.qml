// Main.qml — Hulalisys: "Hula na parang Analysis"
// Galing sa C++ ang data at lahat ng kuwenta ("hula" = HulaApp, isang CoinEngine bawat coin).
// QtQuick at QtQuick.Layouts lang ang gamit, walang Controls.
//
// Itsura: title at Coins menu sa itaas, isang buong card bawat coin sa gitna (swipe),
// at buod ng lahat ng coin sa baba.
//
// Tungkol sa bilis:
//  - Tumatakbo lang ang animation ng "Bullish" kapag kita ang card at ang window.
//  - Walang Canvas o shader. Isang beses bawat segundo lang nag-a-update ang presyo.

import QtQuick
import QtQuick.Layouts

Window {
    id: root
    width: 400
    height: 820
    // para hindi mapaliit hanggang mawala ang laman (320 = pinakamakitid na phone)
    minimumWidth: 320
    minimumHeight: 480
    visible: true
    color: "#111111"
    title: "Hulalisys"

    // tumitigil ang animation kapag naka-minimize
    readonly property bool animationsEnabled: root.visible && root.visibility !== Window.Minimized

    property bool pickerOpen: false

    // pansamantalang laman habang naglo-load, para walang error sa bindings
    readonly property var placeholder: ({
        dip: ["", 0, "", "", 0], peak: ["", 0, "", "", 0],
        session_name: "", session_verdict: ["no", ""], checks: [], infos: [],
        swing_verdict: ["no", ""], tf: [], market: ["amber", ""], methods: [false, false, false, false],
        details: [], keyprices: [], pvb: []
    })

    // mga kulay
    readonly property color cGreen: "#00E676"
    readonly property color cGreenBorder: "#00C853"
    readonly property color cAmber: "#FAC775"
    readonly property color cAmberBorder: "#BA7517"
    readonly property color cRed: "#F09595"
    readonly property color cRedBorder: "#E24B4A"
    readonly property color cOrange: "#F0997B"
    readonly property color cTeal: "#5DCAA5"
    readonly property color cMuted: "#B3B3B3"
    readonly property color cDim: "#878787"
    readonly property color cBlue: "#378ADD"
    readonly property color cCardBorder: "#185FA5"
    readonly property color cGroupBg: "#0A0A12"
    readonly property color cGroupBorder: "#2E2E4A"
    readonly property color cPurple: "#534AB7"

    function col(name) {
        if (name === "green") return cGreen
        if (name === "amber") return cAmber
        if (name === "red") return cRed
        if (name === "muted") return cMuted
        return "#EFEFEF"
    }
    readonly property var wordOf: ({ "green": "Bullish", "amber": "Sideways", "red": "Bearish" })

    // Pang-mobile: iisang column lang. Hanggang 560px ang lapad at nakagitna,
    // para hindi mabanat kapag binuksan sa malapad na screen.
    readonly property real contentMaxWidth: 560
    // Napakakitid na telepono: gawing tig-isang column ang maliliit na grid para hindi maputol ang mga label
    readonly property bool compact: root.width < 400

    // mga piyesa na paulit-ulit gamitin

    component Divider: RowLayout {
        property string text
        Layout.fillWidth: true
        Layout.topMargin: 4
        Layout.bottomMargin: 6
        spacing: 10
        Rectangle { Layout.fillWidth: true; height: 1; color: root.cPurple }
        Text {
            text: parent.text
            font.pixelSize: 11; font.letterSpacing: 2
            color: "#D9B3FF"; style: Text.Outline; styleColor: "#3A1F66"
        }
        Rectangle { Layout.fillWidth: true; height: 1; color: root.cPurple }
    }

    component Caption: Text {
        font.pixelSize: 11; color: root.cMuted
        Layout.fillWidth: true; wrapMode: Text.WordWrap
    }

    // Sariling guhit ang mga icon. Wala kasi sa font ng Android ang ilang simbolo,
    // kaya nawawala o nag-iiba ang laki. Dito, pareho ang sukat sa lahat ng phone.
    component Icon: Canvas {
        property string kind              // "buy" | "wait" | "no" | "x" | "refresh" | "list" | "more"
        property color tint: "#EFEFEF"
        property int size: 16
        implicitWidth: size; implicitHeight: size
        onKindChanged: requestPaint()
        onTintChanged: requestPaint()
        onPaint: {
            const c = getContext("2d")
            c.reset()
            c.scale(width / 16, height / 16)      // nakaguhit lahat sa 16x16
            c.strokeStyle = tint
            c.lineWidth = 1.8; c.lineCap = "round"; c.lineJoin = "round"
            c.beginPath()
            const line = (x1, y1, x2, y2) => { c.moveTo(x1, y1); c.lineTo(x2, y2) }
            if (kind === "buy") {
                line(3, 8.5, 6.5, 12); c.lineTo(13, 4.5)
            } else if (kind === "wait") {
                c.ellipse(2.8, 2.8, 10.4, 10.4); line(8, 5.2, 8, 8); c.lineTo(10, 9.2)
            } else if (kind === "no") {
                c.ellipse(2.8, 2.8, 10.4, 10.4); line(4.4, 11.6, 11.6, 4.4)
            } else if (kind === "x") {
                line(3.5, 3.5, 12.5, 12.5); line(12.5, 3.5, 3.5, 12.5)
            } else if (kind === "refresh") {
                c.arc(8, 8, 5.5, 0, Math.PI * 1.73, false); line(13.5, 2, 13.5, 5); c.lineTo(10.5, 5)
            } else if (kind === "list") {
                c.roundedRect(2, 2.5, 12, 11, 1.5, 1.5); line(5, 6, 11, 6); line(5, 8.5, 11, 8.5); line(5, 11, 11, 11)
            } else if (kind === "more") {
                line(3, 8, 3.01, 8); line(8, 8, 8.01, 8); line(13, 8, 13.01, 8)
            }
            c.stroke()
        }
    }

    component Row2: RowLayout {
        // isang linya: label sa kaliwa, value sa kanan
        property string label
        property string value
        property color valueColor: "#EFEFEF"
        property string icon: ""
        property color iconColor: root.cGreen
        Layout.fillWidth: true
        spacing: 6
        Icon { visible: parent.icon !== ""; kind: parent.icon; tint: parent.iconColor; size: 12 }
        Text { text: parent.label; color: root.cMuted; font.pixelSize: 13; Layout.fillWidth: true; elide: Text.ElideRight }
        Text { text: parent.value; color: parent.valueColor; font.pixelSize: 13; horizontalAlignment: Text.AlignRight }
    }

    component Card: Rectangle {
        default property alias content: inner.data
        property color borderColor: root.cCardBorder
        Layout.fillWidth: true
        implicitHeight: inner.implicitHeight + 16
        radius: 8; color: "transparent"; border.width: 1; border.color: borderColor
        ColumnLayout {
            id: inner
            anchors.fill: parent; anchors.margins: 8; anchors.leftMargin: 10; anchors.rightMargin: 10
            spacing: 2
        }
    }

    component Meter: ColumnLayout {
        id: meterRoot
        property bool isPeak: false
        property var d                         // [word, score, value, note]
        readonly property int score: d[1]
        readonly property int level: d[4]          // 0 = wala, 1 = mild, 2 = deep/high
        readonly property color tone: level === 0 ? root.cMuted : (isPeak ? root.cTeal : root.cAmber)
        Layout.fillWidth: true
        spacing: 8

        Caption { text: (isPeak ? "PEAK METER" : "DIP METER") + " · info only, not part of verdict" }
        Rectangle {
            Layout.fillWidth: true
            implicitHeight: mcol.implicitHeight + 20
            radius: 10; color: "transparent"; border.width: 1
            border.color: level === 0 ? "#444444" : (isPeak ? "#1D9E75" : root.cAmberBorder)
            ColumnLayout {
                id: mcol
                anchors.fill: parent; anchors.margins: 10
                spacing: 6
                RowLayout {
                    Layout.fillWidth: true
                    Text {
                        text: (level === 0 ? "– " : (isPeak ? "▲ " : "▼ ")) + d[0]
                        color: tone; font.pixelSize: 20; font.weight: Font.Medium
                        Layout.fillWidth: true
                    }
                    Text { text: "score " + score + " / 5"; color: root.cMuted; font.pixelSize: 12 }
                }
                RowLayout {
                    Layout.fillWidth: true; spacing: 3
                    Repeater {
                        model: 5
                        Rectangle {
                            required property int index
                            Layout.fillWidth: true; Layout.preferredWidth: 1
                            implicitHeight: 8; radius: 2
                            color: index < meterRoot.score ? (meterRoot.isPeak ? "#1D9E75" : "#EF9F27") : "#333333"
                        }
                    }
                }
                RowLayout {
                    Layout.fillWidth: true
                    Text { text: isPeak ? "No peak" : "No dip"; color: root.cDim; font.pixelSize: 11; Layout.fillWidth: true }
                    Text { text: "Mild"; color: root.cDim; font.pixelSize: 11; Layout.fillWidth: true; horizontalAlignment: Text.AlignHCenter }
                    Text { text: isPeak ? "High" : "Deep"; color: root.cDim; font.pixelSize: 11; Layout.fillWidth: true; horizontalAlignment: Text.AlignRight }
                }
            }
        }
        Rectangle {
            Layout.fillWidth: true
            implicitHeight: bcol.implicitHeight + 20
            radius: 10; color: "transparent"; border.width: 1
            border.color: isPeak ? "#0F6E56" : "#D85A30"
            ColumnLayout {
                id: bcol
                anchors.fill: parent; anchors.margins: 10
                spacing: 2
                Text { text: isPeak ? "Possible high today" : "Possible low today"; color: root.cMuted; font.pixelSize: 11; Layout.alignment: Qt.AlignHCenter }
                Text { text: d[2]; color: isPeak ? root.cTeal : root.cOrange; font.pixelSize: 24; font.weight: Font.Medium; Layout.alignment: Qt.AlignHCenter }
                Text {
                    text: d[3]; color: root.cMuted; font.pixelSize: 11
                    Layout.fillWidth: true; wrapMode: Text.WordWrap; horizontalAlignment: Text.AlignHCenter
                }
            }
        }
    }

    component GroupBox: Rectangle {
        default property alias content: gbody.data
        property string icon
        property string title
        property string info
        Layout.fillWidth: true
        implicitHeight: gcol.implicitHeight + 20
        radius: 12; color: root.cGroupBg; border.width: 1; border.color: root.cGroupBorder
        ColumnLayout {
            id: gcol
            anchors.fill: parent; anchors.margins: 10
            spacing: 8
            RowLayout {
                Layout.fillWidth: true; spacing: 8
                Icon { kind: icon; tint: root.cBlue; size: 16 }
                Text { text: title; color: "white"; font.pixelSize: 15; font.weight: Font.Medium }
                Text {
                    text: info; color: root.cMuted; font.pixelSize: 11
                    Layout.fillWidth: true; horizontalAlignment: Text.AlignRight; wrapMode: Text.WordWrap
                }
            }
            Rectangle { Layout.fillWidth: true; height: 1; color: root.cGroupBorder }
            ColumnLayout { id: gbody; Layout.fillWidth: true; spacing: 8 }
        }
    }

    // ----- Verdict card (Bullish / Sideways / Bearish) -----
    component VerdictCard: Rectangle {
        id: vc
        property string kind          // "buy" | "wait" | "no"
        property string note
        readonly property bool isBuy: kind === "buy"
        property bool active: true       // false kapag hindi ito ang card na nasa harap
        readonly property bool animate: isBuy && active && root.animationsEnabled && vc.visible

        Layout.fillWidth: true
        implicitHeight: vcol.implicitHeight + 22
        radius: 10; color: "black"; border.width: 1
        border.color: isBuy ? root.cGreenBorder : (kind === "wait" ? root.cAmberBorder : root.cRedBorder)
        transformOrigin: Item.Center

        // Pagsabog: nasa loob ng rectangular clip na 3px ang layo sa gilid,
        // kaya hindi lumalampas sa kurba ng sulok kahit walang shader mask.
        Item {
            id: burstClip
            anchors.fill: parent; anchors.margins: 3
            clip: true
            visible: vc.isBuy
            Rectangle {
                id: radar
                // Ang laki ay sumusunod sa card (diagonal + kaunti), kaya laging sakop ang buong box.
                // Ang animation ay scale lang mula 0.03 hanggang 1, kaya hindi na kailangang kuwentahin ulit.
                width: Math.sqrt(vc.width * vc.width + vc.height * vc.height) + 10
                height: width; radius: width / 2
                anchors.centerIn: parent
                color: Qt.rgba(0, 230 / 255, 118 / 255, 0.30)
                opacity: 0; scale: 0.03
            }
        }

        ColumnLayout {
            id: vcol
            anchors.centerIn: parent
            width: parent.width - 20
            spacing: 2
            Row {
                Layout.alignment: Qt.AlignHCenter
                spacing: 0
                Item {
                    implicitWidth: 26; implicitHeight: 18
                    Layout.alignment: Qt.AlignVCenter
                    Icon {
                        kind: vc.kind === "buy" ? "buy" : (vc.kind === "wait" ? "wait" : "no")
                        tint: vc.isBuy ? root.cGreen : (vc.kind === "wait" ? root.cAmber : root.cRed)
                        size: 18
                    }
                }
                // "Bullish" ay hinati sa bawat letra para sa alon
                Repeater {
                    model: vc.isBuy ? "Bullish".split("") : []
                    Text {
                        id: letter
                        required property string modelData
                        required property int index
                        text: modelData === " " ? "\u00A0" : modelData
                        color: root.cGreen; font.pixelSize: 20; font.weight: Font.Medium
                        SequentialAnimation {
                            running: vc.animate
                            onRunningChanged: if (!running) letter.y = 0
                            PauseAnimation { duration: (letter.index + 1) * 120 }
                            SequentialAnimation {
                                loops: Animation.Infinite
                                YAnimator { target: letter; from: 0; to: -5; duration: 350; easing.type: Easing.InOutSine }
                                YAnimator { target: letter; from: -5; to: 0; duration: 350; easing.type: Easing.InOutSine }
                                PauseAnimation { duration: 700 }
                            }
                        }
                    }
                }
                Text {
                    visible: !vc.isBuy
                    text: vc.kind === "wait" ? "Sideways" : "Bearish"
                    color: vc.kind === "wait" ? root.cAmber : root.cRed
                    font.pixelSize: 20; font.weight: Font.Medium
                }
            }
            Text {
                text: vc.note; color: root.cMuted; font.pixelSize: 11
                Layout.fillWidth: true; horizontalAlignment: Text.AlignHCenter; wrapMode: Text.WordWrap
            }
        }

        // Border trace: dalawang ilaw mula sa gitna ng itaas, nagbabanggaan sa gitna ng ibaba
        Item {
            id: traceLayer
            anchors.fill: parent
            visible: vc.isBuy
            readonly property real a: 0.5          // gitna ng 1px na border
            readonly property real r: 9.5          // radius sa gitna ng border
            Repeater {
                model: vc.isBuy ? 8 : 0            // 4 pakanan + 4 pakaliwa (ulo + 3 buntot)
                Rectangle {
                    id: seg
                    required property int index
                    readonly property bool cw: index < 4
                    readonly property int tailIdx: index % 4
                    readonly property real baseOpacity: [1.0, 0.65, 0.4, 0.2][tailIdx]
                    width: 9; height: 2; radius: 1
                    color: ["#CCFFE5", "#69F0AE", "#00E676", "#00C853"][tailIdx]
                    opacity: 0
                    x: vc.width / 2 - width / 2; y: traceLayer.a - height / 2

                    SequentialAnimation {
                        running: vc.animate
                        onRunningChanged: if (!running) seg.opacity = 0
                        PauseAnimation { duration: seg.tailIdx * 50 }
                        SequentialAnimation {
                            loops: Animation.Infinite
                            PropertyAction { target: seg; property: "opacity"; value: seg.baseOpacity }
                            PathAnimation {
                                target: seg; duration: 1856
                                easing.type: Easing.InOutQuad
                                orientation: PathAnimation.RightFirst
                                anchorPoint: Qt.point(seg.width / 2, seg.height / 2)
                                path: seg.cw ? pathCw : pathCcw
                            }
                            OpacityAnimator { target: seg; to: 0; duration: 96 }
                            PauseAnimation { duration: 1248 }
                        }
                    }
                }
            }
            Path {
                id: pathCw
                readonly property real w: vc.width
                readonly property real h: vc.height
                readonly property real a: traceLayer.a
                readonly property real r: traceLayer.r
                startX: w / 2; startY: a
                PathLine { x: pathCw.w - pathCw.a - pathCw.r; y: pathCw.a }
                PathArc { x: pathCw.w - pathCw.a; y: pathCw.a + pathCw.r; radiusX: pathCw.r; radiusY: pathCw.r }
                PathLine { x: pathCw.w - pathCw.a; y: pathCw.h - pathCw.a - pathCw.r }
                PathArc { x: pathCw.w - pathCw.a - pathCw.r; y: pathCw.h - pathCw.a; radiusX: pathCw.r; radiusY: pathCw.r }
                PathLine { x: pathCw.w / 2; y: pathCw.h - pathCw.a }
            }
            Path {
                id: pathCcw
                readonly property real w: vc.width
                readonly property real h: vc.height
                readonly property real a: traceLayer.a
                readonly property real r: traceLayer.r
                startX: w / 2; startY: a
                PathLine { x: pathCcw.a + pathCcw.r; y: pathCcw.a }
                PathArc { x: pathCcw.a; y: pathCcw.a + pathCcw.r; radiusX: pathCcw.r; radiusY: pathCcw.r; direction: PathArc.Counterclockwise }
                PathLine { x: pathCcw.a; y: pathCcw.h - pathCcw.a - pathCcw.r }
                PathArc { x: pathCcw.a + pathCcw.r; y: pathCcw.h - pathCcw.a; radiusX: pathCcw.r; radiusY: pathCcw.r; direction: PathArc.Counterclockwise }
                PathLine { x: pathCcw.w / 2; y: pathCcw.h - pathCcw.a }
            }
        }

        // Tibok ng buong card (render thread)
        SequentialAnimation {
            running: vc.animate
            loops: Animation.Infinite
            onRunningChanged: if (!running) { vc.scale = 1; vc.opacity = 1 }
            ParallelAnimation {
                ScaleAnimator { target: vc; from: 1; to: 1.03; duration: 750; easing.type: Easing.InOutSine }
                OpacityAnimator { target: vc; from: 1; to: 0.88; duration: 750; easing.type: Easing.InOutSine }
            }
            ParallelAnimation {
                ScaleAnimator { target: vc; from: 1.03; to: 1; duration: 750; easing.type: Easing.InOutSine }
                OpacityAnimator { target: vc; from: 0.88; to: 1; duration: 750; easing.type: Easing.InOutSine }
            }
        }

        // Pagsabog pagkatapos ng banggaan (3.2s bawat ikot, kasabay ng trace)
        SequentialAnimation {
            running: vc.animate
            loops: Animation.Infinite
            onRunningChanged: if (!running) { radar.opacity = 0; radar.scale = 0.03 }
            PauseAnimation { duration: 1856 }
            ParallelAnimation {
                ScaleAnimator { target: radar; to: 0.03; duration: 1 }
                OpacityAnimator { target: radar; to: 0.95; duration: 64 }
            }
            ParallelAnimation {
                ScaleAnimator { target: radar; from: 0.03; to: 1; duration: 800; easing.type: Easing.OutQuad }
                OpacityAnimator { target: radar; from: 0.95; to: 0.4; duration: 800 }
            }
            OpacityAnimator { target: radar; to: 0; duration: 479 }
        }
    }
    // Buong pagsusuri ng isang coin (ito yung dating buong screen)
    component DetailView: Item {
        id: dv
        property var coin
        property bool active: true
        // kapag walang coin (nasa home), ito muna para hindi mag-error ang bindings
        readonly property var c: coin ? coin : ({ base: "", symbol: "", error: "", busy: false, priceText: "", updated: "", refresh: function() {} })
        signal back()
        readonly property bool ready: !!coin && coin.result !== undefined && coin.result.dip !== undefined
        readonly property var s: ready ? coin.result : root.placeholder

        ColumnLayout {
            anchors.fill: parent
            // walang margin sa itaas/baba, nasa labas na; sa gilid maliit lang para kasya sa 320px
            anchors.leftMargin: root.width < 360 ? 4 : 10
            anchors.rightMargin: root.width < 360 ? 4 : 10
            spacing: 10

            // Habang wala pang data o may error
            Rectangle {
                visible: !dv.ready
                Layout.fillWidth: true; Layout.fillHeight: true
                Layout.maximumWidth: root.contentMaxWidth; Layout.alignment: Qt.AlignHCenter
                radius: 12; color: "black"; border.width: 1; border.color: root.cBlue
                ColumnLayout {
                    anchors.centerIn: parent; width: parent.width - 40; spacing: 12
                    Text { text: dv.c.base + "/USDT"; color: "white"; font.pixelSize: 22; Layout.alignment: Qt.AlignHCenter }
                    Text {
                        text: dv.c.error !== "" ? dv.c.error : "Loading " + dv.c.base + " data…"
                        color: dv.c.error !== "" ? root.cRed : root.cMuted; font.pixelSize: 13
                        Layout.fillWidth: true; wrapMode: Text.WordWrap; horizontalAlignment: Text.AlignHCenter
                    }
                    Rectangle {
                        visible: dv.c.error !== "" && !dv.c.busy
                        Layout.alignment: Qt.AlignHCenter
                        implicitWidth: 120; implicitHeight: 32; radius: 8; color: "transparent"; border.width: 1; border.color: root.cBlue
                        Row {
                            anchors.centerIn: parent; spacing: 6
                            Icon { kind: "refresh"; size: 14; anchors.verticalCenter: parent.verticalCenter }
                            Text { text: "Try again"; color: "#EFEFEF"; font.pixelSize: 13 }
                        }
                        TapHandler { onTapped: dv.c.refresh() }
                    }
                }
            }

            // ito ang lalagyan: nakapirmi ang asul na border, ang laman lang sa loob ang nag-i-scroll
            Rectangle {
                visible: dv.ready
                Layout.fillWidth: true
                Layout.fillHeight: true
                radius: 12; color: "black"; border.width: 1; border.color: root.cBlue
                clip: true

                // header ng card: laging kita, hindi sumasama sa scroll
                Item {
                    id: dhead
                    anchors.left: parent.left; anchors.right: parent.right; anchors.top: parent.top
                    anchors.margins: 1
                    height: headRow.implicitHeight + 24
                    RowLayout {
                        id: headRow
                        anchors.left: parent.left; anchors.right: parent.right; anchors.top: parent.top
                        anchors.leftMargin: 14; anchors.rightMargin: 14; anchors.topMargin: 14
                        ColumnLayout {
                            Layout.fillWidth: true
                            spacing: 1
                            Row {
                                spacing: 6
                                Text { text: dv.c.base; color: "white"; font.pixelSize: 20; font.weight: Font.DemiBold }
                                Text { text: "/USDT"; color: root.cDim; font.pixelSize: 12; anchors.bottom: parent.bottom; anchors.bottomMargin: 3 }
                            }
                            Row {
                                spacing: 4
                                Text { text: "Current Price:"; color: root.cMuted; font.pixelSize: 11 }
                                Text {
                                    text: dv.c.priceText
                                    color: "white"; font.pixelSize: 11; font.weight: Font.Medium
                                }
                                Text {
                                    text: hula.live ? "● live" : "offline · reconnecting…"
                                    color: hula.live ? root.cGreen : root.cDim; font.pixelSize: 10
                                    anchors.verticalCenter: parent.verticalCenter
                                }
                            }
                            Text {
                                text: (dv.c.busy ? "Refreshing… · " : "") + "Updated " + dv.c.updated
                                      + (dv.c.error !== "" ? " · " + dv.c.error : "")
                                color: dv.c.error !== "" ? root.cRed : root.cDim; font.pixelSize: 10
                                Layout.fillWidth: true; wrapMode: Text.WordWrap
                            }
                        }
                        Rectangle {
                            Layout.alignment: Qt.AlignTop
                            width: 28; height: 24; radius: 8; color: "transparent"; border.width: 1; border.color: "#5E5E5E"
                            Icon { anchors.centerIn: parent; kind: "x"; size: 12 }
                            TapHandler { onTapped: Qt.quit() }
                        }
                    }
                    Rectangle { anchors.left: parent.left; anchors.right: parent.right; anchors.bottom: parent.bottom; height: 1; color: "#1F2A3A" }
                }

                Flickable {
                    id: dflick
                    anchors.left: parent.left; anchors.right: parent.right; anchors.bottom: parent.bottom
                    anchors.top: dhead.bottom
                    anchors.margins: 1             // para hindi matakpan ang border
                    anchors.topMargin: 0
                    contentWidth: dpopup.width
                    contentHeight: dpopup.height
                    clip: true
                    boundsBehavior: Flickable.StopAtBounds

                    Item {
                        id: dpopup
                        // Hindi lumiliit sa 260px (kasya sa card sa 320px na telepono): kung mas makitid pa ang screen, puwedeng i-scroll pakanan
                        width: Math.max(258, Math.min(dflick.width, root.contentMaxWidth))
                        x: Math.max(0, (dflick.width - width) / 2)
                        height: dbody.implicitHeight + 26

                        ColumnLayout {
                            id: dbody
                            anchors.left: parent.left; anchors.right: parent.right; anchors.top: parent.top
                            anchors.margins: 14
                            anchors.topMargin: 12
                            spacing: 10

                            Divider { text: "METERS" }
                            Meter { d: dv.s.dip }
                            Meter { d: dv.s.peak; isPeak: true }

                            Divider { text: "VERDICTS" }

                            // ----- SESSION -----
                            GroupBox {
                                icon: "wait"; title: "Session"; info: dv.s.session_name
                                VerdictCard { active: dv.active; kind: dv.s.session_verdict[0]; note: dv.s.session_verdict[1] }
                                Card {
                                    Repeater {
                                        model: dv.s.checks
                                        Row2 {
                                            required property var modelData
                                            icon: modelData[0] === 1 ? "buy" : (modelData[0] === 0 ? "x" : "more")
                                            iconColor: modelData[0] === 1 ? root.cGreen : (modelData[0] === 0 ? root.cRed : root.cMuted)
                                            label: modelData[1] ?? ""; value: modelData[2] ?? ""; valueColor: root.col(modelData[3])
                                        }
                                    }
                                    Rectangle { Layout.fillWidth: true; height: 1; color: "#444444"; Layout.topMargin: 3; Layout.bottomMargin: 3 }
                                    Repeater {
                                        model: dv.s.infos
                                        Row2 { required property var modelData; label: modelData[0] ?? ""; value: modelData[1] ?? ""; valueColor: root.col(modelData[2]) }
                                    }
                                }
                            }

                            // ----- SWING -----
                            GroupBox {
                                icon: "list"; title: "Swing"; info: "24H · 12H · 6H"
                                VerdictCard { active: dv.active; kind: dv.s.swing_verdict[0]; note: dv.s.swing_verdict[1] }

                                GridLayout {
                                    Layout.fillWidth: true
                                    columns: 2; columnSpacing: 6; rowSpacing: 6
                                    Repeater {
                                        model: dv.s.tf
                                        Card {
                                            required property var modelData
                                            Text { text: modelData[0]; color: root.cMuted; font.pixelSize: 11 }
                                            Text {
                                                text: root.wordOf[modelData[1]] + " " + modelData[2]
                                                color: root.col(modelData[1]); font.pixelSize: 13; font.weight: Font.Medium
                                            }
                                        }
                                    }
                                    Card {
                                        Text { text: "Market · 200-day MA"; color: root.cMuted; font.pixelSize: 11 }
                                        Text { text: dv.s.market[1]; color: root.col(dv.s.market[0]); font.pixelSize: 13; font.weight: Font.Medium }
                                    }
                                }

                                Card {
                                    Text { text: "Verdicts"; color: "white"; font.pixelSize: 13; font.weight: Font.Medium; Layout.bottomMargin: 2 }
                                    GridLayout {
                                        Layout.fillWidth: true; columns: root.compact ? 1 : 2; columnSpacing: 12; rowSpacing: 3
                                        Repeater {
                                            model: ["Normal", "Strict", "Loose", "Conservative"]
                                            Row2 {
                                                required property string modelData
                                                required property int index
                                                label: modelData
                                                value: dv.s.methods[index] ? "Can buy" : "Don't buy"
                                                valueColor: dv.s.methods[index] ? root.cGreen : root.cRed
                                            }
                                        }
                                    }
                                }

                                Card {
                                    borderColor: root.cGreenBorder
                                    Text { text: "Details"; color: "white"; font.pixelSize: 13; font.weight: Font.Medium; Layout.bottomMargin: 2 }
                                    // header ng table
                                    RowLayout {
                                        Layout.fillWidth: true; spacing: 0
                                        Repeater {
                                            model: ["", "24H", "12H", "6H"]
                                            Text {
                                                required property string modelData
                                                required property int index
                                                text: modelData; color: root.cMuted; font.pixelSize: 12
                                                Layout.fillWidth: true; Layout.preferredWidth: index === 0 ? 4 : 2
                                                horizontalAlignment: index === 0 ? Text.AlignLeft : Text.AlignHCenter
                                            }
                                        }
                                    }
                                    Rectangle { Layout.fillWidth: true; height: 1; color: "#5E5E5E" }
                                    // isang row bawat indicator
                                    Repeater {
                                        model: dv.s.details
                                        ColumnLayout {
                                            required property var modelData
                                            required property int index
                                            Layout.fillWidth: true; spacing: 3
                                            RowLayout {
                                                Layout.fillWidth: true; spacing: 0
                                                Text { text: modelData[0]; color: "#EFEFEF"; font.pixelSize: 12; Layout.fillWidth: true; Layout.preferredWidth: 4 }
                                                Repeater {
                                                    model: modelData[1]
                                                    Text {
                                                        required property var modelData
                                                        text: modelData[0]; color: root.col(modelData[1]); font.pixelSize: 12
                                                        Layout.fillWidth: true; Layout.preferredWidth: 2; horizontalAlignment: Text.AlignHCenter
                                                    }
                                                }
                                            }
                                            Rectangle {
                                                visible: index < dv.s.details.length - 1
                                                Layout.fillWidth: true; height: 1; color: "#444444"
                                            }
                                        }
                                    }
                                }

                                GridLayout {
                                    Layout.fillWidth: true; columns: root.compact ? 1 : 2; columnSpacing: 6; rowSpacing: 6
                                    Card {
                                        Layout.alignment: Qt.AlignTop
                                        Text { text: "Key prices"; color: "white"; font.pixelSize: 13; font.weight: Font.Medium }
                                        Repeater {
                                            model: dv.s.keyprices
                                            Row2 { required property var modelData; label: modelData[0] ?? ""; value: modelData[1] ?? ""; valueColor: root.col(modelData[2]) }
                                        }
                                    }
                                    Card {
                                        Layout.alignment: Qt.AlignTop
                                        Text { text: "Price vs before"; color: "white"; font.pixelSize: 13; font.weight: Font.Medium }
                                        Repeater {
                                            model: dv.s.pvb
                                            Row2 {
                                                required property var modelData
                                                label: modelData[0]; value: modelData[1]
                                                valueColor: modelData[1].charAt(0) === "+" ? root.cGreen : root.cRed
                                            }
                                        }
                                    }
                                }
                            }
                        }
                    }
                }
            }
        }
    }

    // ---------- Page 1: title + menu sa taas, cards sa gitna, buod sa baba ----------
    Item {
        id: home
        anchors.fill: parent
        focus: true
        Keys.onReleased: (e) => {
            if ((e.key === Qt.Key_Back || e.key === Qt.Key_Escape) && root.pickerOpen) { root.pickerOpen = false; e.accepted = true }
        }

        // pang-mobile; sa PC hindi lalampas sa 560px at nakagitna
        Item {
            id: page
            width: Math.min(parent.width, root.contentMaxWidth)
            height: parent.height
            anchors.horizontalCenter: parent.horizontalCenter

            // 1) title, isang beses lang
            Row {
                id: titleRow
                x: 12; y: 10
                spacing: 8
                Text {
                    text: "Hulalisys"
                    color: "#D9B3FF"; font.pixelSize: 20; font.weight: Font.DemiBold; font.letterSpacing: 0.5
                    style: Text.Outline; styleColor: "#7B2FFF"
                }
                Text {
                    text: "Hula na parang Analysis"; color: "#B57CFF"; font.pixelSize: 12; font.italic: true
                    anchors.baseline: parent.children[0].baseline
                }
            }

            // menu: pili ng coin, isang refresh para sa lahat, at kung nasaang card
            RowLayout {
                id: topBar
                anchors.left: parent.left; anchors.right: parent.right; anchors.top: titleRow.bottom
                anchors.leftMargin: 12; anchors.rightMargin: 12; anchors.topMargin: 8
                height: 36
                spacing: 8
                Rectangle {
                    implicitWidth: menuTxt.implicitWidth + 22; implicitHeight: 36; radius: 10
                    color: "#1A1440"; border.width: 1; border.color: "#7B5CFF"
                    Text { id: menuTxt; anchors.centerIn: parent; text: "☰  Coins · " + hula.coins.length + "/" + hula.maxCoins + "  ▾"; color: "white"; font.pixelSize: 13 }
                    TapHandler { onTapped: picker.open() }
                }
                // kusa nang nag-a-update: live ang presyo, at kada 5 min ang candles. Ito ay para sa gustong agad.
                Rectangle {
                    visible: hula.coins.length > 0
                    implicitWidth: rRow.implicitWidth + 20; implicitHeight: 36; radius: 10
                    color: "transparent"; border.width: 1; border.color: root.cBlue
                    Row {
                        id: rRow
                        anchors.centerIn: parent; spacing: 6
                        Icon { visible: !home.anyBusy; kind: "refresh"; size: 14; anchors.verticalCenter: parent.verticalCenter }
                        Text {
                            visible: home.anyBusy || page.width >= 360
                            text: home.anyBusy ? "…" : "Refresh"; color: "#EFEFEF"; font.pixelSize: 13
                        }
                    }
                    TapHandler { onTapped: hula.refreshAll() }
                }
                Item { Layout.fillWidth: true }
                Text {
                    visible: hula.coins.length > 0 && page.width >= 360   // sa makitid, tuldok na lang
                    text: hula.coins.length > 0 && cards.currentIndex >= 0 ? hula.coins[cards.currentIndex].base + "  " + (cards.currentIndex + 1) + "/" + hula.coins.length : ""
                    color: root.cMuted; font.pixelSize: 12
                }
                Row {
                    // tuldok lang kung kasya; kapag marami na, sapat na ang "BTC 1/9"
                    visible: hula.coins.length > 1 && (hula.coins.length <= 6 || page.width < 360)
                    spacing: 5
                    Repeater {
                        model: hula.coins.length
                        Rectangle {
                            required property int index
                            anchors.verticalCenter: parent.verticalCenter
                            width: index === cards.currentIndex ? 14 : 6; height: 6; radius: 3
                            color: index === cards.currentIndex ? "#B57CFF" : "#444444"
                        }
                    }
                }
            }

            Text {
                visible: hula.coins.length === 0
                anchors.centerIn: parent; width: parent.width - 60
                horizontalAlignment: Text.AlignHCenter; wrapMode: Text.WordWrap
                text: "No coins yet.\nTap “☰ Coins” to pick up to " + hula.maxCoins + "."
                color: root.cMuted; font.pixelSize: 13
            }

            // 2) isang buong card bawat coin, i-swipe; may 24px na silip ng kasunod
            ListView {
                id: cards
                anchors.left: parent.left; anchors.right: parent.right
                anchors.top: topBar.bottom; anchors.topMargin: 10
                anchors.bottom: summary.visible ? summary.top : parent.bottom; anchors.bottomMargin: 10
                orientation: ListView.Horizontal
                model: hula.coins
                clip: true
                snapMode: ListView.SnapOneItem
                highlightRangeMode: ListView.StrictlyEnforceRange
                preferredHighlightBegin: 0
                preferredHighlightEnd: cardWidth
                highlightMoveDuration: 250
                boundsBehavior: Flickable.StopAtBounds
                // huwag maging negatibo habang 0 pa ang sukat ng window
                readonly property real cardWidth: Math.max(100, count > 1 ? width - (width < 360 ? 16 : 24) : width)
                delegate: DetailView {
                    required property var modelData
                    width: cards.cardWidth
                    height: cards.height
                    coin: modelData
                    active: ListView.isCurrentItem && !root.pickerOpen   // animation sa nasa harap lang
                }
            }

            // 3) buod ng lahat ng coin, nakapirmi sa baba
            ColumnLayout {
                id: summary
                visible: hula.coins.length > 0
                anchors.left: parent.left; anchors.right: parent.right; anchors.bottom: parent.bottom
                anchors.leftMargin: 12; anchors.rightMargin: 12; anchors.bottomMargin: 12
                spacing: 6
                Text { text: "ALL COINS"; color: root.cDim; font.pixelSize: 10; font.letterSpacing: 1.5 }
                Rectangle {
                    Layout.fillWidth: true
                    // hanggang mga 5 row ang kita; lampas doon, i-scroll
                    // pero sa maliit na screen, hanggang 1/4 lang ng taas para may lugar pa ang card
                    implicitHeight: Math.max(32, Math.min(sumList.contentHeight, 5 * 32, page.height * 0.25 - 40)) + sumHead.height + 14
                    radius: 12; color: root.cGroupBg; border.width: 1; border.color: root.cGroupBorder
                    RowLayout {
                        id: sumHead
                        anchors.left: parent.left; anchors.right: parent.right; anchors.top: parent.top
                        anchors.leftMargin: 14; anchors.rightMargin: 14; anchors.topMargin: 7
                        Text { text: "Coin"; color: root.cDim; font.pixelSize: 10; Layout.fillWidth: true }
                        Text { text: "Session"; color: root.cDim; font.pixelSize: 10; Layout.preferredWidth: 56; horizontalAlignment: Text.AlignHCenter }
                        Text { text: "Swing"; color: root.cDim; font.pixelSize: 10; Layout.preferredWidth: 56; horizontalAlignment: Text.AlignHCenter }
                    }
                    ListView {
                        id: sumList
                        anchors.left: parent.left; anchors.right: parent.right; anchors.top: sumHead.bottom; anchors.bottom: parent.bottom
                        anchors.leftMargin: 8; anchors.rightMargin: 8; anchors.topMargin: 2; anchors.bottomMargin: 6
                        clip: true
                        boundsBehavior: Flickable.StopAtBounds
                        model: hula.coins
                        delegate: Item {
                            id: sumRow
                            required property var modelData
                            required property int index
                            readonly property bool ok: modelData.result !== undefined && modelData.result.dip !== undefined
                            readonly property string sk: ok ? modelData.result.session_verdict[0] : ""
                            readonly property string wk: ok ? modelData.result.swing_verdict[0] : ""
                            readonly property bool both: sk === "buy" && wk === "buy"   // parehong check = berde ang pangalan
                            function icon(k) { return k === "buy" || k === "wait" || k === "no" ? k : "more" }
                            function tone(k) { return k === "buy" ? root.cGreen : (k === "wait" ? root.cAmber : (k === "no" ? root.cRed : root.cDim)) }
                            width: sumList.width; height: 32
                            Rectangle { anchors.fill: parent; radius: 6; color: sumRow.index === cards.currentIndex ? "#15152A" : "transparent" }
                            RowLayout {
                                anchors.fill: parent; anchors.leftMargin: 6; anchors.rightMargin: 6
                                Text {
                                    text: sumRow.modelData.base; font.pixelSize: 13; Layout.preferredWidth: 56; elide: Text.ElideRight
                                    color: sumRow.both ? root.cGreen : "#EFEFEF"
                                    font.weight: sumRow.both ? Font.DemiBold : Font.Normal
                                }
                                Text { text: sumRow.modelData.priceText; color: root.cMuted; font.pixelSize: 12; Layout.fillWidth: true; elide: Text.ElideRight }
                                Item {
                                    Layout.preferredWidth: 56; implicitHeight: 16
                                    Icon { anchors.centerIn: parent; kind: sumRow.icon(sumRow.sk); tint: sumRow.tone(sumRow.sk); size: 16 }
                                }
                                Item {
                                    Layout.preferredWidth: 56; implicitHeight: 16
                                    Icon { anchors.centerIn: parent; kind: sumRow.icon(sumRow.wk); tint: sumRow.tone(sumRow.wk); size: 16 }
                                }
                            }
                            TapHandler { onTapped: cards.currentIndex = sumRow.index }
                        }
                    }
                }
            }
        }

        // may kinukuha pa ba kahit isang coin?
        readonly property bool anyBusy: {
            for (const c of hula.coins) if (c.busy) return true
            return false
        }
    }

    // ---------- Pumili ng coin (bottom sheet) ----------
    Item {
        id: picker
        anchors.fill: parent
        visible: root.pickerOpen
        z: 10

        readonly property real rowH: 44
        property int version: 0          // tinataas tuwing may binago sa selModel, para mag-update ang filter
        property var priceOf: ({})

        function open() {
            selModel.clear()
            for (const s of hula.symbols) selModel.append({ symbol: s })
            search.text = ""
            note.text = ""
            version++
            root.pickerOpen = true
            hula.loadMarkets()
        }
        function done() {
            const list = []
            for (let i = 0; i < selModel.count; ++i) list.push(selModel.get(i).symbol)
            hula.setSymbols(list)
            root.pickerOpen = false
            home.forceActiveFocus()
        }
        function indexOf(sym) {
            for (let i = 0; i < selModel.count; ++i) if (selModel.get(i).symbol === sym) return i
            return -1
        }
        function add(sym) {
            if (selModel.count >= hula.maxCoins) { note.text = "Max " + hula.maxCoins + " coins. Remove one first."; return }
            selModel.append({ symbol: sym }); note.text = ""; version++
        }
        function remove(i) { selModel.remove(i); note.text = ""; version++ }

        // ang hindi pa napili, naka-filter sa search
        readonly property var available: {
            version
            const q = search.text.trim().toUpperCase()
            const out = []
            for (const m of hula.markets) {
                if (q !== "" && m.base.indexOf(q) < 0) continue
                if (indexOf(m.symbol) >= 0) continue
                out.push(m)
                if (out.length >= 300) break     // sapat na, may search naman
            }
            return out
        }

        Connections {
            target: hula
            function onMarketsChanged() {
                const p = {}
                for (const m of hula.markets) p[m.symbol] = m.price
                picker.priceOf = p
            }
        }

        ListModel { id: selModel }

        Rectangle { anchors.fill: parent; color: "#000000"; opacity: 0.7 }
        MouseArea { anchors.fill: parent; onClicked: picker.done() }

        Rectangle {
            id: sheet
            anchors.bottom: parent.bottom
            anchors.horizontalCenter: parent.horizontalCenter
            width: Math.min(parent.width, root.contentMaxWidth)
            height: parent.height * 0.88
            radius: 20; color: "#0E0E16"; border.width: 1; border.color: root.cGroupBorder
            MouseArea { anchors.fill: parent }   // para hindi lumusot ang tap sa likod

            ColumnLayout {
                anchors.fill: parent; anchors.margins: 16; anchors.bottomMargin: 20
                spacing: 8

                Rectangle { implicitWidth: 40; implicitHeight: 4; radius: 2; color: "#444444"; Layout.alignment: Qt.AlignHCenter }
                RowLayout {
                    Layout.fillWidth: true
                    Text { text: "Choose coins"; color: "white"; font.pixelSize: 17; font.weight: Font.Medium; Layout.fillWidth: true }
                    Text { text: selModel.count + " / " + hula.maxCoins; color: "#B57CFF"; font.pixelSize: 13 }
                }

                Rectangle {
                    Layout.fillWidth: true; implicitHeight: 40; radius: 10
                    color: "#16161F"; border.width: 1; border.color: search.activeFocus ? "#7B5CFF" : root.cGroupBorder
                    TextInput {
                        id: search
                        anchors.fill: parent; anchors.leftMargin: 12; anchors.rightMargin: 12
                        verticalAlignment: TextInput.AlignVCenter
                        color: "white"; font.pixelSize: 14; clip: true
                        inputMethodHints: Qt.ImhNoPredictiveText | Qt.ImhPreferUppercase
                        Text {
                            anchors.verticalCenter: parent.verticalCenter
                            visible: search.text === ""
                            text: "Search (e.g. PEPE)"; color: root.cDim; font.pixelSize: 14
                        }
                    }
                }

                Text { id: note; visible: text !== ""; color: root.cAmber; font.pixelSize: 12; Layout.fillWidth: true; wrapMode: Text.WordWrap }

                // napili na; i-drag ang ≡ para ayusin
                Text {
                    visible: selModel.count > 0
                    text: "SELECTED · drag ≡ to reorder"; color: root.cDim; font.pixelSize: 10; font.letterSpacing: 1.2
                }
                ListView {
                    id: selList
                    Layout.fillWidth: true
                    Layout.preferredHeight: count * picker.rowH
                    interactive: false
                    model: selModel
                    moveDisplaced: Transition { NumberAnimation { properties: "y"; duration: 120 } }
                    delegate: Item {
                        id: selRow
                        required property string symbol
                        required property int index
                        width: selList.width; height: picker.rowH
                        RowLayout {
                            anchors.fill: parent; spacing: 10
                            Rectangle {
                                implicitWidth: 20; implicitHeight: 20; radius: 5; color: "#7B5CFF"
                                Text { anchors.centerIn: parent; text: "✓"; color: "white"; font.pixelSize: 12 }
                            }
                            Text { text: selRow.symbol.replace(/USDT$/, ""); color: "#EFEFEF"; font.pixelSize: 14; Layout.fillWidth: true }
                            Text { text: picker.priceOf[selRow.symbol] || ""; color: root.cMuted; font.pixelSize: 13 }
                            Item { implicitWidth: 36; implicitHeight: picker.rowH }
                        }
                        TapHandler { onTapped: picker.remove(selRow.index) }
                        // hawakan para ilipat ang pwesto
                        MouseArea {
                            anchors.right: parent.right; width: 44; height: parent.height
                            preventStealing: true
                            property int cur: -1
                            Text { anchors.centerIn: parent; text: "≡"; color: parent.pressed ? "white" : root.cDim; font.pixelSize: 20 }
                            onPressed: cur = selRow.index
                            onReleased: cur = -1
                            onPositionChanged: (m) => {
                                if (cur < 0) return
                                const p = mapToItem(selList.contentItem, m.x, m.y)
                                const to = Math.max(0, Math.min(selModel.count - 1, Math.floor(p.y / picker.rowH)))
                                if (to !== cur) { selModel.move(cur, to, 1); cur = to }
                            }
                        }
                    }
                }

                Text {
                    text: hula.marketsBusy ? "Loading Bybit pairs…" : (hula.marketsError !== "" ? hula.marketsError : "ALL USDT PAIRS · Bybit spot")
                    color: hula.marketsError !== "" ? root.cRed : root.cDim
                    font.pixelSize: 10; font.letterSpacing: 1.2; Layout.topMargin: 4
                    Layout.fillWidth: true; wrapMode: Text.WordWrap
                }
                ListView {
                    id: allList
                    Layout.fillWidth: true; Layout.fillHeight: true
                    clip: true
                    model: picker.available
                    boundsBehavior: Flickable.StopAtBounds
                    delegate: Item {
                        id: mRow
                        required property var modelData
                        width: allList.width; height: picker.rowH
                        opacity: selModel.count >= hula.maxCoins ? 0.45 : 1
                        RowLayout {
                            anchors.fill: parent; spacing: 10
                            Rectangle { implicitWidth: 20; implicitHeight: 20; radius: 5; color: "transparent"; border.width: 1; border.color: "#555555" }
                            Text { text: mRow.modelData.base; color: "#EFEFEF"; font.pixelSize: 14; Layout.fillWidth: true; elide: Text.ElideRight }
                            Text { text: mRow.modelData.price; color: root.cMuted; font.pixelSize: 13 }
                            Item { implicitWidth: 36; implicitHeight: 1 }
                        }
                        TapHandler { onTapped: picker.add(mRow.modelData.symbol) }
                    }
                }

                Rectangle {
                    Layout.fillWidth: true; implicitHeight: 44; radius: 10
                    color: "#1A1440"; border.width: 1; border.color: "#7B5CFF"
                    Text { anchors.centerIn: parent; text: "Done"; color: "white"; font.pixelSize: 15 }
                    TapHandler { onTapped: picker.done() }
                }
            }
        }
    }
}
