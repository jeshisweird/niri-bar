import QtQuick

// View over SysStats. The old version ran `bash -c "brightnessctl get;
// brightnessctl max; ..."` every 2s, which is two external processes plus a
// shell to read two sysfs files.
Text {
    id: root
    color: colors.yellow
    font.family: "IosevkaTermSlab Nerd Font"
    font.pixelSize: 12
    leftPadding: 10
    rightPadding: 10

    BarColors { id: colors }

    readonly property int pct: SysStats.backlightPct

    text: pct < 0
        ? "󰃝 --"
        : (pct >= 100 ? "󰃠" : pct >= 70 ? "󰃝" : pct >= 50 ? "󰃟" : "󰃞") + " " + pct + "%"
}
