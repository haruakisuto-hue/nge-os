import QtQuick 2.0
import calamares.slideshow 1.0

Presentation {
    id: presentation

    Slide {
        Image {
            anchors.centerIn: parent
            source: "logo.png"
            fillMode: Image.PreserveAspectFit
            width: 300
            height: 200
        }
        Text {
            anchors.horizontalCenter: parent.horizontalCenter
            anchors.top: parent.verticalCenter
            anchors.topMargin: 130
            text: "NgeOS 0.1.2 (Genesis)"
            font.pixelSize: 28
            font.bold: true
            color: "#c0caf5"
        }
        Text {
            anchors.horizontalCenter: parent.horizontalCenter
            anchors.top: parent.verticalCenter
            anchors.topMargin: 180
            text: "次世代のイミュータブル OS"
            font.pixelSize: 16
            color: "#7aa2f7"
        }
    }

    Slide {
        Image {
            anchors.centerIn: parent
            source: "welcome.png"
            fillMode: Image.PreserveAspectFit
            width: 400
            height: 280
        }
        Text {
            anchors.horizontalCenter: parent.horizontalCenter
            anchors.top: parent.verticalCenter
            anchors.topMargin: 170
            text: "セットアップウィザードで初期設定"
            font.pixelSize: 20
            color: "#c0caf5"
        }
    }
}
