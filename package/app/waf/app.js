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
    var obOffered = false;

    // Until the first status arrives, the app shows a loading screen. Only
    // when the server has not answered for LOST_AFTER ms does it say that it
    // has no connection. After a first status, a failed request says so at once.
    var LOST_AFTER = 10000;
    var LOADING_POLL = 2000;    // ms between requests while loading
    var DOT_MS = 600;           // ms per step of the loading dots
    var startedAt = new Date().getTime();
    var everOk = false;         // a status has arrived since the page loaded
    var loadTimer = null, loadStep = 1;

    // Texts come from the language files in package/i18n (see i18n.js).
    var I18N = window.KTS_I18N || { en: {} };

    function $(id) { return document.getElementById(id); }

    // ------------------------------------------------------------ touch
    //
    // The Kindle touch driver sends a finger on the page as a mouse: button
    // down, moves, button up. WebKit 534 does not scroll for that. When the
    // driver sees a swipe, it also sends one tick of the mouse wheel, and
    // WebKit scrolls 40 px for a tick, however far the finger moves. So the
    // app scrolls itself: the page follows the finger, and the wheel tick
    // is not used.
    var TAP_SLOP = 30;      // px. A press that moves further is no tap.
    var PRESS_MS = 120;     // a pressed button stays black at least this long
    var SCROLL_MS = 100;    // the page moves at most this often while the finger moves
    var touch = null;       // the finger on the screen, from mousedown to mouseup

    function isField(n) { return !!(n && n.tagName && /^(INPUT|TEXTAREA|SELECT)$/.test(n.tagName)); }

    function scrollPage(y) {
        // A dialog covers the page. The page below it stays where it is.
        if (!/(^| )hidden( |$)/.test($("overlay").className)) { return; }
        y = Math.max(0, Math.round(y));
        if (y !== window.pageYOffset) { window.scrollTo(0, y); }
    }

    // follow moves the page to y, but not for every move of the finger: the
    // touch screen sends about 50 moves a second, and each scroll draws the
    // page again. The single CPU core cannot draw that fast, and the page
    // would fall behind the finger.
    function follow(t, y) {
        var now = new Date().getTime();
        t.want = y;
        if (now - t.drawn >= SCROLL_MS) {
            t.drawn = now;
            scrollPage(y);
        } else if (!t.timer) {
            t.timer = setTimeout(function () {
                t.timer = null;
                if (touch === t) { t.drawn = new Date().getTime(); scrollPage(t.want); }
            }, SCROLL_MS);
        }
    }

    function unpress(t) {
        if (t.el) { t.el.className = t.el.className.replace(/ pressed/g, ""); }
        t.el = null;
    }

    // Kindle WebKit 534 crashes (SIGSEGV) when a tapped <button> gets focus and
    // the page then changes or disables it. So the app prevents the default
    // action of mousedown (no focus, no click) and runs the action a moment
    // after mouseup, after the event has ended. It never uses "disabled".
    // A finger that moves scrolls the page and presses nothing.
    function bindPress(el, fn) {
        el.addEventListener("mousedown", function (ev) {
            if (ev.preventDefault) { ev.preventDefault(); }
            if (!touch || /(^| )inactive( |$)/.test(el.className)) { return; }
            el.className += " pressed";
            touch.el = el;
            touch.fn = fn;
        }, false);
    }

    function bindTouch() {
        // Capture phase: this runs before the mousedown handler of a button.
        document.addEventListener("mousedown", function (ev) {
            if (touch) { unpress(touch); }
            touch = null;
            // Text fields keep the mouse: caret, selection, keyboard.
            if (isField(ev.target)) { return; }
            touch = { x: ev.screenX, y: ev.screenY, top: window.pageYOffset, time: new Date().getTime(),
                      moved: false, swipe: 0, after: 0, el: null, fn: null, want: 0, drawn: 0, timer: null };
        }, true);

        document.addEventListener("mousemove", function (ev) {
            var t = touch;
            if (!t) { return; }
            if (!ev.which) { touch = null; unpress(t); return; }    // the release got lost
            if (t.swipe) { t.after++; }
            if (!t.moved) {
                if (Math.abs(ev.screenY - t.y) < TAP_SLOP && Math.abs(ev.screenX - t.x) < TAP_SLOP) { return; }
                t.moved = true;
                unpress(t);
            }
            follow(t, t.top + t.y - ev.screenY);
        }, false);

        document.addEventListener("mouseup", function (ev) {
            var t = touch;
            touch = null;
            if (!t) { return; }
            if (t.swipe && !t.after) {
                // A swipe, but the driver sent no moves after it: one step.
                scrollPage(t.top + t.swipe * Math.round(window.innerHeight * 0.75));
            } else if (t.moved) {
                scrollPage(t.top + t.y - ev.screenY);
            } else if (t.fn && !t.swipe) {
                setTimeout(function () {
                    var fn = t.fn;
                    unpress(t);
                    fn();
                }, Math.max(0, PRESS_MS - (new Date().getTime() - t.time)));
                return;
            }
            unpress(t);
        }, false);

        // One wheel tick is one swipe of the finger: up or down, no distance.
        window.addEventListener("mousewheel", function (ev) {
            if (!touch || !ev.wheelDeltaY) { return; }               // no finger, or a swipe to the side
            if (ev.preventDefault) { ev.preventDefault(); }          // not the 40 px of WebKit
            touch.swipe = ev.wheelDeltaY > 0 ? -1 : 1;
            touch.after = 0;
        }, false);
    }

    function setActive(el, active) {
        var has = /(^| )inactive( |$)/.test(el.className);
        if (active && has) { el.className = el.className.replace(/ ?inactive/g, ""); }
        if (!active && !has) { el.className += " inactive"; }
    }
    // Before the first status arrives, the language comes from the session.
    function lang() {
        if (status && I18N[status.lang]) { return status.lang; }
        if (session && I18N[session.lang]) { return session.lang; }
        return "en";
    }
    function t(key) {
        var c = I18N[lang()] || {}, e = I18N.en || {};
        return c["app." + key] || e["app." + key] || key;
    }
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

    // ---------------------------------------------------------- loading
    //
    // viewState says what the page shows: "status" when a status is there,
    // "loading" before the first status for LOST_AFTER ms, else "lost".
    function viewState(hadStatus, hasStatus, since, now) {
        if (hasStatus) { return "status"; }
        if (!hadStatus && now - since < LOST_AFTER) { return "loading"; }
        return "lost";
    }

    // E-ink: no smooth animation. Each step changes one class, and the dots
    // appear one after another: 1, 2, 3, 1, ...
    function tickLoading() {
        loadStep = loadStep % 3 + 1;
        $("ldots").className = "ldots ld" + loadStep;
        if (viewState(everOk, !!status, startedAt, new Date().getTime()) === "lost") { render(); }
    }

    function stopLoading() {
        if (loadTimer) { clearInterval(loadTimer); loadTimer = null; }
        show("loading", false);
    }

    function render() {
        var s = status;
        chrome();
        if (!s) {
            if (viewState(everOk, false, startedAt, new Date().getTime()) === "loading") { return; }
            stopLoading();
            setText("state-text", t("lost"));
            setIcon($("dot"), "off");
            show("login-card", false);
            return;
        }
        everOk = true;
        var stateKey = s.state || "unknown";
        setText("state-text", t(stateKey));
        setIcon($("dot"), stateIcon(s));

        var lines = [];
        if (!s.kernel_ok) { lines.push(t("oldKernel")); }
        else if (!s.binaries) { lines.push(t("noBinaries")); }
        if (s.ip) { lines.push(t("address") + ": " + s.ip); }
        lines.push(t("device") + ": " + s.hostname);
        if (s.running) { lines.push(t("mode") + ": " + s.mode + " · " + t("proxy") + ": " + s.proxy); }
        if (s.state === "Running") {
            if (s.key_expiry) { lines.push(t("expiresOn").replace("{1}", s.key_expiry.substring(0, 10))); }
            else { lines.push(t(s.tagged ? "expiresNeverTag" : "expiresNever")); }
        }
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

        var main = $("main");
        if (s.job_running) {
            setText("main", t("working"));
            setActive(main, false);
        } else {
            setText("main", isConnectedOrTrying(s) ? t("disconnect") : t("connect"));
            setActive(main, s.kernel_ok && s.binaries);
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
        setActive($("b-taildrop"), waiting || (!s.job_running && s.state === "Running" && !s.tagged));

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
        setActive($("b-logout"), !s.job_running && s.state !== "NeedsLogin" && s.binaries);

        setText("l-host", t("hostname"));
        setText("s-host", t("hostnameSub"));
        setText("b-host", s.hostname);
        setActive($("b-host"), !s.job_running);

        setText("l-update", t("update"));
        setText("s-update", (s.ts_version || t("missing")) +
            (s.auto_update === "weekly" ? " · " + t("autoUpdateOn") : " · " + t("autoUpdateOff")));
        setText("b-update", t("versions"));
        setActive($("b-update"), !s.job_running && s.kernel_ok);

        setText("l-ko", t("koreader"));
        var koSub = t("koreaderSub");
        if (s.koreader === "missing") { koSub = t("koreaderMissing"); }
        else if (s.koreader_running) { koSub = t("koreaderRunning"); }
        else if (s.koreader === "other") { koSub = t("koreaderOther"); }
        setText("s-ko", koSub);
        if (s.koreader === "missing") {
            if ($("c-ko").innerHTML !== "") { $("c-ko").innerHTML = ""; }
        } else {
            segmented("c-ko", s.koreader === "on" ? "on" : "off", [["off", t("off")], ["on", t("on")]], function (v) {
                if (!status || status.job_running) { return; }
                if (v === "on" && status.koreader !== "on") { run("koreader-proxy-on"); }
                if (v === "off" && status.koreader === "on") { run("koreader-proxy-off"); }
            });
        }

        setText("l-autostart", t("autostart"));
        setText("s-autostart", (confirmAutostart > new Date().getTime()) ? t("autostartConfirm") : t("autostartSub"));
        segmented("c-autostart", s.autostart ? "on" : "off", [["off", t("off")], ["on", t("on")]], pickAutostart);

        setText("l-quick", t("quick"));
        setText("s-quick", t("quickSub"));
        renderQuickButton();

        setText("l-mode", t("netMode"));
        setText("s-mode", modeNowText(s));
        renderModeButton();

        setText("l-ssh", t("ssh"));
        setText("s-ssh", t("sshSub"));
        segmented("c-ssh", s.ssh ? "on" : "off", [["off", t("off")], ["on", t("on")]], function (v) {
            api("set?k=ssh&v=" + v, function (data, code) {
                took(data, code);
                if (data && data.ok && status && status.running) { run("start"); }
            });
        });

        setText("l-lang", t("lang"));
        renderLangButton();

        setText("b-ob", t("ob.start"));
        setText("b-info", t("info"));
        setText("foot-text", "kindle-tailscale " + s.package);
        if (ob && !ob.returnTo) { drawOnboarding(); }
        if (!ob && !obOffered && s.onboarding !== "done") { obOffered = true; startOnboarding(); }
        // The first complete status is on the page: the loading screen goes.
        stopLoading();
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
        return t("modeNow").replace("{1}", t(s.mode === "tun" ? "modeNowTun" : "modeNowUser"));
    }

    function renderModeButton() {
        var label = t("modeShort." + modeSetting());
        var cell = $("c-mode");
        if (cell.getAttribute("data-v") !== label) {
            cell.setAttribute("data-v", label);
            cell.innerHTML = '<button type="button" id="b-mode" class="small">' + label + "</button>";
            bindPress($("b-mode"), openModeDialog);
        }
    }

    function openModeDialog() {
        if (!status) { return; }
        var cur = modeSetting(), html, i;
        html = '<div class="dialog"><div class="dtitle">' + t("netMode") + "</div>" +
            '<div class="dhint">' + t("modeHelp") + "</div>" +
            '<div class="dline"><b>' + esc(modeNowText(status)) + "</b></div>";
        for (i = 0; i < MODES.length; i++) {
            html += '<button type="button" class="lrow two' + (MODES[i] === cur ? " sel" : "") + '" data-v="' + MODES[i] + '">' +
                '<span class="lname">' + t("mode." + MODES[i]) + '</span><span class="lsub">' + t("mode." + MODES[i] + ".sub") + "</span></button>";
        }
        html += '<button type="button" class="lrow cancel" data-v="">' + t("cancel") + "</button></div>";
        var ov = $("overlay");
        ov.setAttribute("data-v", "");
        ov.innerHTML = html;
        show("overlay", true);
        var rows = ov.getElementsByTagName("button");
        for (i = 0; i < rows.length; i++) {
            bindPress(rows[i], (function (v) {
                return function () {
                    if (!v || v === modeSetting()) { closeOverlay(); return; }
                    // Like the device name: a new mode takes effect when
                    // Tailscale connects again.
                    var wasRunning = status && status.running && !status.job_running;
                    api("set?k=mode&v=" + v, function (d) {
                        closeOverlay();
                        took(d);
                        if (d && d.ok && wasRunning) { run("start"); }
                    });
                };
            }(rows[i].getAttribute("data-v"))));
        }
    }

    // ---------------------------------------------------------- info

    function openInfoDialog() {
        var ov = $("overlay"), keys = ["infoTailscale", "infoTun", "infoQr", "infoKual"], i;
        var html = '<div class="dialog"><div class="dtitle">' + t("infoTitle") + "</div>" +
            '<div class="dline"><b>kindle-tailscale ' + esc(status ? status.package : "") + "</b></div>" +
            '<div class="dinfo">' + t("infoUnofficial") + "</div>" +
            '<div class="dinfo">' + t("infoTrademarks") + "</div>" +
            '<div class="dinfo">' + t("infoLicense") + "</div>" +
            '<div class="dsub">' + t("infoThird") + "</div>";
        for (i = 0; i < keys.length; i++) { html += '<div class="dinfo">' + t(keys[i]) + "</div>"; }
        html += '<div class="dinfo">' + t("infoFiles") + "</div>" +
            '<button type="button" class="lrow cancel" data-a="close">' + t("close") + "</button></div>";
        ov.setAttribute("data-v", "");
        ov.innerHTML = html;
        show("overlay", true);
        bindPress(ov.getElementsByTagName("button")[0], closeOverlay);
    }

    // ---------------------------------------------------------- language

    function flagImg(code) {
        var f = (I18N[code] && I18N[code]._flag) || "none";
        return '<img class="flag" src="flags/' + f + '.svg" alt="">';
    }

    function langName(code) { return (I18N[code] && I18N[code]._name) || code; }

    function renderLangButton() {
        var s = status, html;
        if (s.lang_setting === "auto") {
            html = flagImg(s.lang) + '<span class="lname">' + langName(s.lang) + "</span>" +
                '<span class="lauto">' + t("langAuto") + "</span>";
        } else {
            html = flagImg(s.lang) + '<span class="lname">' + langName(s.lang) + "</span>";
        }
        var cell = $("c-lang");
        if (cell.getAttribute("data-v") !== html) {
            cell.setAttribute("data-v", html);
            cell.innerHTML = '<button type="button" id="b-lang" class="small lang">' + html + "</button>";
            bindPress($("b-lang"), openLangDialog);
        }
    }

    // ---------------------------------------------------------- quick actions

    var QUICK = ["start", "stop", "status", "taildrop", "update", "autostart-on", "autostart-off"];

    function quickList() {
        var v = status && status.quick_actions ? status.quick_actions : "";
        return v ? v.split(",") : [];
    }

    function quickLabel() {
        var n = quickList().length;
        return n === 0 ? t("off") : (n === QUICK.length ? t("quickAll") : t("quickSome").replace("{1}", n));
    }

    function renderQuickButton() {
        var label = quickLabel();
        var cell = $("c-quick");
        if (cell.getAttribute("data-v") !== label) {
            cell.setAttribute("data-v", label);
            cell.innerHTML = '<button type="button" id="b-quick" class="small">' + label + "</button>";
            bindPress($("b-quick"), openQuickDialog);
        }
    }

    function openQuickDialog() {
        var chosen = {}, list = quickList(), i;
        for (i = 0; i < list.length; i++) { chosen[list[i]] = true; }
        var ov = $("overlay");

        function draw() {
            var html = '<div class="dialog"><div class="dtitle">' + t("quickTitle") + "</div>" +
                '<div class="dhint">' + t("quickSub") + "</div>";
            for (var j = 0; j < QUICK.length; j++) {
                html += '<button type="button" class="lrow check' + (chosen[QUICK[j]] ? " sel" : "") +
                    '" data-v="' + QUICK[j] + '"><span class="box' + (chosen[QUICK[j]] ? " on" : "") + '"></span><span class="lname">' + t("qa." + QUICK[j]) + "</span></button>";
            }
            html += '<table class="dbuttons"><tr><td><button type="button" class="lrow cancel" data-v="#cancel">' +
                t("cancel") + '</button></td><td><button type="button" class="lrow ok" data-v="#ok">' +
                t("save") + "</button></td></tr></table></div>";
            ov.innerHTML = html;
            var rows = ov.getElementsByTagName("button");
            for (var k = 0; k < rows.length; k++) {
                bindPress(rows[k], (function (v) {
                    return function () {
                        if (v === "#cancel") { closeOverlay(); return; }
                        if (v === "#ok") {
                            var pick = [];
                            for (var q = 0; q < QUICK.length; q++) { if (chosen[QUICK[q]]) { pick.push(QUICK[q]); } }
                            closeOverlay();
                            note = t("quickNote");
                            noteUntil = new Date().getTime() + 120000;
                            api("quick?v=" + (pick.length ? pick.join(",") : "off"), took);
                            return;
                        }
                        chosen[v] = !chosen[v];
                        draw();
                    };
                }(rows[k].getAttribute("data-v"))));
            }
        }
        draw();
        show("overlay", true);
    }

    function closeOverlay() {
        $("overlay").setAttribute("data-v", "");
        if (ob) { ob.returnTo = false; setTimeout(drawOnboarding, 50); return; }
        show("overlay", false);
        setTimeout(function () { if (!ob) { $("overlay").innerHTML = ""; } }, 300);
    }

    // ---------------------------------------------------------- status icon

    function esc(text) { return String(text || "").replace(/&/g, "&amp;").replace(/</g, "&lt;").replace(/"/g, "&quot;"); }

    // tailscaled can run without a login (after Sign out). Then the main
    // button offers Connect, which shows the login, not Disconnect.
    function isConnectedOrTrying(s) {
        return !!(s && s.running && s.state !== "NeedsLogin" && s.state !== "NeedsMachineAuth");
    }

    function expiryHint(s) {
        return t("expiryHint").replace("{1}", s.key_expiry.substring(0, 10)).replace("{2}", s.hostname);
    }

    function stateIcon(s) {
        if (!s) { return "off"; }
        if (s.state === "Running") { return "ok"; }
        if (s.job_running || s.state === "Starting" || s.state === "NoState") { return "wait"; }
        if (s.state === "NeedsLogin" || s.state === "NeedsMachineAuth") { return "login"; }
        return "off";
    }

    function iconImg(name) { return '<img class="sicon" src="icons/state-' + name + '.svg" alt="">'; }

    function setIcon(el, name) {
        if (el.getAttribute("data-v") === name) { return; }
        el.setAttribute("data-v", name);
        el.innerHTML = iconImg(name);
    }

    // ---------------------------------------------------------- sign out

    // Signing out cannot be undone from the Kindle: a new login is needed,
    // and ACL tags are gone. So the user confirms in a dialog that names
    // the consequences, and the confirm button is not where the first tap was.
    function openLogoutDialog() {
        var ov = $("overlay");
        ov.setAttribute("data-v", "");
        ov.innerHTML = '<div class="dialog"><div class="dtitle">' + t("logoutTitle") + "</div>" +
            '<div class="dhint">' + t("logoutText1") + "</div>" +
            '<div class="dhint">' + t("logoutText2") + "</div>" +
            '<div class="dhint">' + t("logoutText3") + "</div>" +
            '<table class="dbuttons"><tr><td><button type="button" class="lrow ok" data-a="cancel">' +
            t("cancel") + '</button></td><td><button type="button" class="lrow danger" data-a="logout">' +
            t("logoutConfirm") + "</button></td></tr></table></div>";
        show("overlay", true);
        var b = ov.getElementsByTagName("button"), i;
        for (i = 0; i < b.length; i++) {
            bindPress(b[i], (function (a) {
                return function () {
                    closeOverlay();
                    if (a === "logout") { run("logout"); }
                };
            }(b[i].getAttribute("data-a"))));
        }
    }

    // ---------------------------------------------------------- device name

    function openHostDialog() {
        var ov = $("overlay"), cur = status ? status.hostname : "kindle";
        ov.setAttribute("data-v", "");
        ov.innerHTML = '<div class="dialog"><div class="dtitle">' + t("hostname") + "</div>" +
            '<div class="dhint">' + t("hostnameHelp") + "</div>" +
            '<input type="text" id="hostin" class="urlin" maxlength="63" value="' + esc(cur) + '">' +
            '<div class="dline" id="hosterr"></div>' +
            '<table class="dbuttons"><tr><td><button type="button" class="lrow cancel" data-a="cancel">' +
            t("cancel") + '</button></td><td><button type="button" class="lrow ok" data-a="save">' +
            t("save") + "</button></td></tr></table></div>";
        show("overlay", true);
        var b = ov.getElementsByTagName("button"), i;
        for (i = 0; i < b.length; i++) {
            bindPress(b[i], (function (a) {
                return function () {
                    if (a === "cancel") { closeOverlay(); return; }
                    var v = $("hostin").value.replace(/^\s+|\s+$/g, "");
                    if (!/^[A-Za-z0-9](?:[A-Za-z0-9-]{0,61}[A-Za-z0-9])?$/.test(v)) {
                        setText("hosterr", t("hostnameBad"));
                        return;
                    }
                    var wasRunning = status && status.running;
                    api("set?k=hostname&v=" + v, function (d) {
                        if (!d || !d.ok) { setText("hosterr", t("hostnameBad")); return; }
                        closeOverlay();
                        took(d);
                        if (wasRunning) { run("start"); }
                    });
                };
            }(b[i].getAttribute("data-a"))));
        }
    }

    // ---------------------------------------------------------- versions

    function openVersionsDialog() {
        var ov = $("overlay");
        ov.innerHTML = '<div class="dialog"><div class="dtitle">' + t("update") + "</div><p>" +
            t("loading") + "</p></div>";
        show("overlay", true);
        api("versions", function (v) {
            if (!v || !v.ok) { closeOverlay(); return; }
            var html = '<div class="dialog"><div class="dtitle">' + t("update") + "</div>";
            html += '<div class="dline">' + t("installedVersion") + ": <b>" + (v.current || t("missing")) + "</b></div>";
            if (!v.latest) {
                html += '<div class="dline">' + t("noVersionInfo") + "</div>";
            } else if (v.latest !== v.current) {
                html += '<button type="button" class="lrow ok" data-a="update">' +
                    t("updateTo").replace("{1}", v.latest) + "</button>";
            } else if (v.current) {
                html += '<div class="dline">' + t("upToDate") + "</div>";
            }
            html += '<table class="dbuttons"><tr><td class="dlabel">' + t("autoUpdate") + "</td><td>" +
                '<button type="button" class="seg first' + (v.auto_update === "off" ? " sel" : "") +
                '" data-a="auto-off">' + t("off") + "</button>" +
                '<button type="button" class="seg last wide' + (v.auto_update === "weekly" ? " sel" : "") +
                '" data-a="auto-weekly">' + t("weekly") + "</button></td></tr></table>";
            var older = [], seen = {}, i;
            for (i = 0; i < v.kept.length; i++) { older.push([v.kept[i], true]); seen[v.kept[i]] = true; }
            for (i = 0; i < v.remote.length; i++) {
                if (!seen[v.remote[i]] && v.remote[i] !== v.current && older.length < 5) { older.push([v.remote[i], false]); }
            }
            if (older.length) {
                html += '<div class="dsub">' + t("rollbackTitle") + "</div>";
                for (i = 0; i < older.length; i++) {
                    html += '<button type="button" class="lrow" data-a="rb:' + older[i][0] + '">' +
                        t("rollbackTo").replace("{1}", older[i][0]) +
                        '<span class="lauto">' + (older[i][1] ? t("kept") : t("download")) + "</span></button>";
                }
            }
            if (v.log) { html += '<div class="dlog">' + v.log.replace(/</g, "&lt;").replace(/\n/g, "<br>") + "</div>"; }
            html += '<button type="button" class="lrow cancel" data-a="close">' + t("close") + "</button></div>";
            ov.innerHTML = html;
            var b = ov.getElementsByTagName("button");
            for (i = 0; i < b.length; i++) {
                bindPress(b[i], (function (a) {
                    return function () {
                        if (a === "close") { closeOverlay(); return; }
                        if (a === "update") { closeOverlay(); run("update"); return; }
                        if (a === "auto-off" || a === "auto-weekly") {
                            api("set?k=auto_update&v=" + (a === "auto-off" ? "off" : "weekly"), function (d) {
                                took(d);
                                openVersionsDialog();
                            });
                            return;
                        }
                        if (a.indexOf("rb:") === 0) { closeOverlay(); run("rollback?v=" + a.substring(3)); }
                    };
                }(b[i].getAttribute("data-a"))));
            }
        });
    }

    // ---------------------------------------------------------- onboarding
    //
    // A guided first setup. Each step is one decision. Every step can be
    // skipped and the assistant can run again from the foot of the app.

    var ob = null;
    var OB_STEPS = ["lang", "check", "programs", "login", "mode", "koreader", "test", "quick", "autostart"];

    function hex(text) {
        var out = "", i, c;
        for (i = 0; i < text.length; i++) {
            c = text.charCodeAt(i);
            if (c > 126) { return ""; }
            out += (c < 16 ? "0" : "") + c.toString(16);
        }
        return out;
    }

    function startOnboarding() {
        ob = { step: 0, probe: null, catalogs: null, url: "" };
        drawOnboarding();
    }

    function obButton(id, label, cls) {
        return '<button type="button" class="lrow ' + (cls || "") + '" data-a="' + id + '">' + label + "</button>";
    }

    function obCheck(ok, text) {
        return '<div class="obcheck"><span class="box' + (ok ? " on" : "") + '"></span>' + text + "</div>";
    }

    function drawOnboarding() {
        if (!ob || !status) { return; }
        if ($("oburl")) { ob.url = $("oburl").value; }
        var s = status, key = OB_STEPS[ob.step], html, done = false, acts = "";
        html = '<div class="dialog"><div class="dprog">' +
            t("obStep").replace("{1}", ob.step + 1).replace("{2}", OB_STEPS.length) + "</div>";
        html += '<div class="dtitle">' + t("ob." + key) + "</div>";
        html += '<div class="dhint">' + t("ob." + key + ".text") + "</div>";

        if (key === "lang") {
            html += '<div class="dline">' + flagImg(s.lang) + langName(s.lang) + "</div>";
            acts += obButton("pick-lang", t("langTitle"));
            done = true;
        } else if (key === "check") {
            html += obCheck(s.kernel_ok, t("ob.kernel"));
            html += obCheck(s.binaries, t("ob.binaries"));
            html += obCheck(s.koreader !== "missing", t("ob.hasKoreader"));
            done = s.kernel_ok;
        } else if (key === "programs") {
            html += '<div class="dline">' + (s.ts_version ? t("installedVersion") + ": <b>" + s.ts_version + "</b>" : t("missing")) + "</div>";
            if (!s.binaries) { acts += obButton("run:update", t("update_btn"), "ok"); }
            done = s.binaries;
        } else if (key === "login") {
            html += '<div class="dline">' + iconImg(stateIcon(s)) + "<b>" + t(s.state || "unknown") + "</b></div>";
            html += '<div class="dline">' + t("hostname") + ": <b>" + esc(s.hostname) + "</b></div>";
            acts += obButton("pick-host", t("hostnameChange"));
            if (s.login_url && s.state !== "Running") {
                html += '<div class="qr" id="obqr"></div><div class="url">' + s.login_url.replace(/</g, "") + "</div>";
            } else if (s.job_running && s.job === "start" && s.state === "NeedsLogin") {
                html += '<div class="dline">' + t("qrMaking") + "</div>";
            }
            if (s.state !== "Running" && !s.job_running) { acts += obButton("run:start", t("connect"), "ok"); }
            done = s.state === "Running";
            if (done && !s.tagged && s.key_expiry) {
                html += '<div class="note">' + esc(expiryHint(s)) + "</div>";
            } else if (done && !s.tagged) {
                html += '<div class="dline">' + t("expiryOff") + "</div>";
            }
        } else if (key === "mode") {
            html += '<div class="dline">' + t("netMode") + ": <b>" + t("mode." + modeSetting()) + "</b></div>";
            html += '<div class="dline">' + esc(modeNowText(s)) + "</div>";
            acts += obButton("pick-mode", t("modeChange"));
            done = true;
        } else if (key === "koreader") {
            if (s.koreader === "missing") {
                html += '<div class="dline">' + t("koreaderMissing") + "</div>";
                done = true;
            } else {
                html += obCheck(s.koreader === "on", t("koreader"));
                if (s.koreader_running) { html += '<div class="dline">' + t("koreaderRunning") + "</div>"; }
                if (s.koreader !== "on") { acts += obButton("run:koreader-proxy-on", t("ob.koreaderSet"), "ok"); }
                done = s.koreader === "on";
            }
        } else if (key === "test") {
            if (ob.catalogs === null) {
                ob.catalogs = [];
                api("catalogs", function (d) { ob.catalogs = (d && d.catalogs) || []; drawOnboarding(); });
            }
            var i;
            for (i = 0; i < ob.catalogs.length; i++) {
                acts += obButton("probe:" + i, t("ob.testThis").replace("{1}", ob.catalogs[i].replace(/</g, "")));
            }
            html += '<input type="text" id="oburl" class="urlin" value="' + (ob.url || "http://").replace(/"/g, "") + '">';
            acts += obButton("probe:input", t("ob.testUrl"));
            if (ob.probe) {
                var code = ob.probe.code, good = code !== "000" && code.charAt(0) !== "5";
                html += obCheck(good, (good ? t("ob.reached") : t("ob.notReached")) + " (HTTP " + code + ")");
                done = good;
            }
            if (s.state !== "Running") { html += '<div class="dline">' + t("ob.needsConnection") + "</div>"; }
        } else if (key === "quick") {
            html += '<div class="dline">' + quickLabel() + "</div>";
            acts += obButton("pick-quick", t("quickTitle"));
            done = true;
        } else if (key === "autostart") {
            html += obCheck(s.autostart, t("autostart"));
            html += '<div class="dline">' + t("autostartSub") + "</div>";
            if (!s.autostart) {
                var armed = confirmAutostart > new Date().getTime();
                if (armed) { html += '<div class="dline"><b>' + t("autostartConfirm") + "</b></div>"; }
                acts += obButton("ob-autostart", armed ? t("on") : t("ob.autostartOn"), armed ? "ok" : "");
            }
            done = true;
        }
        html += acts;
        html += '<table class="dbuttons"><tr><td>' +
            obButton("back", ob.step ? t("back") : t("close"), "cancel") + "</td><td>" +
            obButton("next", ob.step === OB_STEPS.length - 1 ? t("finish") : (done ? t("next") : t("skip")),
                     done ? "ok" : "") + "</td></tr></table></div>";
        var ov = $("overlay");
        if (ov.getAttribute("data-v") === html) { return; }
        ov.setAttribute("data-v", html);
        ov.innerHTML = html;
        show("overlay", true);
        if ($("obqr")) { qrInto($("obqr"), s.login_url, 380); }
        var b = ov.getElementsByTagName("button"), k;
        for (k = 0; k < b.length; k++) { bindPress(b[k], obAction(b[k].getAttribute("data-a"))); }
    }

    function obAction(a) {
        return function () {
            if (a === "back") {
                if (ob.step === 0) { ob = null; closeOverlay(); api("done", took); return; }
                ob.step--; ob.probe = null; drawOnboarding(); return;
            }
            if (a === "next") {
                if (ob.step === OB_STEPS.length - 1) {
                    ob = null; closeOverlay(); api("done", took); return;
                }
                ob.step++; ob.probe = null; drawOnboarding(); return;
            }
            if (a === "pick-lang") { ob.returnTo = true; openLangDialog(); return; }
            if (a === "pick-host") { ob.returnTo = true; openHostDialog(); return; }
            if (a === "pick-mode") { ob.returnTo = true; openModeDialog(); return; }
            if (a === "ob-autostart") { pickAutostart("on"); drawOnboarding(); return; }
            if (a === "pick-quick") { ob.returnTo = true; openQuickDialog(); return; }
            if (a.indexOf("run:") === 0) { run(a.substring(4)); return; }
            if (a.indexOf("probe:") === 0) {
                var url = a === "probe:input" ? $("oburl").value : ob.catalogs[parseInt(a.substring(6), 10)];
                ob.url = url;
                var h = hex(url);
                ob.probe = { code: "…" };
                if (!h) { ob.probe = { code: "000" }; drawOnboarding(); return; }
                api("probe?u=" + h, function (d) { ob.probe = { code: (d && d.code) || "000" }; drawOnboarding(); });
                drawOnboarding();
            }
        };
    }

    function openLangDialog() {
        var codes = [], c, html, i;
        for (c in I18N) { if (I18N.hasOwnProperty(c)) { codes.push(c); } }
        codes.sort(function (a, b) { return langName(a) < langName(b) ? -1 : 1; });
        var sys = status && status.system_lang ? status.system_lang : "";
        var sysCode = I18N[sys] ? sys : (I18N[sys.split("_")[0]] ? sys.split("_")[0] : "en");
        html = '<div class="dialog"><div class="dtitle">' + t("langTitle") + "</div>";
        html += '<button type="button" class="lrow' + (status.lang_setting === "auto" ? " sel" : "") +
            '" data-v="auto"><span class="lname">' + t("langAutoLong") + "</span>" +
            '<span class="lauto">' + langName(sysCode) + "</span></button>";
        for (i = 0; i < codes.length; i++) {
            html += '<button type="button" class="lrow' +
                (status.lang_setting === codes[i] ? " sel" : "") + '" data-v="' + codes[i] + '">' +
                flagImg(codes[i]) + '<span class="lname">' + langName(codes[i]) + "</span></button>";
        }
        html += '<button type="button" class="lrow cancel" data-v="">' + t("cancel") + "</button></div>";
        var ov = $("overlay");
        ov.innerHTML = html;
        show("overlay", true);
        var rows = ov.getElementsByTagName("button");
        for (i = 0; i < rows.length; i++) {
            bindPress(rows[i], (function (v) {
                return function () {
                    closeOverlay();
                    if (v) { api("set?k=lang&v=" + v, took); }
                };
            }(rows[i].getAttribute("data-v"))));
        }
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
            schedule(!everOk ? LOADING_POLL : (busy ? 2500 : 10000));
        });
    }

    function schedule(ms) {
        if (pollTimer) { clearTimeout(pollTimer); }
        pollTimer = setTimeout(poll, ms);
    }

    bindTouch();
    bindPress($("main"), function () {
        if (!status || status.job_running) { return; }
        run(isConnectedOrTrying(status) ? "stop" : "start");
    });
    bindPress($("b-taildrop"), function () {
        if (status && status.job_running && status.job === "taildrop") { api("cancel", took); return; }
        run("taildrop");
    });
    bindPress($("b-host"), openHostDialog);
    bindPress($("b-logout"), openLogoutDialog);
    // Closing the note hides it until the expiry date changes.
    bindPress($("b-expiry-close"), function () {
        if (!status || !status.key_expiry) { return; }
        api("set?k=expiry_note&v=" + status.key_expiry.substring(0, 10), took);
    });
    bindPress($("b-update"), openVersionsDialog);
    bindPress($("b-ob"), startOnboarding);
    bindPress($("b-info"), openInfoDialog);

    // Test hook: launch.sh writes "autotest" into the session only when the
    // developer sets KTS_AUTOTEST. It taps one control like a finger.
    if (session && session.autotest) {
        setTimeout(function () {
            var target = $(session.autotest);
            if (!target) { return; }
            var types = ["mousedown", "mouseup"], i, ev;
            for (i = 0; i < types.length; i++) {
                ev = document.createEvent("MouseEvents");
                ev.initMouseEvent(types[i], true, true, window, 1, 0, 0, 0, 0, false, false, false, false, 0, null);
                target.dispatchEvent(ev);
            }
        }, 4000);
    }

    try {
        kindle.appmgr.ongo = function () { chrome(); schedule(0); };
    } catch (e) { /* outside the Kindle */ }

    loadTimer = setInterval(tickLoading, DOT_MS);
    chrome();
    render();
    poll();
}());
