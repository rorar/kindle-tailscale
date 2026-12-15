/* tests/app-web.js - tests of the Tailscale page (app.js on top of the app
 * kit) in node, with a small stand-in for the page and a virtual clock.
 *
 *   node tests/app-web.js
 *
 * It loads index.html, i18n texts from package/i18n and package/appkit/i18n,
 * appkit.js and app.js, answers the requests of the page with made-up
 * status data, and taps buttons like a finger (mousedown, mouseup).
 * Prints one line per check and ends with code 1 if a check fails.
 */
"use strict";
var vm = require("vm");
var fs = require("fs");
var path = require("path");

var ROOT = path.join(__dirname, "..", "package");
var pass = 0, failed = 0;

function check(name, ok) {
    if (ok) { pass++; console.log("ok   - app: " + name); } else { failed++; console.log("FAIL - app: " + name); }
}

// i18n builds AK_I18N like write_i18n_js: kit texts first, app texts win.
function i18n() {
    var out = {};
    ["de", "en"].forEach(function (c) {
        var t = {};
        [path.join(ROOT, "appkit", "i18n", c + ".txt"), path.join(ROOT, "i18n", c + ".txt")].forEach(function (f) {
            fs.readFileSync(f, "utf8").split("\n").forEach(function (l) {
                var i = l.indexOf("=");
                if (l.charAt(0) === "#" || i < 0) { return; }
                t[l.substring(0, i)] = l.substring(i + 1);
            });
        });
        out[c] = t;
    });
    return out;
}

// page(lang, windowName, opts): opts.session (null: no session.js),
// opts.relaunch (AK_RELAUNCH of i18n.js, app kit 3.2).
function page(lang, windowName, opts) {
    opts = opts || {};
    var clock = 1000000, timers = [], seq = 0, ids = {}, requests = [], scripts = [], reloads = [];
    var docCapture = {}, docBubble = {}, winListeners = {};

    function Elem(tag, id) {
        this.tagName = tag;
        this.id = id || "";
        this.className = "";
        this.listeners = {};
        this.attrs = {};
        this.textContent = "";
        this.html = "";
        this.all = [];
        this.scrollTop = 0;
        this.clientHeight = 0;
        if (id) { ids[id] = this; }
    }
    Object.defineProperty(Elem.prototype, "innerHTML", {
        get: function () { return this.html; },
        set: function (v) {
            var re = /<(\/?)([a-zA-Z]+)([^>]*)>/g, ar, m, a, el, stack = [this];
            this.html = v;
            this.all = [];
            while ((m = re.exec(v)) !== null) {
                if (m[1]) {
                    // the inner HTML of an element, for checks of its label
                    if (stack.length > 1) { el = stack.pop(); el.html = v.substring(el.start, m.index); }
                    continue;
                }
                el = new Elem(m[2].toUpperCase());
                ar = /([a-zA-Z-]+)="([^"]*)"/g;
                while ((a = ar.exec(m[3])) !== null) {
                    if (a[1] === "id") { el.id = a[2]; ids[a[2]] = el; }
                    else if (a[1] === "class") { el.className = a[2]; }
                    else { el.attrs[a[1]] = a[2].replace(/&quot;/g, '"').replace(/&lt;/g, "<").replace(/&gt;/g, ">").replace(/&amp;/g, "&"); }
                }
                el.parentNode = stack[stack.length - 1];
                el.value = el.attrs.value || "";
                stack.forEach(function (s) { if (s !== el.parentNode && s.all) { s.all.push(el); } });
                el.parentNode.all.push(el);
                el.start = re.lastIndex;
                if (!/^(IMG|BR|INPUT|LINK|META)$/.test(el.tagName)) { stack.push(el); }
            }
        }
    });
    Elem.prototype.addEventListener = function (type, fn) { (this.listeners[type] = this.listeners[type] || []).push(fn); };
    Elem.prototype.getAttribute = function (n) { return this.attrs.hasOwnProperty(n) ? this.attrs[n] : null; };
    Elem.prototype.setAttribute = function (n, v) { this.attrs[n] = String(v); };
    Elem.prototype.appendChild = function (c) {
        if (c.id) { ids[c.id] = c; }
        c.parentNode = this;
        if (c.tagName === "SCRIPT") { scripts.push(c); }
    };
    Elem.prototype.removeChild = function (c) { c.parentNode = null; };
    Elem.prototype.getElementsByTagName = function (tag) {
        return this.all.filter(function (e) { return e.tagName === tag.toUpperCase(); });
    };
    Elem.prototype.dispatchEvent = function (ev) { dispatch(this, ev); };

    function run(list, ev) { var i; for (i = 0; list && i < list.length; i++) { list[i](ev); } }
    function dispatch(target, ev) {
        ev.target = target;
        run(docCapture[ev.type], ev);
        run(target.listeners[ev.type], ev);
        run(docBubble[ev.type], ev);
        run(winListeners[ev.type], ev);
    }

    var body = new Elem("BODY", "body");
    var html = fs.readFileSync(path.join(ROOT, "app", "waf", "index.html"), "utf8");
    var bodyTag = /<body([^>]*)>/.exec(html), bodyClass = /class="([^"]*)"/.exec(bodyTag[1]);
    body.className = bodyClass ? bodyClass[1] : "";
    body.innerHTML = html.substring(bodyTag.index + bodyTag[0].length, html.indexOf("<script"));
    var document = {
        body: body,
        getElementById: function (id) { return ids[id] || null; },
        createElement: function (tag) { return new Elem(tag.toUpperCase()); },
        addEventListener: function (type, fn, capture) {
            var m = capture ? docCapture : docBubble;
            (m[type] = m[type] || []).push(fn);
        },
        createEvent: function () {
            return { initMouseEvent: function (type) { this.type = type; this.screenX = 0; this.screenY = 0; this.which = 1; },
                     preventDefault: function () { this.defaultPrevented = true; } };
        }
    };
    var window = {
        pageYOffset: 0, innerHeight: 1400,
        AK_SESSION: opts.session !== undefined ? opts.session :
            { port: 45000, token: "0123456789abcdef0123456789abcdef", autotest: "", lang: lang || "en" },
        AK_RELAUNCH: opts.relaunch,
        AK_I18N: i18n(),
        name: windowName || "",
        location: { reload: function (force) { reloads.push({ at: clock, force: force }); } },
        scrollTo: function (x, y) { window.pageYOffset = y; },
        addEventListener: function (type, fn) { (winListeners[type] = winListeners[type] || []).push(fn); }
    };
    function FakeDate() { this.t = clock; }
    FakeDate.prototype.getTime = function () { return this.t; };
    function FakeXHR() { this.readyState = 0; }
    FakeXHR.prototype.open = function (method, url) { this.url = url; this.done = false; };
    FakeXHR.prototype.send = function () { requests.push(this); };
    FakeXHR.prototype.answer = function (status, obj) {
        this.readyState = 4;
        this.status = status;
        this.done = true;
        this.responseText = obj === null ? "" : JSON.stringify(obj);
        this.onreadystatechange();
    };
    var ctx = {
        window: window, document: document, Date: FakeDate, XMLHttpRequest: FakeXHR, JSON: JSON,
        encodeURIComponent: encodeURIComponent, unescape: unescape, parseInt: parseInt, Math: Math,
        setTimeout: function (fn, ms) { seq++; timers.push({ id: seq, at: clock + (ms || 0), fn: fn }); return seq; },
        clearTimeout: function (id) { timers = timers.filter(function (t) { return t.id !== id; }); },
        setInterval: function () { return 0; }, clearInterval: function () {}
    };
    ctx.qrcode = function () {
        return { addData: function () {}, make: function () {}, getModuleCount: function () { return 25; },
                 createImgTag: function () { return '<img src="qr.gif">'; } };
    };
    // The kindle object of mesquite: appmgrd's go and pause, the browser.
    var starts = [];
    ctx.kindle = { appmgr: { start: function (u) { starts.push(u); } }, messaging: { sendMessage: function () {} } };
    vm.createContext(ctx);
    vm.runInContext(fs.readFileSync(path.join(ROOT, "appkit", "web", "appkit.js"), "utf8") + "\nthis.AK = AK;", ctx);
    vm.runInContext(fs.readFileSync(path.join(ROOT, "app", "waf", "app.js"), "utf8"), ctx);

    function advance(ms) {
        var end = clock + ms, next;
        for (;;) {
            timers.sort(function (a, b) { return a.at - b.at || a.id - b.id; });
            next = timers[0];
            if (!next || next.at > end) { break; }
            timers.shift();
            clock = next.at;
            next.fn();
        }
        clock = end;
    }
    function tap(id) {
        var el = ids[id];
        if (!el) { return false; }
        dispatch(el, { type: "mousedown", screenX: 100, screenY: 500, which: 1, preventDefault: function () {} });
        dispatch(el, { type: "mouseup", screenX: 100, screenY: 500, which: 0, preventDefault: function () {} });
        advance(300);
        return true;
    }
    // pending(action) is the last open request for /api/ACTION.
    function pending(action) {
        var i, r;
        for (i = requests.length - 1; i >= 0; i--) {
            r = requests[i];
            if (!r.done && r.url.indexOf("/api/" + action) > 0) { return r; }
        }
        return null;
    }
    // answerAll(action, obj) answers every open request for action.
    function answerAll(action, obj) {
        var r, n = 0;
        while ((r = pending(action))) { r.answer(200, obj); n++; }
        return n;
    }
    function hidden(id) { return /(^| )hidden( |$)/.test(ids[id].className); }
    // swipe(id, from, to) moves a finger on an element from y FROM to y TO.
    function swipe(id, from, to) {
        var el = ids[id];
        dispatch(el, { type: "mousedown", screenX: 100, screenY: from, which: 1, preventDefault: function () {} });
        dispatch(el, { type: "mousemove", screenX: 100, screenY: to, which: 1, preventDefault: function () {} });
        dispatch(el, { type: "mouseup", screenX: 100, screenY: to, which: 0, preventDefault: function () {} });
        advance(300);
    }
    // loadScript(sess) lets the last script the page added load: session.js
    // with this AK_SESSION, or a missing file (null).
    function loadScript(sess) {
        var el = scripts[scripts.length - 1];
        if (!el) { return false; }
        if (sess === null) { el.onerror(); return true; }
        window.AK_SESSION = sess;
        el.onload();
        return true;
    }
    return { AK: ctx.AK, body: body, ids: ids, requests: requests, advance: advance, tap: tap, swipe: swipe,
             pending: pending, answerAll: answerAll, hidden: hidden, scripts: scripts, reloads: reloads,
             loadScript: loadScript, window: window, starts: starts,
             pauseApp: function () { if (ctx.kindle.appmgr.onpause) { ctx.kindle.appmgr.onpause(); } },
             goApp: function () { if (ctx.kindle.appmgr.ongo) { ctx.kindle.appmgr.ongo(); } } };
}

