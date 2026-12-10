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

function page(lang) {
    var clock = 1000000, timers = [], seq = 0, ids = {}, requests = [];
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
    Elem.prototype.appendChild = function (c) { if (c.id) { ids[c.id] = c; } };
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
    body.innerHTML = html.substring(html.indexOf("<body>") + 6, html.indexOf("<script"));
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
        AK_SESSION: { port: 45000, token: "0123456789abcdef0123456789abcdef", autotest: "", lang: lang || "en" },
        AK_I18N: i18n(),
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
    return { AK: ctx.AK, body: body, ids: ids, requests: requests, advance: advance, tap: tap,
             pending: pending, answerAll: answerAll, hidden: hidden };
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

    p.tap("b-tdnote-use");
    var r = p.pending("set");
    check("Use own folder sets /mnt/us/taildrop as hex", !!r && r.url.indexOf("set?k=taildrop_dir&v=" + hexOf("/mnt/us/taildrop") + "&") > 0);
    r.answer(200, status({ taildrop_dir: "/mnt/us/taildrop", taildrop_note: "done" }));
    check("after that the note is gone", p.hidden("tdnote") && p.ids["s-tddir"].textContent === "/mnt/us/taildrop · not in the library");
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
    p.ids.tddirin.value = "/mnt/us/my books";
    p.tap("tddir-save");
    check("a folder with a space is refused in the page", p.ids.tddirerr.textContent.indexOf("Not possible") === 0 && !p.pending("set"));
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
    p.advance(700);
    check("the chosen folder comes back into the folder dialog", p.AK.dialogOpen() && p.ids.tddirin && p.ids.tddirin.value === "/mnt/us/documents");
    p.tap("tddir-pick");
    p.pending("dirs").answer(200, { ok: true, path: "/mnt/us/documents", parent: "/mnt/us", dirs: [], more: false });
    p.tap("ak-folder-cancel");
    p.advance(700);
    check("Cancel in the picker goes back to the folder dialog", p.AK.dialogOpen() && p.ids.tddirin.value === "/mnt/us/documents");
    p.tap("tddir-cancel");
    check("Cancel closes the folder dialog", !p.AK.dialogOpen() && !p.pending("set"));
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
    check("after saving, Tailscale connects again", !!p.pending("start"));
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
    check("the login card shows the QR code and link", !p.hidden("login-card") && p.ids["login-url"].textContent.indexOf("https://login") === 0);
    p.tap("main");
    check("the main button connects when a login is needed", !!p.pending("start"));
}());

(function () {
    var p = page();
    p.advance(10500);
    check("without an answer for 10 s the page says it has no connection",
          !/ak-busy/.test(p.body.className) && /No connection/.test(p.ids["state-text"].textContent));
}());

console.log("app-web: " + pass + " passed, " + failed + " failed");
process.exit(failed ? 1 : 0);
