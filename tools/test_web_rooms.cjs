// The local test driver controls one browser inside each of four independently booted VMs.
const { chromium } = require("playwright");
const { existsSync, writeFileSync } = require("node:fs");
const path = require("node:path");
const { setTimeout: delay } = require("node:timers/promises");
const output = process.env.LAN_OUTPUT;
const devices = (process.env.LAN_CDP || "").split(",");
const errors = [];
let routeName;
const server = { url: process.env.LAN_URL, loopback: process.env.LAN_LOOPBACK, ip: process.env.LAN_SITE_IP };

async function until(check, label, timeout = 90000) {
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
    window.roomProbe = { connections: [], states: [], snapshots: 0, sent: 0 };
    const create = RTCPeerConnection.prototype.createDataChannel;
    RTCPeerConnection.prototype.createDataChannel = function (...args) {
        if (!window.roomProbe.connections.includes(this)) {
            window.roomProbe.connections.push(this);
            this.addEventListener("connectionstatechange", () => {
                roomProbe.states.push([Math.round(performance.now() / 1000), this.connectionState]);
            });
        }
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
    console.log(routeName, label, "opening", new URL(url).origin);
    const context = browser.contexts()[0];
    const site = new URL(server.url);
    site.hostname = server.ip;
    const allowed = new Set([new URL(server.loopback).origin, new URL(server.url).origin, site.origin, new URL(process.env.LAN_LIBRARY).origin]);
    const page = await context.newPage();
    // A complete Godot WebAssembly boot can occupy an emulated CPU for several minutes.
    page.setDefaultTimeout(480000);
    page.setDefaultNavigationTimeout(480000);
    await page.setViewportSize({ width: 640, height: 360 });
    const player = { page, label, rooms: [], directoryOnline: false, publishedPlayers: 0, rosterChanges: [], events: [], packs: [] };
    await page.addInitScript(observeChannels);
    page.on("request", request => {
        const target = new URL(request.url());
        if (target.pathname.endsWith(".pck")) player.packs.push(target.pathname);
        if (["http:", "https:"].includes(target.protocol) && !allowed.has(target.origin)) {
            errors.push(label + " requested an external origin: " + target.origin);
        }
        if (target.pathname === "/lan-rtc") {
            const body = request.postDataJSON();
            if (body?.advert?.id && body.advert.players !== player.publishedPlayers) {
                player.publishedPlayers = body.advert.players;
                player.rosterChanges.push(player.publishedPlayers);
                console.log(routeName, label, "published roster", player.publishedPlayers);
            }
            for (const message of body?.messages || []) {
                if (player.events.length < 40) {
                    const candidates = (message.data.sdp || "").split(/\r?\n/)
                        .filter(line => line.startsWith("a=candidate:")).map(line => line.split(" ")[4]);
                    player.events.push([message.data.kind, message.data.seat, ...candidates]);
                }
            }
        }
    });
    page.on("pageerror", error => errors.push(label + ": " + error));
    page.on("console", message => {
        if (/^(?:SCRIPT ERROR|SHADER ERROR|ERROR):/.test(message.text())) errors.push(label + ": " + message.text());
    });
    page.on("response", async response => {
        if (response.url().endsWith("/lan-rtc") && response.ok()) {
            try {
                const responseData = await response.json();
                player.rooms = responseData.rooms;
                player.canHost = responseData.can_host;
                if (!player.directoryOnline && Array.isArray(player.rooms)) console.log(routeName, label, "LAN directory ready");
                player.directoryOnline = Array.isArray(player.rooms);
            } catch (error) {
                if (!page.isClosed() && !player.directoryOnline) console.log(label, "directory response:", error.message);
            }
        }
    });
    page.on("requestfailed", request => {
        if (request.url().includes("/lan-rtc")) console.log(label, "directory request:", request.failure()?.errorText);
    });
    if (routeName === "directory" || routeName === "provider-loss") {
        await page.goto(process.env.LAN_LIBRARY);
        await page.locator('.card[href="#blast"]').click();
        await page.getByRole("link", { name: "进入联机大厅" }).click();
        await page.waitForURL(target => [new URL(server.loopback).origin, new URL(server.url).origin].includes(target.origin));
    } else {
        await page.goto(url);
        if (routeName === "previous-directory") await page.locator("#start").click({ noWaitAfter: true });
    }
    try {
        await page.waitForFunction(() => document.querySelector("#launcher").hidden ||
            document.querySelector("#start").textContent === "重新加载", undefined, { timeout: 480000 });
        if (!await page.locator("#launcher").isHidden()) throw new Error(await page.locator("#status").textContent());
    } catch (error) {
        await screenshot(player, "load-failed-" + label).catch(() => {});
        console.error(label, "launcher:", await page.locator("#status").textContent({ timeout: 5000 }).catch(() => "unresponsive"));
        throw error;
    }
    console.log(routeName, label, "game started");
    if (routeName !== "previous-directory" && (player.packs.includes("/index.pck") || !player.packs.includes("/index.lan.pck")))
        throw new Error(label + " loaded unexpected game packs: " + player.packs);
    if (routeName === "invitation" && new URL(page.url()).origin !== new URL(url).origin)
        throw new Error("Invitation left the room owner's lobby on " + label);
    await delay(1100);
    return player;
}

async function screenshot(player, name) {
    await player.page.screenshot({ path: path.join(output, routeName + "-" + name + ".png"), timeout: 30000 });
}

async function clickGame(player, x, y) {
    // Layout coordinates correspond to the project's logical 1280 x 720 viewport.
    const screen = player.page.viewportSize();
    await player.page.evaluate(() => new Promise(done => requestAnimationFrame(() => requestAnimationFrame(done))));
    await player.page.mouse.click(x * screen.width / 1280, y * screen.height / 720);
}

async function createRoom(player) {
    await clickGame(player, 220, 500);
    await until(() => player.publishedPlayers === 1, "room opened and advertised");
    await delay(750);
}

async function copyDialog(player, x, y, title) {
    await clickGame(player, x, y);
    await player.page.locator("#room-share[open]").waitFor({ timeout: 15000 });
    if (await player.page.locator("#room-share-label").textContent() !== title) throw new Error("Missing " + title);
    const value = await player.page.locator("#room-invite").inputValue();
    await player.page.locator("#close-share").click();
    return value;
}

async function connected(player, n) {
    return player.page.evaluate(count => roomProbe.connections.filter(c => c.connectionState === "connected").length === count, n);
}

async function inspectLanIce(browser, entry) {
    const page = await browser.contexts()[0].newPage();
    try {
        await page.goto(entry + "lan-rooms.json");
        return await page.evaluate(async () => {
            const token = [...crypto.getRandomValues(new Uint8Array(16))].map(b => b.toString(16).padStart(2, "0")).join("");
            const response = await fetch("/lan-rtc", { method: "POST", headers: { "Content-Type": "application/json" },
                body: JSON.stringify({ token, advert: {}, messages: [] }) });
            const config = await response.json();
            const pc = new RTCPeerConnection({ iceServers: [{ urls: "stun:" + config.share_ip + ":" + config.stun_port }] });
            try {
                const candidates = [];
                const end = new Promise(resolve => {
                    pc.onicecandidate = e => e.candidate ? candidates.push([e.candidate.type, e.candidate.address]) : resolve();
                    setTimeout(resolve, 12000);
                });
                pc.createDataChannel("ice-check");
                await pc.setLocalDescription(await pc.createOffer());
                await end;
                return candidates;
            } finally {
                pc.close();
            }
        });
    } finally {
        await page.close();
    }
}

async function runScenario(browsers, directory, name = directory ? "directory" : "invitation") {
    routeName = name;
    const players = [];
    try {
        if (directory) {
            players.push(...await Promise.all(browsers.map((browser, i) => startPlayer(browser,
                server.url, i === 0 ? "host" : "guest-" + i))));
        } else {
            players.push(await startPlayer(browsers[0], server.loopback, "host"));
        }
        const host = players[0];
        await until(() => host.directoryOnline, "host finds LAN service");
        await createRoom(host);
        await screenshot(host, "host-room");
        let room;
        if (directory) {
            const waiting = players[1];
            await until(() => waiting.rooms.some(r => r.players === 1), "waiting guest sees the newly opened room");
            room = waiting.rooms.find(r => r.players === 1).id;
            if (name === "directory") {
                const secondHost = players[3];
                if (!host.canHost || !secondHost.canHost || waiting.canHost || players[2].canHost)
                    throw new Error("Only the two configured PCs should offer hosting");
                await createRoom(secondHost);
                await until(() => waiting.rooms.length === 2 && players[2].rooms.length === 2, "two distinct hosts appear on both waiting devices");
                await delay(900);
                await screenshot(waiting, "two-rooms");
                const ids = waiting.rooms.map(r => r.id);
                const hosts = waiting.rooms.map(r => ({ name: r.host, account: r.host_id }));
                if (new Set(ids).size !== 2 || !ids.includes(room)) throw new Error("Duplicate or missing LAN room");
                if (hosts.some(h => !h.name || !h.account) || new Set(hosts.map(h => h.account)).size !== 2)
                    throw new Error("Room creators must be identifiable even with identical nicknames");
                await clickGame(secondHost, 460, 505);
                await until(() => waiting.rooms.length === 1 && waiting.rooms[0].id === room, "only the closed room disappears");
                writeFileSync(path.join(output, "room-list.json"), JSON.stringify({ entry: server.url, visible: ids, hosts, remaining: room }, null, 2));
            }
        } else {
            const invite = new URL(await copyDialog(host, 310, 505, "房间邀请"));
            const token = decodeURIComponent(invite.hash.slice(6));
            const reachable = new URL(server.url);
            reachable.hostname = server.ip;
            if (invite.origin !== reachable.origin || !/^ycroom:\/\/[a-f0-9]{16}\/rtc\/[a-f0-9]{16}$/.test(token)) {
                throw new Error("Invitation must carry the LAN service origin and a reusable room route");
            }
            room = token.split("/")[2];
            const next = new URL(await copyDialog(host, 310, 505, "房间邀请"));
            if (next.href !== invite.href) throw new Error("Sharing changed the room link");
            // All three guests can open the same invitation simultaneously,
            // including a PC running its own independent lobby.
            const invited = await Promise.all(browsers.slice(1).map((browser, index) =>
                startPlayer(browser, invite.href, "guest-" + (index + 1))));
            players.push(...invited);
        }
        const guests = players.slice(1);
        for (const [index, guest] of guests.entries()) {
            if (directory) {
                await until(() => guest.rooms.some(r => r.id === room), "new room appears for " + guest.label);
                await delay(450);
                await clickGame(guest, 720, 425);
            }
            await until(() => connected(guest, 1), "guest joined " + guest.label);
            if (directory) {
                await until(() => host.publishedPlayers === index + 2, "directory confirms room member " + (index + 2));
                console.log(routeName + ": room member " + (index + 2) + " confirmed by host");
            }
        }
        await until(async () => host.publishedPlayers === 4 && await connected(host, 3), "four confirmed roster seats");
        if (name !== "previous-directory") {
            const status = await host.page.evaluate(async () => (await fetch("/lan-status")).json());
            if (status.rooms !== 1 || status.lobby_seconds == null || status.lobby_seconds > 15)
                throw new Error("Missing activity at the room owner's lobby: " + JSON.stringify(status));
            const visible = await guests[0].page.evaluate(async () => (await fetch("/lan-status")).status);
            if (visible !== 403) throw new Error("Remote users must not see host diagnostics");
        }
        await screenshot(host, "four-joined");
        for (const guest of guests) await clickGame(guest, 153, 505);
        await delay(800);
        await screenshot(host, "four-ready");
        await clickGame(host, 152, 505);
        await until(async () => (await Promise.all(guests.map(g => g.page.evaluate(() => roomProbe.snapshots)))).every(n => n >= 5),
            "each guest receives battle snapshots");
        const localOnly = await host.page.evaluate(ip => roomProbe.connections.every(c => c.getConfiguration().iceServers
            .every(s => [s.urls].flat().every(url => url.startsWith("stun:" + ip + ":")))), server.ip);
        if (!localOnly) throw new Error("LAN rooms used an external ICE server");
        const snapshots = await Promise.all(guests.map(g => g.page.evaluate(() => roomProbe.snapshots)));
        if (directory && host.rosterChanges.join(",") !== "1,2,3,4") throw new Error("Unexpected room sizes: " + host.rosterChanges);
        const paths = await Promise.all(guests.map(g => g.page.evaluate(async () => {
            const pc = roomProbe.connections.find(c => c.connectionState === "connected");
            const stats = await pc.getStats();
            const transport = [...stats.values()].find(s => s.type === "transport" && s.selectedCandidatePairId);
            const pair = stats.get(transport?.selectedCandidatePairId) ||
                [...stats.values()].find(s => s.type === "candidate-pair" && s.nominated && s.state === "succeeded");
            const remote = stats.get(pair.remoteCandidateId);
            return { address: remote.address, protocol: remote.protocol, type: remote.candidateType,
                sent: pair.bytesSent, received: pair.bytesReceived };
        })));
        if (paths.some(p => p.protocol !== "udp" || p.type === "relay" || !p.sent || !p.received)) throw new Error("Missing direct UDP traffic");
        writeFileSync(path.join(output, routeName + ".json"), JSON.stringify({ room, roster: host.rosterChanges, snapshots, paths }, null, 2));
        await screenshot(host, "four-playing");
        console.log("PASS: four players on LAN-only HTTP started a match via " + (directory ? "automatic discovery" : "the same link with zero guest clicks"));
        if (errors.length) throw new Error(errors.join("\n"));
    } catch (error) {
        for (const player of players) {
            await screenshot(player, "failed-" + player.label).catch(() => {});
            console.error(player.label, "published roster", player.publishedPlayers, "directory", player.directoryOnline, "signals", player.events, await player.page.evaluate(() => ({ states: roomProbe.states, connections: roomProbe.connections.map(c => ({
                state: c.connectionState, gathering: c.iceGatheringState, local: c.localDescription?.type, remote: c.remoteDescription?.type
            })) })).catch(() => null));
        }
        throw error;
    } finally {
        for (const player of players) await player.page.close();
    }
}

async function verifyProviderLoss(browsers) {
    routeName = "provider-loss";
    const first = await startPlayer(browsers[0], server.url, "host-a");
    const survivor = await startPlayer(browsers[3], server.url, "host-b");
    const viewer = await startPlayer(browsers[1], server.url, "viewer");
    await until(() => first.canHost && survivor.canHost && viewer.directoryOnline, "both independent providers online");
    const marker = player => player.page.evaluate(async () => {
        const res = await fetch("/lan-site", {method: "HEAD", cache: "no-store"});
        return [res.headers.get("Yichuan-Provider"), res.headers.get("Yichuan-Entry")];
    });
    const [idA, roleA] = await marker(first);
    const [idB, roleB] = await marker(survivor);
    if (!idA || !idB || idA === idB || roleA !== "active" || roleB !== "standby")
        throw new Error("Missing independent room providers or incorrect initial entry owner");
    await createRoom(first);
    await until(() => viewer.rooms.length === 1, "new room A visible");
    const roomA = viewer.rooms[0].id;
    await createRoom(survivor);
    await until(() => viewer.rooms.length === 2, "A and B advertised on separate PCs");
    const roomB = viewer.rooms.find(r => r.id !== roomA).id;
    await viewer.page.close();
    writeFileSync(path.join(output, "power-off-a.request"), "");
    await until(() => existsSync(path.join(output, "power-off-a.done")), "first host VM powered off");
    await until(async () => (await marker(survivor))[1] === "active", "surviving provider publishes the fixed LAN name");
    const fresh = await startPlayer(browsers[2], server.url, "new-guest");
    await until(() => fresh.rooms.length === 1 && fresh.rooms[0].id === roomB, "new player sees only the surviving room");
    if ((await marker(fresh))[0] !== idB) throw new Error("The new player did not discover the surviving PC");
    await clickGame(fresh, 720, 425);
    await until(async () => survivor.publishedPlayers === 2 && await connected(fresh, 1), "new player joins B after A powers off");
    await screenshot(survivor, "new-guest-joined");
    writeFileSync(path.join(output, "provider-loss.json"), JSON.stringify({idA, idB, roomA, roomB, players: 2}, null, 2));
    console.log("PASS: A powered off; a new player found B from the same website and joined its existing room");
    await survivor.page.close();
    await fresh.page.close();
}

async function main() {
    if (devices.length !== 4 || new Set(devices).size !== 4 || !server.url) {
        throw new Error("Run test_lan_vms.py with four independent guest machines");
    }
    const browsers = [];
    try {
        for (const device of devices) browsers.push(await chromium.connectOverCDP(device));
        const ice = await Promise.all(browsers.map((browser, i) => inspectLanIce(browser, i === 0 ? server.loopback : server.url)));
        writeFileSync(path.join(output, "ice.json"), JSON.stringify(ice, null, 2));
        console.log("LAN ICE candidates", JSON.stringify(ice));
        await runScenario(browsers, true);
        await runScenario(browsers, false);
        if (process.env.LAN_BASELINE) {
            const currentUrl = server.url;
            server.url = process.env.LAN_BASELINE;
            try {
                await runScenario(browsers, true, "previous-directory");
            } catch (error) {
                writeFileSync(path.join(output, "previous-directory-failure.txt"), String(error));
                console.log("Previous build comparison:", error.message);
            }
            server.url = currentUrl;
        }
        await verifyProviderLoss(browsers);
    } finally {
        await Promise.all(browsers.map(browser => browser.close()));
    }
}

main().catch(error => { console.error(error); process.exitCode = 1; });
