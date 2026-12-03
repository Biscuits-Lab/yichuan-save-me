// Run against a full Web export with Node, Playwright and Chromium.
const { chromium } = require("playwright");
const { spawn } = require("node:child_process");
const { mkdtempSync, existsSync } = require("node:fs");
const path = require("node:path");
const { setTimeout: delay } = require("node:timers/promises");

const project = path.resolve(process.argv[2] || path.join(__dirname, ".."));
const scenario = process.argv[3] || "both";
const python = process.env.PYTHON || "python";
const output = mkdtempSync(path.join(project, ".tools", "web-host-test-"));
const errors = [];

async function until(check, label, timeout = 25000) {
    const end = Date.now() + timeout;
    do {
        if (errors.length) throw new Error(errors.join("\n"));
        if (await check()) return;
        await delay(160);
    } while (Date.now() < end);
    throw new Error("Timed out: " + label);
}

async function serve(directory) {
    const args = directory
        ? ["-u", path.join(project, "tools", "serve_lan_web.py"), "--bind", "127.0.0.1", "--port", "0"]
        : ["-u", "-m", "http.server", "0", "--bind", "127.0.0.1", "--directory", path.join(project, "build", "web")];
    const child = spawn(python, args, { cwd: project, windowsHide: true, stdio: ["ignore", "pipe", "ignore"] });
    let port = "";
    child.stdout.on("data", data => { port ||= String(data).match(/(?:port |127\.0\.0\.1:)(\d+)/)?.[1] || ""; });
    try {
        await until(() => port, "start local web server");
        return { child, url: "http://127.0.0.1:" + port + "/" };
    } catch (error) {
        child.kill();
        throw error;
    }
}

// Observe the browser's real channels without replacing the game protocol or sending test packets.
function observeChannels() {
    window.roomProbe = { connections: [], snapshots: 0, sent: 0 };
    const create = RTCPeerConnection.prototype.createDataChannel;
    RTCPeerConnection.prototype.createDataChannel = function (...args) {
        if (!window.roomProbe.connections.includes(this)) window.roomProbe.connections.push(this);
        const channel = create.apply(this, args);
        channel.addEventListener("message", event => {
            const size = event.data.byteLength ?? event.data.size;
            if (size >= 610 && size < 730) window.roomProbe.snapshots++;
        });
        const send = channel.send;
        channel.send = function (data) {
            window.roomProbe.sent++;
            return send.call(this, data);
        };
        return channel;
    };
}

async function startPlayer(browser, url, label) {
    const context = await browser.newContext({ viewport: { width: 1280, height: 720 } });
    const page = await context.newPage();
    const player = { page, label, rooms: [], context, directoryRequests: 0 };
    await page.addInitScript(observeChannels);
    page.on("request", request => {
        if (["/lan-rtc", "/lan-rooms.json"].includes(new URL(request.url()).pathname)) player.directoryRequests++;
    });
    page.on("pageerror", error => errors.push(label + ": " + error));
    page.on("console", message => {
        if (/^(?:SCRIPT ERROR|SHADER ERROR|ERROR):/.test(message.text())) errors.push(label + ": " + message.text());
    });
    page.on("response", async response => {
        if (response.url().endsWith("/lan-rtc") && response.ok()) {
            try { player.rooms = (await response.json()).rooms; } catch { /* page closing */ }
        }
    });
    await page.goto(url);
    const library = await page.locator("#start").textContent() === "打开游戏库";
    await page.locator("#start").click();
    await page.locator("#launcher").waitFor({ state: "hidden", timeout: 100000 });
    await delay(1400);
    if (library) {
        await page.keyboard.press("l");
        await page.keyboard.press("Enter");
        await delay(700);
    }
    return player;
}

async function screenshot(player, name) {
    await player.page.screenshot({ path: path.join(output, name + ".png"), timeout: 12000 });
}

async function createRoom(player) {
    await player.page.mouse.click(220, 500);
    await delay(650);
}

async function copyDialog(player, x, y, title) {
    await player.page.mouse.click(x, y);
    await player.page.locator("#room-share[open]").waitFor({ timeout: 15000 });
    if (await player.page.locator("#room-share-label").textContent() !== title) throw new Error("Missing " + title);
    const value = await player.page.locator("#room-invite").inputValue();
    await player.page.locator("#close-share").click();
    return value;
}

async function connected(player, n) {
    return player.page.evaluate(count => roomProbe.connections.filter(c => c.connectionState === "connected").length === count, n);
}

