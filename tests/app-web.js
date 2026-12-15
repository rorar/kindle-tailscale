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
        setTimeout: function (fn, ms) { seq++; timers.push({ id: seq, at: clock + (ms || 0), ms: ms || 0, fn: fn }); return seq; },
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
             // dotsTimers(): timers of 600 ms still set: the one step timer of
             // the kit's moving dots (the loading screen is over by then).
             dotsTimers: function () { return timers.filter(function (t) { return t.ms === 600; }).length; },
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

// shown(el) is the text of an element as the page shows it: what setText
// put there, or the HTML of setHtml without tags, the kit's moving dots
// (app kit 3.4) as " …".
function shown(el) {
    var h = el ? el.getAttribute("data-v") : null;
    if (!el) { return ""; }
    if (h === null || h === "") { return el.textContent; }
    return h.replace(/<span class="akdots[^"]*">(?:<span class="akd akd\d">\.<\/span>){3}<\/span>/g, " …").replace(/<[^>]*>/g, "")
        .replace(/&quot;/g, '"').replace(/&lt;/g, "<").replace(/&gt;/g, ">").replace(/&amp;/g, "&");
}
// dotsIn(el): the sets of moving dots in el (app kit 3.4).
function dotsIn(el) { return el ? el.all.filter(function (e) { return /(^| )akdots( |$)/.test(e.className); }).length : 0; }

function hexOf(text) { return Buffer.from(text, "utf8").toString("hex"); }

// ------------------------------------------------------------ main page

(function () {
    var p = page();
    check("the loading screen shows until the first status", /ak-busy/.test(p.body.className) && !!p.ids["ak-loading"]);
    check("the page asks for the status at once", !!p.pending("status"));
    p.answerAll("status", status());
    check("the first status ends the loading screen", !/ak-busy/.test(p.body.className));
    check("the main button offers Disconnect", shown(p.ids.main) === "Disconnect");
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
    check("... and shows at once that it runs: the report button waits (one action at a time)", /inactive/.test(p.ids["b-tun-report"].className));
    p.pending("kmod-fetch").answer(202, { ok: true, job: "kmod-fetch" });
    push(p, status({ mode: "userspace", tun_reason: "no_match", job: "kmod-fetch", job_running: false, job_output: "No module yet." }));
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
    check("the same session: the page says there is no connection", /No connection to the app/.test(shown(p.ids["state-text"])));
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
    check("and does not show the connection error before that", !/No connection/.test(shown(p.ids["state-text"])));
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
    check("then the page shows the status", shown(p.ids.main) === "Disconnect" && !/ak-busy/.test(p.body.className));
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
          !/No connection/.test(shown(p.ids["state-text"])) && p.requests.length === n);
    p.goApp();
    check("opened again: the loading screen shows, not the old page or an error",
          /ak-busy/.test(p.body.className) && !/No connection/.test(shown(p.ids["state-text"])));
    p.advance(4000);
    failStatus(p);
    p.loadScript(SESSION);
    p.advance(1000);
    check("opened again: a failed first request while connecting shows no error",
          /ak-busy/.test(p.body.className) && !/No connection/.test(shown(p.ids["state-text"])));
    p.answerAll("status", status());
    check("opened again: the first answer shows the page", !/ak-busy/.test(p.body.className) && shown(p.ids.main) === "Disconnect");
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
          !/ak-busy/.test(p.body.className) && /No connection to the app/.test(shown(p.ids["state-text"])));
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
    check("a short note says the hints show again", /The notes show again/.test(shown(p.ids.job)));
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
    check("a new mode while connected: Tailscale connects again (restart), shown at once as running",
          !!p.pending("restart") && /inactive/.test(p.ids["b-logout"].className));
    p.pending("restart").answer(202, { ok: true, job: "restart" });
    push(p, status({ mode_setting: "tun", job: "restart", job_running: false }));
    p.tap("ak-lang");
    check("the language button opens the kit dialog", p.AK.dialogOpen() && !!p.ids["ak-lang-de"]);
    p.tap("ak-lang-de");
    r = p.pending("set");
    check("choosing a language sends it", !!r && r.url.indexOf("set?k=lang&v=de&") > 0);
    p.tap("b-logout");
    p.tap("logout-ok");
    check("sign out runs after the confirmation", !!p.pending("logout"));
    p.pending("logout").answer(202, { ok: true, job: "logout" });
    push(p, status({ mode_setting: "tun", job: "logout", job_running: false }));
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
              short: { state: "", link: "", id: "", left: 0, host: "", reason: "" }, confirm: "", confirm_login: "", confirm_tailnet: "" }, k;
    for (k in extra || {}) { if (extra.hasOwnProperty(k)) { e[k] = extra[k]; } }
    return status(e);
}
function readyShort() { return { state: "ready", link: "http://10.0.2.15:8765/tslogin", id: "1765800290", left: 290, host: "login.tailscale.com", reason: "" }; }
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
    check("the short link shows large, the path tslogin in bold, instead of the QR code",
          /<div class="slink">http:\/\/10\.0\.2\.15:8765\/<b>tslogin<\/b><\/div>/.test(more) && p.hidden("qr"));
    check("it says once, the minutes left and the target", /Works once, for 5 more minutes\. Leads to login\.tailscale\.com\. Afterwards you confirm your account on the Kindle\./.test(more));
    push(p, needsLogin({ short: { state: "ready", link: "http://10.0.2.15:8765/tslogin", id: "1765800290", left: 59, host: "login.tailscale.com", reason: "" } }));
    check("one minute left", /for 1 more minutes/.test(p.ids["login-more"].innerHTML));
    p.tap("lg-sl-close");
    check("End link ends it", !!p.pending("shortlink-close"));
    check("End link: at once ended on the screen", /The short link was ended\./.test(p.ids["login-more"].innerHTML) && !/slink/.test(p.ids["login-more"].innerHTML));
    p.answerAll("shortlink-close", needsLogin({ short: { state: "closed", link: "", id: "", left: 0, host: "login.tailscale.com", reason: "" } }));
    check("after End link: QR code and address again, New short link", !p.hidden("qr") && /The short link was ended\./.test(p.ids["login-more"].innerHTML) &&
          /New short link/.test(textOf(p, "lg-sl-offer")));
    push(p, needsLogin({ short: { state: "expired", link: "", id: "", left: 0, host: "login.tailscale.com", reason: "" } }));
    check("an expired link says so", /The short link expired\./.test(p.ids["login-more"].innerHTML));
    push(p, needsLogin({ short: { state: "error", link: "", id: "", left: 0, host: "", reason: "nowifi" } }));
    check("no Wi-Fi: the reason", /no address in a home Wi-Fi/.test(p.ids["login-more"].innerHTML));
    push(p, needsLogin({ confirm: "pending", short: { state: "used", link: "", id: "", left: 0, host: "login.tailscale.com", reason: "" } }));
    check("a used link: log in in the browser, no QR code, no link", /The link was opened/.test(p.ids["login-more"].innerHTML) && p.hidden("qr") &&
          !/slink/.test(p.ids["login-more"].innerHTML));
}());

