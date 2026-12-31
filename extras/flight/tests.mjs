/** Node smoke test for the same WASM and adapter that the browser downloads. */
import assert from 'node:assert/strict';
import {readFile} from 'node:fs/promises';
import {createSim,advanceFrame} from './web/sim.mjs';

const sim=await createSim(await readFile(new URL('./web/flight.wasm',import.meta.url)));
const s=sim.state;
let dt=1/120;
function run(ticks,...keys){
    const held=new Set(keys);
    for(let i=0;i<ticks;i++)sim.step(dt,held);
}
function tap(key){sim.step(dt,null,new Set([key]));sim.step(dt);}
assert.equal(s.phase,'ready');
assert.equal(s.time,0);
assert.equal(s.simTime,0);
assert.equal(s.rain,1);
assert.equal(s.storm,1);
assert.equal(s.forecast,0);
const cloud=s.cloud;
assert.deepEqual(cloud,{
    physical:true,coverage:.894,density:3.68,altitude:100,thickness:6800,
    layoutScale:1,offset:[0,0],drift:[0,0,0],tint:[82/255,101/255,121/255]
});
assert.equal(s.cloudDensity,0);
assert.equal(s.rpm,0);
assert.equal(s.heat,0);
assert.equal(s.thirdPerson,false);
const {drops}=s.fx;
assert.ok(drops.visible && s.fx.dew && drops.positions.length>0);
assert.equal(drops.indices.length%3,0);
assert.ok(Math.max(...drops.indices)<drops.positions.length/3);
assert.ok(drops.positions[0]>40 && drops.positions[2]>60);
const initialX=drops.positions[0];
tap('KeyH');
run(240);
assert.equal(s.forecast,1);
assert.notEqual(drops.positions[0],initialX);
assert.equal(s.storm,1);
assert.ok(Math.abs(Math.hypot(...cloud.drift)-39*s.time)<1.e-8);
assert.ok(Math.abs(Math.atan2(cloud.drift[1],cloud.drift[0])-32*Math.PI/180)<1.e-8);
tap('KeyH');
run(718);
assert.equal(s.forecast,2);
assert.ok(Math.abs(s.storm-.5)<1.e-8);
assert.ok(Math.abs(cloud.altitude-(210-110*(.5-.44)/.56))<1.e-6);
const midDrift=cloud.drift[0];
run(360);
assert.ok(cloud.altitude>210 && cloud.altitude<1820 && cloud.density<2.48);
assert.ok(cloud.drift[0]>midDrift);
run(380);
assert.equal(s.storm,0);
assert.equal(s.rain,0);
assert.equal(s.speed,0);
assert.deepEqual([cloud.coverage,cloud.density,cloud.altitude,cloud.thickness],[.372,1.36,1820,4200]);
const clearDrift=Math.hypot(...cloud.drift);
run(120);
assert.ok(Math.abs(Math.hypot(...cloud.drift)-clearDrift-22)<1.e-8);
tap('KeyH');
run(1450);
assert.equal(s.forecast,0);
assert.equal(cloud.altitude,100);
assert.ok(Math.hypot(...cloud.drift)>clearDrift);

sim.reset();
sim.step(dt,null,null,1,-1);
assert.ok(s.pitch>0 && s.pitch<.04 && s.yaw>0 && s.yaw<.04);
sim.reset();
sim.step(dt,null,null,0,16);
assert.ok(s.pitch<-.45 && s.pitch>-.6);
run(120,'Mouse2');
assert.ok(s.fov<60);
tap('Tab');
assert.ok(s.thirdPerson && s.fov===95);
run(840,'KeyW');
assert.ok(!s.grounded && s.speed>4000 && s.rpm>1400);
run(300,'KeyW','ArrowDown','KeyR');
assert.equal(s.phase,'lost');
assert.ok(s.crashed && s.damage===1);
assert.equal(s.fx.debris.length,3);
assert.ok(s.fx.debris.every(p=>p.id===18 && p.pos.every(Number.isFinite)));
assert.ok(s.fx.fire.count>0 && s.fx.sprites.length>0);
assert.ok(s.sounds.some(e=>e.key==='wreckSound' && e.b===1));
run(1);
tap('KeyR');
assert.equal(s.phase,'ready');
assert.ok(s.thirdPerson && s.grounded && !s.crashed && s.time<.03);
assert.equal(s.speed+s.rpm+s.throttle+s.heat+s.damage,0);
assert.equal(s.storm+s.rain,2);
assert.equal(s.fx.debris.length+s.fx.fire.count+s.fx.wake.count+s.fx.plume.count+s.sounds.length,0);
run(840,'KeyW');
assert.ok(!s.grounded && s.thirdPerson);

