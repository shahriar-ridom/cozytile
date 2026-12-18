pragma Singleton
import QtQuick
import Quickshell
import Quickshell.Io
import "../config"

// Pending system updates (pacman repos, AUR through paru, Flatpak) and the one-click upgrade.
// Checks a minute after startup and then hourly, notifies when new updates show up, and reports
// the running upgrade's progress (the island shows it). The work is done by scripts/updates.sh.
Singleton {
    id: root

    readonly property string script: Quickshell.shellPath("scripts/updates.sh")

    // { source: repo|aur|flatpak, name, from, to, size (download bytes, 0 = unknown or cached) }
    property var items: []
    property var failed: []               // sources whose check failed (offline, paru error, ...)
    readonly property int count: items.length
    readonly property real downloadSize: items.reduce((a, i) => a + i.size, 0)
    function countOf(src) { return items.filter(i => i.source === src).length; }
    property bool checking: false
    property date lastCheck: new Date(0)

    // ---- running upgrade ----
    property bool running: false
    property var stages: []               // sources being upgraded, in order
    property string stage: ""             // current source
    property string step: ""              // what it is doing now, for display
    property real stageProgress: 0
    readonly property real progress: stages.length === 0 ? 0
        : Math.min(1, (Math.max(0, stages.indexOf(stage)) + stageProgress) / stages.length)
    property string result: ""            // "" | ok | failed   (last finished run)
    property string error: ""             // why it failed, for display
    property bool restartNeeded: false    // kernel, firmware, systemd, glibc or drivers changed
    property int updatedCount: 0
    readonly property ListModel log: ListModel {}

    readonly property var labels: ({ repo: "System", aur: "AUR", flatpak: "Flatpak" })

    function check() {
        if (checking || running) return;
        checking = true;
        checkProc.running = true;
    }

    // upgrade every source that has something pending. The list can be an hour old, so it is
    // checked again first: a source that had nothing pending then would otherwise be skipped.
    property bool _updateAfterCheck: false
    function update() {
        if (running || _updateAfterCheck) return;
        _updateAfterCheck = true;
        if (!checking) { checking = true; checkProc.running = true; }
    }
    function _start() {
        if (running || count === 0) return;
        const order = ["repo", "aur", "flatpak"].filter(s => countOf(s) > 0);
        stages = order;
        stage = order[0];
        stageProgress = 0;
        step = "Waiting for authentication";
        result = "";
        error = "";
        restartNeeded = false;
        updatedCount = 0;
        log.clear();
        _p = { total: countOf(order[0]), dl: 0, inst: 0, hooks: false, hook: 0, hookTotal: 0, built: 0 };
        _names = [];
        running = true;
        runProc.command = [script, "run"].concat(order);
        runProc.running = true;
        ActivityService.toast("updates", "", "Updating " + count + " package" + (count === 1 ? "" : "s"), "info");
    }

    // ---- check ----
    Process {
        id: checkProc
        command: [root.script, "check"]
        stdout: StdioCollector {
            onStreamFinished: {
                const list = [], bad = [];
                for (const line of text.split("\n")) {
                    if (line.startsWith("@error ")) { bad.push(line.slice(7).trim()); continue; }
                    const f = line.split("\t");
                    if (f.length < 5) continue;
                    list.push({ source: f[0], name: f[1], from: f[2], to: f[3], size: Number(f[4]) || 0 });
                }
                list.sort((a, b) => a.source === b.source ? a.name.localeCompare(b.name) : ["repo", "aur", "flatpak"].indexOf(a.source) - ["repo", "aur", "flatpak"].indexOf(b.source));
                root.items = list;
                root.failed = bad;
                root.lastCheck = new Date();
                root.checking = false;
                if (root._updateAfterCheck) { root._updateAfterCheck = false; root._start(); }
                root._announce();
            }
        }
    }

    // ---- notification for updates not announced before ----
    property var _seen: ({})              // name|version already announced this session
    function _announce() {
        const fresh = items.filter(i => !_seen[i.name + "|" + i.to]);
        for (const i of items) _seen[i.name + "|" + i.to] = true;
        if (fresh.length === 0 || running) return;
        const names = fresh.slice(0, 4).map(i => i.name).join(", ") + (fresh.length > 4 ? " and " + (fresh.length - 4) + " more" : "");
        const title = fresh.length === count ? count + " update" + (count === 1 ? "" : "s") + " available"
                                             : fresh.length + " new update" + (fresh.length === 1 ? "" : "s") + " · " + count + " pending";
        notify(title, names, true);
    }
    // notify-send waits (-w) so a click on an action comes back on stdout
    function notify(title, body, offerUpdate) {
        notifyProc.running = false;
        notifyProc.command = ["notify-send", "-a", "Software Update", "-i", "system-software-update", "-w",
                              "-A", "default=Open"].concat(offerUpdate ? ["-A", "update=Update now"] : []).concat([title, body]);
        notifyProc.running = true;
    }
    Process {
        id: notifyProc
        stdout: StdioCollector {
            onStreamFinished: {
                const a = text.trim();
                if (a === "update") root.update();
                else if (a === "default") { UiState.closeAll(); UiState.updates = true; }
            }
        }
    }

    // ---- upgrade output ----
    property var _p: ({})
    property var _names: []               // packages the repo stage touched (restart detection)
    Process {
        id: runProc
        stdout: SplitParser { onRead: line => root._line(line) }
        onExited: (code, status) => root._finish(code === 0)
    }

    function _line(raw) {
        const line = raw.replace(/\x1b\[[0-9;]*[A-Za-z]/g, "").replace(/\r/g, "");
        let m;
        if ((m = line.match(/^@stage (\S+)/))) {
            stage = m[1];
            stageProgress = 0;
            _p = { total: countOf(stage), dl: 0, inst: 0, hooks: false, hook: 0, hookTotal: 0, built: 0 };
            step = stage === "aur" ? "Building AUR packages" : stage === "flatpak" ? "Updating Flatpak apps" : "Waiting for authentication";
            return;
        }
        if ((m = line.match(/^@result (\S+) (\d+)/))) {
            if (m[2] === "0") stageProgress = 1;
            // pkexec exits 126 when the password dialog is dismissed, 127 when authorization fails
            else if (!error) error = (m[2] === "126" || m[2] === "127") && stage !== "flatpak" ? "Authentication was cancelled"
                                   : labels[m[1]] + " update failed (exit code " + m[2] + ")";
            return;
        }
        if (line.trim() !== "") {
            log.append({ line: line });
            if (log.count > 1500) log.remove(0, log.count - 1500);
        }
        const p = _p;
        if (stage === "repo") {
            // pacman without a tty: "Packages (N) ...", "<pkg> downloading...", "upgrading <pkg>...", hooks "(i/n) ..."
            if ((m = line.match(/^Packages \((\d+)\)/))) p.total = Number(m[1]);
            else if ((m = line.match(/^\s*(\S+) downloading\.\.\.$/))) { p.dl++; step = "Downloading " + m[1]; }
            else if ((m = line.match(/^(installing|upgrading|reinstalling|downgrading|removing) (\S+)\.\.\.$/))) {
                p.inst++; _names.push(m[2]);
                step = m[1].charAt(0).toUpperCase() + m[1].slice(1) + " " + m[2];
            }
            else if (/^:: Synchronizing/.test(line)) step = "Syncing databases";
            else if (/^:: Running post-transaction hooks/.test(line)) { p.hooks = true; step = "Finishing up"; }
            else if (p.hooks && (m = line.match(/^\((\d+)\/(\d+)\) (.*)/))) { p.hook = Number(m[1]); p.hookTotal = Number(m[2]); step = m[3].replace(/\.\.\.$/, ""); }
            const t = Math.max(1, p.total);
            stageProgress = Math.min(1, 0.3 * Math.min(1, p.dl / t) + 0.6 * Math.min(1, p.inst / t)
                                        + 0.1 * (p.hookTotal > 0 ? p.hook / p.hookTotal : 0));
            updatedCount = p.inst;
        } else if (stage === "aur") {
            if ((m = line.match(/==> Making package: (\S+)/))) { p.built++; step = "Building " + m[1]; }
            else if ((m = line.match(/^(upgrading|installing) (\S+)\.\.\.$/))) step = "Installing " + m[2];
            stageProgress = Math.min(0.95, p.built / Math.max(1, p.total));
        } else if (stage === "flatpak") {
            if ((m = line.match(/^(Updating|Installing)\s+(\S+)/))) { p.inst++; step = m[1] + " " + (m[2].split("/")[1] || m[2]); }
            stageProgress = Math.min(0.95, p.inst / Math.max(1, p.total));
        }
    }

    function _finish(ok) {
        running = false;
        result = ok ? "ok" : "failed";
        step = "";
        restartNeeded = _names.some(n => /^(linux(-\S+)?|systemd|glibc|mesa|nvidia\S*|\S+-ucode|linux-firmware\S*)$/.test(n));
        if (ok) {
            ActivityService.toast("updates", "", "System up to date", "good");
            notify("Update complete", restartNeeded ? "Restart to finish applying system updates." : "Everything is up to date.", false);
        } else {
            if (!error) error = "Update failed";
            ActivityService.toast("updates", "", error, "bad");
            if (error !== "Authentication was cancelled") notify("Update failed", error + ". Open Software Update to see the log.", false);
        }
        check();
    }

    // ---- schedule ----
    Timer { interval: 60 * 1000; running: true; onTriggered: root.check() }
    Timer { interval: 60 * 60 * 1000; running: true; repeat: true; onTriggered: root.check() }
}
