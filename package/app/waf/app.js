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
    var hidden = {};            // notes closed with × whose answer is still out
    var TAILDROP_OLD_DIR = "/mnt/us/documents";
    var TAILDROP_NEW_DIR = "/mnt/us/taildrop";

    function pencil() { return '<img class="eicon" src="icons/edit.svg" alt="">'; }

    // folderIcon() is the kit's folder (white inside, so it shows on the
    // black button of the next step too).
    function folderIcon() { return '<img class="ficon" src="icons/folder.svg" alt="">'; }

    function settingsIcon() { return '<img class="picon" src="icons/settings.svg" alt="">'; }

    function chrome() { AK.chrome(t("title")); }

    // subDialog(fn) opens a dialog on top of another one (the assistant, the
    // folder dialog, the settings). The kit has one dialog at a time: when
    // the sub-dialog closes (its own buttons call closeOverlay, the kit's
    // dialogs call goBack from onPick, onSave and onCancel), fn draws the
    // first one again.
    function subDialog(fn) { back = fn; }

    // goBack() draws the dialog a sub-dialog returns to, if there is one.
    function goBack() {
        var fn = back;
        back = null;
        if (fn) { fn(); }
    }

    function closeOverlay() { AK.closeDialog(); goBack(); }

    // Something runs: the text with its "…" (or "...") as the kit's three
    // moving dots (app kit 3.4: one timer for the page and the dialog; it
    // stops when the state changes). passing(s) says whether the state of
    // tailscaled itself is one that passes by itself.
    function dotsLine(text) { return AK.dotsHtml(text); }
    function passing(s) { return s.state === "Starting" || s.state === "NoState" || s.state === "Stopping"; }

    // jobHtml(s): the box below the main button while a job runs: its name
    // and its last lines, the name and a last line that ends in "..." with
    // the moving dots.
    function jobHtml(s) {
        var lines = s.job_output ? String(s.job_output).split("\n") : [], html = dotsLine(t("job." + s.job)), i, l;
        for (i = 0; i < lines.length; i++) {
            l = lines[i];
            html += "\n" + (i === lines.length - 1 && /(?:\u2026|\.\.\.)\s*$/.test(l) ? dotsLine(l.replace(/\s+$/, "")) : esc(l));
        }
        return html;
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

    // ---------------------------------------------------------- login
    //
    // The login link as a QR code, as an address to type (large, in groups
    // of four), and on request as a short link in the Wi-Fi (lib.sh, "short
    // link"). A login through the short link waits until the user confirmed
    // the account (status confirm "ask"). The main card and step 4 of the
    // assistant show the same parts (loginParts).

    // urlHtml(url): the login link to type: without "https://", the code at
    // its end (after the last "/" or "-") in groups of four characters.
    function urlHtml(url) {
        var m = /^(https?):\/\/([^\/]+)(\/.*)$/.exec(url || ""), i, last, g = "", k;
        if (!m) { return esc(url); }
        i = Math.max(m[3].lastIndexOf("/"), m[3].lastIndexOf("-"));
        last = m[3].substring(i + 1);
        for (k = 0; k < last.length; k += 4) { g += '<span class="ug">' + esc(last.substring(k, k + 4)) + "</span>"; }
        return '<div class="uhead">' + esc((m[1] === "https" ? "" : "http://") + m[2] + m[3].substring(0, i + 1)) + "</div>" +
            '<div class="ucode">' + g + "</div>";
    }

    // shortLinkHtml(link): http://ADDRESS:PORT/ and the path (tslogin) in
    // bold.
    function shortLinkHtml(link) {
        var i = link.lastIndexOf("/");
        return '<div class="slink">' + esc(link.substring(0, i + 1)) + "<b>" + esc(link.substring(i + 1)) + "</b></div>";
    }

    // shortOf(s): the short link of a status. While "Create link" waits
    // for its answer (slPending, seconds on a Kindle), a status from before
    // the controller started still counts as "being made", so the offer
    // does not come back in between.
    var slPending = false;
    function shortOf(s) {
        var sh = (s && s.short) || {};
        if (slPending && sh.state !== "ready" && sh.state !== "error" && sh.state !== "used") { return { state: "starting", host: sh.host || "" }; }
        return sh;
    }
    function shortActive(s) { var st = shortOf(s).state; return st === "ready" || st === "starting"; }

    // Hide puts the QR code and the address back while the short link
    // stays valid; "Show short link" brings the same link back (no second
    // link while one is valid). slHidden is the id of the hidden link (its
    // end time: every link has the same address), so a new link shows at
    // once. A reload of the page shows the link again.
    var slHidden = "";
    function shortHidden(s) { var sh = shortOf(s); return sh.state === "ready" && !!sh.id && String(sh.id) === slHidden; }
    function shortShown(s) { return shortActive(s) && !shortHidden(s); }
    function shortMinutes(s) { return Math.max(1, Math.ceil((shortOf(s).left || 0) / 60)); }
    function confirmAsk(s) { return !!(s && s.confirm === "ask"); }
    function linkUsed(s) { return !!(s && s.confirm === "pending" && shortOf(s).state === "used"); }

    // qrWanted(s): the QR code and the address show while a login is
    // needed and no short link or confirmation takes their place.
    // loginHidden(s): false while the login card shows the login (then the
    // output of Connect, with the same link, is not shown again).
    function loginHidden(s) { return !(qrWanted(s) || shortActive(s) || linkUsed(s) || confirmAsk(s)); }

    function qrWanted(s) {
        return !!(s && s.login_url && s.state === "NeedsLogin" && !shortShown(s) && !linkUsed(s) && !confirmAsk(s));
    }

    // loginParts(s, p): the HTML below the QR code; button ids start with p.
    // Actions: sl-offer, sl-show, sl-hide, sl-close, cf-yes, cf-no
    // (loginAction).
    function loginParts(s, p) {
        var sh = shortOf(s), html = "", end;
        if (confirmAsk(s)) {
            html += '<div class="cftitle">' + esc(t("cfTitle")) + "</div>" +
                '<div class="dline"><b>' + esc(t("cfAccount", s.confirm_login || "?")) + "</b></div>" +
                '<div class="dline">' + esc(t("cfTailnet", s.confirm_tailnet || "?")) + "</div>" +
                '<div class="dinfo">' + esc(t("cfText")) + "</div>" +
                AK.buttonPair(AK.button("cf-no", esc(t("cfNo")), "danger", p + "cf-no"),
                              AK.button("cf-yes", esc(t("cfYes")), "ok", p + "cf-yes"));
            return html;
        }
        if (linkUsed(s)) { return '<div class="dinfo slused">' + esc(t("slUsed")) + "</div>"; }
        if (sh.state === "starting") { return '<div class="dinfo">' + dotsLine(t("slMaking")) + "</div>"; }
        if (shortShown(s)) {
            return '<div class="dinfo">' + esc(t("slReady")) + "</div>" + shortLinkHtml(sh.link) +
                '<div class="dinfo">' + esc(t("slInfo", shortMinutes(s), sh.host)) + "</div>" +
                '<div class="dinfo">' + esc(t("slHideHelp")) + "</div>" +
                AK.buttonPair(AK.button("sl-hide", esc(t("slHide")), "mid", p + "sl-hide"),
                              AK.button("sl-close", esc(t("slClose")), "mid", p + "sl-close"));
        }
        if (!qrWanted(s)) { return ""; }
        html += '<div class="dinfo">' + esc(t("typeUrl")) + "</div>" + urlHtml(s.login_url);
        if (shortHidden(s)) {
            return html + AK.button("sl-show", esc(t("slShow", shortMinutes(s))), "mid", p + "sl-show");
        }
        end = sh.state === "error" ? t("slErr." + (sh.reason === "nowifi" || sh.reason === "nologin" || sh.reason === "firewall" ? sh.reason : "other")) :
              (sh.state === "expired" || sh.state === "app" || sh.state === "wifi" || sh.state === "error") ? t("slEnd." + sh.state) :
              (sh.state === "closed" ? t("slEnd.closed") : "");
        if (end) { html += '<div class="dinfo"><b>' + esc(end) + "</b></div>"; }
        html += AK.button("sl-offer", esc(end ? t("slNew") : t("slOffer")), "mid", p + "sl-offer");
        return html;
    }

    // openShortDialog(): "Create a short link?" (only on request).
    function openShortDialog() {
        var host = (status && status.login_host) || "login.tailscale.com";
        AK.dialog('<div class="dtitle">' + esc(t("slTitle")) + "</div>" +
            '<div class="dhint">' + esc(t("slText1", host)) + "</div>" +
            '<div class="dhint">' + esc(t("slText2")) + "</div>" +
            AK.buttonPair(AK.button("cancel", esc(t("cancel")), "cancel", "sl-cancel"),
                          AK.button("create", esc(t("slCreate")), "ok", "sl-create")),
            function (a) {
                closeOverlay();
                if (a !== "create") { return; }
                // At once on the screen; the Kindle needs some seconds.
                slPending = true;
                showShort("starting");
                AK.api("shortlink", function (d) { slPending = false; took(d); });
            });
    }

    // showShort(state): the page shows a new state of the short link before
    // the answer of the app server (it takes seconds on a Kindle).
    function showShort(st) {
        if (!status) { return; }
        status.short = { state: st, link: "", id: "", left: 0, host: (status.short && status.short.host) || "", reason: "" };
        lastJson = "";
        render();
    }

    // redraw() draws the page (and the open assistant) again at once.
    function redraw() { lastJson = ""; obHtml = ""; render(); }

    function loginAction(a) {
        if (!status || !a) { return; }
        if (a === "sl-show" || (a === "sl-offer" && shortOf(status).state === "ready")) { slHidden = ""; redraw(); return; }
        if (a === "sl-hide") { slHidden = String(shortOf(status).id || ""); redraw(); return; }
        if (a === "sl-offer") { if (ob) { obSub(openShortDialog); } else { openShortDialog(); } return; }
        if (a === "sl-close") { showShort("closed"); AK.api("shortlink-close", took); return; }
        if (a === "cf-yes") { run("login-confirm?v=yes"); return; }
        if (a === "cf-no") { run("login-confirm?v=no"); }
    }

    // The buttons of loginParts in the main card.
    function bindLoginButtons() {
        var b = $("login-more").getElementsByTagName("button"), i;
        for (i = 0; i < b.length; i++) {
            AK.bindPress(b[i], (function (btn) { return function () { loginAction(btn.getAttribute("data-a")); }; }(b[i])));
        }
    }

    function inLibrary(dir) { return dir === TAILDROP_OLD_DIR || dir.indexOf(TAILDROP_OLD_DIR + "/") === 0; }

    function render() {
        var s = view(status);
        chrome();
        if (!s) {
            if (AK.isLoading()) { return; }
            AK.setHtml("state-text", esc(t("lost")));
            AK.setIcon($("dot"), "off");
            show("login-card", false);
            show("main", false);
            setText("b-reload", AK.kt("reload"));
            show("b-reload", true);
            return;
        }
        show("main", true);
        show("b-reload", false);
        AK.setLang(s.lang);
        AK.setHtml("state-text", confirmAsk(s) ? esc(t("Confirm")) : (passing(s) ? dotsLine(t(s.state)) : esc(t(s.state || "unknown"))));
        AK.setIcon($("dot"), stateIcon(s));

        var lines = [], usable = kernelUsable(s);
        if (s.kernel_level === "old" && usable) { lines.push(t("oldKernelAllowed", s.kernel_short || "?")); }
        else if (!s.kernel_ok && s.kernel_level !== "old") { lines.push(t("oldKernel", s.kernel_short || s.kernel || "?")); }
        else if (!s.binaries) { lines.push(t("noBinaries")); }
        if (s.ip && !confirmAsk(s)) { lines.push(t("address") + ": " + s.ip); }
        lines.push(t("device") + ": " + s.hostname);
        if (s.running) { lines.push(t("mode") + ": " + s.mode + " · " + t("proxy") + ": " + s.proxy); }
        if (s.state === "Running") {
            if (s.key_expiry) { lines.push(t("expiresOn", s.key_expiry.substring(0, 10))); }
            else { lines.push(t(s.tagged ? "expiresNeverTag" : "expiresNever")); }
        }
        var html = "", i;
        for (i = 0; i < lines.length; i++) { html += "<div>" + esc(lines[i]) + "</div>"; }
        AK.setHtml("details", html);

        // The login: only while tailscaled needs one (the status has no
        // login link otherwise), a short link runs, or the account waits
        // for the user's confirmation.
        var needsLogin = qrWanted(s);
        var makingQr = !s.login_url && s.job_running && (s.job === "start" || s.job === "restart") && s.state === "NeedsLogin";
        var more = loginParts(s, "lg-");
        show("login-card", !!(needsLogin || makingQr || more));
        renderQr(needsLogin ? s.login_url : "");
        show("qr", needsLogin);
        AK.setHtml("login-hint", needsLogin ? esc(t("scan")) : (makingQr ? dotsLine(t("qrMaking")) : ""));
        show("login-hint", needsLogin || makingQr);
        if (AK.setHtml("login-more", more)) { bindLoginButtons(); }

        if (s.job_running || s.state === "Stopping") {
            AK.setHtml("main", dotsLine(t("working")));
            setActive("main", false);
        } else {
            AK.setHtml("main", esc(isConnectedOrTrying(s) ? t("disconnect") : t("connect")));
            setActive("main", usable && s.binaries);
        }
        // "Is this your account?" has its own buttons.
        show("main", !confirmAsk(s));

        // While a job runs: its name and last lines. Afterwards: only results
        // that the status card does not show already.
        var jobText = "";
        if (s.job_running) { jobText = jobHtml(s); }
        else if (s.job_output && !(((s.job === "start" || s.job === "restart" || s.job === "login-confirm") && (s.state === "Running" || !loginHidden(s))) || s.job === "stop")) {
            jobText = esc(s.job_output);
        }
        if (jobText === "" && noteUntil > new Date().getTime()) { jobText = esc(note); }
        AK.setHtml("job", jobText);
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
        // to choose another folder (the folder dialog of "Change", with the
        // folder of new installs filled in). After "Show hints again"
        // (taildrop_note=again) the note shows for every folder.
        var tdOld = s.taildrop_dir === TAILDROP_OLD_DIR;
        var tdNote = s.onboarding === "done" && ((tdOld && s.taildrop_note === "show") || s.taildrop_note === "again");
        setText("tdnote-text", !tdNote ? "" : tdOld ? t("tdNote", TAILDROP_NEW_DIR) :
                t(inLibrary(s.taildrop_dir) ? "tdNoteDir" : "tdNoteDirNoLib", s.taildrop_dir));
        AK.setHtml("b-tdnote-use", folderIcon() + esc(t("tdNoteUse")));
        show("tdnote", tdNote && !hidden.tdnote);

        // TUN: no module for this kernel build, or it did not load. Proxy
        // mode works; the note offers the module index and a device report.
        // An own module (Settings > Advanced) that is missing or did not load
        // points to the settings instead.
        var tunBad = s.mode_setting !== "userspace" &&
            (s.tun_reason === "no_match" || s.tun_reason === "checksum" || s.tun_reason === "insmod_failed" ||
             s.tun_reason === "custom_missing");
        var tunOwn = s.tun_module === "custom";
        show("tunnote", tunBad);
        if (tunBad) {
            setText("tunnote-text", s.tun_reason === "no_match" ? t("tunNote") :
                    (s.tun_reason === "custom_missing" ? t("tr.custom_missing") : t("tunNoteBad", s.tun_reason)));
            setText("tunnote-help", tunOwn ? t("tunOwnHelp") :
                    (s.tun_reason === "no_match" ? t("tunFetchHelp") + " " : "") + t("tunReportHelp"));
            setText("b-tun-fetch", t("tunFetch"));
            setText("b-tun-report", t("tunReport"));
            AK.setHtml("b-tun-settings", settingsIcon() + '<span class="lname">' + esc(t("settings")) + "</span>");
            show("b-tun-fetch", s.tun_reason === "no_match" && !tunOwn);
            show("b-tun-report", !tunOwn);
            show("b-tun-settings", tunOwn);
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
        show("expiry", expiryText !== "" && hidden.expiry !== s.key_expiry);

        setText("l-logout", t("logout"));
        setText("s-logout", t("logoutSub"));
        setText("b-logout", t("logoutBtn"));
        setActive("b-logout", !s.job_running && s.state !== "NeedsLogin" && s.binaries);

        setText("l-host", t("hostname"));
        setText("s-host", t("hostnameSub"));
        AK.setHtml("b-host", '<span class="hname">' + esc(s.hostname) + "</span>" + pencil());
        setActive("b-host", !s.job_running);

        // Updates of the app itself (app kit 3.1): the banner at the top
        // (offered, running, failed or finished update, an action still to
        // do after an update), and the row that opens "App updates".
        AK.updateNote("upd", s, { done: function () { schedule(300); } });
        setText("l-appupd", AK.kt("updTitle"));
        setText("s-appupd", appUpdateLine(s.update));
        setText("b-appupd", t("appUpdatesOpen"));

        setText("l-update", t("update"));
        setText("s-update", (s.ts_version || t("missing")) +
            (s.auto_update === "weekly" ? " · " + t("autoUpdateOn") : " · " + t("autoUpdateOff")));
        setText("b-update", t("versions"));
        setActive("b-update", !s.job_running && (usable || s.kernel_level === "old"));

        // Linux 3.0 and 3.1: experimental. Tailscale starts only after the
        // user allowed it once (two steps, like sign out).
        var oldAsk = s.kernel_level === "old" && !usable;
        show("oknote", oldAsk);
        if (oldAsk) {
            setText("oknote-text", t("oldKernelNote", s.kernel_short || "3.0"));
            setText("b-oknote", t("oldKernelAllow"));
        }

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
                if (!status || view(status).job_running) { return; }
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
                if (data && data.ok && status && status.running) { run("restart"); }
            });
        });

        setText("l-lang", t("lang"));
        AK.langButton("c-lang", s.lang, s.lang_setting, t("langAuto"), openLangDialog);

        // The open settings show the TUN state of the last status.
        if ($("set-tun-now")) { setText("set-tun-now", t("tunNow", t("tr." + (s.tun_reason || "not_tried")))); }

        setText("b-ob", t("ob.start"));
        setText("b-info", t("info"));
        setText("foot-text", "kindle-tailscale " + s.package);
        if (ob && !back) { drawOnboarding(); }
        if (!ob && !obOffered && s.onboarding !== "done") { obOffered = true; startOnboarding(); }
    }

    // ---------------------------------------------------------- network mode

    var MODES = ["auto", "tun", "userspace"];

    // appUpdateLine(u) is the short line of the row "App updates".
    function appUpdateLine(u) {
        if (!u || !u.enabled) { return ""; }
        if (u.pending === "restart-device" || u.pending === "restart-app") {
            return AK.kt(u.pending === "restart-device" ? "updPendDevice" : "updPendApp", u.pending_version);
        }
        if (u.state === "available") { return AK.kt("updAvailable", u.version); }
        if (u.state === "running") { return AK.kt("updRunning", u.version); }
        if (u.auto === "off") { return t("appUpdatesOff"); }
        return u.auto === "install" ? t("appUpdatesInstall") : t("appUpdatesCheck");
    }

    function openAppUpdates() {
        if (status) { AK.updateDialog(status, { done: function () { schedule(300); } }); }
    }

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
                if (d && d.ok && wasRunning) { run("restart"); }
            });
        });
    }

    // ---------------------------------------------------------- settings
    //
    // The gear top right opens the settings. Section "Advanced": which tun
    // module (tun.ko) the package may load for TUN mode, if the Kindle has
    // no TUN of its own: the one of the package (auto), the user's own file
    // (custom), or none (off). The own file is checked on the Kindle before
    // it is taken: a kernel module whose vermagic and symbol CRCs fit this
    // kernel.

    var TUN_MODULES = ["auto", "off", "custom"];
    var koFolder = "", koSeq = 0;

    function tunModule() {
        var m = status && status.tun_module;
        return (m === "custom" || m === "off") ? m : "auto";
    }

    // Without a status (no connection to the app) the gear still opens:
    // the settings need the status, so it shows the reason and Reload.
    function openSettings() {
        if (!status) { openSettingsLost(); return; }
        var s = status, cur = tunModule(), html, i, m, sub;
        html = '<div class="dtitle">' + esc(t("settings")) + "</div>" +
            '<div class="dsub">' + esc(t("advanced")) + "</div>" +
            '<div class="dline"><b>' + esc(t("tunModule")) + "</b></div>" +
            '<div class="dinfo">' + esc(t("tunModuleHelp")) + "</div>" +
            '<div class="dline" id="set-tun-now">' + esc(t("tunNow", t("tr." + (s.tun_reason || "not_tried")))) + "</div>";
        for (i = 0; i < TUN_MODULES.length; i++) {
            m = TUN_MODULES[i];
            sub = m === "custom" && s.custom_ko ? t("tm.custom.file", s.custom_ko) : t("tm." + m + ".sub");
            html += AK.button("tm:" + m, '<span class="lname">' + esc(t("tm." + m)) + '</span><span class="lsub">' +
                esc(sub) + "</span>", "two" + (m === cur ? " sel" : ""), "set-tm-" + m);
        }
        if (s.custom_ko) {
            html += '<div class="dinfo">' + esc(t("customVermagic", s.custom_vermagic || "?")) +
                (s.custom_same_kernel ? "" : " " + esc(t("customOther"))) + "</div>";
        }
        html += AK.button("pick", esc(t("customPick")) + pencil(), "", "set-ko-pick");
        html += '<div class="dinfo">' + esc(t("settingsNext")) + "</div>";
        html += '<div class="dsub">' + esc(t("hints")) + "</div>" +
            '<div class="dinfo">' + esc(t("hintsHelp")) + "</div>" +
            AK.button("hints", esc(t("hintsAgain")), "", "set-hints");
        html += '<div class="dinfo">' + esc(t("reloadHelp")) + "</div>" +
            AK.button("reload", esc(AK.kt("reload")), "", "set-reload");
        html += AK.button("close", esc(t("close")), "cancel", "set-close");
        AK.dialog(html, function (a) {
            if (!a || a === "close") { closeOverlay(); return; }
            if (a === "reload") { AK.reload(); return; }
            if (a === "pick") { pickKoFolder(); return; }
            if (a === "hints") { hintsAgain(); return; }
            if (a.indexOf("tm:") === 0) {
                m = a.substring(3);
                if (m === "custom" && !status.custom_ko) { pickKoFolder(); return; }
                if (m === tunModule()) { return; }
                setTunModule(m);
            }
        });
    }

    function openSettingsLost() {
        AK.dialog('<div class="dtitle">' + esc(t("settings")) + "</div>" +
            '<div class="dinfo">' + esc(t("lost")) + "</div>" +
            '<div class="dinfo">' + esc(t("reloadHelp")) + "</div>" +
            AK.button("reload", esc(AK.kt("reload")), "next", "set-reload") +
            AK.button("close", esc(t("close")), "cancel", "set-close"), function (a) {
            if (a === "reload") { AK.reload(); return; }
            closeOverlay();
        });
    }

    // hintsAgain() shows the closed notes again (hints-reset) and closes
    // the settings, so the notes are in sight.
    function hintsAgain() {
        AK.api("hints-reset", function (d) {
            if (!d || !d.ok) { return; }
            hidden = {};
            closeOverlay();
            note = t("hintsDone");
            noteUntil = new Date().getTime() + 10000;
            took(d);
        });
    }

    // setTunModule(m) stores the setting; like the network mode it takes
    // effect when Tailscale connects again, so a running Tailscale does.
    function setTunModule(m) {
        var wasRunning = status && status.running && !status.job_running && status.mode_setting !== "userspace";
        AK.api("set?k=tun_module&v=" + m, function (d) {
            took(d);
            if (d && d.ok && wasRunning) { run("restart"); }
            openSettings();
        });
    }

    // pickKoFolder lets the user choose the folder with the tun.ko file
    // (the kit's folder picker), then lists the .ko files in it.
    function pickKoFolder() {
        AK.folderPicker(koFolder || "/mnt/us", function (path) { koFolder = path; openKoFiles(path); },
                        { title: t("customFolderTitle"), onCancel: openSettings });
    }

    function fitText(fit) { return t("fit." + (fit === "ok" || fit === "notelf" || fit === "vermagic" || fit === "crc" ? fit : "failed")); }

    // openKoFiles(path) lists the .ko files of a folder with the result of
    // the check. The first check on a Kindle reads the modules of the
    // system and can take some seconds.
    function openKoFiles(path) {
        var mine = ++koSeq;
        AK.dialog('<div class="dtitle">' + esc(t("customFilesTitle")) + '</div><div class="dline fpath">' + esc(path) +
                  "</div><p>" + esc(t("customChecking")) + "</p>" + AK.button("back", esc(t("back")), "cancel", "ko-back"),
                  function (a) { if (a === "back") { koSeq++; openSettings(); } });
        AK.api("kofiles?p=" + AK.hex(path), function (d) {
            if (mine !== koSeq || !AK.dialogOpen()) { return; }
            var html = '<div class="dtitle">' + esc(t("customFilesTitle")) + '</div><div class="dline fpath">' + esc(path) + "</div>", i, f;
            var files = (d && d.ok && d.files) || [];
            if (!d || !d.ok) { html += '<div class="dline">' + esc(t("customError")) + "</div>"; }
            else if (!files.length) { html += '<div class="dline">' + esc(t("customNone")) + "</div>"; }
            for (i = 0; i < files.length; i++) {
                f = files[i];
                html += AK.button("ko:" + i, '<span class="lname">' + esc(f.name) + '</span><span class="lsub">' +
                    esc(fitText(f.fit)) + "</span>", "two", "ko-file-" + i);
            }
            html += AK.buttonPair(AK.button("back", esc(t("back")), "cancel", "ko-back"),
                                  AK.button("folder", esc(t("customOtherFolder")), "mid", "ko-folder"));
            AK.dialog(html, function (a) {
                if (a === "back") { openSettings(); return; }
                if (a === "folder") { pickKoFolder(); return; }
                if (a && a.indexOf("ko:") === 0) { openKoConfirm(path, files[parseInt(a.substring(3), 10)], d.kernel_vermagic || ""); }
            });
        });
    }

    // openKoConfirm shows what the file was built for and what this Kindle
    // runs; only a file that fits can be taken.
    function openKoConfirm(path, f, kernelMagic) {
        if (!f) { return; }
        var ok = f.fit === "ok";
        var html = '<div class="dtitle">' + esc(f.name) + "</div>" +
            '<div class="dline">' + esc(t("customVermagic", f.vermagic || "?")) + "</div>" +
            '<div class="dline">' + esc(t("customKernel", kernelMagic || (status && status.kernel) || "?")) + "</div>" +
            '<div class="dline"><b>' + esc(ok ? t("customFits") : t("customRefused", fitText(f.fit))) + "</b></div>" +
            '<div class="dinfo">' + esc(t(ok ? "customUseHelp" : "customFitHelp")) + "</div>" +
            '<div class="dline" id="ko-err"></div>';
        html += ok ? AK.buttonPair(AK.button("back", esc(t("back")), "cancel", "ko-back"),
                                   AK.button("use", esc(t("customUse")), "ok", "ko-use"))
                   : AK.button("back", esc(t("back")), "cancel", "ko-back");
        AK.dialog(html, function (a) {
            if (a === "back") { openKoFiles(path); return; }
            if (a !== "use" || !ok) { return; }
            var wasRunning = status && status.running && !status.job_running && status.mode_setting !== "userspace";
            AK.api("kouse?p=" + AK.hex(path + "/" + f.name), function (d) {
                if (!d || !d.ok) { setText("ko-err", t("customRefused", fitText(d && d.error))); return; }
                took(d);
                note = t("customStoredNote", f.name);
                noteUntil = new Date().getTime() + 120000;
                if (wasRunning) { run("restart"); }
                openSettings();
            });
        });
    }

    // ---------------------------------------------------------- info

    // docLinks() for the info dialog: the repository and the guides in the
    // language in use, on GitHub (opened in the Kindle's browser after a
    // question; the package carries no copy of the documents). FILES: the
    // license, the notices, the third-party list and the changes, linked in
    // the words of the license and third-party texts (AK.linkText, kit 2.1).
    var REPO = "https://github.com/rorar/kindle-tailscale", FILES = AK.repoLinks(REPO);
    function docLinks() {
        var d = AK.lang() === "de" ? "de" : "en";
        function doc(f) { return AK.repoFile(REPO, f); }
        return [{ label: t("linkRepo"), url: REPO },
                { label: t("linkReadme"), url: doc(d === "de" ? "README.de.md" : "README.md") },
                { label: t("linkGuide"), url: doc("docs/" + d + "/user-guide.md") },
                { label: t("linkTrouble"), url: doc("docs/" + d + "/troubleshooting.md") },
                { label: t("linkDevices"), url: doc("docs/" + d + "/devices.md") }];
    }

    function openInfoDialog() {
        var keys = ["infoTailscale", "infoTun", "infoQr", "infoKual", "infoKit"], i;
        var html = '<div class="dtitle">' + esc(t("infoTitle")) + "</div>" +
            '<div class="dline"><b>kindle-tailscale ' + esc(status ? status.package : "") + "</b></div>" +
            '<div class="dinfo">' + esc(t("infoUnofficial")) + "</div>" +
            '<div class="dinfo">' + esc(t("infoTrademarks")) + "</div>" +
            '<div class="dinfo">' + AK.linkText(t("infoLicense"), FILES) + "</div>" +
            '<div class="dsub">' + AK.linkText(t("infoThird"), FILES) + "</div>";
        for (i = 0; i < keys.length; i++) { html += '<div class="dinfo">' + AK.linkText(t(keys[i]), FILES) + "</div>"; }
        html += '<div class="dinfo">' + AK.linkText(t("infoFiles"), FILES) + "</div>" +
            '<div class="dsub">' + esc(t("linksTitle")) + "</div>" +
            '<div class="dinfo">' + esc(t("linksHint")) + "</div>" +
            AK.linkButtons(docLinks()) +
            AK.button("close", esc(t("close")), "cancel", "info-close");
        AK.dialog(html, function (a) {
            if (AK.linkAction(a, docLinks(), openInfoDialog) || AK.linkAction(a, FILES, openInfoDialog)) { return; }
            if (a === "close") { closeOverlay(); }
        });
    }

    // ---------------------------------------------------------- language

    function openLangDialog() {
        if (!status) { return; }
        AK.langDialog({ setting: status.lang_setting, systemLang: status.system_lang, title: t("langTitle"),
                        autoLabel: t("langAutoLong"), cancel: t("cancel"),
                        onPick: function (code) { AK.api("set?k=lang&v=" + code, took); goBack(); },
                        onCancel: goBack });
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
            goBack();
        }, { title: t("quickTitle"), hint: t("quickSub"), save: t("save"), cancel: t("cancel"), onCancel: goBack });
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
        if (confirmAsk(s)) { return "login"; }
        if (s.job_running || s.state === "Starting" || s.state === "NoState" || s.state === "Stopping") { return "wait"; }
        if (s.state === "NeedsLogin" || s.state === "NeedsMachineAuth") { return "login"; }
        return "off";
    }

    // ---------------------------------------------------------- old kernel

    // kernelUsable(s): Tailscale may start: Linux 3.2 or newer, or 3.0/3.1
    // after the user allowed it (old_kernel=allow).
    function kernelUsable(s) {
        return s.kernel_usable !== undefined ? !!s.kernel_usable : !!s.kernel_ok;
    }

    // The confirm button is not where the first tap was (like sign out).
    function openOldKernelDialog() {
        if (!status) { return; }
        var v = status.kernel_short || "3.0";
        AK.dialog('<div class="dtitle">' + esc(t("oldKernelTitle", v)) + "</div>" +
            '<div class="dhint">' + esc(t("oldKernelText1", v)) + "</div>" +
            '<div class="dhint">' + esc(t("oldKernelText2")) + "</div>" +
            AK.buttonPair(AK.button("cancel", esc(t("cancel")), "ok", "oldk-cancel"),
                          AK.button("allow", esc(t("oldKernelConfirm")), "danger", "oldk-ok")),
            function (a) {
                closeOverlay();
                if (a === "allow") { AK.api("set?k=old_kernel&v=allow", took); }
            });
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
                    if (wasRunning) { run("restart"); }
                });
            });
    }

    // ---------------------------------------------------------- Taildrop folder

    // The text rules of valid_taildrop_text in lib.sh (the server also
    // checks that the folder stays in /mnt/us on disk): below /mnt/us, any
    // letters with spaces and umlauts, but no control characters, none of
    // \ : * ? " < > |, no part that starts with "." or a space or ends with
    // "." or a space, no "//", at most 512 bytes. One "/" at the end is
    // removed before.
    function validTaildropDir(v) {
        var parts, i;
        if (v.indexOf("/mnt/us/") !== 0 || /[\x00-\x1f\x7f\\:*?"<>|]/.test(v) || v.indexOf("//") >= 0) { return false; }
        if (unescape(encodeURIComponent(v)).length > 512) { return false; }
        parts = v.substring(8).split("/");
        for (i = 0; i < parts.length; i++) {
            if (parts[i] === "" || /^[. ]/.test(parts[i]) || /[. ]$/.test(parts[i])) { return false; }
        }
        return true;
    }

    // The next step is black: first "Choose a folder …", after a folder
    // was chosen in the picker (picked) "Save".
    function openTaildropDirDialog(value, picked) {
        if (!status) { return; }
        tddirValue = value !== undefined ? value : status.taildrop_dir;
        AK.dialog('<div class="dtitle">' + esc(t("tddirTitle")) + "</div>" +
            '<div class="dhint">' + esc(t("tddirHelp")) + "</div>" +
            '<input type="text" id="tddirin" class="textin" maxlength="512" value="' + esc(tddirValue) + '">' +
            '<div class="dline" id="tddirerr"></div>' +
            AK.button("pick", folderIcon() + esc(t("tddirPick")), picked ? "mid" : "next", "tddir-pick") +
            AK.buttonPair(AK.button("cancel", esc(t("cancel")), "cancel", "tddir-cancel"),
                          AK.button("save", esc(t("save")), picked ? "ok" : "mid", "tddir-save")),
            function (a) {
                var v = $("tddirin").value.replace(/^\s+|\s+$/g, "").replace(/\/+$/, "");
                if (a === "cancel") { closeOverlay(); return; }
                if (a === "pick") {
                    // The kit's picker, with New folder and Rename. Choose and
                    // Cancel come back to this dialog.
                    tddirValue = v;
                    var again = function () { openTaildropDirDialog(tddirValue); };
                    AK.folderPicker(validTaildropDir(v) ? v : "/mnt/us",
                                    function (path) { tddirValue = path; openTaildropDirDialog(path, true); },
                                    { title: t("tddirTitle"), edit: true, onCancel: again });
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
        ob = { step: 0, probe: null, catalogs: null, url: "", vers: null, pick: "", installing: null, checking: null, vfail: false, progNeed: false };
        obHtml = "";
        drawOnboarding();
    }

    // Every button of the assistant has its text centred (mid; ok and
    // cancel are centred by the kit).
    function obButton(a, label, cls) {
        return AK.button(a, label, "mid" + (cls ? " " + cls : ""), "ob-" + a.replace(/[^a-z0-9-]/g, "-"));
    }

    // obCheck(ok, text, opt): a check line; opt marks an optional item
    // (a dashed box when it is missing: not an error).
    function obCheck(ok, text, opt) {
        return '<div class="obcheck"><span class="box' + (ok ? " on" : "") + (opt && !ok ? " opt" : "") + '"></span>' + esc(text) + "</div>";
    }

    // obRunning(s): the job that runs, with the moving dots.
    function obRunning(s) {
        return s.job_running && s.job ? '<div class="dline">' + AK.iconImg("wait") + dotsLine(t("job." + s.job)) + "</div>" : "";
    }

    // tunUsed(s): Tailscale reaches the tailnet through TUN on this Kindle:
    // it runs in TUN mode, or (not running) the chosen mode takes TUN and
    // the last attempt found TUN. Then every program reaches the tailnet,
    // and the proxy in KOReader is not needed.
    var TUN_OK = { builtin: 1, system_module: 1, ok: 1, compatible: 1, custom: 1 };
    function tunUsed(s) {
        if (s.running && (s.mode === "tun" || s.mode === "userspace")) { return s.mode === "tun"; }
        return s.mode_setting !== "userspace" && !!TUN_OK[s.tun_reason];
    }

    function drawOnboarding() {
        if (!ob || !status) { return; }
        if ($("oburl")) { ob.url = $("oburl").value; }
        var s = view(status), key = OB_STEPS[ob.step], html, done = false, acts = "", skip = false;
        var koTun = key === "koreader" && s.koreader !== "missing" && tunUsed(s);
        html = '<div class="dprog">' + esc(t("obStep", ob.step + 1, OB_STEPS.length)) + "</div>";
        html += '<div class="dtitle">' + esc(t(koTun ? "ob.koreaderOpt" : "ob." + key)) + "</div>";
        // With TUN the KOReader step says why the proxy is optional instead
        // of how it works.
        // The programs step names the download (size, Wi-Fi) only while the
        // programs are missing or being downloaded.
        var hint = "ob." + key + ".text", pr = null;
        if (key === "programs") {
            pr = obPrograms(s);
            if (pr.state === "ok" && !pr.busy) { hint = "ob.programs.textOk"; }
        }
        if (!koTun) { html += '<div class="dhint">' + esc(t(hint)) + "</div>"; }

        if (key === "lang") {
            html += '<div class="dline">' + AK.flagImg(s.lang) + esc(AK.langName(s.lang)) + "</div>";
            acts += obButton("pick-lang", esc(t("langTitle")));
            done = true;
        } else if (key === "check") {
            html += obCheck(kernelUsable(s), t("ob.kernel"));
            html += obCheck(s.binaries, t("ob.binaries"));
            html += obCheck(s.koreader !== "missing", t(s.koreader !== "missing" ? "ob.hasKoreader" : "ob.noKoreader"), true);
            done = kernelUsable(s);
        } else if (key === "programs") {
            html += pr.html;
            acts += pr.acts;
            done = pr.done;
        } else if (key === "login") {
            html += '<div class="dline">' + AK.iconImg(stateIcon(s)) + "<b>" +
                (s.job_running && s.job ? dotsLine(t("job." + s.job)) : passing(s) ? dotsLine(t(s.state)) : esc(t(confirmAsk(s) ? "Confirm" : (s.state || "unknown")))) + "</b></div>";
            html += '<div class="dline">' + esc(t("hostname")) + ": <b>" + esc(s.hostname) + "</b></div>";
            acts += obButton("pick-host", esc(t("hostnameChange")) + pencil());
            if (qrWanted(s)) {
                html += '<div class="qr" id="obqr"></div>';
            } else if (s.job_running && s.job === "start" && s.state === "NeedsLogin") {
                html += '<div class="dline">' + dotsLine(t("qrMaking")) + "</div>";
            }
            html += loginParts(s, "ob-");
            if (s.state !== "Running" && !s.job_running && !passing(s) && !confirmAsk(s) && !linkUsed(s) && !shortActive(s)) {
                acts += obButton("run:start", esc(t("connect")), "ok");
            }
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
                // TUN: KOReader reaches the tailnet without the proxy; the
                // step says so and recommends Skip (the black button).
                if (koTun) { html += '<div class="note">' + esc(t("ob.koreaderTun")) + "</div>"; }
                html += obCheck(s.koreader === "on", t("koreader"));
                if (s.koreader_running) { html += '<div class="dline">' + esc(t("koreaderRunning")) + "</div>"; }
                html += obRunning(s);
                if (s.koreader !== "on" && !s.job_running) { acts += obButton("run:koreader-proxy-on", esc(t("ob.koreaderSet")), koTun ? "" : "ok"); }
                done = s.koreader === "on";
                skip = koTun && !done;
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
            if (ob.probe && ob.probe.code === "…") {
                html += '<div class="dline">' + dotsLine(t("ob.testing")) + "</div>";
            } else if (ob.probe) {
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
            // On or off, both ways: a second run of the assistant can switch
            // it off again. On asks once more (it writes to the system area).
            html += obCheck(s.autostart, t(s.autostart ? "ob.autostartIsOn" : "ob.autostartIsOff"));
            html += '<div class="dinfo">' + esc(t("ob.autostartHow")) + "</div>";
            html += obRunning(s);
            if (!s.job_running && !s.autostart) {
                var armed = confirmAutostart > new Date().getTime();
                if (armed) { html += '<div class="dline"><b>' + esc(t("autostartConfirm")) + "</b></div>"; }
                acts += obButton("ob-autostart", esc(armed ? t("on") : t("ob.autostartOn")), armed ? "ok" : "");
            } else if (!s.job_running) {
                acts += obButton("ob-autostart-off", esc(t("ob.autostartOff")));
            }
            done = true;
        }
        html += acts;
        html += AK.buttonPair(obButton("back", esc(ob.step ? t("back") : t("close")), "cancel"),
            pr ? obButton("next", esc(pr.next), pr.cls) :
            obButton("next", esc(ob.step === OB_STEPS.length - 1 ? t("finish") : (done ? t("next") : t("skip"))),
                     done || skip ? "ok" : ""));
        if (html === obHtml && AK.dialogOpen()) { return; }
        obHtml = html;
        AK.dialog(html, obAction);
        if ($("obqr")) { qrInto($("obqr"), s.login_url, 380); }
    }

    // ---------------------------------------------------------- step 3: versions
    //
    // The version picker of step 3 uses the answer of "versions" (the same
    // as the dialog Versions: the newest version of pkgs.tailscale.com, the
    // kept versions, recent releases) and its field "programs": ok, missing
    // or broken (the SHA-256 recorded at the install, lib.sh
    // programs_state). The newest version is chosen first. Next does
    // nothing more when the chosen version is installed and intact; else it
    // runs "rollback?v=VERSION" (download and check, or a kept version
    // without a download; damaged programs are downloaded again) and goes on
    // when the programs are that version and intact. Without Wi-Fi only the
    // installed version can be chosen.

    function obVersionList(v) {
        var list = [], seen = {}, i;
        function add(x) { if (x && !seen[x] && list.length < 5) { seen[x] = true; list.push(x); } }
        add(v.latest);
        add(v.current);
        for (i = 0; i < (v.kept || []).length; i++) { add(v.kept[i]); }
        for (i = 0; i < (v.remote || []).length; i++) { add(v.remote[i]); }
        return list;
    }

    function obKept(v, x) {
        var i;
        for (i = 0; i < (v.kept || []).length; i++) { if (v.kept[i] === x) { return true; } }
        return false;
    }

    // obVersions() asks "versions" once per visit of the step. After a
    // change of version (ob.checking) its answer says whether it worked.
    function obVersions() {
        ob.vers = "loading";
        AK.api("versions", function (d) {
            if (!ob) { return; }
            ob.vers = d && d.ok ? d : { ok: false, current: (status && status.ts_version) || "", latest: "", kept: [], remote: [],
                                        programs: status && status.binaries ? "ok" : "missing" };
            if (ob.checking) {
                if (ob.vers.current === ob.checking && ob.vers.programs === "ok") {
                    ob.checking = null;
                    if (OB_STEPS[ob.step] === "programs") { ob.step++; ob.vers = null; }
                } else {
                    ob.checking = null;
                    ob.vfail = true;
                }
            }
            obHtml = "";
            drawOnboarding();
        });
    }

    // obPrograms(s): the parts of step 3 (html, acts, the label and class
    // of the next button, done, state, busy).
    function obPrograms(s) {
        var v = ob.vers, r = { html: "", acts: "", next: t("next"), cls: "ok", done: false, state: "", busy: false }, list, i, x, sub, cur, kept;
        r.busy = !!(s.job_running && (s.job === "update" || s.job === "rollback"));
        if (ob.installing && !r.busy) { ob.checking = ob.installing; ob.installing = null; v = null; }
        if (v === null && !r.busy) { obVersions(); v = ob.vers; }
        r.state = v && v.programs ? v.programs : (s.binaries ? "ok" : "missing");
        cur = (v && v.current) || s.ts_version || "";
        r.html += '<div class="dline">' + (cur ? esc(t("installedVersion")) + ": <b>" + esc(cur) + "</b>" +
            (r.state === "broken" ? " (" + esc(t("ob.damaged")) + ")" : "") : esc(t("missing"))) + "</div>";
        ob.progNeed = false;
        if (r.busy) {
            r.html += '<div class="dline">' + AK.iconImg("wait") + jobHtml(s).replace(/\n/g, "<br>") + "</div>";
            r.cls = "ok inactive";
            return r;
        }
        if (ob.vfail) { r.html += '<div class="note"><b>' + esc(t("ob.versionFailed")) + "</b> " + esc(s.job_output || "") + "</div>"; }
        if (v === "loading" || v === null || ob.checking) {
            r.html += '<div class="dline">' + dotsLine(t("loading")) + "</div>";
            r.done = r.state === "ok";
            if (!r.done) { r.next = t("skip"); r.cls = ""; }
            return r;
        }
        if (r.state === "broken") { r.html += '<div class="note">' + esc(t("ob.programs.broken")) + "</div>"; }
        r.html += '<div class="dinfo">' + esc(v.latest ? t("ob.offered", v.latest) : t("ob.noList")) + "</div>";
        list = obVersionList(v);
        if (!ob.pick || list.indexOf(ob.pick) < 0) { ob.pick = v.latest || cur; }
        for (i = 0; i < list.length; i++) {
            x = list[i];
            sub = [];
            if (x === cur) { sub.push(t(r.state === "broken" ? "ob.verDamaged" : "ob.verInstalled")); }
            if (x === v.latest) { sub.push(t("ob.verNewest")); }
            if (x !== cur) { sub.push(obKept(v, x) ? t("kept") : t("download")); }
            r.acts += obButton("ver:" + x, '<span class="lname">' + esc(t("rollbackTo", x)) + '</span><span class="lsub">' +
                esc(sub.join(" · ")) + "</span>", "two" + (x === ob.pick ? " sel" : ""));
        }
        if (ob.pick && ob.pick === cur && r.state === "ok") {
            r.done = true;
            return r;
        }
        kept = !!ob.pick && obKept(v, ob.pick);
        if (!ob.pick || (!kept && !v.latest && !(v.remote || []).length)) {
            // nothing to download from: no Wi-Fi
            r.html += '<div class="dinfo"><b>' + esc(t("ob.needWifi")) + "</b></div>";
            r.next = t("skip");
            r.cls = "";
            return r;
        }
        ob.progNeed = true;
        r.html += '<div class="dinfo">' + esc(t(kept ? "ob.willSwitch" : "ob.willLoad", ob.pick)) + "</div>";
        r.acts += obButton("skip", esc(t("skip")), "cancel");
        r.next = t(kept ? "ob.switchNext" : "ob.loadNext");
        return r;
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
            ob.step--; ob.probe = null; ob.vers = null; ob.vfail = false; drawOnboarding(); return;
        }
        if (a === "next" && OB_STEPS[ob.step] === "programs" && ob.progNeed) {
            if (view(status).job_running) { return; }
            ob.installing = ob.pick;
            ob.vfail = false;
            run("rollback?v=" + ob.pick);
            return;
        }
        if (a === "next" || a === "skip") {
            if (ob.step === OB_STEPS.length - 1) { obFinish(); return; }
            ob.step++; ob.probe = null; ob.vers = null; ob.vfail = false; drawOnboarding(); return;
        }
        if (a.indexOf("ver:") === 0) { ob.pick = a.substring(4); ob.vfail = false; obHtml = ""; drawOnboarding(); return; }
        if (a === "pick-lang") { obSub(openLangDialog); return; }
        if (a === "pick-host") { obSub(openHostDialog); return; }
        if (a === "pick-mode") { obSub(openModeDialog); return; }
        if (a === "pick-quick") { obSub(openQuickDialog); return; }
        if (a === "ob-autostart") { pickAutostart("on"); drawOnboarding(); return; }
        if (a === "ob-autostart-off") { pickAutostart("off"); return; }
        if (/^(sl|cf)-/.test(a)) { loginAction(a); return; }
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

    // An action shows as running from the tap on (localJob), not only when
    // a status says so: on a Kindle a status takes seconds, and a short job
    // such as Sign out could end before any status showed it (finger test
    // of 0.12.0: "Melde vom Tailnet ab" stood still). localJob ends with the
    // first status asked for after the server started the job (pollSeq), or
    // when the server refused it.
    var localJob = null, pollSeq = 0, wasBusy = false;

    // view(s): the status as the page shows it: with the action of
    // localJob as the running job until a status reports on it.
    function view(s) {
        if (!s || !localJob || s.job_running) { return s; }
        var c = {}, k;
        for (k in s) { if (s.hasOwnProperty(k)) { c[k] = s[k]; } }
        c.job_running = true;
        c.job = localJob.name;
        c.job_output = "";
        return c;
    }

    function run(action) {
        var name = action.split("?")[0], mine = { name: name, after: -1 };
        localJob = mine;
        lastJson = "";
        obHtml = "";
        render();
        AK.api(action, function (data, code) {
            if (localJob === mine) {
                if (code === 202 || (data && data.ok)) { mine.after = pollSeq; } else { localJob = null; lastJson = ""; obHtml = ""; render(); }
            }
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
        var seq = ++pollSeq;
        AK.api("status", function (data) {
            if (localJob && localJob.after >= 0 && seq > localJob.after && data && data.ok) { localJob = null; lastJson = ""; obHtml = ""; }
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
            var busy = localJob || data && (data.job_running || data.state === "Starting" || data.state === "NoState" ||
                                data.state === "Stopping" || (data.login_url && data.state !== "Running") ||
                                shortActive(data) || data.confirm === "pending" ||
                                (data.update && (data.update.state === "running" || data.update.checking)));
            // One quick look more after something ran: the status that saw
            // the end of a job can still hold the state of tailscaled from
            // before (Sign out: "Off" with Disconnect for 10 s).
            schedule(busy || wasBusy ? 2500 : 10000);
            wasBusy = !!busy;
        });
    }

    function schedule(ms) { AK.schedule("poll", poll, ms); }

    AK.init({ appId: APP_ID, name: t("title"), icon: "icons/app.png", lostAfter: 10000,
              onLost: function () { status = null; lastJson = "lost"; render(); },
              onShow: function () { chrome(); schedule(0); } });

    AK.bindPress("main", function () {
        if (!status || view(status).job_running) { return; }
        run(isConnectedOrTrying(status) ? "stop" : "start");
    });
    AK.bindPress("b-taildrop", function () {
        if (status && view(status).job_running && view(status).job === "taildrop") { AK.api("cancel", took); return; }
        run("taildrop");
    });
    AK.bindPress("b-tddir", function () { openTaildropDirDialog(); });
    AK.bindPress("b-host", openHostDialog);
    AK.bindPress("b-logout", openLogoutDialog);
    // closeNote(id, value, query): × hides a note at once and then stores
    // that (the answer, with the status, takes seconds on a Kindle). If
    // storing fails, the note comes back. hidden[id] holds value until
    // "Show hints again".
    function closeNote(id, value, query) {
        hidden[id] = value;
        show(id, false);
        AK.api(query, function (d) {
            if (!d || !d.ok) { delete hidden[id]; render(); return; }
            took(d);
        });
    }
    // Closing the note hides it until the expiry date changes.
    AK.bindPress("b-expiry-close", function () {
        if (!status || !status.key_expiry) { return; }
        closeNote("expiry", status.key_expiry, "set?k=expiry_note&v=" + status.key_expiry.substring(0, 10));
    });
    // The Taildrop note: keep documents/ (close), or choose a folder: the
    // same dialog as "Change" at "Target folder", with the folder of new
    // installs filled in. Saving a folder answers the note.
    AK.bindPress("b-tdnote-close", function () { closeNote("tdnote", true, "set?k=taildrop_note&v=done"); });
    AK.bindPress("b-tdnote-use", function () {
        openTaildropDirDialog(status && status.taildrop_dir !== TAILDROP_OLD_DIR ? undefined : TAILDROP_NEW_DIR);
    });
    AK.bindPress("b-tun-fetch", function () { run("kmod-fetch"); });
    AK.bindPress("b-tun-report", function () { run("report"); });
    AK.bindPress("b-tun-settings", openSettings);
    AK.bindPress("b-settings", openSettings);
    AK.bindPress("b-reload", function () { AK.reload(); });
    AK.bindPress("b-oknote", openOldKernelDialog);
    AK.bindPress("b-update", openVersionsDialog);
    AK.bindPress("b-appupd", openAppUpdates);
    AK.bindPress("b-ob", startOnboarding);
    AK.bindPress("b-info", openInfoDialog);

    chrome();
    poll();
}());
