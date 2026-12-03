// Launched by test_lan_network.py. Every Chromium process lives on its own virtual LAN device.
const { chromium } = require("playwright");
const { writeFileSync } = require("node:fs");
const path = require("node:path");
const { setTimeout: delay } = require("node:timers/promises");
const output = process.env.LAN_OUTPUT;
const namespaces = (process.env.LAN_NAMESPACES || "").split(",");
const errors = [];
let routeName;
const server = { url: process.env.LAN_URL, loopback: process.env.LAN_LOOPBACK };

async function until(check, label, timeout = 25000) {
    const end = Date.now() + timeout;
    do {
        if (errors.length) throw new Error(errors.join("\n"));
        if (await check()) return;
        await delay(160);
    } while (Date.now() < end);
    throw new Error("Timed out: " + label);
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
    const allowed = new Set([new URL(server.loopback).origin, new URL(server.url).origin]);
    await context.route("**/*", route => {
        const target = new URL(route.request().url());
        if (["http:", "https:"].includes(target.protocol) && !allowed.has(target.origin)) {
            errors.push("Unexpected external request: " + target.origin);
            return route.abort();
        }
        return route.continue();
    });
    const page = await context.newPage();
    const player = { page, label, rooms: [], context, directoryRequests: 0, publishedPlayers: 0, events: [] };
    await page.addInitScript(observeChannels);
    page.on("request", request => {
        if (new URL(request.url()).pathname === "/lan-rtc") {
            player.directoryRequests++;
            const body = request.postDataJSON();
            if (body?.advert?.id) player.publishedPlayers = body.advert.players;
            for (const message of body?.messages || []) {
                if (player.events.length < 40) player.events.push([message.data.kind, message.data.seat]);
            }
        }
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
    // An invitation must boot the game and take its seat without a guest click.
    if (!new URL(url).hash) await page.locator("#start").click();
    await page.locator("#launcher").waitFor({ state: "hidden", timeout: 100000 });
    await delay(1100);
    return player;
}

async function screenshot(player, name) {
    await player.page.screenshot({ path: path.join(output, routeName + "-" + name + ".png"), timeout: 12000 });
}

async function createRoom(player) {
    await player.page.mouse.click(220, 500);
    await until(() => player.publishedPlayers === 1, "room opened and advertised");
    await delay(750);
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

async function runScenario(browsers, directory) {
    routeName = directory ? "directory" : "invitation";
    const players = [];
    try {
        const host = await startPlayer(browsers[0], directory ? server.url : server.loopback, "host");
        players.push(host);
        if (directory) players.push(await startPlayer(browsers[1], server.url, "waiting-guest"));
        await until(() => host.directoryRequests > 0, "host finds LAN service");
        await createRoom(host);
        await screenshot(host, "host-room");
        const invite = new URL(await copyDialog(host, 310, 505, "房间邀请"));
        const token = decodeURIComponent(invite.hash.slice(6));
        if (invite.origin !== new URL(server.url).origin || !/^ycroom:\/\/[a-f0-9]{16}\/rtc\/[a-f0-9]{16}$/.test(token)) {
            throw new Error("Invitation must carry the LAN service origin and a reusable room route");
        }
        const room = token.split("/")[2];
        const next = new URL(await copyDialog(host, 310, 505, "房间邀请"));
        if (next.href !== invite.href) throw new Error("Sharing changed the room link");
        if (directory) {
            const more = await Promise.all([1, 2].map(i => startPlayer(browsers[i + 1], server.url, "guest-" + i)));
            players.push(...more);
        } else {
            for (let seat = 1; seat <= 3; seat++) {
                const guest = await startPlayer(browsers[seat], invite.href, "guest-" + seat);
                players.push(guest);
                await until(async () => host.publishedPlayers === seat + 1 && await connected(host, seat) && await connected(guest, 1), "room member " + (seat + 1));
                console.log("Room member " + (seat + 1) + " connected with the original link");
            }
        }
        const guests = players.slice(1);
        await Promise.all(guests.map(async guest => {
            if (directory) {
                await until(() => guest.rooms.some(r => r.id === room), "new room appears for " + guest.label);
                await delay(450);
                await guest.page.mouse.click(720, 425);
            }
            await until(() => connected(guest, 1), "guest joined " + guest.label);
            await delay(750);
            await guest.page.mouse.click(153, 505);
        }));
        await until(async () => host.publishedPlayers === 4 && await connected(host, 3), "four confirmed roster seats");
        await delay(800);
        await screenshot(host, "four-ready");
        await host.page.mouse.click(152, 505);
        await until(async () => (await Promise.all(guests.map(g => g.page.evaluate(() => roomProbe.snapshots)))).every(n => n >= 5),
            "each guest receives battle snapshots");
        const localOnly = await host.page.evaluate(() => roomProbe.connections.every(c => c.getConfiguration().iceServers.length === 0));
        if (!localOnly) throw new Error("LAN rooms used an external ICE server");
        const snapshots = await Promise.all(guests.map(g => g.page.evaluate(() => roomProbe.snapshots)));
        writeFileSync(path.join(output, routeName + ".json"), JSON.stringify({ room, roster: host.publishedPlayers, snapshots }, null, 2));
        await screenshot(host, "four-playing");
        console.log("PASS: four players on LAN-only HTTP started a match via " + (directory ? "automatic discovery" : "the same link with zero guest clicks"));
        if (errors.length) throw new Error(errors.join("\n"));
    } catch (error) {
        for (const player of players) {
            await screenshot(player, "failed-" + player.label).catch(() => {});
            console.error(player.label, "published roster", player.publishedPlayers, "directory", player.directoryRequests, "signals", player.events, await player.page.evaluate(() => roomProbe.connections.map(c => ({
                state: c.connectionState, gathering: c.iceGatheringState, local: c.localDescription?.type, remote: c.remoteDescription?.type
            }))).catch(() => null));
        }
        throw error;
    } finally {
        for (const player of players) await player.context.close();
    }
}

async function main() {
    if (process.platform !== "linux" || namespaces.length !== 4 || new Set(namespaces).size !== 4 || !server.url) {
        throw new Error("Run test_lan_network.py with four isolated network namespaces");
    }
    const browsers = [];
    try {
        for (const namespace of namespaces) {
            browsers.push(await chromium.launch({
                executablePath: process.env.LAN_CHROME_WRAPPER,
                env: { ...process.env, LAN_DEVICE: namespace },
                headless: true,
                args: ["--enable-unsafe-swiftshader", "--use-gl=angle", "--use-angle=swiftshader", "--disable-renderer-backgrounding",
                    "--disable-background-timer-throttling", "--disable-backgrounding-occluded-windows", "--no-proxy-server"]
            }));
        }
        if (process.env.LAN_REPLAY !== "directory") await runScenario(browsers, false);
        await runScenario(browsers, true);
    } finally {
        await Promise.all(browsers.map(browser => browser.close()));
    }
}

main().catch(error => { console.error(error); process.exitCode = 1; });