// Cross the storm base, then fly out of cloud as the weather clears.
sim.reset();
dt=1/60;
assert.equal(Math.hypot(...cloud.drift),0);
run(420,'KeyW');
run(39,'KeyW','ArrowUp');
assert.equal(s.quat[0],0);
run(261,'KeyW');
assert.ok(s.pos[2]<cloud.altitude*100 && !s.grounded);
assert.equal(s.cloudDensity,0);
assert.ok(Math.abs(s.quat[0])<1.e-8);
run(23*60,'KeyW');
// NativeClouds.h at the pre-integration location (118829.47,.02,56445.33) cm.
assert.ok(Math.abs(s.cloudDensity-.57099187374115)<1.e-5);
assert.ok(s.roll===0 && Math.abs(s.quat[0])>.0005);
run(17*60,'KeyW');
assert.equal(s.cloudDensity,1);
run(1,'KeyW','KeyH');run(59,'KeyW');
run(1,'KeyW','KeyH');run(719,'KeyW');
assert.ok(s.pos[2]>100000 && s.pos[2]<cloud.altitude*100);
assert.equal(s.cloudDensity,0);
// R is gated until defeat. Dive into the ground under the clear preset.
const dive=new Set(['KeyW','ArrowDown']),straight=new Set(['KeyW']);
for(let i=0;i<60*25 && !s.crashed;i++){
    const [x,y,z,w]=s.quat;
    sim.step(dt,Math.asin(2*(x*z-w*y))>-.9?dive:straight);
}
assert.ok(s.crashed && s.cloud.altitude===1820);
const beforeReset=Math.hypot(...cloud.drift);
run(1,'KeyR');
assert.equal(cloud.altitude,100);
assert.ok(Math.abs(Math.hypot(...cloud.drift)-beforeReset-22*dt)<1.e-8);
console.log('PASS H weather presets, advection, in-cloud buffet, clearing and restart');

// Match the native world clock by parking through the duration of a previous
// sortie. Equal crash times must generate identical debris trajectories.
function crash(){
    run(420,'KeyW');
    run(120,'KeyW','ArrowDown');
    assert.ok(s.crashed && s.fx.debris.length===3);
    return s.fx.debris.flatMap(p=>p.pos);
}
sim.reset();
crash();
const epoch=s.simTime;
run(1,'KeyR');
assert.ok(Math.abs(s.time-dt)<1.e-9 && Math.abs(s.simTime-epoch-dt)<1.e-9);
assert.equal(s.lastWarning,-10);
assert.equal(s.lossStart,0);
assert.equal(s.sounds.length,0);
const fragments=crash();
assert.ok(s.lossStart>7 && s.time-s.lossStart>1 && s.time-s.lossStart<2);
assert.equal(s.sounds.find(e=>e.key==='wreckSound').time,s.lossStart);
assert.ok(s.sounds.every(e=>e.time>=0 && e.time<=s.time));
const absoluteTime=s.simTime;
run(1,'KeyR');
const climb=new Set(['KeyW']);
for(let i=0;i<60*300 && s.lastWarning<0 && s.phase!=='lost';i++)sim.step(dt,climb);
assert.ok(s.lastWarning>0 && s.lastWarning===s.time);
assert.ok(Math.abs(s.simTime-s.time-absoluteTime)<1.e-9);
sim.reset();
run(541);
assert.deepEqual(crash(),fragments);
assert.equal(s.simTime,absoluteTime);
console.log('PASS continuous world clock, restart-relative HUD, warnings and sound events');

// Catch-up distributes relative motion and consumes each press only once.
{
    const steps=[], held=new Set(['KeyW']), pressed=new Set(['Tab']);
    const probe={step(t,h,p,x,y){steps.push([t,h.has('KeyW'),p.has('Tab'),x,y])}};
    advanceFrame(probe,1,held,pressed,15,-10);
    assert.equal(steps.length,5);
    steps.forEach((v,i)=>assert.deepEqual(v,[1/60,true,i===0,3,-2]));
    assert.equal(pressed.size,0);
    for(const hz of [30,59.94,60,90,120,144,165,240,360]){
        sim.reset();
        let elapsed=0;
        for(let i=0;i<Math.round(hz*2);i++){
            const now=Math.round(10000*(i+1)/hz)/10000;
            const previous=s.simTime;
            advanceFrame(sim,now-elapsed,held,pressed,0,0);
            assert.ok(s.simTime>previous && Math.abs(s.simTime-now)<1e-9);
            elapsed=now;
        }
    }
    console.log('PASS per-refresh simulation, elapsed time and input splitting');
}

