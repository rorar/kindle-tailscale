/* kindle-tailscale app. ES5 only: the Kindle runs WebKit 534. */
(function () {
    "use strict";

    var APP_ID = "io.github.rorar.kindletailscale";
    var session = window.KTS_SESSION || null;
    var status = null;
    var lastJson = "";
    var pollTimer = null;
    var confirmAutostart = 0;
    var note = "", noteUntil = 0;

    var T = {
        en: {
            title: "Tailscale",
            Running: "Connected", Stopped: "Off", Starting: "Starting …",
            NeedsLogin: "Login needed", NeedsMachineAuth: "Waiting for approval",
            NoState: "Starting …", Stopping: "Stopping …", unknown: "Unknown",
            connect: "Connect", disconnect: "Disconnect", working: "Please wait …",
            address: "Address", device: "Device", mode: "Mode", proxy: "Proxy for KOReader",
            scan: "Scan with your phone to log in",
            taildrop: "Taildrop", taildropSub: "Get files sent to this Kindle", receive: "Receive",
            update: "Tailscale programs", update_btn: "Update", missing: "Not installed",
            autostart: "Autostart", autostartSub: "Start after each restart. Writes a file to the system area.",
            autostartConfirm: "Writes to the system area. Tap On again to confirm.",
            quick: "Quick actions", quickSub: "Single Tailscale entries in the library",
            ssh: "Tailscale SSH", sshSub: "Root shell from your tailnet, if your rules allow it",
            lang: "Language", on: "On", off: "Off",
            lost: "No connection to the app. Close the app and open it again.",
            quickNote: "The library updates in 1 to 2 minutes.",
            oldKernel: "This Kindle's kernel is too old for Tailscale.",
            noBinaries: "Tailscale programs are missing. Tap Update.",
            busy: "Another action is still running.",
            jobs: { start: "Connecting …", stop: "Disconnecting …", taildrop: "Receiving files …",
                    update: "Updating …", "autostart-on": "Turning on autostart …",
                    "autostart-off": "Turning off autostart …" }
        },
        de: {
            title: "Tailscale",
            Running: "Verbunden", Stopped: "Aus", Starting: "Startet …",
            NeedsLogin: "Anmeldung nötig", NeedsMachineAuth: "Wartet auf Freigabe",
            NoState: "Startet …", Stopping: "Stoppt …", unknown: "Unbekannt",
            connect: "Verbinden", disconnect: "Trennen", working: "Bitte warten …",
            address: "Adresse", device: "Gerät", mode: "Modus", proxy: "Proxy für KOReader",
            scan: "Mit dem Handy scannen und anmelden",
            taildrop: "Taildrop", taildropSub: "Dateien abholen, die an diesen Kindle geschickt wurden", receive: "Abholen",
            update: "Tailscale-Programme", update_btn: "Aktualisieren", missing: "Nicht installiert",
            autostart: "Autostart", autostartSub: "Nach jedem Neustart starten. Schreibt eine Datei in den Systembereich.",
            autostartConfirm: "Schreibt in den Systembereich. Zum Bestätigen noch einmal auf An tippen.",
            quick: "Quick Actions", quickSub: "Einzelne Tailscale-Einträge in der Bibliothek",
            ssh: "Tailscale-SSH", sshSub: "Root-Shell aus deinem Tailnet, wenn deine Regeln es erlauben",
            lang: "Sprache", on: "An", off: "Aus",
            lost: "Keine Verbindung zur App. App schließen und neu öffnen.",
            quickNote: "Die Bibliothek aktualisiert sich in 1 bis 2 Minuten.",
            oldKernel: "Der Kernel dieses Kindle ist zu alt für Tailscale.",
            noBinaries: "Tailscale-Programme fehlen. Tippe auf Aktualisieren.",
            busy: "Eine andere Aktion läuft noch.",
            jobs: { start: "Verbinde …", stop: "Trenne …", taildrop: "Hole Dateien ab …",
                    update: "Aktualisiere …", "autostart-on": "Schalte Autostart ein …",
                    "autostart-off": "Schalte Autostart aus …" }
        }
    };

    function $(id) { return document.getElementById(id); }

    // Kindle WebKit 534 crashes (SIGSEGV) when a tapped <button> gets focus and
    // the page then changes or disables it. So the app reacts on mousedown,
    // prevents the default action (no focus, no click) and runs the action a
    // moment later, after the event has ended. It never uses "disabled".
    function bindPress(el, fn) {
        el.addEventListener("mousedown", function (ev) {
            if (ev.preventDefault) { ev.preventDefault(); }
            if (/(^| )inactive( |$)/.test(el.className)) { return; }
            el.className += " pressed";
            setTimeout(function () {
                el.className = el.className.replace(/ pressed/g, "");
                fn();
            }, 120);
        }, false);
    }

    function setActive(el, active) {
        var has = /(^| )inactive( |$)/.test(el.className);
        if (active && has) { el.className = el.className.replace(/ ?inactive/g, ""); }
        if (!active && !has) { el.className += " inactive"; }
    }
    function lang() { return (status && status.lang === "de") ? "de" : "en"; }
    function t(key) { return T[lang()][key] || T.en[key] || key; }
    function setText(id, text) { var e = $(id); if (e.textContent !== text) { e.textContent = text; } }
    function show(id, visible) {
        var e = $(id), has = /(^| )hidden( |$)/.test(e.className);
        if (visible && has) { e.className = e.className.replace(/(^| )hidden( |$)/, " "); }
        if (!visible && !has) { e.className += " hidden"; }
    }

    function api(path, done) {
        if (!session) { done(null); return; }
        var x = new XMLHttpRequest();
        var sep = path.indexOf("?") < 0 ? "?" : "&";
        x.onreadystatechange = function () {
            if (x.readyState !== 4) { return; }
            var data = null;
            try { data = JSON.parse(x.responseText); } catch (e) { data = null; }
            done(data, x.status);
        };
        x.open("GET", "http://127.0.0.1:" + session.port + "/api/" + path + sep +
               "t=" + session.token + "&n=" + new Date().getTime(), true);
        x.send(null);
    }

    function chrome() {
        try {
            kindle.messaging.sendMessage("com.lab126.chromebar", "configureChrome", {
                appId: APP_ID,
                topNavBar: { template: "title", title: t("title"),
                             buttons: [{ id: "KPP_CLOSE", state: "enabled", handling: "system" }] },
                systemMenu: { clientParams: { profile: { name: "default", items: [] } } }
            });
        } catch (e) { /* outside the Kindle */ }
    }

    function segmented(cellId, value, options, onPick) {
        var cell = $(cellId), html = "", i;
        for (i = 0; i < options.length; i++) {
            html += '<button type="button" class="seg' + (i === 0 ? " first" : "") +
                (i === options.length - 1 ? " last" : "") + (options[i][0] === value ? " sel" : "") +
                '" data-v="' + options[i][0] + '">' + options[i][1] + "</button>";
        }
        if (cell.innerHTML !== html) {
            cell.innerHTML = html;
            var buttons = cell.getElementsByTagName("button");
            for (i = 0; i < buttons.length; i++) {
                bindPress(buttons[i], (function (v) { return function () { onPick(v); }; }(buttons[i].getAttribute("data-v"))));
            }
        }
    }

    function renderQr(url) {
        var box = $("qr");
        if (box.getAttribute("data-url") === url) { return; }
        box.setAttribute("data-url", url);
        box.innerHTML = "";
        if (!url || typeof qrcode !== "function") { return; }
        var qr = qrcode(0, "M");
        qr.addData(url);
        qr.make();
        var cells = qr.getModuleCount() + 8;
        var size = Math.max(4, Math.floor(480 / cells));
        box.innerHTML = qr.createImgTag(size, size * 4);
    }

    function render() {
        var s = status, L = T[lang()];
        chrome();
        if (!s) {
            setText("state-text", t("lost"));
            $("dot").className = "dot";
            show("login-card", false);
            return;
        }
        var stateKey = s.state || "unknown";
        setText("state-text", L[stateKey] || stateKey);
        $("dot").className = (s.state === "Running") ? "dot on" : "dot";

        var lines = [];
        if (!s.kernel_ok) { lines.push(t("oldKernel")); }
        else if (!s.binaries) { lines.push(t("noBinaries")); }
        if (s.ip) { lines.push(t("address") + ": " + s.ip); }
        lines.push(t("device") + ": " + s.hostname);
        if (s.running) { lines.push(t("mode") + ": " + s.mode + " · " + t("proxy") + ": " + s.proxy); }
        var details = lines.join("\n");
        if ($("details").getAttribute("data-v") !== details) {
            $("details").setAttribute("data-v", details);
            $("details").innerHTML = "";
            for (var i = 0; i < lines.length; i++) {
                var d = document.createElement("div");
                d.textContent = lines[i];
                $("details").appendChild(d);
            }
        }

        var needsLogin = s.login_url && s.state !== "Running";
        show("login-card", !!needsLogin);
        if (needsLogin) {
            renderQr(s.login_url);
            setText("login-hint", t("scan"));
            setText("login-url", s.login_url);
        }

        var main = $("main");
        if (s.job_running) {
            setText("main", t("working"));
            setActive(main, false);
        } else {
            setText("main", s.running ? t("disconnect") : t("connect"));
            setActive(main, s.kernel_ok && s.binaries);
        }

        // While a job runs: its name and last lines. Afterwards: only results
        // that the status card does not show already.
        var jobText = "";
        if (s.job_running) { jobText = (L.jobs[s.job] || s.job) + (s.job_output ? "\n" + s.job_output : ""); }
        else if (s.job_output && !((s.job === "start" && s.state === "Running") || s.job === "stop")) {
            jobText = s.job_output;
        }
        if (jobText === "" && noteUntil > new Date().getTime()) { jobText = note; }
        setText("job", jobText);
        show("job", jobText !== "");

        setText("l-taildrop", t("taildrop"));
        setText("s-taildrop", t("taildropSub"));
        setText("b-taildrop", t("receive"));
        setActive($("b-taildrop"), !s.job_running && s.state === "Running");

        setText("l-update", t("update"));
        setText("s-update", s.ts_version || t("missing"));
        setText("b-update", t("update_btn"));
        setActive($("b-update"), !s.job_running && s.kernel_ok);

        setText("l-autostart", t("autostart"));
        setText("s-autostart", (confirmAutostart > new Date().getTime()) ? t("autostartConfirm") : t("autostartSub"));
        segmented("c-autostart", s.autostart ? "on" : "off", [["off", t("off")], ["on", t("on")]], pickAutostart);

        setText("l-quick", t("quick"));
        setText("s-quick", t("quickSub"));
        segmented("c-quick", s.quick_actions ? "on" : "off", [["off", t("off")], ["on", t("on")]], function (v) {
            note = t("quickNote");
            noteUntil = new Date().getTime() + 120000;
            api("quick?v=" + v, took);
        });

        setText("l-ssh", t("ssh"));
        setText("s-ssh", t("sshSub"));
        segmented("c-ssh", s.ssh ? "on" : "off", [["off", t("off")], ["on", t("on")]], function (v) {
            api("set?k=ssh&v=" + v, function (data, code) {
                took(data, code);
                if (data && data.ok && status && status.running) { run("start"); }
            });
        });

        setText("l-lang", t("lang"));
        segmented("c-lang", lang(), [["de", "Deutsch"], ["en", "English"]], function (v) {
            api("set?k=lang&v=" + v, took);
        });

        setText("foot", "kindle-tailscale " + s.package);
    }

    function took(data) {
        if (data && data.state !== undefined) {
            status = data;
            lastJson = JSON.stringify(data);
            render();
        }
        schedule(300);
    }

    function run(action) {
        api(action, function (data, code) {
            if (code === 409) { setText("job", t("busy")); show("job", true); }
            schedule(500);
        });
    }

    function pickAutostart(v) {
        if (!status) { return; }
        if (v === "off") { if (status.autostart) { run("autostart-off"); } return; }
        if (status.autostart) { return; }
        var now = new Date().getTime();
        if (confirmAutostart > now) {
            confirmAutostart = 0;
            run("autostart-on");
        } else {
            confirmAutostart = now + 10000;
            render();
        }
    }

    function poll() {
        pollTimer = null;
        api("status", function (data) {
            var json = data ? JSON.stringify(data) : "";
            if (data && data.ok) {
                if (json !== lastJson) { lastJson = json; status = data; render(); }
            } else if (lastJson !== "lost") {
                lastJson = "lost";
                status = null;
                render();
            }
            var busy = data && (data.job_running || data.state === "Starting" || data.state === "NoState" ||
                                (data.login_url && data.state !== "Running"));
            schedule(busy ? 2500 : 10000);
        });
    }

    function schedule(ms) {
        if (pollTimer) { clearTimeout(pollTimer); }
        pollTimer = setTimeout(poll, ms);
    }

    bindPress($("main"), function () {
        if (!status || status.job_running) { return; }
        run(status.running ? "stop" : "start");
    });
    bindPress($("b-taildrop"), function () { run("taildrop"); });
    bindPress($("b-update"), function () { run("update"); });

    // Test hook: launch.sh writes "autotest" into the session only when the
    // developer sets KTS_AUTOTEST. It presses one control like a finger.
    if (session && session.autotest) {
        setTimeout(function () {
            var target = $(session.autotest);
            if (!target) { return; }
            var ev = document.createEvent("MouseEvents");
            ev.initMouseEvent("mousedown", true, true, window, 1, 0, 0, 0, 0, false, false, false, false, 0, null);
            target.dispatchEvent(ev);
        }, 4000);
    }

    try {
        kindle.appmgr.ongo = function () { chrome(); schedule(0); };
    } catch (e) { /* outside the Kindle */ }

    chrome();
    render();
    poll();
}());