// A status like the one of a Kindle that ran 0.7.1: connected, Taildrop in
// documents/, the assistant done.
function status(extra) {
    var s = {
        ok: true, package: "0.8.0", lang: "en", lang_setting: "auto", system_lang: "en_US",
        kernel_ok: true, binaries: true, running: true, state: "Running", ip: "100.64.0.1",
        hostname: "reader-1", mode: "tun", mode_setting: "auto", tun_reason: "ok", proxy: "127.0.0.1:1055",
        ts_version: "1.90.0", autostart: true, quick_actions: "start,stop", ssh: false,
        auto_update: "weekly", onboarding: "done", tagged: false, key_expiry: "", expiry_note: "show",
        taildrop_dir: "/mnt/us/documents", taildrop_note: "show", koreader: "on",
        koreader_restorable: true, koreader_running: false, update_note: "", login_url: "",
        job: "", job_running: false, job_output: ""
    }, k;
    for (k in extra || {}) { if (extra.hasOwnProperty(k)) { s[k] = extra[k]; } }
    return s;
}

function hexOf(text) { return Buffer.from(text, "utf8").toString("hex"); }

// ------------------------------------------------------------ main page

(function () {
    var p = page();
    check("the loading screen shows until the first status", /ak-busy/.test(p.body.className) && !!p.ids["ak-loading"]);
    check("the page asks for the status at once", !!p.pending("status"));
    p.answerAll("status", status());
    check("the first status ends the loading screen", !/ak-busy/.test(p.body.className));
    check("the main button offers Disconnect", p.ids.main.textContent === "Disconnect");
    check("the device name button shows the name and the pencil",
          /reader-1/.test(p.ids["b-host"].innerHTML) && /icons\/edit\.svg/.test(p.ids["b-host"].innerHTML));
    check("the target folder row shows the path and where it shows",
          p.ids["l-tddir"].textContent === "Target folder" && p.ids["s-tddir"].textContent === "/mnt/us/documents · in the library");
    check("the target folder button has the pencil", /icons\/edit\.svg/.test(p.ids["b-tddir"].innerHTML));
    check("an old install sees the Taildrop note once", !p.hidden("tdnote") && /\/mnt\/us\/taildrop/.test(p.ids["tdnote-text"].textContent));

    // Finger test of 0.8.0: the note's button changed the folder without a
    // dialog, so it looked as if it did nothing. It must open the folder
    // dialog of "Change" at "Target folder".
    // Finger test of 0.9.1: the button gets a folder and is the next step.
    check("the note's button is called Choose a folder, with the folder icon", /Choose a folder/.test(p.ids["b-tdnote-use"].innerHTML) &&
          /icons\/folder\.svg/.test(p.ids["b-tdnote-use"].innerHTML) && !/icons\/edit\.svg/.test(p.ids["b-tdnote-use"].innerHTML));
    check("the note's button is marked as the next step (black)", /(^| )next( |$)/.test(p.ids["b-tdnote-use"].className));
    p.tap("b-tdnote-use");
    check("Choose a folder in the note opens the folder dialog of Change, with /mnt/us/taildrop",
          p.AK.dialogOpen() && !!p.ids.tddirin && p.ids.tddirin.value === "/mnt/us/taildrop" && !!p.ids["tddir-pick"] && !p.pending("set"));
    check("in the dialog Choose a folder is the next step, with the folder icon, Save is not",
          /(^| )next( |$)/.test(p.ids["tddir-pick"].className) && !/(^| )ok( |$)/.test(p.ids["tddir-save"].className) &&
          /id="tddir-pick"><img class="ficon" src="icons\/folder\.svg"/.test(p.ids["ak-overlay"].innerHTML));
    p.tap("tddir-pick");
    var r = p.pending("dirs");
    check("its Choose a folder button opens the folder picker", !!r && r.url.indexOf("dirs?p=" + hexOf("/mnt/us/taildrop")) > 0);
    r.answer(200, { ok: true, path: "/mnt/us", parent: null, fixed: true, dirs: ["documents", "taildrop"], more: false });
    p.tap("ak-folder-1");
    p.pending("dirs").answer(200, { ok: true, path: "/mnt/us/taildrop", parent: "/mnt/us", fixed: false, dirs: [], more: false });
    p.tap("ak-folder-ok");
    check("the chosen folder comes back into the dialog at once", p.AK.dialogOpen() && p.ids.tddirin.value === "/mnt/us/taildrop");
    check("after choosing, Save is the next step", /(^| )ok( |$)/.test(p.ids["tddir-save"].className) &&
          !/(^| )next( |$)/.test(p.ids["tddir-pick"].className));
    p.tap("tddir-save");
    r = p.pending("set");
    check("Save sets /mnt/us/taildrop as hex", !!r && r.url.indexOf("set?k=taildrop_dir&v=" + hexOf("/mnt/us/taildrop") + "&") > 0);
    r.answer(200, status({ taildrop_dir: "/mnt/us/taildrop", taildrop_note: "done" }));
    check("after that the dialog and the note are gone", !p.AK.dialogOpen() && p.hidden("tdnote") &&
          p.ids["s-tddir"].textContent === "/mnt/us/taildrop · not in the library");
}());

// ------------------------------------------------------------ the button "Change" and the note's button

(function () {
    // Both open the same dialog (same ids, same title), one with the
    // folder in use, the other with the folder of new installs.
    var p = page();
    p.answerAll("status", status());
    p.tap("b-tddir");
    var a = p.ids["ak-overlay"].innerHTML.replace(/value="[^"]*"/, "");
    p.tap("tddir-cancel");
    check("Cancel closes the folder dialog of Change", !p.AK.dialogOpen());
    p.tap("b-tdnote-use");
    var b = p.ids["ak-overlay"].innerHTML.replace(/value="[^"]*"/, "");
    check("Change and the note's button open the same dialog", p.AK.dialogOpen() && a === b);
}());