async function runScenario(browser, directory) {
    const server = await serve(directory);
    const players = [];
    try {
        const host = await startPlayer(browser, server.url + "?lan=1", "host");
        players.push(host);
        await screenshot(host, directory ? "lan-entry" : "static-entry");
        await createRoom(host);
        await screenshot(host, directory ? "lan-host" : "static-host");
        const invite = await copyDialog(host, 310, 505, "房间邀请");
        const token = invite.startsWith("http") ? decodeURIComponent(new URL(invite).hash.slice(6)) : invite;
        if (!/^ycroom:\/\/[a-f0-9]{16}\/rtc\//.test(token)) throw new Error("Browser failed to create a WebRTC room");
        if (directory) {
            const room = token.split("/")[2];
            const guests = await Promise.all(Array.from({ length: 3 }, (_, i) => startPlayer(browser, server.url, "guest-" + i)));
            players.push(...guests);
            await Promise.all(guests.map(async guest => {
                await until(() => guest.rooms.some(r => r.id === room), "room listed for " + guest.label);
                await delay(350);
                await guest.page.mouse.click(720, 425);
                await until(() => connected(guest, 1), "join from room list: " + guest.label);
                await delay(700);
                await guest.page.mouse.click(153, 505);
            }));
            await until(() => connected(host, 3), "three connected guests");
            await delay(900);
            await screenshot(host, "four-ready");
            await host.page.mouse.click(152, 505);
            await until(async () => (await Promise.all(guests.map(g => g.page.evaluate(() => roomProbe.snapshots)))).every(n => n >= 5), "every player receives battle snapshots");
            await guests[0].page.keyboard.press("Space");
            await screenshot(host, "browser-host-match");
            console.log("PASS: browser host and three isolated guests joined from the LAN list, readied and started the match");
        } else {
            if (token.split("/").length !== 7) throw new Error("Static invite omitted its connection description");
            for (let seat = 1; seat <= 3; seat++) {
                const next = seat === 1 ? token : await copyDialog(host, 310, 505, "房间邀请");
                const url = next.startsWith("http") ? next : server.url + "#room=" + encodeURIComponent(next);
                const guest = await startPlayer(browser, url, "invite-guest-" + seat);
                players.push(guest);
                await guest.page.mouse.click(1115, 545);
                await delay(1500);
                if (seat === 1) await screenshot(guest, "reply-entry");
                const reply = await copyDialog(guest, 150, 156, "入房回执");
                if (!reply.startsWith("ycreply://")) throw new Error("Missing reply code");
                await host.page.mouse.click(465, 505);
                await host.page.locator("#room-share[open] #room-invite").fill(reply);
                await host.page.locator("#apply-reply").click();
                await until(async () => await connected(host, seat) && await connected(guest, 1), "static invite connects seat " + seat);
                await delay(650);
                if (seat === 1) await screenshot(host, "static-two-players");
                await guest.page.mouse.click(153, 505);
            }
            await delay(800);
            await screenshot(host, "static-four-ready");
            await host.page.mouse.click(152, 505);
            await until(async () => (await Promise.all(players.slice(1).map(g => g.page.evaluate(() => roomProbe.snapshots)))).every(n => n >= 5), "four-player battle on the static site");
            await screenshot(host, "static-host-match");
            if (players.some(player => player.directoryRequests)) throw new Error("Static lobby requested a LAN directory");
            console.log("PASS: four isolated browsers started a match on a static site using invitations and replies, without a directory");
        }
        if (errors.length) throw new Error(errors.join("\n"));
    } catch (error) {
        for (const player of players) {
            await screenshot(player, "failed-" + player.label).catch(() => {});
            console.error(player.label, await player.page.evaluate(() => roomProbe.connections.map(c => ({
                state: c.connectionState, gathering: c.iceGatheringState, local: c.localDescription?.type, remote: c.remoteDescription?.type
            }))).catch(() => null));
        }
        throw error;
    } finally {
        server.child.kill();
        for (const player of players) await player.context.close();
    }
}

async function main() {
    if (!["both", "invite", "directory"].includes(scenario)) throw new Error("Use both, invite or directory");
    const installed = process.env.CHROME_PATH || (process.platform === "win32" && path.join(process.env.ProgramFiles, "Google", "Chrome", "Application", "chrome.exe"));
    const browser = await chromium.launch({
        executablePath: installed && existsSync(installed) ? installed : undefined,
        headless: true,
        args: ["--enable-unsafe-swiftshader", "--use-gl=angle", "--use-angle=swiftshader", "--disable-renderer-backgrounding",
            "--disable-background-timer-throttling", "--disable-backgrounding-occluded-windows", "--no-proxy-server"]
    });
    console.log("Browser QA:", output);
    try {
        if (scenario !== "directory") await runScenario(browser, false);
        if (scenario !== "invite") await runScenario(browser, true);
    } finally { await browser.close(); }
}

main().catch(error => { console.error(error); process.exitCode = 1; });