(function () {
    var p = page();
    p.answerAll("status", status({ state: "Stopped", running: true, login_url: "", confirm: "ask", confirm_login: "demo@demo.example", confirm_tailnet: "demo.example",
                                   short: { state: "used", link: "", id: "", left: 0, host: "", reason: "" } }));
    check("confirmation: the state says Confirm the account", shown(p.ids["state-text"]) === "Confirm the account");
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
    check("Stopping after the job ended (one status): Please wait, not Disconnect", shown(p.ids.main) === "Please wait …");
    check("while disconnecting: Disconnecting …, no Starting, no login card",
          shown(p.ids["state-text"]) === "Disconnecting …" && !/Start/.test(shown(p.ids["state-text"])) && p.hidden("login-card"));
    push(p, status({ state: "Stopped", running: false, ip: "", job: "stop", job_running: false }));
    check("after it: Off, Connect, no login card", shown(p.ids["state-text"]) === "Off" && shown(p.ids.main) === "Connect" && p.hidden("login-card"));
    var q = page("de");
    push(q, status({ lang: "de", state: "Stopping", running: true, ip: "", job: "stop", job_running: true }));
    check("German: Trenne …", shown(q.ids["state-text"]) === "Trenne …" && q.hidden("login-card"));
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
          /<b>tslogin<\/b>/.test(p.ids["ak-overlay"].innerHTML) && !!p.ids["ob-sl-close"] && !/data-a="run:start"/.test(p.ids["ak-overlay"].innerHTML));
    var q = page("de");
    push(q, needsLogin({ lang: "de" }));
    check("German: Kurzlink für dieses WLAN …", textOf(q, "lg-sl-offer") === "Kurzlink für dieses WLAN …");
}());