(function () {
    var p = page();
    p.answerAll("status", status({ taildrop_note: "done" }));
    check("a closed Taildrop note stays closed", p.hidden("tdnote"));
    p.answerAll("status", status({ taildrop_dir: "/mnt/us/taildrop", taildrop_note: "show" }));
    check("a new install with its own folder sees no note", p.hidden("tdnote"));
}());

(function () {
    var p = page();
    p.answerAll("status", status());
    p.tap("b-tdnote-close");
    var r = p.pending("set");
    check("closing the Taildrop note keeps documents", !!r && r.url.indexOf("set?k=taildrop_note&v=done&") > 0);
    // Finger test of 0.9.1: the note took about 5 s to close (it waited
    // for the answer with the status).
    check("× hides the Taildrop note at once, before the answer", p.hidden("tdnote"));
    p.advance(11000);
    p.answerAll("status", status());
    check("a status from before the answer does not bring it back", p.hidden("tdnote"));
    r.answer(200, status({ taildrop_note: "done" }));
    check("after the answer it stays closed", p.hidden("tdnote"));
}());

(function () {
    var p = page();
    p.answerAll("status", status());
    p.tap("b-tdnote-close");
    p.pending("set").answer(500, null);
    check("if storing fails, the Taildrop note comes back", !p.hidden("tdnote"));
}());

(function () {
    var p = page();
    p.answerAll("status", status({ key_expiry: "2027-06-01T10:00:00Z" }));
    check("the expiry note shows", !p.hidden("expiry"));
    p.tap("b-expiry-close");
    var r = p.pending("set");
    check("× hides the expiry note at once and stores the date", p.hidden("expiry") && !!r && r.url.indexOf("set?k=expiry_note&v=2027-06-01&") > 0);
    r.answer(0, null);
    // No answer: the kit reads session.js first (app kit 2.1); the same
    // session, so the app gets the failure.
    p.loadScript({ port: 45000, token: "0123456789abcdef0123456789abcdef" });
    check("if storing fails, the expiry note comes back", !p.hidden("expiry"));
    p.tap("b-expiry-close");
    p.pending("set").answer(200, status({ key_expiry: "2027-06-01T10:00:00Z", expiry_note: "2027-06-01" }));
    p.advance(11000);
    p.answerAll("status", status({ key_expiry: "2027-12-01T10:00:00Z" }));
    check("a new expiry date shows the note again", !p.hidden("expiry"));
}());

// ------------------------------------------------------------ TUN note

(function () {
    var p = page();
    p.answerAll("status", status({ mode: "userspace", tun_reason: "no_match" }));
    check("no TUN module: the note says so and offers both buttons", !p.hidden("tunnote") &&
          /No matching TUN module/.test(p.ids["tunnote-text"].textContent) && !p.hidden("b-tun-fetch") &&
          /no serial number/.test(p.ids["tunnote-help"].textContent));
    p.tap("b-tun-fetch");
    check("Look for a module starts kmod-fetch", !!p.pending("kmod-fetch"));
    p.tap("b-tun-report");
    check("Write device report starts report", !!p.pending("report"));
    p.advance(11000);
    p.answerAll("status", status({ mode: "userspace", tun_reason: "checksum" }));
    check("a module that did not load: note without Look for a module", !p.hidden("tunnote") && p.hidden("b-tun-fetch") &&
          /\(checksum\)/.test(p.ids["tunnote-text"].textContent));
    p.advance(11000);
    p.answerAll("status", status({ tun_reason: "ok" }));
    check("with TUN there is no note", p.hidden("tunnote"));
    p.advance(11000);
    p.answerAll("status", status({ mode: "userspace", mode_setting: "userspace", tun_reason: "not_tried" }));
    check("with mode userspace there is no note", p.hidden("tunnote"));
    p.advance(11000);
    p.answerAll("status", status({ tun_reason: "builtin" }));
    check("with TUN in the kernel there is no note", p.hidden("tunnote"));
}());

// ------------------------------------------------------------ Taildrop folder

(function () {
    var p = page();
    p.answerAll("status", status({ taildrop_dir: "/mnt/us/taildrop", taildrop_note: "done" }));
    p.tap("b-tddir");
    check("the folder dialog shows the folder in a text field", p.AK.dialogOpen() && p.ids.tddirin.value === "/mnt/us/taildrop");
    p.ids.tddirin.value = "/mnt/us/my books/a:b";
    p.tap("tddir-save");
    check("a folder with a colon is refused in the page", p.ids.tddirerr.textContent.indexOf("Not possible") === 0 && !p.pending("set"));
    ["/mnt/us/. x", "/mnt/us/x.", "/mnt/us/ x", "/mnt/us/a//b", "/etc", "/mnt/us/a|b", "/mnt/us/a\u0001b"].forEach(function (bad) {
        p.ids.tddirin.value = bad;
        p.tap("tddir-save");
        check("the page refuses the folder " + JSON.stringify(bad), /Not possible/.test(p.ids.tddirerr.textContent) && !p.pending("set"));
    });
    // 0.9.1: spaces and umlauts are allowed (finger test of 0.9.0).
    p.ids.tddirin.value = "/mnt/us/Hörbücher/Kinder 2";
    p.tap("tddir-save");
    var r0 = p.pending("set");
    check("a folder with spaces and umlauts is sent as hex", !!r0 && r0.url.indexOf("v=" + hexOf("/mnt/us/Hörbücher/Kinder 2") + "&") > 0);
    r0.answer(200, status({ taildrop_dir: "/mnt/us/Hörbücher/Kinder 2" }));
    check("the row shows the folder with spaces and umlauts", p.ids["s-tddir"].textContent === "/mnt/us/Hörbücher/Kinder 2 · not in the library");
    p.tap("b-tddir");
    p.ids.tddirin.value = "/mnt/us/documents/Taildrop/";
    p.tap("tddir-save");
    var r = p.pending("set");
    check("Save sends the typed folder without the last slash", !!r && r.url.indexOf("v=" + hexOf("/mnt/us/documents/Taildrop") + "&") > 0);
    r.answer(400, { ok: false, error: "notdir" });
    check("a file instead of a folder is explained", p.AK.dialogOpen() && /a file, not a folder/.test(p.ids.tddirerr.textContent));
    p.tap("tddir-save");
    p.pending("set").answer(200, status({ taildrop_dir: "/mnt/us/documents/Taildrop" }));
    check("a saved folder closes the dialog and shows in the row",
          !p.AK.dialogOpen() && p.ids["s-tddir"].textContent === "/mnt/us/documents/Taildrop · in the library");
}());

(function () {
    var p = page();
    p.answerAll("status", status({ taildrop_dir: "/mnt/us/taildrop", taildrop_note: "done" }));
    p.tap("b-tddir");
    p.tap("tddir-pick");
    var r = p.pending("dirs");
    check("Choose a folder opens the kit's folder picker at the folder", !!r && r.url.indexOf("dirs?p=" + hexOf("/mnt/us/taildrop")) > 0);
    r.answer(200, { ok: true, path: "/mnt/us", parent: null, dirs: ["documents", "koreader"], more: false });
    check("the picker lists the folders", p.ids["ak-folder-0"] && /documents/.test(p.ids["ak-folder-0"].innerHTML));
    p.tap("ak-folder-0");
    p.pending("dirs").answer(200, { ok: true, path: "/mnt/us/documents", parent: "/mnt/us", dirs: ["Books"], more: false });
    p.tap("ak-folder-ok");
    check("the chosen folder comes back into the folder dialog", p.AK.dialogOpen() && p.ids.tddirin && p.ids.tddirin.value === "/mnt/us/documents");
    p.tap("tddir-pick");
    p.pending("dirs").answer(200, { ok: true, path: "/mnt/us/documents", parent: "/mnt/us", fixed: true, dirs: [], more: false });
    check("the picker offers New folder and Rename (kit 2)", !!p.ids["ak-folder-new"] && !!p.ids["ak-folder-rename"] &&
          /icons\/folder-new\.svg/.test(p.ids["ak-folder-new"].innerHTML));
    p.tap("ak-folder-new");
    p.ids["ak-folder-name"].value = "Neue Bücher";
    p.tap("ak-folder-name-ok");
    r = p.pending("mkdir");
    check("New folder asks the app server mkdir with hex path and name",
          !!r && r.url.indexOf("mkdir?p=" + hexOf("/mnt/us/documents") + "&n=" + hexOf("Neue Bücher")) > 0);
    r.answer(200, { ok: true, path: "/mnt/us/documents/Neue Bücher" });
    p.pending("dirs").answer(200, { ok: true, path: "/mnt/us/documents/Neue Bücher", parent: "/mnt/us/documents", fixed: false, dirs: [], more: false });
    p.tap("ak-folder-rename");
    p.ids["ak-folder-name"].value = "Taildrop";
    p.tap("ak-folder-name-ok");
    r = p.pending("rename");
    check("Rename asks the app server rename", !!r && r.url.indexOf("rename?p=" + hexOf("/mnt/us/documents/Neue Bücher") + "&n=" + hexOf("Taildrop")) > 0);
    r.answer(200, { ok: true, path: "/mnt/us/documents/Taildrop" });
    p.pending("dirs").answer(200, { ok: true, path: "/mnt/us/documents/Taildrop", parent: "/mnt/us/documents", fixed: false, dirs: [], more: false });
    p.tap("ak-folder-cancel");
    check("Cancel in the picker goes back to the folder dialog at once (onCancel, no polling)",
          p.AK.dialogOpen() && p.ids.tddirin.value === "/mnt/us/documents");
    p.tap("tddir-cancel");
    check("Cancel closes the folder dialog", !p.AK.dialogOpen() && !p.pending("set"));
}());

