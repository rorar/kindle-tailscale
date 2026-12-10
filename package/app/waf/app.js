/* kindle-tailscale app. ES5 only: the Kindle runs WebKit 534.
 *
 * Touch handling, buttons, the loading screen, dialogs, server calls and
 * texts come from the app kit (appkit.js, global AK; see docs/appkit.md in
 * kindle-devkit). This file holds only what is Tailscale.
 */
(function () {
    "use strict";

    var APP_ID = "io.github.rorar.kindletailscale";
    var $ = AK.$, t = AK.t, esc = AK.esc, setText = AK.setText, show = AK.show, setActive = AK.setActive;
    var status = null;
    var lastJson = "";
    var confirmAutostart = 0;
    var note = "", noteUntil = 0;
    var obOffered = false;
    var back = null;            // redraws the dialog that a sub-dialog returns to
    var tddirValue = "";        // text of the Taildrop folder dialog
    var TAILDROP_OLD_DIR = "/mnt/us/documents";
    var TAILDROP_NEW_DIR = "/mnt/us/taildrop";

    function pencil() { return '<img class="eicon" src="icons/edit.svg" alt="">'; }

    function chrome() { AK.chrome(t("title")); }

    function closeOverlay() { AK.closeDialog(); }

    // subDialog(fn) opens a dialog on top of another one (the assistant, the
    // folder dialog). The kit has one dialog at a time: when the sub-dialog
    // closes, fn draws the first one again.
    function subDialog(fn) {
        back = fn;
        AK.schedule("back", watchBack, 300);
    }

    function watchBack() {
        if (!back) { return; }
        if (AK.dialogOpen()) { AK.schedule("back", watchBack, 300); return; }
        var fn = back;
        back = null;
        fn();
    }

    function qrInto(box, url, px) {
        if (box.getAttribute("data-url") === url) { return; }
        box.setAttribute("data-url", url);
        box.innerHTML = "";
        if (!url || typeof qrcode !== "function") { return; }
        var qr = qrcode(0, "M");
        qr.addData(url);
        qr.make();
        var cells = qr.getModuleCount() + 8;
        var size = Math.max(4, Math.floor(px / cells));
        box.innerHTML = qr.createImgTag(size, size * 4);
    }

    function renderQr(url) { qrInto($("qr"), url, 480); }

    function inLibrary(dir) { return dir === TAILDROP_OLD_DIR || dir.indexOf(TAILDROP_OLD_DIR + "/") === 0; }

    function render() {
        var s = status;
        chrome();
        if (!s) {
            if (AK.isLoading()) { return; }
            setText("state-text", t("lost"));
            AK.setIcon($("dot"), "off");
            show("login-card", false);
            return;
        }
        AK.setLang(s.lang);
        setText("state-text", t(s.state || "unknown"));
        AK.setIcon($("dot"), stateIcon(s));

        var lines = [];
        if (!s.kernel_ok) { lines.push(t("oldKernel")); }
        else if (!s.binaries) { lines.push(t("noBinaries")); }
        if (s.ip) { lines.push(t("address") + ": " + s.ip); }
        lines.push(t("device") + ": " + s.hostname);
        if (s.running) { lines.push(t("mode") + ": " + s.mode + " · " + t("proxy") + ": " + s.proxy); }
        if (s.state === "Running") {
            if (s.key_expiry) { lines.push(t("expiresOn", s.key_expiry.substring(0, 10))); }
            else { lines.push(t(s.tagged ? "expiresNeverTag" : "expiresNever")); }
        }
        var html = "", i;
        for (i = 0; i < lines.length; i++) { html += "<div>" + esc(lines[i]) + "</div>"; }
        AK.setHtml("details", html);

        var needsLogin = s.login_url && s.state !== "Running";
        var makingQr = !s.login_url && s.job_running && s.job === "start" && s.state === "NeedsLogin";
        show("login-card", !!(needsLogin || makingQr));
        if (needsLogin) {
            renderQr(s.login_url);
            setText("login-hint", t("scan"));
            setText("login-url", s.login_url);
        } else if (makingQr) {
            renderQr("");
            setText("login-hint", t("qrMaking"));
            setText("login-url", "");
        }

        if (s.job_running) {
            setText("main", t("working"));
            setActive("main", false);
        } else {
            setText("main", isConnectedOrTrying(s) ? t("disconnect") : t("connect"));
            setActive("main", s.kernel_ok && s.binaries);
        }

        // While a job runs: its name and last lines. Afterwards: only results
        // that the status card does not show already.
        var jobText = "";
        if (s.job_running) { jobText = t("job." + s.job) + (s.job_output ? "\n" + s.job_output : ""); }
        else if (s.job_output && !((s.job === "start" && s.state === "Running") || s.job === "stop")) {
            jobText = s.job_output;
        }
        if (jobText === "" && noteUntil > new Date().getTime()) { jobText = note; }
        setText("job", jobText);
        show("job", jobText !== "");

        setText("l-taildrop", t("taildrop"));
        var waiting = s.job_running && s.job === "taildrop";
        setText("s-taildrop", s.tagged ? t("taildropTagged") : (waiting ? t("taildropWaiting") : t("taildropSub")));
        setText("b-taildrop", waiting ? t("cancel") : t("receive"));
        setActive("b-taildrop", waiting || (!s.job_running && s.state === "Running" && !s.tagged));

        setText("l-tddir", t("tddir"));
        setText("s-tddir", s.taildrop_dir + " · " + (inLibrary(s.taildrop_dir) ? t("tddirLib") : t("tddirNoLib")));
        AK.setHtml("b-tddir", esc(t("change")) + pencil());

        // Installs before 0.8.0 receive into documents/. Once, the app offers
        // the folder of new installs.
        var tdNote = s.taildrop_dir === TAILDROP_OLD_DIR && s.taildrop_note === "show" && s.onboarding === "done";
        setText("tdnote-text", tdNote ? t("tdNote", TAILDROP_NEW_DIR) : "");
        setText("b-tdnote-use", t("tdNoteUse"));
        show("tdnote", tdNote);

        // TUN: no module for this kernel build, or it did not load. Proxy
        // mode works; the note offers the module index and a device report.
        var tunBad = s.mode_setting !== "userspace" &&
            (s.tun_reason === "no_match" || s.tun_reason === "checksum" || s.tun_reason === "insmod_failed");
        show("tunnote", tunBad);
        if (tunBad) {
            setText("tunnote-text", s.tun_reason === "no_match" ? t("tunNote") : t("tunNoteBad", s.tun_reason));
            setText("tunnote-help", (s.tun_reason === "no_match" ? t("tunFetchHelp") + " " : "") + t("tunReportHelp"));
            setText("b-tun-fetch", t("tunFetch"));
            setText("b-tun-report", t("tunReport"));
            show("b-tun-fetch", s.tun_reason === "no_match");
            setActive("b-tun-fetch", !s.job_running);
            setActive("b-tun-report", !s.job_running);
        }

        // Without an ACL tag the node key expires (180 days by default), and
        // the Kindle then needs a new login. Tagged devices do not expire.
        var expiryText = "";
        if (s.state === "Running" && !s.tagged && s.key_expiry && s.expiry_note !== s.key_expiry.substring(0, 10)) {
            expiryText = expiryHint(s);
        }
        setText("expiry-text", expiryText);
        show("expiry", expiryText !== "");

        setText("l-logout", t("logout"));
        setText("s-logout", t("logoutSub"));
        setText("b-logout", t("logoutBtn"));
        setActive("b-logout", !s.job_running && s.state !== "NeedsLogin" && s.binaries);

        setText("l-host", t("hostname"));
        setText("s-host", t("hostnameSub"));
        AK.setHtml("b-host", '<span class="hname">' + esc(s.hostname) + "</span>" + pencil());
        setActive("b-host", !s.job_running);

        setText("l-update", t("update"));
        setText("s-update", (s.ts_version || t("missing")) +
            (s.auto_update === "weekly" ? " · " + t("autoUpdateOn") : " · " + t("autoUpdateOff")));
        setText("b-update", t("versions"));
        setActive("b-update", !s.job_running && s.kernel_ok);

        setText("l-ko", t("koreader"));
        var koSub = t("koreaderSub");
        if (s.koreader === "missing") { koSub = t("koreaderMissing"); }
        else if (s.koreader_running) { koSub = t("koreaderRunning"); }
        else if (s.koreader === "other") { koSub = t("koreaderOther"); }
        setText("s-ko", koSub);
        if (s.koreader === "missing") {
            AK.setHtml("c-ko", "");
        } else {
            AK.segmented("c-ko", s.koreader === "on" ? "on" : "off", [["off", t("off")], ["on", t("on")]], function (v) {
                if (!status || status.job_running) { return; }
                if (v === "on" && status.koreader !== "on") { run("koreader-proxy-on"); }
                if (v === "off" && status.koreader === "on") { run("koreader-proxy-off"); }
            });
        }

        setText("l-autostart", t("autostart"));
        setText("s-autostart", (confirmAutostart > new Date().getTime()) ? t("autostartConfirm") : t("autostartSub"));
        AK.segmented("c-autostart", s.autostart ? "on" : "off", [["off", t("off")], ["on", t("on")]], pickAutostart);

        setText("l-quick", t("quick"));
        setText("s-quick", t("quickSub"));
        if (AK.setHtml("c-quick", '<button type="button" id="b-quick" class="small">' + esc(quickLabel()) + "</button>")) {
            AK.bindPress("b-quick", openQuickDialog);
        }

        setText("l-mode", t("netMode"));
        setText("s-mode", modeNowText(s));
        if (AK.setHtml("c-mode", '<button type="button" id="b-mode" class="small">' + esc(t("modeShort." + modeSetting())) + "</button>")) {
            AK.bindPress("b-mode", openModeDialog);
        }

        setText("l-ssh", t("ssh"));
        setText("s-ssh", t("sshSub"));
        AK.segmented("c-ssh", s.ssh ? "on" : "off", [["off", t("off")], ["on", t("on")]], function (v) {
            AK.api("set?k=ssh&v=" + v, function (data) {
                took(data);
                if (data && data.ok && status && status.running) { run("start"); }
            });
        });

        setText("l-lang", t("lang"));
        AK.langButton("c-lang", s.lang, s.lang_setting, t("langAuto"), openLangDialog);

        setText("b-ob", t("ob.start"));
        setText("b-info", t("info"));
        setText("foot-text", "kindle-tailscale " + s.package);
        if (ob && !back) { drawOnboarding(); }
        if (!ob && !obOffered && s.onboarding !== "done") { obOffered = true; startOnboarding(); }
    }

    // ---------------------------------------------------------- network mode

    var MODES = ["auto", "tun", "userspace"];

    function modeSetting() {
        var m = status && status.mode_setting;
        return (m === "tun" || m === "userspace") ? m : "auto";
    }

    // The mode tailscaled uses now: tun or userspace, only while it runs.
    function modeNowText(s) {
        if (!s.running || (s.mode !== "tun" && s.mode !== "userspace")) { return t("modeNext"); }
        return t("modeNow", t(s.mode === "tun" ? "modeNowTun" : "modeNowUser"));
    }

    function openModeDialog() {
        if (!status) { return; }
        var cur = modeSetting(), html, i;
        html = '<div class="dtitle">' + esc(t("netMode")) + "</div>" +
            '<div class="dhint">' + esc(t("modeHelp")) + "</div>" +
            '<div class="dline"><b>' + esc(modeNowText(status)) + "</b></div>";
        for (i = 0; i < MODES.length; i++) {
            html += AK.button(MODES[i], '<span class="lname">' + esc(t("mode." + MODES[i])) + '</span><span class="lsub">' +
                esc(t("mode." + MODES[i] + ".sub")) + "</span>", "two" + (MODES[i] === cur ? " sel" : ""), "mode-" + MODES[i]);
        }
        html += AK.button("", esc(t("cancel")), "cancel", "mode-cancel");
        AK.dialog(html, function (v) {
            if (!v || v === modeSetting()) { closeOverlay(); return; }
            // Like the device name: a new mode takes effect when Tailscale
            // connects again.
            var wasRunning = status && status.running && !status.job_running;
            AK.api("set?k=mode&v=" + v, function (d) {
                closeOverlay();
                took(d);
                if (d && d.ok && wasRunning) { run("start"); }
            });
        });
    }

    // ---------------------------------------------------------- info

    function openInfoDialog() {
        var keys = ["infoTailscale", "infoTun", "infoQr", "infoKual", "infoKit"], i;
        var html = '<div class="dtitle">' + esc(t("infoTitle")) + "</div>" +
            '<div class="dline"><b>kindle-tailscale ' + esc(status ? status.package : "") + "</b></div>" +
            '<div class="dinfo">' + esc(t("infoUnofficial")) + "</div>" +
            '<div class="dinfo">' + esc(t("infoTrademarks")) + "</div>" +
            '<div class="dinfo">' + esc(t("infoLicense")) + "</div>" +
            '<div class="dsub">' + esc(t("infoThird")) + "</div>";
        for (i = 0; i < keys.length; i++) { html += '<div class="dinfo">' + esc(t(keys[i])) + "</div>"; }
        html += '<div class="dinfo">' + esc(t("infoFiles")) + "</div>" +
            AK.button("close", esc(t("close")), "cancel", "info-close");
        AK.dialog(html, closeOverlay);
    }

    // ---------------------------------------------------------- language

    function openLangDialog() {
        if (!status) { return; }
        AK.langDialog({ setting: status.lang_setting, systemLang: status.system_lang, title: t("langTitle"),
                        autoLabel: t("langAutoLong"), cancel: t("cancel"),
                        onPick: function (code) { AK.api("set?k=lang&v=" + code, took); } });
    }

    // ---------------------------------------------------------- quick actions

    var QUICK = ["start", "stop", "status", "taildrop", "update", "autostart-on", "autostart-off"];

    function quickList() {
        var v = status && status.quick_actions ? status.quick_actions : "";
        return v ? v.split(",") : [];
    }

    function quickLabel() {
        var n = quickList().length;
        return n === 0 ? t("off") : (n === QUICK.length ? t("quickAll") : t("quickSome", n));
    }

    function openQuickDialog() {
        var labels = {}, i;
        for (i = 0; i < QUICK.length; i++) { labels[QUICK[i]] = t("qa." + QUICK[i]); }
        AK.quickDialog(QUICK, labels, quickList(), function (pick) {
            note = t("quickNote");
            noteUntil = new Date().getTime() + 120000;
            AK.api("quick?v=" + (pick.length ? pick.join(",") : "off"), took);
        }, { title: t("quickTitle"), hint: t("quickSub"), save: t("save"), cancel: t("cancel") });
    }

    // ---------------------------------------------------------- status icon

    // tailscaled can run without a login (after Sign out). Then the main
    // button offers Connect, which shows the login, not Disconnect.
    function isConnectedOrTrying(s) {
        return !!(s && s.running && s.state !== "NeedsLogin" && s.state !== "NeedsMachineAuth");
    }

    function expiryHint(s) {
        return t("expiryHint", s.key_expiry.substring(0, 10), s.hostname);
    }

    function stateIcon(s) {
        if (!s) { return "off"; }
        if (s.state === "Running") { return "ok"; }
        if (s.job_running || s.state === "Starting" || s.state === "NoState") { return "wait"; }
        if (s.state === "NeedsLogin" || s.state === "NeedsMachineAuth") { return "login"; }
        return "off";
    }

    // ---------------------------------------------------------- sign out

    // Signing out cannot be undone from the Kindle: a new login is needed,
    // and ACL tags are gone. So the user confirms in a dialog that names
    // the consequences, and the confirm button is not where the first tap was.
    function openLogoutDialog() {
        AK.dialog('<div class="dtitle">' + esc(t("logoutTitle")) + "</div>" +
            '<div class="dhint">' + esc(t("logoutText1")) + "</div>" +
            '<div class="dhint">' + esc(t("logoutText2")) + "</div>" +
            '<div class="dhint">' + esc(t("logoutText3")) + "</div>" +
            AK.buttonPair(AK.button("cancel", esc(t("cancel")), "ok", "logout-cancel"),
                          AK.button("logout", esc(t("logoutConfirm")), "danger", "logout-ok")),
            function (a) {
                closeOverlay();
                if (a === "logout") { run("logout"); }
            });
    }

    // ---------------------------------------------------------- device name

    function openHostDialog() {
        var cur = status ? status.hostname : "kindle";
        AK.dialog('<div class="dtitle">' + esc(t("hostname")) + "</div>" +
            '<div class="dhint">' + esc(t("hostnameHelp")) + "</div>" +
            '<input type="text" id="hostin" class="textin" maxlength="63" value="' + esc(cur) + '">' +
            '<div class="dline" id="hosterr"></div>' +
            AK.buttonPair(AK.button("cancel", esc(t("cancel")), "cancel", "host-cancel"),
                          AK.button("save", esc(t("save")), "ok", "host-save")),
            function (a) {
                if (a === "cancel") { closeOverlay(); return; }
                var v = $("hostin").value.replace(/^\s+|\s+$/g, "");
                if (!/^[A-Za-z0-9](?:[A-Za-z0-9-]{0,61}[A-Za-z0-9])?$/.test(v)) {
                    setText("hosterr", t("hostnameBad"));
                    return;
                }
                var wasRunning = status && status.running;
                AK.api("set?k=hostname&v=" + v, function (d) {
                    if (!d || !d.ok) { setText("hosterr", t("hostnameBad")); return; }
                    closeOverlay();
                    took(d);
                    if (wasRunning) { run("start"); }
                });
            });
    }

    // ---------------------------------------------------------- Taildrop folder

    // The same rule as valid_taildrop_dir in lib.sh: below /mnt/us, only
    // A-Z a-z 0-9 . _ - / and no "..".
    function validTaildropDir(v) {
        return /^\/mnt\/us\/[A-Za-z0-9._\/-]+$/.test(v) && v.indexOf("..") < 0 && v.indexOf("//") < 0 && v.length <= 200;
    }

    function openTaildropDirDialog(value) {
        if (!status) { return; }
        tddirValue = value !== undefined ? value : status.taildrop_dir;
        AK.dialog('<div class="dtitle">' + esc(t("tddirTitle")) + "</div>" +
            '<div class="dhint">' + esc(t("tddirHelp")) + "</div>" +
            '<input type="text" id="tddirin" class="textin" maxlength="200" value="' + esc(tddirValue) + '">' +
            '<div class="dline" id="tddirerr"></div>' +
            AK.button("pick", esc(t("tddirPick")), "", "tddir-pick") +
            AK.buttonPair(AK.button("cancel", esc(t("cancel")), "cancel", "tddir-cancel"),
                          AK.button("save", esc(t("save")), "ok", "tddir-save")),
            function (a) {
                var v = $("tddirin").value.replace(/^\s+|\s+$/g, "").replace(/\/+$/, "");
                if (a === "cancel") { closeOverlay(); return; }
                if (a === "pick") {
                    tddirValue = v;
                    subDialog(function () { openTaildropDirDialog(tddirValue); });
                    AK.folderPicker(validTaildropDir(v) ? v : "/mnt/us", function (path) { tddirValue = path; },
                                    { title: t("tddirTitle") });
                    return;
                }
                if (!validTaildropDir(v)) { setText("tddirerr", t("tddirBad")); return; }
                saveTaildropDir(v, function (err) { if (err) { setText("tddirerr", err); } else { closeOverlay(); } });
            });
    }

    // saveTaildropDir(path, done) stores the folder; done(error text or "").
    function saveTaildropDir(v, done) {
        AK.api("set?k=taildrop_dir&v=" + AK.hex(v), function (d) {
            if (!d || !d.ok) { done(t(d && d.error === "notdir" ? "tddirNotDir" : "tddirBad")); return; }
            took(d);
            done("");
        });
    }

    // ---------------------------------------------------------- versions

    function openVersionsDialog() {
        AK.dialog('<div class="dtitle">' + esc(t("update")) + "</div><p>" + esc(t("loading")) + "</p>", closeOverlay);
        AK.api("versions", function (v) {
            if (!AK.dialogOpen()) { return; }
            if (!v || !v.ok) { closeOverlay(); return; }
            var html = '<div class="dtitle">' + esc(t("update")) + "</div>";
            html += '<div class="dline">' + esc(t("installedVersion")) + ": <b>" + esc(v.current || t("missing")) + "</b></div>";
            if (!v.latest) {
                html += '<div class="dline">' + esc(t("noVersionInfo")) + "</div>";
            } else if (v.latest !== v.current) {
                html += AK.button("update", esc(t("updateTo", v.latest)), "ok", "ver-update");
            } else if (v.current) {
                html += '<div class="dline">' + esc(t("upToDate")) + "</div>";
            }
            html += '<table class="dbuttons"><tr><td class="dlabel">' + esc(t("autoUpdate")) + "</td><td>" +
                '<button type="button" id="ver-auto-off" class="seg first' + (v.auto_update === "off" ? " sel" : "") +
                '" data-a="auto-off">' + esc(t("off")) + "</button>" +
                '<button type="button" id="ver-auto-weekly" class="seg last wide' + (v.auto_update === "weekly" ? " sel" : "") +
                '" data-a="auto-weekly">' + esc(t("weekly")) + "</button></td></tr></table>";
            var older = [], seen = {}, i;
            for (i = 0; i < v.kept.length; i++) { older.push([v.kept[i], true]); seen[v.kept[i]] = true; }
            for (i = 0; i < v.remote.length; i++) {
                if (!seen[v.remote[i]] && v.remote[i] !== v.current && older.length < 5) { older.push([v.remote[i], false]); }
            }
            if (older.length) {
                html += '<div class="dsub">' + esc(t("rollbackTitle")) + "</div>";
                for (i = 0; i < older.length; i++) {
                    html += AK.button("rb:" + older[i][0], esc(t("rollbackTo", older[i][0])) +
                        '<span class="lauto">' + esc(older[i][1] ? t("kept") : t("download")) + "</span>", "", "ver-rb-" + i);
                }
            }
            if (v.log) { html += '<div class="dlog">' + esc(v.log).replace(/\n/g, "<br>") + "</div>"; }
            html += AK.button("close", esc(t("close")), "cancel", "ver-close");
            AK.dialog(html, function (a) {
                if (a === "close") { closeOverlay(); return; }
                if (a === "update") { closeOverlay(); run("update"); return; }
                if (a === "auto-off" || a === "auto-weekly") {
                    AK.api("set?k=auto_update&v=" + (a === "auto-off" ? "off" : "weekly"), function (d) {
                        took(d);
                        openVersionsDialog();
                    });
                    return;
                }
                if (a && a.indexOf("rb:") === 0) { closeOverlay(); run("rollback?v=" + a.substring(3)); }
            });
        });
    }

    // ---------------------------------------------------------- onboarding
    //
    // A guided first setup. Each step is one decision. Every step can be
    // skipped and the assistant can run again from the foot of the app.

    var ob = null;
    var obHtml = "";
    var OB_STEPS = ["lang", "check", "programs", "login", "mode", "koreader", "test", "quick", "autostart"];

    function startOnboarding() {
        ob = { step: 0, probe: null, catalogs: null, url: "" };
        obHtml = "";
        drawOnboarding();
    }

    function obButton(a, label, cls) {
        return AK.button(a, label, cls || "", "ob-" + a.replace(/[^a-z0-9-]/g, "-"));
    }

    function obCheck(ok, text) {
        return '<div class="obcheck"><span class="box' + (ok ? " on" : "") + '"></span>' + esc(text) + "</div>";
    }

    function drawOnboarding() {
        if (!ob || !status) { return; }
        if ($("oburl")) { ob.url = $("oburl").value; }
        var s = status, key = OB_STEPS[ob.step], html, done = false, acts = "";
        html = '<div class="dprog">' + esc(t("obStep", ob.step + 1, OB_STEPS.length)) + "</div>";
        html += '<div class="dtitle">' + esc(t("ob." + key)) + "</div>";
        html += '<div class="dhint">' + esc(t("ob." + key + ".text")) + "</div>";

        if (key === "lang") {
            html += '<div class="dline">' + AK.flagImg(s.lang) + esc(AK.langName(s.lang)) + "</div>";
            acts += obButton("pick-lang", esc(t("langTitle")));
            done = true;
        } else if (key === "check") {
            html += obCheck(s.kernel_ok, t("ob.kernel"));
            html += obCheck(s.binaries, t("ob.binaries"));
            html += obCheck(s.koreader !== "missing", t("ob.hasKoreader"));
            done = s.kernel_ok;
        } else if (key === "programs") {
            html += '<div class="dline">' + (s.ts_version ? esc(t("installedVersion")) + ": <b>" + esc(s.ts_version) + "</b>" : esc(t("missing"))) + "</div>";
            if (!s.binaries) { acts += obButton("run:update", esc(t("update_btn")), "ok"); }
            done = s.binaries;
        } else if (key === "login") {
            html += '<div class="dline">' + AK.iconImg(stateIcon(s)) + "<b>" + esc(t(s.state || "unknown")) + "</b></div>";
            html += '<div class="dline">' + esc(t("hostname")) + ": <b>" + esc(s.hostname) + "</b></div>";
            acts += obButton("pick-host", esc(t("hostnameChange")) + pencil());
            if (s.login_url && s.state !== "Running") {
                html += '<div class="qr" id="obqr"></div><div class="url">' + esc(s.login_url) + "</div>";
            } else if (s.job_running && s.job === "start" && s.state === "NeedsLogin") {
                html += '<div class="dline">' + esc(t("qrMaking")) + "</div>";
            }
            if (s.state !== "Running" && !s.job_running) { acts += obButton("run:start", esc(t("connect")), "ok"); }
            done = s.state === "Running";
            if (done && !s.tagged && s.key_expiry) {
                html += '<div class="note">' + esc(expiryHint(s)) + "</div>";
            } else if (done && !s.tagged) {
                html += '<div class="dline">' + esc(t("expiryOff")) + "</div>";
            }
        } else if (key === "mode") {
            html += '<div class="dline">' + esc(t("netMode")) + ": <b>" + esc(t("mode." + modeSetting())) + "</b></div>";
            html += '<div class="dline">' + esc(modeNowText(s)) + "</div>";
            acts += obButton("pick-mode", esc(t("modeChange")));
            done = true;
        } else if (key === "koreader") {
            if (s.koreader === "missing") {
                html += '<div class="dline">' + esc(t("koreaderMissing")) + "</div>";
                done = true;
            } else {
                html += obCheck(s.koreader === "on", t("koreader"));
                if (s.koreader_running) { html += '<div class="dline">' + esc(t("koreaderRunning")) + "</div>"; }
                if (s.koreader !== "on") { acts += obButton("run:koreader-proxy-on", esc(t("ob.koreaderSet")), "ok"); }
                done = s.koreader === "on";
            }
        } else if (key === "test") {
            if (ob.catalogs === null) {
                ob.catalogs = [];
                AK.api("catalogs", function (d) { if (ob) { ob.catalogs = (d && d.catalogs) || []; drawOnboarding(); } });
            }
            var i;
            for (i = 0; i < ob.catalogs.length; i++) {
                acts += obButton("probe:" + i, esc(t("ob.testThis", ob.catalogs[i])));
            }
            html += '<input type="text" id="oburl" class="textin" value="' + esc(ob.url || "http://") + '">';
            acts += obButton("probe:input", esc(t("ob.testUrl")));
            if (ob.probe) {
                var code = ob.probe.code, good = code !== "000" && code.charAt(0) !== "5";
                html += obCheck(good, (good ? t("ob.reached") : t("ob.notReached")) + " (HTTP " + code + ")");
                done = good;
            }
            if (s.state !== "Running") { html += '<div class="dline">' + esc(t("ob.needsConnection")) + "</div>"; }
        } else if (key === "quick") {
            html += '<div class="dline">' + esc(quickLabel()) + "</div>";
            acts += obButton("pick-quick", esc(t("quickTitle")));
            done = true;
        } else if (key === "autostart") {
            html += obCheck(s.autostart, t("autostart"));
            html += '<div class="dline">' + esc(t("autostartSub")) + "</div>";
            if (!s.autostart) {
                var armed = confirmAutostart > new Date().getTime();
                if (armed) { html += '<div class="dline"><b>' + esc(t("autostartConfirm")) + "</b></div>"; }
                acts += obButton("ob-autostart", esc(armed ? t("on") : t("ob.autostartOn")), armed ? "ok" : "");
            }
            done = true;
        }
        html += acts;
        html += AK.buttonPair(obButton("back", esc(ob.step ? t("back") : t("close")), "cancel"),
            obButton("next", esc(ob.step === OB_STEPS.length - 1 ? t("finish") : (done ? t("next") : t("skip"))),
                     done ? "ok" : ""));
        if (html === obHtml && AK.dialogOpen()) { return; }
        obHtml = html;
        AK.dialog(html, obAction);
        if ($("obqr")) { qrInto($("obqr"), s.login_url, 380); }
    }

    // obSub opens a dialog from the assistant and comes back to it.
    function obSub(open) {
        subDialog(function () { obHtml = ""; drawOnboarding(); });
        open();
    }

    function obFinish() {
        ob = null;
        obHtml = "";
        closeOverlay();
        AK.api("done", took);
    }

    function obAction(a) {
        if (!ob || !a) { return; }
        if (a === "back") {
            if (ob.step === 0) { obFinish(); return; }
            ob.step--; ob.probe = null; drawOnboarding(); return;
        }
        if (a === "next") {
            if (ob.step === OB_STEPS.length - 1) { obFinish(); return; }
            ob.step++; ob.probe = null; drawOnboarding(); return;
        }
        if (a === "pick-lang") { obSub(openLangDialog); return; }
        if (a === "pick-host") { obSub(openHostDialog); return; }
        if (a === "pick-mode") { obSub(openModeDialog); return; }
        if (a === "pick-quick") { obSub(openQuickDialog); return; }
        if (a === "ob-autostart") { pickAutostart("on"); drawOnboarding(); return; }
        if (a.indexOf("run:") === 0) { run(a.substring(4)); return; }
        if (a.indexOf("probe:") === 0) {
            var url = a === "probe:input" ? $("oburl").value : ob.catalogs[parseInt(a.substring(6), 10)];
            ob.url = url;
            ob.probe = { code: "…" };
            AK.api("probe?u=" + AK.hex(url), function (d) {
                if (!ob) { return; }
                ob.probe = { code: (d && d.code) || "000" };
                drawOnboarding();
            });
            drawOnboarding();
        }
    }

    // ---------------------------------------------------------- server

    function took(data) {
        if (data && data.state !== undefined) {
            AK.online();
            status = data;
            lastJson = JSON.stringify(data);
            render();
        }
        schedule(300);
    }

    function run(action) {
        AK.api(action, function (data, code) {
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

    // poll asks for the status. While the loading screen shows, a missing
    // answer is tried again soon; the kit says when to show "no connection".
    function poll() {
        AK.api("status", function (data) {
            if (data && data.ok) {
                AK.online();
                var json = JSON.stringify(data);
                if (json !== lastJson) { lastJson = json; status = data; render(); }
            } else if (AK.offline()) {
                if (lastJson !== "lost") { lastJson = "lost"; status = null; render(); }
            } else {
                schedule(1000);
                return;
            }
            var busy = data && (data.job_running || data.state === "Starting" || data.state === "NoState" ||
                                (data.login_url && data.state !== "Running"));
            schedule(busy ? 2500 : 10000);
        });
    }

    function schedule(ms) { AK.schedule("poll", poll, ms); }

    AK.init({ appId: APP_ID, name: t("title"), icon: "icons/app.png", lostAfter: 10000,
              onLost: function () { status = null; lastJson = "lost"; render(); },
              onShow: function () { chrome(); schedule(0); } });

    AK.bindPress("main", function () {
        if (!status || status.job_running) { return; }
        run(isConnectedOrTrying(status) ? "stop" : "start");
    });
    AK.bindPress("b-taildrop", function () {
        if (status && status.job_running && status.job === "taildrop") { AK.api("cancel", took); return; }
        run("taildrop");
    });
    AK.bindPress("b-tddir", function () { openTaildropDirDialog(); });
    AK.bindPress("b-host", openHostDialog);
    AK.bindPress("b-logout", openLogoutDialog);
    // Closing the note hides it until the expiry date changes.
    AK.bindPress("b-expiry-close", function () {
        if (!status || !status.key_expiry) { return; }
        AK.api("set?k=expiry_note&v=" + status.key_expiry.substring(0, 10), took);
    });
    // The Taildrop note: keep documents/, or use the folder of new installs.
    AK.bindPress("b-tdnote-close", function () { AK.api("set?k=taildrop_note&v=done", took); });
    AK.bindPress("b-tdnote-use", function () { saveTaildropDir(TAILDROP_NEW_DIR, function () {}); });
    AK.bindPress("b-tun-fetch", function () { run("kmod-fetch"); });
    AK.bindPress("b-tun-report", function () { run("report"); });
    AK.bindPress("b-update", openVersionsDialog);
    AK.bindPress("b-ob", startOnboarding);
    AK.bindPress("b-info", openInfoDialog);

    chrome();
    poll();
}());