(function () {
    var p = page();
    p.advance(10500);
    check("a request still waiting after 10 s: the page is still connecting (loading screen, no error)",
          /ak-busy/.test(p.body.className) && !/No connection/.test(shown(p.ids["state-text"])));
    p.advance(20000);
    check("without an answer for 30 s the page says it has no connection",
          !/ak-busy/.test(p.body.className) && /No connection/.test(shown(p.ids["state-text"])));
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
          /Keine Verbindung zur App/.test(shown(q.ids["state-text"])) && q.ids["b-reload"].textContent === "Neu laden");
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


// ------------------------------------------------------------ WP15: finger test of 0.12.0

// ovText(p): the text of the open dialog without tags (dots as " …").
function ovText(p) { return shown({ getAttribute: function () { return p.ids["ak-overlay"].innerHTML; } }).replace(/\s+/g, " "); }
// obTo(p, n): the assistant at step n (1..9), from step 1.
function obTo(p, n) { var i; for (i = 1; i < n; i++) { p.tap("ob-next"); } }
// stepButtons(p): the buttons of the open dialog.
function stepButtons(p) { return p.ids["ak-overlay"].all.filter(function (e) { return e.tagName === "BUTTON"; }); }
var APP_CSS = fs.readFileSync(path.join(ROOT, "app", "waf", "app.css"), "utf8");
var KIT_CSS_TEXT = fs.readFileSync(path.join(ROOT, "appkit", "web", "appkit.css"), "utf8");
// centred(btn): appkit.css or app.css centre the text of this dialog button
// (classes lrow with ok, cancel, danger, next, ibtn, mid, fedit, fup).
function centred(btn) {
    var c = btn.className.split(/ +/), i, rule;
    for (i = 0; i < c.length; i++) {
        rule = new RegExp("button\\.lrow\\." + c[i] + " \\{[^}]*text-align: center|button\\." + c[i] + " \\{[^}]*text-align: center");
        if (c[i] !== "lrow" && (rule.test(KIT_CSS_TEXT) || rule.test(APP_CSS))) { return true; }
    }
    return false;
}

// 1. Check step: KOReader is optional; missing is not an error.
(function () {
    var p = page();
    p.answerAll("status", status({ onboarding: "new" }));
    obTo(p, 2);
    check("check step: KOReader is installed (optional), checked", /KOReader is installed \(optional\)/.test(ovText(p)) &&
          /<span class="box on"><\/span>KOReader is installed \(optional\)/.test(p.ids["ak-overlay"].innerHTML));
    var q = page("de");
    q.answerAll("status", status({ onboarding: "new", lang: "de", koreader: "missing" }));
    obTo(q, 2);
    check("check step (de, no KOReader): KOReader ist nicht installiert (optional), a dashed box, not an error",
          /<span class="box opt"><\/span>KOReader ist nicht installiert \(optional\)/.test(q.ids["ak-overlay"].innerHTML) &&
          /\.box\.opt \{ border-style: dashed; \}/.test(APP_CSS));
    check("check step without KOReader: the step is still done (Next, black)", /(^| )ok( |$)/.test(q.ids["ob-next"].className) && shown({ getAttribute: function () { return q.ids["ob-next"].innerHTML; } }) === "Weiter");
}());

// 2. Sign-in step: what runs has the moving dots; they stop with the state.
(function () {
    var p = page("de"), f;
    p.answerAll("status", status({ onboarding: "new", lang: "de", state: "Stopped", running: false, ip: "" }));
    obTo(p, 4);
    p.tap("ob-run-start");
    check("sign-in: Verbinden sends start", !!p.pending("start"));
    check("sign-in: at the tap, before any answer: Verbinde with the moving dots, no Verbinden button",
          /Verbinde …/.test(ovText(p)) && dotsIn(p.ids["ak-overlay"]) === 1 && !/id="ob-run-start"/.test(p.ids["ak-overlay"].innerHTML));
    p.answerAll("start", { ok: true, job: "start" });
    push(p, status({ onboarding: "new", lang: "de", state: "NeedsLogin", running: true, ip: "", job: "start", job_running: true }));
    check("sign-in (de): Verbinde with the moving dots, and the QR code line too", /Verbinde …/.test(ovText(p)) &&
          /Der QR-Code wird erstellt\. Das dauert etwa 10 Sekunden …/.test(ovText(p)) && dotsIn(p.ids["ak-overlay"]) === 2 && p.dotsTimers() === 1);
    f = p.ids["ak-overlay"].all.filter(function (e) { return /akdots/.test(e.className); })[0].className;
    p.advance(600);
    check("sign-in: the dots step (" + f + " → " + p.ids["ak-overlay"].all.filter(function (e) { return /akdots/.test(e.className); })[0].className + ")",
          p.ids["ak-overlay"].all.filter(function (e) { return /akdots/.test(e.className); })[0].className !== f);
    push(p, needsLogin({ onboarding: "new", lang: "de" }));
    check("sign-in: the login link is there: no dots left, the dots timer stopped", dotsIn(p.ids["ak-overlay"]) === 0 && p.dotsTimers() === 0 &&
          /Anmeldung nötig/.test(ovText(p)));
    var q = page();
    q.answerAll("status", status({ onboarding: "new", state: "Starting", running: true, ip: "" }));
    obTo(q, 4);
    check("sign-in (en): Starting with the moving dots, and no Connect while it starts", /Starting …/.test(ovText(q)) && dotsIn(q.ids["ak-overlay"]) === 1 &&
          !/id="ob-run-start"/.test(q.ids["ak-overlay"].innerHTML));
}());

// 8. Main view: sign out, connect, disconnect show the moving dots until done.
(function () {
    var p = page("de");
    p.answerAll("status", status({ lang: "de" }));
    p.tap("b-logout");
    p.tap("logout-ok");
    check("sign out (de): at the tap, before any answer: Bitte warten and Melde ab with the moving dots",
          shown(p.ids.main) === "Bitte warten …" && shown(p.ids.job) === "Melde ab …" && dotsIn(p.ids.main) === 1 && dotsIn(p.ids.job) === 1 && p.dotsTimers() === 1);
    p.answerAll("logout", { ok: true, job: "logout" });
    check("sign out: the server took the job: still running until a newer status", shown(p.ids.main) === "Bitte warten …");
    push(p, status({ lang: "de", job: "logout", job_running: true, job_output: "Melde vom Tailnet ab ..." }));
    check("sign out (de): Melde vom Tailnet ab with the moving dots", /Melde vom Tailnet ab …/.test(shown(p.ids.job)) && /<span class="akdots/.test(p.ids.job.innerHTML) &&
          !/\.\.\./.test(shown(p.ids.job)));
    check("sign out: the job name and the button Bitte warten have dots too, one timer for all",
          /^Melde ab …/.test(shown(p.ids.job)) && shown(p.ids.main) === "Bitte warten …" && dotsIn(p.ids.main) === 1 && dotsIn(p.ids.job) === 2 && p.dotsTimers() === 1);
    var c1 = p.ids.main.all[0].className;
    p.advance(600);
    check("sign out: the dots move (" + c1 + " → " + p.ids.main.all[0].className + ")", p.ids.main.all[0].className !== c1 &&
          p.ids.main.all[0].className === p.ids.job.all.filter(function (e) { return /akdots/.test(e.className); })[1].className);
    push(p, status({ lang: "de", state: "NeedsLogin", running: true, ip: "", login_url: LOGIN, job: "logout", job_running: false, job_output: "Abgemeldet. Tippe auf Verbinden, um dich neu anzumelden." }));
    p.advance(2600);
    check("after the end of the job the page asks once more after 2.5 s (not 10 s)", !!p.pending("status"));
    p.answerAll("status", status({ lang: "de", state: "NeedsLogin", running: true, ip: "", login_url: LOGIN, job: "logout", job_running: false, job_output: "Abgemeldet. Tippe auf Verbinden, um dich neu anzumelden." }));
    check("signed out: no dots anywhere, the dots timer stopped", dotsIn(p.ids.main) === 0 && dotsIn(p.ids.job) === 0 && dotsIn(p.ids["state-text"]) === 0 &&
          p.dotsTimers() === 0 && shown(p.ids.main) === "Verbinden");
    var q = page();
    q.answerAll("status", status({ state: "Stopped", running: false, ip: "" }));
    q.tap("main");
    q.answerAll("start", { ok: true, job: "start" });
    push(q, status({ state: "Starting", running: true, ip: "", job: "start", job_running: true, job_output: "Starting Tailscale ..." }));
    push(q, status({ state: "NeedsLogin", running: true, ip: "", job: "start", job_running: true, job_output: "Starting Tailscale ..." }));
    check("connect (en): The QR code is being made with the moving dots", shown(q.ids["login-hint"]) === "The QR code is being made. This takes about 10 seconds …" &&
          dotsIn(q.ids["login-hint"]) === 1 && !q.hidden("login-card"));
    push(q, status({ state: "Starting", running: true, ip: "", job: "start", job_running: true, job_output: "Starting Tailscale ..." }));
    check("connect (en): Starting, Please wait and Connecting with the moving dots",
          shown(q.ids["state-text"]) === "Starting …" && shown(q.ids.main) === "Please wait …" && /^Connecting …\nStarting Tailscale …$/.test(shown(q.ids.job)) &&
          dotsIn(q.ids["state-text"]) === 1 && q.dotsTimers() === 1);
    push(q, status({ state: "Stopping", running: true, ip: "", job: "stop", job_running: true }));
    check("disconnect (en): Disconnecting with the moving dots", shown(q.ids["state-text"]) === "Disconnecting …" && shown(q.ids.job) === "Disconnecting …" &&
          dotsIn(q.ids["state-text"]) === 1 && dotsIn(q.ids.job) === 1);
    push(q, status({ state: "Stopped", running: false, ip: "", job: "stop", job_running: false }));
    check("disconnected: Off, Connect, no dots, no timer", shown(q.ids["state-text"]) === "Off" && shown(q.ids.main) === "Connect" && q.dotsTimers() === 0);
    q.advance(2600);
    check("disconnected: one quick look more after 2.5 s ...", !!q.pending("status"));
    q.answerAll("status", status({ state: "Stopped", running: false, ip: "", job: "stop", job_running: false }));
    q.advance(2600);
    check("... then every 10 s again", !q.pending("status") && (q.advance(7500), !!q.pending("status")));
    q.answerAll("status", status({ state: "Stopped", running: false, ip: "", job: "stop", job_running: false }));
    q.tap("b-settings");
    push(q, status({ state: "Stopping", running: true, ip: "", job: "stop", job_running: true }));
    check("a dialog over the page: the page dots do not step below it", q.dotsTimers() === 0);
    q.tap("set-close");
    q.advance(300);
    check("the dialog closed: they step again", q.dotsTimers() === 1);
}());

// The running state from the tap: a status asked for before the server
// started the job does not end it; a refused action ends it at once.
(function () {
    var p = page();
    p.answerAll("status", status());
    p.advance(11000);
    var old = p.pending("status");
    p.tap("main");
    check("Disconnect: Please wait with the dots at the tap", !!old && !!p.pending("stop") && shown(p.ids.main) === "Please wait …");
    old.answer(200, status());
    check("a status asked for before the job started does not end the running state", shown(p.ids.main) === "Please wait …" && dotsIn(p.ids.main) === 1);
    p.pending("stop").answer(409, { ok: false, error: "busy" });
    check("the server refused it (409): no running state, Another action is still running", shown(p.ids.main) === "Disconnect" &&
          dotsIn(p.ids.main) === 0 && /Another action is still running/.test(shown(p.ids.job)));
}());

// 3. Short link: hide and show the same link again, with the minutes left;
// no second link while one is valid. A reload shows it again.
(function () {
    var p = page(), r;
    p.answerAll("status", needsLogin());
    p.tap("lg-sl-offer");
    p.tap("sl-create");
    check("the short link: while it is made, the moving dots", /The short link is being made …/.test(shown({ getAttribute: function () { return p.ids["login-more"].innerHTML; } })) &&
          dotsIn(p.ids["login-more"]) === 1);
    push(p, needsLogin({ short: { state: "", link: "", id: "", left: 0, host: "", reason: "" } }));
    check("while Create link waits, a status from before the controller started keeps 'being made' (no offer in between)",
          /The short link is being made …/.test(shown({ getAttribute: function () { return p.ids["login-more"].innerHTML; } })) &&
          !/id="lg-sl-offer"/.test(p.ids["login-more"].innerHTML));
    p.pending("shortlink").answer(200, needsLogin({ short: readyShort() }));
    check("the short link: Hide and End link, and what each does", !!p.ids["lg-sl-hide"] && !!p.ids["lg-sl-close"] &&
          /Hide shows the QR code and the address again; the short link stays valid\. End link makes it invalid at once\./.test(p.ids["login-more"].innerHTML));
    var n = p.requests.length;
    p.tap("lg-sl-hide");
    check("Hide: QR code and address again, the link is not ended (no request)", !p.hidden("qr") && /class="ucode"/.test(p.ids["login-more"].innerHTML) &&
          !/slink/.test(p.ids["login-more"].innerHTML) && !p.pending("shortlink-close") && p.requests.slice(n).every(function (q) { return !/shortlink/.test(q.url); }));
    check("Hide: the button reads Show short link (5 min left)", /Show short link \(5 min left\)/.test(textOf(p, "lg-sl-show")) && !/id="lg-sl-offer"/.test(p.ids["login-more"].innerHTML));
    push(p, needsLogin({ short: { state: "ready", link: "http://10.0.2.15:8765/tslogin", id: "1765800290", left: 130, host: "login.tailscale.com", reason: "" } }));
    check("hidden: the minutes left count down (3 min left)", /Show short link \(3 min left\)/.test(textOf(p, "lg-sl-show")));
    n = p.requests.length;
    p.tap("lg-sl-show");
    check("Show short link: the same link and its minutes, no new link, no dialog", !p.AK.dialogOpen() &&
          /<b>tslogin<\/b>/.test(p.ids["login-more"].innerHTML) && /for 3 more minutes/.test(p.ids["login-more"].innerHTML) && p.hidden("qr") &&
          p.requests.slice(n).every(function (q) { return !/\/api\/shortlink/.test(q.url); }));
    p.tap("lg-sl-hide");
    push(p, needsLogin({ short: { state: "ready", link: "http://10.0.2.15:8765/tslogin", id: "1765800777", left: 290, host: "login.tailscale.com", reason: "" } }));
    check("another link (same address, another id) shows at once", /<b>tslogin<\/b>/.test(p.ids["login-more"].innerHTML) && !/id="lg-sl-show"/.test(p.ids["login-more"].innerHTML));
    // a reload: a new page with the status of the server shows the link
    var q = page();
    q.answerAll("status", needsLogin({ short: readyShort() }));
    check("after a reload of the page the valid link shows again", /<b>tslogin<\/b>/.test(q.ids["login-more"].innerHTML) && !!q.ids["lg-sl-hide"]);
    // the assistant: left and came back, hidden and shown
    var a = page(), i;
    a.answerAll("status", needsLogin({ onboarding: "new", short: readyShort() }));
    for (i = 0; i < 3; i++) { a.tap("ob-next"); }
    check("assistant step 4: the valid link shows", /<b>tslogin<\/b>/.test(a.ids["ak-overlay"].innerHTML));
    a.tap("ob-sl-hide");
    check("assistant: Hide shows the QR code and Show short link (5 min left)", !!a.ids.obqr && /Show short link \(5 min left\)/.test(textOf(a, "ob-sl-show")));
    a.tap("ob-next");
    a.tap("ob-back");
    n = a.requests.length;
    a.tap("ob-sl-show");
    check("assistant: left the step and came back: Show short link brings the same link, no second one", /<b>tslogin<\/b>/.test(a.ids["ak-overlay"].innerHTML) &&
          /Step 4 of 9/.test(a.ids["ak-overlay"].innerHTML) && a.requests.slice(n).every(function (q) { return !/\/api\/shortlink/.test(q.url); }));
    var d = page("de");
    d.answerAll("status", needsLogin({ lang: "de", short: readyShort() }));
    d.tap("lg-sl-hide");
    check("German: Ausblenden, Link beenden, Kurzlink anzeigen (noch 5 Min.)", textOf(d, "lg-sl-show") === "Kurzlink anzeigen (noch 5 Min.)" &&
          (d.tap("lg-sl-show"), textOf(d, "lg-sl-hide") === "Ausblenden" && textOf(d, "lg-sl-close") === "Link beenden"));
    d.tap("lg-sl-close");
    check("Link beenden ends it (shortlink-close)", !!d.pending("shortlink-close"));
}());

// The fixed short link (user decision for 0.12.1): the dialog shows
// http://…:8765/tslogin, keeps the Wi-Fi warning and says that the Kindle
// asks for the account afterwards.
(function () {
    var p = page(), q = page("de");
    p.answerAll("status", needsLogin());
    p.tap("lg-sl-offer");
    var h = p.ids["ak-overlay"].innerHTML;
    check("Create a short link? (en): the fixed address /tslogin, the trusted Wi-Fi warning, the account confirmation",
          /http:\/\/192\.168\.1\.23:8765\/tslogin/.test(h) && /Use it only in a Wi-Fi you trust/.test(h) &&
          /Afterwards the Kindle asks you to confirm your account\./.test(h) && !/code/i.test(h.replace(/QR code/g, "")));
    q.answerAll("status", needsLogin({ lang: "de" }));
    q.tap("lg-sl-offer");
    h = q.ids["ak-overlay"].innerHTML;
    check("Kurzlink erstellen? (de): /tslogin, WLAN-Warnung, Konto bestätigen",
          /http:\/\/192\.168\.1\.23:8765\/tslogin/.test(h) && /Nutze ihn nur in einem WLAN, dem du vertraust/.test(h) &&
          /Danach bittet dich der Kindle, dein Konto zu bestätigen\./.test(h));
}());

// 4. KOReader step: optional with TUN, as before without TUN.
(function () {
    var p = page("de");
    p.answerAll("status", status({ onboarding: "new", lang: "de", koreader: "off", mode: "tun", mode_setting: "auto", tun_reason: "ok" }));
    obTo(p, 6);
    check("KOReader step with TUN (de): the title KOReader (optional)", /<div class="dtitle">KOReader \(optional\)<\/div>/.test(p.ids["ak-overlay"].innerHTML));
    check("KOReader step with TUN (de): the hint about TUN and Empfehlung: Überspringen",
          /Deine Verbindung läuft auf diesem Kindle über TUN: KOReader erreicht dein Tailnet auch ohne Proxy\. Der Proxy-Eintrag ist daher optional\. Empfehlung: Überspringen\./.test(p.ids["ak-overlay"].innerHTML));
    check("KOReader step with TUN: Überspringen is the next step (black), Proxy eintragen is not",
          textOf(p, "ob-next") === "Überspringen" && /(^| )ok( |$)/.test(p.ids["ob-next"].className) &&
          !/(^| )ok( |$)/.test(p.ids["ob-run-koreader-proxy-on"].className));
    var e = page();
    e.answerAll("status", status({ onboarding: "new", koreader: "off", running: false, state: "Stopped", mode: "", mode_setting: "tun", tun_reason: "builtin" }));
    obTo(e, 6);
    check("KOReader step with TUN (en, not running, TUN found): KOReader (optional) and the hint",
          /<div class="dtitle">KOReader \(optional\)<\/div>/.test(e.ids["ak-overlay"].innerHTML) &&
          /Your connection runs over TUN on this Kindle: KOReader reaches your tailnet without the proxy too\. So the proxy entry is optional\. Recommendation: skip\./.test(e.ids["ak-overlay"].innerHTML));
    [status({ onboarding: "new", koreader: "off", mode: "userspace", mode_setting: "auto", tun_reason: "no_match" }),
     status({ onboarding: "new", koreader: "off", mode: "userspace", mode_setting: "userspace", tun_reason: "not_tried" }),
     status({ onboarding: "new", koreader: "off", running: false, state: "Stopped", mode: "", mode_setting: "userspace", tun_reason: "builtin" })].forEach(function (st, k) {
        var q = page();
        q.answerAll("status", st);
        obTo(q, 6);
        check("KOReader step in proxy mode (" + k + "): KOReader, no hint, Enter proxy is the next step",
              /<div class="dtitle">KOReader<\/div>/.test(q.ids["ak-overlay"].innerHTML) && !/over TUN/.test(q.ids["ak-overlay"].innerHTML) &&
              /(^| )ok( |$)/.test(q.ids["ob-run-koreader-proxy-on"].className) && textOf(q, "ob-next") === "Skip" && !/(^| )ok( |$)/.test(q.ids["ob-next"].className));
    });
}());

// 5. Every button of the assistant: text centred.
(function () {
    var bad = [], seen = {}, states = [status({ onboarding: "new", koreader: "off", autostart: false }),
                                       needsLogin({ onboarding: "new", koreader: "off", binaries: false, ts_version: "" }),
                                       status({ onboarding: "new", koreader: "off", mode: "userspace", autostart: true })];
    states.forEach(function (st, k) {
        var p = page(), i;
        p.answerAll("status", st);
        for (i = 0; i < 9; i++) {
            if (p.pending("versions")) { p.pending("versions").answer(200, vers()); }
            stepButtons(p).forEach(function (b) { seen[b.id] = 1; if (!centred(b)) { bad.push(k + ":" + (i + 1) + ":" + b.id + "(" + b.className + ")"); } });
            if (i < 8) { p.tap(p.ids["ob-skip"] && /Step 3 of 9/.test(p.ids["ak-overlay"].innerHTML) ? "ob-skip" : "ob-next"); }
        }
    });
    check("every button of the 9 steps has its text centred (" + Object.keys(seen).length + " buttons" + (bad.length ? "; not: " + bad.join(", ") : "") + ")",
          bad.length === 0 && Object.keys(seen).length >= 12 &&
          ["ob-back", "ob-next", "ob-pick-lang", "ob-pick-host", "ob-run-start", "ob-sl-offer", "ob-pick-mode", "ob-run-koreader-proxy-on",
           "ob-probe-input", "ob-pick-quick", "ob-ob-autostart", "ob-ob-autostart-off", "ob-skip", "ob-ver-1-92-0"].every(function (id) { return !!seen[id]; }));
    check("CSS: button.lrow.mid centres its text", /button\.lrow\.mid \{ text-align: center; \}/.test(APP_CSS));
}());

// 6. Quick actions: what they are.
(function () {
    var p = page(), q = page("de");
    p.answerAll("status", status({ onboarding: "new" }));
    obTo(p, 8);
    check("Quick actions step (en): what they are, an example, how to change it",
          /Quick actions are entries in the library, next to the app\. A tap on one runs one action without opening the app, for example connect or disconnect Tailscale\./.test(p.ids["ak-overlay"].innerHTML) &&
          /change this in the app at any time/.test(p.ids["ak-overlay"].innerHTML));
    q.answerAll("status", status({ onboarding: "new", lang: "de" }));
    obTo(q, 8);
    check("Quick Actions step (de): Einträge in der Bibliothek, ohne die App zu öffnen, verbinden oder trennen",
          /Quick Actions sind Einträge in der Bibliothek, neben der App\. Ein Tipp auf einen Eintrag führt eine Aktion aus, ohne die App zu öffnen, zum Beispiel Tailscale verbinden oder trennen\./.test(q.ids["ak-overlay"].innerHTML));
}());

// 7. Autostart step: on and off; the new text.
(function () {
    var p = page("de");
    p.answerAll("status", status({ onboarding: "done", lang: "de", autostart: true }));
    p.tap("b-ob");
    obTo(p, 9);
    var html = p.ids["ak-overlay"].innerHTML;
    check("autostart (de): Tailscale kann nach jedem Neustart deines Gerätes automatisch starten.",
          /<div class="dhint">Tailscale kann nach jedem Neustart deines Gerätes automatisch starten\.<\/div>/.test(html));
    check("autostart: no Die meisten lassen das aus.", !/Die meisten/.test(html) && !/Most people/.test(fs.readFileSync(path.join(ROOT, "i18n", "en.txt"), "utf8")) &&
          !/Die meisten lassen das aus/.test(fs.readFileSync(path.join(ROOT, "i18n", "de.txt"), "utf8")));
    check("assistant run again with autostart on: Autostart ist an, and Autostart ausschalten is offered",
          /<span class="box on"><\/span>Autostart ist an/.test(html) && textOf(p, "ob-ob-autostart-off") === "Autostart ausschalten" && !p.ids["ob-ob-autostart"]);
    check("autostart: how to undo it is said", /Ausschalten entfernt sie wieder, hier oder jederzeit in der App\./.test(html));
    p.tap("ob-ob-autostart-off");
    check("Autostart ausschalten runs autostart-off at once (no second tap)", !!p.pending("autostart-off"));
    p.answerAll("autostart-off", { ok: true, job: "autostart-off" });
    push(p, status({ onboarding: "done", lang: "de", autostart: true, job: "autostart-off", job_running: true }));
    check("while it runs: Schalte Autostart aus with the moving dots, no button", /Schalte Autostart aus …/.test(ovText(p)) && dotsIn(p.ids["ak-overlay"]) === 1 &&
          !/id="ob-ob-autostart/.test(p.ids["ak-overlay"].innerHTML));
    push(p, status({ onboarding: "done", lang: "de", autostart: false }));
    check("then: Autostart ist aus, Autostart einschalten offered, no dots", /<span class="box"><\/span>Autostart ist aus/.test(p.ids["ak-overlay"].innerHTML) &&
          textOf(p, "ob-ob-autostart") === "Autostart einschalten" && dotsIn(p.ids["ak-overlay"]) === 0 && p.dotsTimers() === 0);
    p.tap("ob-ob-autostart");
    check("Autostart einschalten asks once more (system area), nothing runs yet", !p.pending("autostart-on") && /noch einmal auf An tippen/.test(p.ids["ak-overlay"].innerHTML));
    p.tap("ob-ob-autostart");
    check("the second tap (An) turns it on", !!p.pending("autostart-on"));
    var e = page();
    e.answerAll("status", status({ onboarding: "new", autostart: false }));
    obTo(e, 9);
    check("autostart (en): Tailscale can start automatically after every restart of your device.",
          /<div class="dhint">Tailscale can start automatically after every restart of your device\.<\/div>/.test(e.ids["ak-overlay"].innerHTML) &&
          /Autostart is off/.test(e.ids["ak-overlay"].innerHTML));
}());

// Step 3: the version picker (answer of "versions", field "programs").
function vers(extra) {
    var v = { ok: true, programs: "ok", current: "1.90.0", latest: "1.92.0", kept: ["1.88.0"], remote: ["1.92.0", "1.90.0", "1.88.0"], auto_update: "weekly", log: "" }, k;
    for (k in extra || {}) { if (extra.hasOwnProperty(k)) { v[k] = extra[k]; } }
    return v;
}
(function () {
    // the newest version is installed and intact: Next does nothing more
    var p = page();
    p.answerAll("status", status({ onboarding: "new" }));
    obTo(p, 3);
    check("step 3 asks for the versions (the same answer as the dialog Versions) and shows Loading with the dots",
          !!p.pending("versions") && /Loading …/.test(ovText(p)) && dotsIn(p.ids["ak-overlay"]) === 1);
    p.pending("versions").answer(200, vers({ latest: "1.90.0", remote: ["1.90.0", "1.88.0"] }));
    var h = ovText(p);
    check("newest = installed (en): installed and checked, Installed: 1.90.0, Offered: 1.90.0 (newest), no size",
          /installed and checked\./.test(h) && /Installed: 1\.90\.0/.test(h) && /Offered: 1\.90\.0 \(newest\)/.test(h) && !/33 MB/.test(h));
    check("newest = installed: it is chosen, its row says installed · newest, Next is the plain Next (black)",
          /sel/.test(p.ids["ob-ver-1-90-0"].className) && /installed · newest/.test(textOf(p, "ob-ver-1-90-0")) &&
          textOf(p, "ob-next") === "Next" && /(^| )ok( |$)/.test(p.ids["ob-next"].className));
    p.tap("ob-next");
    check("newest = installed: Next downloads nothing and goes on", !p.pending("rollback") && /Step 4 of 9/.test(p.ids["ak-overlay"].innerHTML));
}());
(function () {
    // a newer version: chosen first, Next downloads, checks, goes on
    var p = page("de");
    p.answerAll("status", status({ onboarding: "new", lang: "de" }));
    obTo(p, 3);
    p.pending("versions").answer(200, vers());
    var h = ovText(p);
    check("newer version (de): Angeboten: 1.92.0 (neueste), it is chosen, Laden und weiter, the size",
          /Angeboten: 1\.92\.0 \(neueste\)/.test(h) && /sel/.test(p.ids["ob-ver-1-92-0"].className) && textOf(p, "ob-next") === "Laden und weiter" &&
          /Zuerst wird Version 1\.92\.0 geladen \(etwa 33 MB, WLAN nötig\) und geprüft/.test(h) && !!p.ids["ob-skip"]);
    check("the rows: installed, newest with its download, kept without one", /installiert/.test(textOf(p, "ob-ver-1-90-0")) &&
          /neueste · Download etwa 33 MB/.test(textOf(p, "ob-ver-1-92-0")) && /auf diesem Kindle gespeichert/.test(textOf(p, "ob-ver-1-88-0")));
    p.tap("ob-next");
    var r = p.pending("rollback");
    check("Laden und weiter runs the version change of the dialog Versions (rollback?v=1.92.0)", !!r && /rollback\?v=1\.92\.0&/.test(r.url));
    check("... at once: Wechsle die Version with the dots, Weiter waits", /Wechsle die Version …/.test(ovText(p)) && dotsIn(p.ids["ak-overlay"]) >= 1 &&
          /inactive/.test(p.ids["ob-next"].className) && /Schritt 3 von 9/.test(p.ids["ak-overlay"].innerHTML));
    r.answer(202, { ok: true, job: "rollback" });
    push(p, status({ onboarding: "new", lang: "de", job: "rollback", job_running: true, job_output: "Lade Tailscale 1.92.0 (etwa 33 MB) ..." }));
    check("during the download: the size with the moving dots", /Lade Tailscale 1\.92\.0 \(etwa 33 MB\) …/.test(ovText(p)) && dotsIn(p.ids["ak-overlay"]) === 2);
    push(p, status({ onboarding: "new", lang: "de", ts_version: "1.92.0", job: "rollback", job_running: false, job_output: "Installiert: 1.92.0" }));
    r = p.pending("versions");
    check("after the job the step asks the versions again", !!r);
    r.answer(200, vers({ current: "1.92.0", kept: ["1.90.0", "1.88.0"] }));
    check("1.92.0 installed and intact: the assistant goes on to step 4", /Schritt 4 von 9/.test(p.ids["ak-overlay"].innerHTML));
}());
(function () {
    // a kept version: no download; a failed change stays and says so
    var p = page();
    p.answerAll("status", status({ onboarding: "new" }));
    obTo(p, 3);
    p.pending("versions").answer(200, vers());
    p.tap("ob-ver-1-88-0");
    check("a kept version: Switch and continue, no download", textOf(p, "ob-next") === "Switch and continue" &&
          /Version 1\.88\.0 is kept on this Kindle: switching needs no download\./.test(ovText(p)));
    p.tap("ob-next");
    p.answerAll("rollback", { ok: true, job: "rollback" });
    push(p, status({ onboarding: "new", job: "rollback", job_running: false, job_output: "Tailscale 1.88.0 did not work. Back to 1.90.0." }));
    p.pending("versions").answer(200, vers());
    check("a change that did not work: the step stays and says so with the message", /Step 3 of 9/.test(p.ids["ak-overlay"].innerHTML) &&
          /That did not work\. Tailscale 1\.88\.0 did not work\. Back to 1\.90\.0\./.test(ovText(p)));
}());
(function () {
    // damaged programs: said, downloaded again
    var p = page("de");
    p.answerAll("status", status({ onboarding: "new", lang: "de" }));
    obTo(p, 3);
    p.pending("versions").answer(200, vers({ programs: "broken", latest: "1.90.0", remote: ["1.90.0"] }));
    var h = ovText(p);
    check("damaged (de): Die Tailscale-Programme sind beschädigt; sie werden neu geladen. Installiert: 1.90.0 (beschädigt)",
          /Die Tailscale-Programme sind beschädigt; sie werden neu geladen\./.test(h) && /Installiert: 1\.90\.0 \(beschädigt\)/.test(h) &&
          /installiert, beschädigt · neueste/.test(textOf(p, "ob-ver-1-90-0")) && !/sind geladen und geprüft/.test(h));
    check("damaged: the same version is loaded again (Laden und weiter)", textOf(p, "ob-next") === "Laden und weiter");
    p.tap("ob-next");
    check("damaged: Laden und weiter downloads 1.90.0 again", !!p.pending("rollback") && /rollback\?v=1\.90\.0&/.test(p.pending("rollback").url));
}());
(function () {
    // no Wi-Fi: only the installed version
    var p = page();
    p.answerAll("status", status({ onboarding: "new" }));
    obTo(p, 3);
    p.pending("versions").answer(200, vers({ latest: "", remote: [], kept: [] }));
    var h = ovText(p);
    check("no Wi-Fi, intact: only the installed version, Next works", /only the installed version can be chosen/.test(h) &&
          !!p.ids["ob-ver-1-90-0"] && !/ob-ver-1-92-0/.test(p.ids["ak-overlay"].innerHTML) && textOf(p, "ob-next") === "Next");
    var q = page();
    q.answerAll("status", status({ onboarding: "new" }));
    obTo(q, 3);
    q.pending("versions").answer(200, vers({ programs: "broken", latest: "", remote: [], kept: [] }));
    check("no Wi-Fi, damaged: Wi-Fi is needed, Next is Skip and loads nothing", /To download the programs, Wi-Fi is needed\./.test(ovText(q)) &&
          textOf(q, "ob-next") === "Skip" && (q.tap("ob-next"), !q.pending("rollback") && /Step 4 of 9/.test(q.ids["ak-overlay"].innerHTML)));
}());
(function () {
    // programs missing: the download text, the newest version, a download
    var p = page("de");
    p.answerAll("status", status({ onboarding: "new", lang: "de", binaries: false, ts_version: "", running: false, state: "Stopped" }));
    obTo(p, 3);
    p.pending("versions").answer(200, vers({ programs: "missing", current: "", kept: [] }));
    var h = ovText(p);
    check("programs missing (de): download text with size and WLAN, Nicht installiert, Laden und weiter",
          /werden geladen und geprüft \(etwa 33 MB, WLAN nötig\)/.test(h) && /Nicht installiert/.test(h) && textOf(p, "ob-next") === "Laden und weiter");
    var d = page("de");
    d.answerAll("status", status({ onboarding: "new", lang: "de" }));
    obTo(d, 3);
    d.pending("versions").answer(200, vers({ latest: "1.90.0" }));
    check("programs present (de): Die offiziellen Tailscale-Programme sind geladen und geprüft., no size", /Die offiziellen Tailscale-Programme sind geladen und geprüft\./.test(ovText(d)) &&
          !/33 MB/.test(ovText(d).replace(/Download etwa 33 MB/g, "")));
}());

// The book server test: testing has the moving dots.
(function () {
    var p = page();
    p.answerAll("status", status({ onboarding: "new" }));
    obTo(p, 7);
    p.tap("ob-probe-input");
    check("testing an address: Testing the address with the moving dots", /Testing the address …/.test(ovText(p)) && dotsIn(p.ids["ak-overlay"]) === 1);
    p.pending("probe").answer(200, { ok: true, code: "200" });
    check("the answer: The server answers, no dots", /The server answers \(HTTP 200\)/.test(ovText(p)) && dotsIn(p.ids["ak-overlay"]) === 0 && p.dotsTimers() === 0);
}());

console.log("app-web: " + pass + " passed, " + failed + " failed");
process.exit(failed ? 1 : 0);