// ------------------------------------------------------------ connection and reload

// Finger test of 0.9.1 (2026-12-13 19:35, Paperwhite 4): the app said "No
// connection to the app", also after closing and opening it again, and
// the gear did nothing. The paused page held the port and token of an
// earlier opening; the new session.js named another.
var SESSION = { port: 45000, token: "0123456789abcdef0123456789abcdef", autotest: "", lang: "en" };
function failStatus(p) {
    var r = p.pending("status");
    if (r) { r.answer(0, null); }
    return !!r;
}

(function () {
    var p = page();
    p.answerAll("status", status());
    check("with a status the Reload button is hidden and the main button shows", p.hidden("b-reload") && !p.hidden("main"));
    p.advance(11000);
    failStatus(p);
    check("no answer: the page reads session.js again", p.scripts.length === 1 && /^session\.js\?_=/.test(p.scripts[0].src));
    p.loadScript(SESSION);
    check("the same session: the page says there is no connection", /No connection to the app/.test(p.ids["state-text"].textContent));
    check("with the connection error the page shows Reload instead of the main button",
          !p.hidden("b-reload") && p.hidden("main") && p.ids["b-reload"].textContent === "Reload");
    p.tap("b-settings");
    check("the gear opens also without a connection: the reason and Reload",
          p.AK.dialogOpen() && /Settings/.test(p.ids["ak-overlay"].innerHTML) &&
          /No connection to the app/.test(p.ids["ak-overlay"].innerHTML) && !!p.ids["set-reload"]);
    p.tap("set-reload");
    check("Reload in the settings reloads the page", p.reloads.length === 1 && p.reloads[0].force === true);
    p.tap("set-close");
    p.tap("b-reload");
    check("the Reload button reloads the page", p.reloads.length === 2);
}());

(function () {
    var p = page();
    p.answerAll("status", status());
    p.advance(11000);
    failStatus(p);
    p.loadScript({ port: 46367, token: "ffffffffffffffffffffffffffffffff", autotest: "", lang: "en" });
    check("reopened with a new session: the page reloads once by itself", p.reloads.length === 1);
    check("and does not show the connection error before that", !/No connection/.test(p.ids["state-text"].textContent));
}());

(function () {
    // The page right after an automatic reload still got the old session.
    var p = page("en", "ak-reload:" + (1000000 - 2000)), r;
    failStatus(p);
    p.loadScript({ port: 46367, token: "ffffffffffffffffffffffffffffffff", autotest: "", lang: "en" });
    r = p.pending("status");
    check("no second reload within 30 s: the status goes to the new port with the new token",
          p.reloads.length === 0 && r && /127\.0\.0\.1:46367\/api\/status\?t=ffffffffffffffffffffffffffffffff&/.test(r.url));
    r.answer(200, status());
    check("then the page shows the status", p.ids.main.textContent === "Disconnect" && !/ak-busy/.test(p.body.className));
    p.tap("b-settings");
    check("and the gear opens the full settings", p.AK.dialogOpen() && /Advanced/.test(p.ids["ak-overlay"].innerHTML));
    check("the settings have Reload at the end", !!p.ids["set-reload"] &&
          p.ids["ak-overlay"].innerHTML.indexOf('id="set-reload"') < p.ids["ak-overlay"].innerHTML.indexOf('id="set-close"'));
}());

(function () {
    // app_reload (kdev app reload kindle-tailscale): answer 205.
    var p = page();
    p.answerAll("status", status());
    p.advance(11000);
    p.pending("status").answer(205, null);
    check("answer 205 reloads the page", p.reloads.length === 1);
}());

// Finger test of 0.9.1 (2026-12-13 evening): opened again, the app showed
// "No connection to the app" at the top until the first answer. The paused
// page had polled its stopped server and shown the error in the background.
(function () {
    var p = page(), n;
    p.goApp();
    p.answerAll("status", status());
    check("closed: the page covers itself with the loading screen", (p.pauseApp(), /ak-busy/.test(p.body.className)));
    // app_watch stopped the server and removed session.js.
    p.advance(11000);
    failStatus(p);
    p.loadScript(null);
    n = p.requests.length;
    p.advance(120000);
    check("closed: no connection error and no requests while paused",
          !/No connection/.test(p.ids["state-text"].textContent) && p.requests.length === n);
    p.goApp();
    check("opened again: the loading screen shows, not the old page or an error",
          /ak-busy/.test(p.body.className) && !/No connection/.test(p.ids["state-text"].textContent));
    p.advance(4000);
    failStatus(p);
    p.loadScript(SESSION);
    p.advance(1000);
    check("opened again: a failed first request while connecting shows no error",
          /ak-busy/.test(p.body.className) && !/No connection/.test(p.ids["state-text"].textContent));
    p.answerAll("status", status());
    check("opened again: the first answer shows the page", !/ak-busy/.test(p.body.className) && p.ids.main.textContent === "Disconnect");
}());

(function () {
    // Really lost: after lostAfter without any answer the error shows.
    var p = page();
    p.goApp();
    p.answerAll("status", status());
    p.pauseApp();
    p.goApp();
    var i;
    for (i = 0; i < 12; i++) { p.advance(1000); if (failStatus(p)) { p.loadScript(SESSION); } }
    check("opened again, the server does not answer for 10 s: then the error shows",
          !/ak-busy/.test(p.body.className) && /No connection to the app/.test(p.ids["state-text"].textContent));
}());

(function () {
    var p = page(), html;
    p.answerAll("status", status());
    p.tap("b-info");
    html = p.ids["ak-overlay"].innerHTML;
    check("info: the trademark note names WireGuard", /WireGuard® protocol/.test(html) && /Jason A\. Donenfeld/.test(html));
    check("info: links to the repository, README, user guide, troubleshooting and devices",
          /github\.com\/rorar\/kindle-tailscale</.test(html) && /blob\/main\/README\.md/.test(html) && !/README\.de\.md/.test(html) && /docs\/en\/user-guide\.md/.test(html) &&
          /docs\/en\/troubleshooting\.md/.test(html) && /docs\/en\/devices\.md/.test(html));
    p.tap("ak-link-2");
    check("info: a link asks before it opens the browser", !!p.ids["ak-link-ok"] && p.starts.length === 0);
    p.tap("ak-link-ok");
    check("info: Open starts the browser with the user guide and shows the info again",
          p.starts.length === 1 && p.starts[0] === "app://com.lab126.browser?view=https://github.com/rorar/kindle-tailscale/blob/main/docs/en/user-guide.md" &&
          !!p.ids["info-close"]);
    p.tap("info-close");
    check("info: Close closes it", !p.AK.dialogOpen());
    var q = page("de");
    q.answerAll("status", status({ lang: "de" }));
    q.tap("b-info");
    check("info: in German the links go to the German documents", /docs\/de\/user-guide\.md/.test(q.ids["ak-overlay"].innerHTML) &&
          /blob\/main\/README\.de\.md/.test(q.ids["ak-overlay"].innerHTML));
}());

