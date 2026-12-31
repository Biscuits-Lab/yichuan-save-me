// Web Audio is a sink. The simulation clock keeps radio, subtitles and queues
// running even when the browser has no audio device or the player presses M.
const guns = ["Browning", "BrowningB", "BrowningC"];
const hits = ["RaiderHit", "RaiderHitB", "RaiderHitC"];
const wings = ["WingTwo", "WingThree", "WingFour", "WingFive", "WingSix"];
const tower = ["RadioDeparture", "RadioContact", "RadioPair", "RadioReturn"];
const chatter = ["RadioFormation", "RadioSignal", "RadioTurn", "RadioFuel"];
const clamp = x => Math.min(1, Math.max(0, x));

async function get(file) {
  const response = await fetch(new URL("./audio/" + file, import.meta.url));
  if (!response.ok) throw new Error(file + " HTTP " + response.status);
  return response;
}

export function createSound(onError = console.warn) {
  const clips = new Map(), loops = new Map(), voices = new Set();
  let context, master, loading, enabled = false, failed = false;
  // These blueprint defaults also apply when index.json cannot be decoded.
  let config = {RadioIntervalSec:45, PilotRadioIntervalSec:150, WingRadioVolume:.52};
  let lastTime = -1, lastMix, lastEvent, lastWarning, arrival, departure;
  let voice = -1, radioVoice, channelFree, radioReady = 0, nextCall, pilots, wingQueue, heard;
  let salvo, launches, hitCount, hullHits, incoming, blasts, thunder;
  let ended = false, silent = false;
  const slots = new Map();
  const traffic = Array.from({length:18}, () => ({live:false, pass:null}));

  function report(error) {
    console.warn("Flight audio", error);
    if (!failed) onError("部分音效无法播放，可继续飞行");
    failed = true;
  }

  async function loadBank(bank, entries) {
    const raw = await (await get(bank + ".ogg")).arrayBuffer();
    const buffer = await context.decodeAudioData(raw);
    for (const [name, [start, length]] of Object.entries(entries)) {
      if (start + length > buffer.duration) throw new Error("Truncated clip " + name);
      clips.set(name, {buffer, start, length});
    }
  }

  async function load() {
    const index = await (await get("index.json")).json();
    config = index.config;
    await Promise.all(Object.entries(index.banks).map(([bank, entries]) => loadBank(bank, entries).catch(report)));
  }

  async function resume() {
    try {
      if (!context) {
        context = new AudioContext();
        master = context.createGain();
        master.gain.value = .7;
        master.connect(context.destination);
      }
      enabled = true;
      const running = context.resume();
      loading ??= load().catch(report);
      await Promise.all([running, loading]);
    } catch (error) {
      report(error);
    }
  }

  function pause() {
    enabled = false;
    if (context) context.suspend().catch(report);
  }

  function play(name, gain, pitch = 1, loop = false, spatial = false) {
    if (!enabled || context.state !== "running") return;
    const clip = clips.get(name);
    if (!clip || voices.size >= 64) return;
    const source = context.createBufferSource(), volume = context.createGain();
    const balance = spatial ? context.createStereoPanner() : null;
    source.buffer = clip.buffer;
    source.loop = loop;
    source.playbackRate.value = pitch;
    volume.gain.value = gain;
    source.connect(volume);
    if (balance) volume.connect(balance).connect(master);
    else volume.connect(master);
    const item = {source,volume,balance,pitch,gain};
    source.onended = () => {
      voices.delete(source);
      source.disconnect();
      volume.disconnect();
      balance?.disconnect();
    };
    voices.add(source);
    if (loop) {
      source.loopStart = clip.start;
      source.loopEnd = clip.start + clip.length;
      source.start(0, clip.start);
      if (!spatial) loops.set(name, item);
    } else {
      source.start(0, clip.start, clip.length);
    }
    return item;
  }

  function fade(item, seconds) {
    if (!item || !voices.has(item.source)) return;
    const now = context.currentTime;
    const gain = item.volume.gain;
    gain.cancelScheduledValues(now);
    gain.setValueAtTime(gain.value, now);
    gain.linearRampToValueAtTime(0, now + seconds);
    item.source.stop(now + seconds);
  }

  // Match the native voice limits per effect. A rapid burst can replace its
  // oldest report without cutting off an unrelated engine or radio channel.
  function cue(slot, seconds, name, gain, pitch = 1) {
    fade(slots.get(slot), seconds);
    slots.set(slot,play(name,gain,pitch));
  }

  function ride(name, pitch, gain, response) {
    const voice = loops.get(name);
    if (!voice) {
      if (gain > .001) play(name, gain, pitch, true);
      return;
    }
    if (gain < .001) gain = 0;
    const now = context.currentTime;
    if (gain && Math.abs(voice.pitch - pitch) >= .004) {
      voice.source.playbackRate.setTargetAtTime(pitch, now, 1 / response);
      voice.pitch = pitch;
    }
    if (Math.abs(voice.gain - gain) >= .002 || (!gain && voice.gain)) {
      voice.volume.gain.setTargetAtTime(gain, now, 1 / response);
      voice.gain = gain;
    }
  }

  function stopVoices() {
    for (const voice of voices) voice.stop();
    voices.clear();
    loops.clear();
    slots.clear();
    for (const track of traffic) track.pass = null;
    radioVoice = null;
  }

  function reset(t) {
    stopVoices();
    lastMix = lastWarning = arrival = departure = -10;
    lastEvent = salvo = launches = hitCount = hullHits = incoming = blasts = thunder = 0;
    nextCall = Infinity;
    channelFree = 0;
    radioReady = Math.max(0,radioReady-Math.max(0,lastTime));
    pilots = chatter.slice();
    wingQueue = [];
    heard = new Set();
    voice = -1;
    ended = false;
    lastTime = t;
  }

  function mix(s, held, strip) {
    const rotation = Math.min(1.22, s.rpm / 1512), ignition = clamp(s.rpm / 360);
    const air = clamp(s.speed / 7900), roll = s.grounded ? clamp(s.speed / 3000) : 0;
    const load = s.grounded ? 0 : clamp(Math.abs(s.gForce - 1) / 3.8);
    const stress = clamp(load + .3*s.cloudDensity + .15*s.damage), rough = roll * (strip ? 1 : 1.38);
    const rain = s.rain;
    ride("PropEngine", .55 + .75 * rotation, ignition * (.26 + .25 * rotation + .045*s.spinUp), 9);
    ride("WindRush", .76 + .45 * air, .015 + .28 * air + .065 * stress, 4);
    ride("Oxygen", .9 + .23 * stress + .14 * load, .13 + .07 * air + .1 * stress, 1.8);
    ride("Airframe", .83 + .14 * rotation + .09 * rough, .054 * ignition + .13 * rough + .11 * stress + .038*s.spinUp, 6);
    ride("Runway", .49 + .64 * roll, rough * (held.has("KeyB") ? .37 : .3), s.grounded ? 8 : 18);
    ride("CanopyRain", .88 + .13 * rain + .16 * air, rain * (.33 + .13 * air), 5);
    if (s.repairing) {
      if (!loops.has("RepairRatchet")) play("RepairRatchet",.36,1,true);
    } else if (loops.has("RepairRatchet")) {
      fade(loops.get("RepairRatchet"),.03);
      loops.delete("RepairRatchet");
    }
  }

  function transmit(key, gain, t, duration) {
    if (gain > 0) {
      radioVoice = play(key,gain);
      radioReady = t + config.RadioIntervalSec;
    }
    channelFree = t + duration;
  }

  function towerCall(s, call, t) {
    if (call === 0 && config.PilotRadioIntervalSec > 0)
      nextCall = t + config.PilotRadioIntervalSec * (.5 + .1*Math.sin(t*7.31));
    if (heard.has(call) || t < radioReady || t < channelFree || wingQueue.length ||
        s.grounded || s.crashed || s.damage >= .8) return;
    transmit(tower[call],.46,t,3.6);
    heard.add(call);
  }

  function radio(s,t) {
    if (voice >= 0) {
      if (t < channelFree && traffic[13+voice].live) return;
      fade(radioVoice,.04);
      voice = -1;
    }
    if (t < channelFree) return;
    while (wingQueue.length) {
      const wing = wingQueue.shift();
      if (!traffic[13+wing].live) continue;
      voice = wing;
      transmit(wings[wing],config.WingRadioVolume,t,3.75);
      return;
    }
    if (t < radioReady || t < nextCall || !pilots.length || s.grounded || s.crashed ||
        s.damage >= .8 || s.repairing || salvo || s.repairWait > 0) return;
    const i = Math.floor((t * 137) % pilots.length);
    transmit(pilots[i],.39,t,7.1);
    pilots[i] = pilots[pilots.length - 1];
    pilots.pop();
    nextCall = t + config.PilotRadioIntervalSec * (1 + .2*Math.sin(t*3.73));
  }

  // Same listener-right projection, radial Doppler and 11–100 m attenuation
  // as PlaySoundAttached. Convert Echo's square-root law to StereoPanner's angle.
  function flybys(s,t) {
    for (const track of traffic) track.live = false;
    for (const plane of s.planes) {
      if (plane.hp <= 0) continue;
      const track = traffic[plane.id];
      track.live = true;
      if (!enabled || (track.pass && t < track.next)) continue;
      const p = plane.pos, c = s.camPos, v = plane.vel, own = s.playerV;
      const x = p[0]-c[0], y = p[1]-c[1], z = p[2]-c[2], d2 = x*x+y*y+z*z;
      if (d2 > 11500*11500) {
        fade(track.pass,.08);
        track.pass = null;
        continue;
      }
      const vx = v[0]-own[0], vy = v[1]-own[1], vz = v[2]-own[2];
      const approach = -(x*vx+y*vy+z*vz) / Math.sqrt(d2+650*650);
      const speed2 = vx*vx+vy*vy+vz*vz;
      if (!track.pass) {
        if (d2 > 10000*10000 || approach <= 0 || speed2 < 3000*3000) continue;
        track.pass = play("RaiderFlyby",0,1,true,true);
        if (!track.pass) continue;
        track.gain = Math.min(.88,Math.max(.3,Math.sqrt(speed2)/17500));
        track.start = t;
      }
      if (speed2 < 2000*2000) {
        fade(track.pass,.25);
        track.pass = null;
        continue;
      }
      track.next = t + .025;
      const item = track.pass, q = s.camQuat, now = context.currentTime;
      const pitch = 34300/(34300-Math.max(-13500,Math.min(10500,approach)));
      const length = Math.sqrt(d2);
      const pan = length < 1.e-6 ? 0 :
        (x*2*(q[0]*q[1]-q[3]*q[2]) + y*(1-2*(q[0]*q[0]+q[2]*q[2])) +
         z*2*(q[1]*q[2]+q[3]*q[0])) / length;
      const level = track.gain*clamp((10000-length)/8900)*clamp((t-track.start)/.05);
      if (Math.abs(pitch-item.pitch) >= .006) {
        item.source.playbackRate.setTargetAtTime(pitch,now,.008);
        item.pitch = pitch;
      }
      item.volume.gain.setTargetAtTime(level,now,.008);
      item.balance.pan.setTargetAtTime(2/Math.PI*Math.asin(Math.max(-1,Math.min(1,pan))),now,.008);
    }
    for (const track of traffic) if (!track.live && track.pass) {
      fade(track.pass,.12);
      track.pass = null;
    }
  }

  function event(s,strip,e) {
    const {a,b,time:t} = e;
    switch (e.key) {
      case "announce": {
        const old = wingQueue.indexOf(a);
        if (old >= 0) wingQueue.splice(old,1);
        wingQueue.push(a);
        break;
      }
      case "radio":
        towerCall(s,a,t);
        break;
      case "gearSound": {
        if (!s.crashed && t - (a ? departure : arrival) < .65) break;
        if (a) departure=t; else arrival=t;
        const force = s.crashed ? 1 : clamp(b/495);
        const name = a ? "Unload" : s.crashed ? "HardContact" : strip ? "Touchdown" : "TurfContact";
        cue(a ? "depart" : "arrive",.03,name,a ? .245 : s.crashed ? .57 : .245+.215*force,
            .91+.13*clamp(s.speed/3800)-.065*force);
        break;
      }
      case "playThunder": {
        if (s.rain < .01 || s.crashed) break;
        const d = clamp((a-60000)/220000), near = 1-d, slot = thunder++%2;
        if (near > .22) cue("crack"+slot,.11,"ThunderCrack",.60*near*near,1.025-.12*d+.035*Math.sin(t*3.1));
        cue("roll"+slot,.16,"ThunderRoll",.24+.18*near,1.01-.12*d+.026*Math.cos(t));
        break;
      }
      case "gunBurstSound":
        cue("gun"+a%3,.012,guns[a%3],salvo ? .58 : .64,.99+.037*Math.sin(a*2.19)+.022*b);
        salvo++;
        break;
      case "incomingSound": {
        const near = 1/(1+a/36000);
        cue("in"+incoming%3,.025,"RaiderGun",.84*near,.74+.24*near+.048*Math.sin(incoming*2.17));
        incoming++;
        break;
      }
      case "raiderHitSound": {
        const near = 1/(1+a/26000), key = hits[hitCount++%3];
        cue(key,.009,key,.38+.29*near,.91+.12*near+.036*Math.sin(hitCount*2.34));
        break;
      }
      case "cockpitHitSound":
        cue("hull"+hullHits++%3,.02,"CockpitHit",.50,.96+.086*Math.sin(hullHits*2.4));
        break;
      case "collisionSound": {
        const volume = (.36+.39*a)/(1+b/5500);
        cue("hull"+hullHits++%3,.02,"HardContact",volume,.76+.14*a);
        cue("hull"+hullHits++%3,.02,"CockpitHit",volume*.65,.66+.12*a);
        break;
      }
      case "wreckSound": {
        const near = 1/(1+a/72000);
        cue("wreck"+blasts++%4,.09,"RaiderBlast",b ? .49*near : .23+.43*near,
            (b ? .72 : .91)+.11*near+.03*Math.sin(t*5));
        break;
      }
      case "missileLaunchSound":
        cue("launch"+launches++%2,.06,"MissileAway",.62,.98+.04*Math.sin(t*3));
        break;
      case "missileHitSound": {
        const near = 1/(1+Math.max(0,a)/49000);
        cue("impact"+blasts++%2,.12,"MissileImpact",.62*near,.83+.19*near+.035*Math.sin(t*7));
        break;
      }
    }
  }

  function update(s,held) {
    const t = s.time;
    if (lastTime < 0 || t < lastTime || (ended && s.phase === "ready")) reset(t);
    if (!enabled && !silent) stopVoices();
    silent = !enabled;
    lastTime = t;
    const terminal = s.phase === "lost" || s.phase === "landed";
    if (!ended && terminal) {
      fade(radioVoice,.08);
      voice = -1;
      wingQueue.length = 0;
      for (const item of loops.values()) fade(item,.055);
      loops.clear();
      for (const track of traffic) {
        fade(track.pass,.08);
        track.pass = null;
      }
    }
    ended = terminal;
    const strip = s.pos[0]>=config.StartX && s.pos[0]<=config.EndX && Math.abs(s.pos[1])<=config.HalfWidth;
    if (!terminal && enabled && context.state === "running" && t-lastMix>=.025) {
      mix(s,held,strip);
      lastMix = t;
    }
    // The ring may contain several fixed steps. Consume each event exactly once
    // and leave the simulation untouched, even across a mute/unmute cycle.
    const events = s.sounds;
    if (events.length) {
      const first = Math.max(0,lastEvent+1-events[0].id);
      for (let i=first; i<events.length; ++i) {
        event(s,strip,events[i]);
        lastEvent = events[i].id;
      }
    }
    if (terminal) return;
    if (salvo && (s.gunWait<=0 || s.phase!=="combat" || s.grounded)) {
      cue("bolt",.025,"BrowningTail",salvo>2 ? .29 : .21,.97+.04*Math.cos(s.gunShots));
      salvo = 0;
    }
    if (s.lastWarning !== lastWarning) {
      lastWarning = s.lastWarning;
      if (lastWarning < 0) fade(slots.get("alert"),.025);
      else {
        const urgent = s.damage > .90;
        cue("alert",0,"HullKlaxon",urgent ? .28 : .23,urgent ? 1.04 : .96);
      }
    }
    flybys(s,t);
    radio(s,t);
  }

  return {resume,pause,update,get voice(){return voice;}};
}