// Fly through combat and landing using the same scheduler as the browser.
for(const hz of [60,120,144,240]){
    dt=1/hz;
    sim.reset();
    const keys=new Set(), phases=new Set(), pressed=new Set();
    let peakHeat=0, locked=false, launched=false;
    const maxima={fire:0,wake:0,plume:0,sprites:0,debris:0,tracers:0,jets:0};
    const sounds=new Set();
    let lightning=false;
    for(let i=0;i<45*hz && s.phase!=='landed';i++){
        keys.clear();
        if (i<hz*21) keys.add('KeyW');
        else {keys.add('KeyS');keys.add('KeyB');}
        keys.add('Mouse0');
        if(s.lock===1){keys.add('KeyX');locked=true;}
        if(i>hz*23.8 && !s.grounded){
            const [x,y,z,w]=s.quat;
            const pitch=Math.asin(2*(x*z-w*y));
            const desired=s.pos[2]>1200?-.2:s.pos[2]>650?-.12:-.045;
            if(pitch>desired+.015)keys.add('ArrowDown');
            if(pitch<desired-.015)keys.add('ArrowUp');
        }
        advanceFrame(sim,dt,keys,pressed,0,0);
        phases.add(s.phase);
        const fx=s.fx;
        assert.strictEqual(fx.drops,drops);
        if(s.lightning.active && s.lightning.flash>0)lightning=true;
        for(const key of ['fire','wake','plume']){
            const m=fx[key];
            if(m.count>maxima[key]){
                maxima[key]=m.count;
                assert.equal(m.count%6,0);
                assert.ok(m.count*6<=m.data.length && m.data.subarray(0,m.count*6).every(Number.isFinite));
                for(let j=5;j<m.count*6;j+=6)assert.ok(m.data[j]>=0 && m.data[j]<=1);
            }
        }
        for(const key of ['sprites','debris','tracers','jets']){
            if(fx[key].length>maxima[key]){
                maxima[key]=fx[key].length;
                assert.ok(fx[key].every(p=>p.pos.every(Number.isFinite)));
            }
        }
        assert.ok(s.sounds.length<=64);
        for(const e of s.sounds)sounds.add(e.key);
        for(const p of s.planes){
            assert.equal(typeof p.blocked,'boolean');
            assert.ok(Number.isFinite(p.radarY+p.radarZ));
        }
        launched||=s.rockets.length>0;
        peakHeat=Math.max(peakHeat,s.heat);
        assert.ok(s.heat>=0 && s.heat<=1);
        assert.ok(s.pos.every(Number.isFinite) && s.camQuat.every(Number.isFinite));
        assert.ok(Math.abs(Math.hypot(...s.quat)-1)<1e-6);
    }
    assert.deepEqual([...phases],['ready','combat','break','return','landed']);
    assert.ok(locked && launched && s.missiles<4);
    assert.ok(s.hits>0 && s.enemyShots>0 && peakHeat>.5 && s.heat===0);
    assert.equal(s.wave,2);
    assert.equal(s.kills,3);
    assert.ok(s.grounded && s.speed<350 && !s.crashed);
    assert.ok(lightning);
    assert.ok(Object.values(maxima).every(n=>n>0));
    for(const cue of ['gearSound','gunBurstSound','playThunder','missileLaunchSound','wreckSound','radio'])
        assert.ok(sounds.has(cue),cue);
    assert.equal(s.phaseIndex,5);
    assert.ok(s.missileHits>0 && s.fired>0);
    assert.ok(s.fx.debris.length===0 && s.fx.wake.count===0);
    console.log('PASS '+hz+' Hz flight, effects, audio events, intercept and landing',
        {seconds:+s.time.toFixed(3),shots:s.gunShots,hits:s.hits,kills:s.kills,waves:s.wave});
}
sim.reset();
dt=1/60;
// Allow reinforcements and damage to accumulate. Exercise the circular event
// buffer, warning clock, oil smoke, AI slots, non-impact defeat and debris.
const held=new Set(['KeyW']);
let damaged=false, escorted=false, oil=false, wrapped=false;
for(let i=0;i<60*300 && s.phase!=='lost';i++){
    if(s.damage>.75)held.add('KeyJ'); else held.delete('KeyJ');
    sim.step(dt,held,i===4?new Set(['Tab']):null);
    if(s.fx.oil.length)oil=true;
    if(s.fx.warningGlow>0)damaged=true;
    if(s.planes.some(p=>p.ally))escorted=true;
    if(s.sounds.length===64 && s.sounds[0].id>1){
        wrapped=true;
        assert.equal(s.sounds[63].id-s.sounds[0].id,63);
    }
}
assert.ok(damaged && escorted && oil && wrapped);
assert.equal(s.phase,'lost');
assert.ok(!s.crashed && s.fx.debris.length===3);
assert.ok(s.sounds.some(e=>e.key==='wreckSound' && !e.b));
console.log('PASS reinforcement flight, oil smoke, warning lights, event queue and loss');