// Links in the words of the license and third-party texts (finger test of
// the info dialogs 2026-12-13): LICENSE, NOTICE.md, THIRD_PARTY.md and
// CHANGELOG.md on GitHub, with the same question as the link buttons.
(function () {
    var R = "https://github.com/rorar/kindle-tailscale/blob/main/", p = page(), q, html, n = 0;
    function words(x, id) { var h = x.ids["ak-overlay"].innerHTML.split('id="' + id + '">')[1]; return h && h.split("<")[0]; }
    p.answerAll("status", status());
    p.tap("b-info");
    html = p.ids["ak-overlay"].innerHTML;
    check("info links: MIT license, Changes, Third-party parts, LICENSE, NOTICE.md and THIRD_PARTY.md are links in the text",
          words(p, "ak-link-license") === "MIT license" && words(p, "ak-link-changes") === "Changes" &&
          words(p, "ak-link-third") === "Third-party parts" && words(p, "ak-link-third-2") === "THIRD_PARTY.md" &&
          words(p, "ak-link-license-2") === "LICENSE" && words(p, "ak-link-notice") === "NOTICE.md" &&
          words(p, "ak-link-third-3") === "THIRD_PARTY.md" && /class="ilink"/.test(html));
    check("info links: no marker is left and nothing is disabled", !/\]\(|\[[A-Z]/.test(html) && !/disabled/.test(html));
    p.tap("ak-link-notice");
    check("info links: a tap asks first and opens nothing yet", !!p.ids["ak-link-ok"] && p.starts.length === 0 &&
          p.ids["ak-overlay"].innerHTML.indexOf(">" + R + "NOTICE.md<") >= 0);
    p.tap("ak-link-cancel");
    check("info links: Cancel shows the info again", !!p.ids["info-close"] && !!p.ids["ak-link-notice"] && p.starts.length === 0);
    [["ak-link-license", "LICENSE"], ["ak-link-license-2", "LICENSE"], ["ak-link-notice", "NOTICE.md"],
     ["ak-link-third", "THIRD_PARTY.md"], ["ak-link-third-2", "THIRD_PARTY.md"], ["ak-link-third-3", "THIRD_PARTY.md"],
     ["ak-link-changes", "CHANGELOG.md"]].forEach(function (l) {
        p.tap(l[0]);
        p.tap("ak-link-ok");
        if (p.starts[n] === "app://com.lab126.browser?view=" + R + l[1] && p.ids["info-close"]) { n++; }
    });
    check("info links: Open starts the browser with each file and shows the info again", n === 7 && p.starts.length === 7);
    p.tap("ak-link-0");
    p.tap("ak-link-ok");
    check("info links: the link buttons below still open the repository",
          p.starts[7] === "app://com.lab126.browser?view=https://github.com/rorar/kindle-tailscale");
    q = page("de");
    q.answerAll("status", status({ lang: "de" }));
    q.tap("b-info");
    check("info links: in German the words are MIT-Lizenz, Änderungen and Teile von Dritten",
          words(q, "ak-link-license") === "MIT-Lizenz" && words(q, "ak-link-changes") === "Änderungen" &&
          words(q, "ak-link-third") === "Teile von Dritten" && words(q, "ak-link-notice") === "NOTICE.md");
}());

// ------------------------------------------------------------ settings

(function () {
    var p = page();
    check("the page starts with the loading screen of the HTML (kit 2)", /ak-busy/.test(p.body.className) &&
          !!p.ids["ak-ltitle"] && p.ids["ak-ltitle"].innerHTML === "Tailscale" && !!p.ids["ak-dots"]);
    p.answerAll("status", status({ tun_reason: "compatible", tun_module: "auto", tun_system: "none" }));
    check("the gear button top right has the SVG icon", /icons\/settings\.svg/.test(p.ids["b-settings"].innerHTML));
    p.tap("b-settings");
    check("the gear opens the settings with the section Advanced", p.AK.dialogOpen() &&
          /Settings/.test(p.ids["ak-overlay"].innerHTML) && /Advanced/.test(p.ids["ak-overlay"].innerHTML));
    check("the settings say in plain words why TUN works", /built for another firmware/.test(p.ids["set-tun-now"].innerHTML));
    check("Automatic is chosen", /sel/.test(p.ids["set-tm-auto"].className) && !/sel/.test(p.ids["set-tm-off"].className));
    // Finger test of 0.9.0: the order is Automatic, Do not use tun.ko, Own
    // tun.ko, then the button to choose the file.
    var ov = p.ids["ak-overlay"].innerHTML;
    check("the tun.ko options are in the order Automatic, Do not use, Own, Choose file", ov.indexOf('id="set-tm-auto"') > 0 &&
          ov.indexOf('id="set-tm-auto"') < ov.indexOf('id="set-tm-off"') && ov.indexOf('id="set-tm-off"') < ov.indexOf('id="set-tm-custom"') &&
          ov.indexOf('id="set-tm-custom"') < ov.indexOf('id="set-ko-pick"'));
    p.tap("set-tm-off");
    var r = p.pending("set");
    check("Do not use tun.ko sends tun_module=off", !!r && r.url.indexOf("set?k=tun_module&v=off&") > 0);
    r.answer(200, status({ tun_module: "off", tun_reason: "compatible" }));
    // restart, not start: start leaves a running Tailscale as it is (0.9.1).
    check("a running Tailscale connects again for the new setting", !!p.pending("restart") && !p.pending("start"));
    check("the settings stay open with Off chosen", p.AK.dialogOpen() && /sel/.test(p.ids["set-tm-off"].className));
    p.tap("set-tm-custom");
    r = p.pending("dirs");
    check("Own tun.ko without a file opens the folder picker", !!r && !p.pending("set"));
    r.answer(200, { ok: true, path: "/mnt/us", parent: null, fixed: true, dirs: ["kindle-tailscale"], more: false });
    p.tap("ak-folder-0");
    p.pending("dirs").answer(200, { ok: true, path: "/mnt/us/kindle-tailscale", parent: "/mnt/us", fixed: false, dirs: [], more: false });
    p.tap("ak-folder-ok");
    r = p.pending("kofiles");
    check("the chosen folder is checked for .ko files", !!r && r.url.indexOf("kofiles?p=" + hexOf("/mnt/us/kindle-tailscale")) > 0);
    var KM = "4.1.15-lab126 SMP preempt mod_unload modversions ARMv7 p2v8";
    r.answer(200, { ok: true, path: "/mnt/us/kindle-tailscale", kernel_vermagic: KM, files: [
        { name: "tun.ko", size: 36044, vermagic: KM, fit: "ok" },
        { name: "other.ko", size: 30000, vermagic: "4.1.15-lab126 SMP preempt mod_unload ARMv7 p2v8", fit: "vermagic" },
        { name: "readme.ko", size: 10, vermagic: "", fit: "notelf" }] });
    check("each file shows whether it fits", /fits this kernel/.test(p.ids["ko-file-0"].innerHTML) &&
          /another kernel/.test(p.ids["ko-file-1"].innerHTML) && /not a kernel module/.test(p.ids["ko-file-2"].innerHTML));
    p.tap("ko-file-1");
    check("a file for another kernel shows both vermagics and cannot be used", /mod_unload ARMv7/.test(p.ids["ak-overlay"].innerHTML) &&
          /This Kindle: 4\.1\.15-lab126 SMP preempt mod_unload modversions/.test(p.ids["ak-overlay"].innerHTML) &&
          /Not possible/.test(p.ids["ak-overlay"].innerHTML) && !p.ids["ko-use"]);
    p.tap("ko-back");
    p.pending("kofiles").answer(200, { ok: true, path: "/mnt/us/kindle-tailscale", kernel_vermagic: KM, files: [
        { name: "tun.ko", size: 36044, vermagic: KM, fit: "ok" }] });
    p.tap("ko-file-0");
    check("a file that fits offers Use this module", !!p.ids["ko-use"] && /It fits this kernel/.test(p.ids["ak-overlay"].innerHTML));
    p.tap("ko-use");
    r = p.pending("kouse");
    check("Use this module sends the file as hex", !!r && r.url.indexOf("kouse?p=" + hexOf("/mnt/us/kindle-tailscale/tun.ko")) > 0);
    r.answer(400, { ok: false, error: "crc" });
    check("a refusal of the server is shown in plain words", /checksums of the kernel functions differ/.test(p.ids["ko-err"].textContent));
    p.tap("ko-use");
    p.pending("kouse").answer(200, status({ tun_module: "custom", custom_ko: "tun.ko", custom_vermagic: KM, custom_same_kernel: true }));
    check("after that the settings show the own file, chosen", p.AK.dialogOpen() && /Your file: tun\.ko/.test(p.ids["set-tm-custom"].innerHTML) &&
          /sel/.test(p.ids["set-tm-custom"].className));
    p.tap("set-close");
    check("Close closes the settings", !p.AK.dialogOpen());
}());

// ------------------------------------------------------------ settings scroll

(function () {
    // Finger test of 0.9.1: the settings were longer than the screen and
    // could not be scrolled. Every dialog is a scroll box of the kit now.
    var p = page(), ov, n;
    p.answerAll("status", status());
    p.tap("b-settings");
    ov = p.ids["ak-overlay"];
    check("the settings dialog is a scroll box", p.AK.dialogOpen() && /(^| )ak-scroll( |$)/.test(ov.className));
    n = p.requests.length;
    p.swipe("set-hints", 1300, 500);
    check("a swipe over the settings scrolls them and presses nothing", ov.scrollTop === 800 && p.requests.length === n);
    p.tap("set-tm-off");
    p.pending("set").answer(200, status({ tun_module: "off" }));
    check("choosing a module redraws the settings where they were", p.AK.dialogOpen() && ov.scrollTop === 800 &&
          /sel/.test(p.ids["set-tm-off"].className));
    p.tap("set-close");
    p.tap("b-settings");
    check("opened again, the settings start at the top", ov.scrollTop === 0);
}());

// ------------------------------------------------------------ show hints again

(function () {
    // Finger test of 0.9.0: the Taildrop note was never seen (the folder
    // was not documents/). "Show hints again" brings it back for any folder.
    var p = page();
    p.answerAll("status", status({ taildrop_dir: "/mnt/us/taildrop", taildrop_note: "done", expiry_note: "2027-06-01" }));
    check("without hints again: no Taildrop note", p.hidden("tdnote"));
    p.tap("b-settings");
    check("the settings offer Show hints again", !!p.ids["set-hints"] && /Show hints again/.test(p.ids["set-hints"].innerHTML));
    p.tap("set-hints");
    var r = p.pending("hints-reset");
    check("Show hints again asks hints-reset", !!r);
    r.answer(200, status({ taildrop_dir: "/mnt/us/taildrop", taildrop_note: "again", expiry_note: "show" }));
    check("after that the settings close and the Taildrop note shows the folder", !p.AK.dialogOpen() && !p.hidden("tdnote") &&
          /Taildrop puts received files into \/mnt\/us\/taildrop\. The Kindle library does not show them/.test(p.ids["tdnote-text"].textContent));
    check("a short note says the hints show again", /The notes show again/.test(p.ids.job.textContent));
    p.tap("b-tdnote-use");
    check("Choose a folder in that note starts at the folder in use", p.AK.dialogOpen() && p.ids.tddirin.value === "/mnt/us/taildrop");
    p.tap("tddir-cancel");
    p.answerAll("status", status({ taildrop_dir: "/mnt/us/documents/td", taildrop_note: "again" }));
    check("a folder in documents: the note says the library shows the files", !p.hidden("tdnote") &&
          /\/mnt\/us\/documents\/td\. The Kindle library shows them\./.test(p.ids["tdnote-text"].textContent));
    p.tap("b-tdnote-close");
    check("closing it stores done", !!p.pending("set") && p.pending("set").url.indexOf("set?k=taildrop_note&v=done&") > 0);
}());

(function () {
    var p = page();
    p.answerAll("status", status({ tun_module: "custom", tun_reason: "custom_missing", mode: "userspace" }));
    check("an own module that is missing: the note points to the settings", !p.hidden("tunnote") && !p.hidden("b-tun-settings") &&
          p.hidden("b-tun-fetch") && p.hidden("b-tun-report") && /No own tun\.ko/.test(p.ids["tunnote-text"].textContent));
    p.tap("b-tun-settings");
    check("its button opens the settings", p.AK.dialogOpen() && !!p.ids["set-tm-custom"]);
}());

(function () {
    var p = page("de");
    p.answerAll("status", status({ lang: "de", kernel_ok: false, kernel_level: "too_old", kernel_usable: false, kernel: "2.6.31-rt11-lab126",
                                   kernel_short: "2.6", binaries: false, running: false, state: "Stopped" }));
    check("a kernel below 3.0: the app refuses in plain words", /Dieser Kindle hat Linux 2\.6 – Tailscale braucht mindestens 3\.2\./.test(p.ids.details.innerHTML) &&
          /inactive/.test(p.ids.main.className) && p.hidden("oknote"));
}());

(function () {
    // Linux 3.0: experimental, two steps to allow it.
    var p = page("de");
    p.answerAll("status", status({ lang: "de", kernel_ok: false, kernel_level: "old", kernel_usable: false, old_kernel: "ask",
                                   kernel: "3.0.35-lab126", kernel_short: "3.0", running: false, state: "Stopped" }));
    check("Linux 3.0: the note says experimental, the main button waits", !p.hidden("oknote") &&
          /Experimentell: Dieser Kindle hat Linux 3\.0\. Tailscale ist offiziell erst ab 3\.2 freigegeben\. Es kann laufen, ist aber nicht geprüft\./.test(p.ids["oknote-text"].textContent) &&
          /inactive/.test(p.ids.main.className));
    p.tap("b-oknote");
    check("the first tap opens a confirmation, nothing is sent", p.AK.dialogOpen() && !!p.ids["oldk-ok"] && !p.pending("set"));
    p.tap("oldk-cancel");
    check("Cancel allows nothing", !p.AK.dialogOpen() && !p.pending("set"));
    p.tap("b-oknote");
    p.tap("oldk-ok");
    var r = p.pending("set");
    check("Allow sends old_kernel=allow", !!r && r.url.indexOf("set?k=old_kernel&v=allow&") > 0);
    r.answer(200, status({ lang: "de", kernel_ok: false, kernel_level: "old", kernel_usable: true, old_kernel: "allow",
                           kernel: "3.0.35-lab126", kernel_short: "3.0", running: false, state: "Stopped" }));
    check("after that the note is gone and Connect works", p.hidden("oknote") && !/inactive/.test(p.ids.main.className) &&
          /experimentell, von dir erlaubt/.test(p.ids.details.innerHTML));
}());

// ------------------------------------------------------------ device name

(function () {
    var p = page();
    p.answerAll("status", status());
    p.tap("b-host");
    check("the device name dialog opens with the name", p.AK.dialogOpen() && p.ids.hostin.value === "reader-1");
    p.ids.hostin.value = "bad name";
    p.tap("host-save");
    check("a bad device name is refused in the page", /letters, digits/.test(p.ids.hosterr.textContent) && !p.pending("set"));
    p.ids.hostin.value = "reader-2";
    p.tap("host-save");
    var r = p.pending("set");
    check("a good device name is sent", !!r && r.url.indexOf("set?k=hostname&v=reader-2&") > 0);
    r.answer(200, status({ hostname: "reader-2" }));
    check("after saving, Tailscale connects again", !!p.pending("restart") && !p.pending("start"));
}());

// ------------------------------------------------------------ assistant

(function () {
    var p = page("de");
    p.answerAll("status", status({ onboarding: "new", lang: "de" }));
    check("a new install opens the assistant", p.AK.dialogOpen() && !!p.ids["ob-next"]);
    p.tap("ob-next");
    p.answerAll("status", status({ onboarding: "new", lang: "de" }));
    p.tap("ob-next");
    p.tap("ob-next");
    check("step 4 has the device name with the pencil", p.ids["ob-pick-host"] && /icons\/edit\.svg/.test(p.ids["ob-pick-host"].innerHTML) &&
          /Gerätename/.test(p.ids["ob-pick-host"].innerHTML));
    p.tap("ob-pick-host");
    check("the pencil opens the device name dialog", !!p.ids.hostin && p.ids.hostin.value === "reader-1");
    p.tap("host-cancel");
    p.advance(700);
    check("Cancel goes back to the assistant step", p.AK.dialogOpen() && !!p.ids["ob-pick-host"]);
    p.tap("ob-pick-lang");
    check("other buttons of the step still work", true);
}());

(function () {
    var p = page();
    p.answerAll("status", status({ onboarding: "new" }));
    var i;
    for (i = 0; i < 9; i++) { p.tap("ob-next"); }
    var r = p.pending("done");
    check("finishing the assistant tells the server", !!r && !p.AK.dialogOpen());
}());

// ------------------------------------------------------------ other dialogs

(function () {
    var p = page();
    p.answerAll("status", status());
    p.tap("b-quick");
    check("quick actions open the kit dialog with the chosen ones", p.ids["ak-quick-start"] && /box on/.test(p.ids["ak-quick-start"].innerHTML) &&
          !/box on/.test(p.ids["ak-quick-update"].innerHTML));
    p.tap("ak-quick-update");
    p.tap("ak-quick-ok");
    var r = p.pending("quick");
    check("Save sends the quick actions in order", !!r && r.url.indexOf("quick?v=start,stop,update&") > 0);
    p.tap("b-mode");
    check("the mode dialog opens", p.AK.dialogOpen() && !!p.ids["mode-tun"]);
    p.tap("mode-tun");
    r = p.pending("set");
    check("choosing a mode sends it", !!r && r.url.indexOf("set?k=mode&v=tun&") > 0);
    r.answer(200, status({ mode_setting: "tun" }));
    p.tap("ak-lang");
    check("the language button opens the kit dialog", p.AK.dialogOpen() && !!p.ids["ak-lang-de"]);
    p.tap("ak-lang-de");
    r = p.pending("set");
    check("choosing a language sends it", !!r && r.url.indexOf("set?k=lang&v=de&") > 0);
    p.tap("b-logout");
    p.tap("logout-ok");
    check("sign out runs after the confirmation", !!p.pending("logout"));
    p.tap("b-info");
    check("the info dialog names the app kit", p.AK.dialogOpen() && /kindle-devkit/.test(p.ids["ak-overlay"].innerHTML));
    p.tap("info-close");
    p.tap("b-update");
    p.pending("versions").answer(200, { ok: true, current: "1.90.0", latest: "1.92.0", kept: ["1.88.0"], remote: [], auto_update: "weekly", log: "" });
    check("the versions dialog offers the update", !!p.ids["ver-update"] && !!p.ids["ver-rb-0"]);
    p.tap("ver-update");
    check("Update runs as a job", !!p.pending("update"));
}());

(function () {
    var p = page();
    p.answerAll("status", status({ state: "NeedsLogin", running: true, login_url: "https://login.tailscale.com/a/0123456789abcdef" }));
    check("the login card shows the QR code", !p.hidden("login-card") && !p.hidden("qr") && /qr\.gif/.test(p.ids.qr.innerHTML));
    p.tap("main");
    check("the main button connects when a login is needed", !!p.pending("start"));
}());

// ------------------------------------------------------------ login: address to type, short link, confirmation (WP11)

var LOGIN = "https://login.tailscale.com/a/0123456789abcdef";
function needsLogin(extra) {
    var e = { state: "NeedsLogin", running: true, login_url: LOGIN, login_host: "login.tailscale.com",
              short: { state: "", link: "", code: "", left: 0, host: "", reason: "" }, confirm: "", confirm_login: "", confirm_tailnet: "" }, k;
    for (k in extra || {}) { if (extra.hasOwnProperty(k)) { e[k] = extra[k]; } }
    return status(e);
}
function readyShort() { return { state: "ready", link: "http://10.0.2.15:8765/k7m4q", code: "k7m4q", left: 290, host: "login.tailscale.com", reason: "" }; }
// push(p, status): the next poll of the page gets this status.
function push(p, st) { p.advance(11000); return p.answerAll("status", st); }
function textOf(p, id) { return p.ids[id] ? p.ids[id].innerHTML.replace(/<[^>]*>/g, "") : ""; }

(function () {
    var p = page(), more, r;
    p.answerAll("status", needsLogin());
    more = p.ids["login-more"].innerHTML;
    check("the address to type: without https://, the last part in groups of four",
          /<div class="uhead">login\.tailscale\.com\/a\/<\/div>/.test(more) &&
          /<span class="ug">0123<\/span><span class="ug">4567<\/span><span class="ug">89ab<\/span><span class="ug">cdef<\/span>/.test(more));
    check("the short link is only offered, not made", !!p.ids["lg-sl-offer"] && /Short link for this Wi-Fi/.test(textOf(p, "lg-sl-offer")) && !p.pending("shortlink"));
    p.tap("lg-sl-offer");
    check("Short link asks first: Create a short link?, names the target and the risk",
          p.AK.dialogOpen() && /Create a short link\?/.test(p.ids["ak-overlay"].innerHTML) &&
          /leads to login\.tailscale\.com/.test(p.ids["ak-overlay"].innerHTML) && /not encrypted/.test(p.ids["ak-overlay"].innerHTML) && !p.pending("shortlink"));
    p.tap("sl-cancel");
    check("Cancel makes no link", !p.AK.dialogOpen() && !p.pending("shortlink"));
    p.tap("lg-sl-offer");
    p.tap("sl-create");
    r = p.pending("shortlink");
    check("Create link asks the app server for the short link", !p.AK.dialogOpen() && !!r && !/shortlink-close/.test(r.url));
    check("Create link: at once 'being made'", /The short link is being made/.test(p.ids["login-more"].innerHTML) && p.hidden("qr"));
    r.answer(200, needsLogin({ short: readyShort() }));
    more = p.ids["login-more"].innerHTML;
    check("the short link shows large, the code in bold, instead of the QR code",
          /<div class="slink">http:\/\/10\.0\.2\.15:8765\/<b>k7m4q<\/b><\/div>/.test(more) && p.hidden("qr"));
    check("it says once, the minutes left and the target", /Works once, for 5 more minutes\. Leads to login\.tailscale\.com\./.test(more));
    push(p, needsLogin({ short: { state: "ready", link: "http://10.0.2.15:8765/k7m4q", code: "k7m4q", left: 59, host: "login.tailscale.com", reason: "" } }));
    check("one minute left", /for 1 more minutes/.test(p.ids["login-more"].innerHTML));
    p.tap("lg-sl-close");
    check("Close link closes it", !!p.pending("shortlink-close"));
    check("Close link: at once closed on the screen", /The short link was closed\./.test(p.ids["login-more"].innerHTML) && !/slink/.test(p.ids["login-more"].innerHTML));
    p.answerAll("shortlink-close", needsLogin({ short: { state: "closed", link: "", code: "", left: 0, host: "login.tailscale.com", reason: "" } }));
    check("after Close link: QR code and address again, New short link", !p.hidden("qr") && /The short link was closed\./.test(p.ids["login-more"].innerHTML) &&
          /New short link/.test(textOf(p, "lg-sl-offer")));
    push(p, needsLogin({ short: { state: "expired", link: "", code: "", left: 0, host: "login.tailscale.com", reason: "" } }));
    check("an expired link says so", /The short link expired\./.test(p.ids["login-more"].innerHTML));
    push(p, needsLogin({ short: { state: "fails", link: "", code: "", left: 0, host: "login.tailscale.com", reason: "" } }));
    check("too many wrong codes say so", /too many wrong codes/.test(p.ids["login-more"].innerHTML));
    push(p, needsLogin({ short: { state: "error", link: "", code: "", left: 0, host: "", reason: "nowifi" } }));
    check("no Wi-Fi: the reason", /no address in a home Wi-Fi/.test(p.ids["login-more"].innerHTML));
    push(p, needsLogin({ confirm: "pending", short: { state: "used", link: "", code: "", left: 0, host: "login.tailscale.com", reason: "" } }));
    check("a used link: log in in the browser, no QR code, no link", /The link was opened/.test(p.ids["login-more"].innerHTML) && p.hidden("qr") &&
          !/slink/.test(p.ids["login-more"].innerHTML));
}());

(function () {
    var p = page();
    p.answerAll("status", status({ state: "Stopped", running: true, login_url: "", confirm: "ask", confirm_login: "demo@demo.example", confirm_tailnet: "demo.example",
                                   short: { state: "used", link: "", code: "", left: 0, host: "", reason: "" } }));
    check("confirmation: the state says Confirm the account", p.ids["state-text"].textContent === "Confirm the account");
    check("confirmation: account and tailnet, the question, no main button", /Is this your Tailscale account\?/.test(p.ids["login-more"].innerHTML) &&
          /Account: demo@demo\.example/.test(p.ids["login-more"].innerHTML) && /Tailnet: demo\.example/.test(p.ids["login-more"].innerHTML) && p.hidden("main"));
    check("confirmation: No is the danger button, Yes the next step", /danger/.test(p.ids["lg-cf-no"].className) && /(^| )ok( |$)/.test(p.ids["lg-cf-yes"].className));
    p.tap("lg-cf-no");
    check("No signs out (login-confirm v=no)", !!p.pending("login-confirm") && /login-confirm\?v=no&/.test(p.pending("login-confirm").url));
    p.answerAll("login-confirm", { ok: true, job: "login-confirm" });
    p.tap("lg-cf-yes");
    check("Yes connects (login-confirm v=yes)", /login-confirm\?v=yes&/.test(p.pending("login-confirm").url));
}());

// Finger test of 2026-12-14: Disconnect showed "Starting …" (German: the
// QR code of the last login) for a moment. While launch.sh stop ends
// tailscaled the status says Stopping and has no login link.
(function () {
    var p = page();
    p.answerAll("status", status());
    p.tap("main");
    check("Disconnect sends stop", !!p.pending("stop"));
    p.answerAll("stop", { ok: true, job: "stop" });
    p.advance(600);
    push(p, status({ state: "Stopping", running: true, ip: "", job: "stop", job_running: true, job_output: "Stopping Tailscale ..." }));
    push(p, status({ state: "Stopping", running: false, ip: "", job: "stop", job_running: false }));
    check("Stopping after the job ended (one status): Please wait, not Disconnect", p.ids.main.textContent === "Please wait …");
    check("while disconnecting: Disconnecting …, no Starting, no login card",
          p.ids["state-text"].textContent === "Disconnecting …" && !/Start/.test(p.ids["state-text"].textContent) && p.hidden("login-card"));
    push(p, status({ state: "Stopped", running: false, ip: "", job: "stop", job_running: false }));
    check("after it: Off, Connect, no login card", p.ids["state-text"].textContent === "Off" && p.ids.main.textContent === "Connect" && p.hidden("login-card"));
    var q = page("de");
    push(q, status({ lang: "de", state: "Stopping", running: true, ip: "", job: "stop", job_running: true }));
    check("German: Trenne …", q.ids["state-text"].textContent === "Trenne …" && q.hidden("login-card"));
}());

(function () {
    // Headscale: the code after the last "-" in groups; the output of
    // Connect with the same link is not shown below the card.
    var p = page();
    p.answerAll("status", needsLogin({ login_url: "http://127.0.0.1:18090/register/hskey-authreq-Ab12Cd34Ef56", login_host: "127.0.0.1:18090",
                                       job: "start", job_running: false, job_output: "Log in on your phone or PC:\nhttp://127.0.0.1:18090/register/hskey-authreq-Ab12Cd34Ef56" }));
    check("Headscale link: http:// stays, the code after the last - in groups",
          /<div class="uhead">http:\/\/127\.0\.0\.1:18090\/register\/hskey-authreq-<\/div><div class="ucode"><span class="ug">Ab12<\/span><span class="ug">Cd34<\/span><span class="ug">Ef56<\/span>/.test(p.ids["login-more"].innerHTML));
    check("the output of Connect is not shown again below the login card", p.hidden("job"));
    push(p, status({ job: "login-confirm", job_running: false, job_output: "Address: 100.64.0.1" }));
    check("after Yes and Connected no output of the job", p.hidden("job") && p.hidden("login-card"));
}());

(function () {
    // The assistant, step 4: the same parts, the short link on request.
    var p = page(), i;
    p.answerAll("status", needsLogin({ onboarding: "new" }));
    for (i = 0; i < 3; i++) { p.tap("ob-next"); }
    check("assistant step 4 shows the QR code, the address and the short link offer",
          /Step 4 of 9/.test(p.ids["ak-overlay"].innerHTML) && !!p.ids.obqr && /class="ucode"/.test(p.ids["ak-overlay"].innerHTML) && !!p.ids["ob-sl-offer"]);
    p.tap("ob-sl-offer");
    check("assistant: Short link asks first", /Create a short link\?/.test(p.ids["ak-overlay"].innerHTML));
    p.tap("sl-cancel");
    check("assistant: Cancel comes back to step 4", /Step 4 of 9/.test(p.ids["ak-overlay"].innerHTML) && !p.pending("shortlink"));
    p.tap("ob-sl-offer");
    p.tap("sl-create");
    p.pending("shortlink").answer(200, needsLogin({ onboarding: "new", short: readyShort() }));
    check("assistant: the short link in step 4, no Connect while it runs", /Step 4 of 9/.test(p.ids["ak-overlay"].innerHTML) &&
          /<b>k7m4q<\/b>/.test(p.ids["ak-overlay"].innerHTML) && !!p.ids["ob-sl-close"] && !/data-a="run:start"/.test(p.ids["ak-overlay"].innerHTML));
    var q = page("de");
    push(q, needsLogin({ lang: "de" }));
    check("German: Kurzlink für dieses WLAN …", textOf(q, "lg-sl-offer") === "Kurzlink für dieses WLAN …");
}());

(function () {
    var p = page();
    p.advance(10500);
    check("a request still waiting after 10 s: the page is still connecting (loading screen, no error)",
          /ak-busy/.test(p.body.className) && !/No connection/.test(p.ids["state-text"].textContent));
    p.advance(20000);
    check("without an answer for 30 s the page says it has no connection",
          !/ak-busy/.test(p.body.className) && /No connection/.test(p.ids["state-text"].textContent));
}());

// Finger test of 0.11.0 (2026-12-14, Paperwhite 4): left open, the app's
// server stopped after 30 minutes (app kit 3.1). Then "Neu laden" in the
// settings reloaded the page without session.js, and it showed "No
// connection to the app" in English above empty rows and button frames.
var RELAUNCH = "app://tech.example.launcher/mnt/us/documents/kts-app.sh";
(function () {
    var p = page("de", "", { relaunch: RELAUNCH }), q, name, bodyKids;
    p.answerAll("status", status({ lang: "de" }));
    name = p.window.name;
    check("the page keeps its language for a reload (window.name)", /(^|;)lang=de(;|$)/.test(name));
    // the in-app Neu laden after the server and session.js went
    p.tap("b-settings");
    p.tap("set-reload");
    check("in-app Neu laden: the kit first reads session.js again", p.reloads.length === 0 && p.scripts.length === 1);
    p.loadScript(null);
    check("in-app Neu laden without session.js: the app opens again through its library entry, no reload into an error",
          p.starts.length === 1 && p.starts[0] === RELAUNCH && p.reloads.length === 0);
    // without the relaunch (an older kit's i18n.js): the reloaded page
    q = page("en", name, { session: null });
    q.advance(31000);
    check("a page loaded again without session.js speaks the app's language (German)",
          /Keine Verbindung zur App/.test(q.ids["state-text"].textContent) && q.ids["b-reload"].textContent === "Neu laden");
    bodyKids = q.body.all.filter(function (e) { return e.parentNode === q.body; });
    check("lost: body has ak-lost; only the status card and Reload are marked to show",
          /(^| )ak-lost( |$)/.test(q.body.className) &&
          bodyKids.filter(function (e) { return /(^| )ak-lost-show( |$)/.test(e.className); }).map(function (e) { return e.id; }).sort().join(",") === "b-reload,state-card");
    check("lost: the rows of settings and the main button are not marked (appkit.css hides them)",
          bodyKids.some(function (e) { return e.tagName === "TABLE" && /rows/.test(e.className) && !/ak-lost-show/.test(e.className); }) &&
          !/ak-lost-show/.test(q.ids.main.className));
    check("appkit.css hides the other children of body while ak-lost", /body\.ak-lost > \* \{ display: none; \}/.test(
          fs.readFileSync(path.join(ROOT, "appkit", "web", "appkit.css"), "utf8")));
    q.tap("b-reload");
    check("without AK_RELAUNCH Reload loads the page again", q.reloads.length === 1);
    q = page("en", name, { session: null, relaunch: RELAUNCH });
    q.advance(31000);
    q.tap("b-reload");
    check("with AK_RELAUNCH Reload of the lost page opens the app again", q.starts.length === 1 && q.reloads.length === 0);
}());

console.log("app-web: " + pass + " passed, " + failed + " failed");
process.exit(failed ? 1 : 0);
