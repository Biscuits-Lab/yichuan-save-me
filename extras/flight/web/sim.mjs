/** Browser adapter for the CloudAerobatics WASM module.
 * Positions in cm, +X nose, +Y right, +Z up. Quaternion order [x,y,z,w].
 * state.cloud holds layer parameters in metres. cloudDensity is the local
 * 0..1 sample used for buffet, wind noise and wingtip condensation.
 * simTime is continuous across R. time, lossStart, lastWarning and event
 * timestamps are seconds since restart for HUD and audio consumers.
 * Arrays are borrowed by the renderer and refreshed in place after each step.
 */
export async function createSim(binary) {
    if (!binary) {
        const response = await fetch(new URL('./flight.wasm', import.meta.url));
        if (!response.ok) throw new Error('飞行模块下载失败（HTTP ' + response.status + '）');
        binary = await response.arrayBuffer();
    }
    const math=Object.create(Math);
    math.fmod=(a,b)=>a%b;
    math.round=x=>x<0?-Math.round(-x):Math.round(x);
    const {instance} = await WebAssembly.instantiate(binary, {env:math});
    const wasm = instance.exports;
    const range = wasm.mouseRange();
    const axis = delta => Math.max(-1,Math.min(1,delta/range));
    const codes = new Map(), bytes = new Uint8Array(wasm.memory.buffer);
    for (let i=0; ; ++i) {
        const start = wasm.controls(i);
        if (!start) break;
        const text = new TextDecoder().decode(bytes.subarray(start, bytes.indexOf(0, start)));
        codes.set(text, 1<<i);
    }
    const values = new Float64Array(wasm.memory.buffer, wasm.reset(), wasm.capacity());
    const effects = new Float64Array(wasm.memory.buffer, wasm.effects(), wasm.capacity());
    const info = new Uint32Array(wasm.memory.buffer, wasm.streams(), 12);
    const floats = i => new Float32Array(wasm.memory.buffer,info[i],info[i+1]);
    const mesh = i => ({data:floats(i),count:0});
    const fx = {
        wake:mesh(0),fire:mesh(2),plume:mesh(4),fracture:mesh(6),
        drops:{positions:floats(8),indices:new Uint16Array(wasm.memory.buffer,info[10],info[11])},
        sprites:[],debris:[],jets:[],oil:[],tracers:[],blasts:[]
    };
    let contents=values, dirty=true;
    const phases = ['ready','ready','combat','break','return','landed','lost'];
    const state = {pos:[],quat:[],camPos:[],camQuat:[],sightPoint:[],
        planes:[],shots:[],rockets:[],flashes:[],puffs:[],
        cloud:{drift:[],offset:[],tint:[]},
        sounds:[],playerV:[],lightning:{center:[]},dials:[3,4,4].map(n=>({digits:new Array(n)})),
        get fx(){if(dirty)syncEffects();return fx;}
    };
    // Retain audio events across catch-up ticks. Readers consume IDs once.
    const audio=new Float64Array(wasm.memory.buffer,wasm.soundEvents(),64*5);
    const events=['incomingSound','raiderHitSound','collisionSound','wreckSound',
        'missileHitSound','gearSound','playThunder','gunBurstSound','cockpitHitSound',
        'missileLaunchSound','announce','radio'];
    const eventPool=[];
    let serial=-1;
    function syncSounds(latest){
        if(latest===serial)return;
        serial=latest;
        const count=Math.min(latest,64);
        for(let i=0;i<count;i++){
            const offset=((latest-count+i)%64)*5;
            const item=eventPool[i]??={};
            item.id=audio[offset]; item.key=events[audio[offset+1]];
            item.a=audio[offset+2];item.b=audio[offset+3];item.time=audio[offset+4];
            state.sounds[i]=item;
        }
        state.sounds.length=count;
    }
    let cursor;
    const number = () => contents[cursor++];
    const vec = a => {a[0]=number();a[1]=number();a[2]=number();};
    const rot = a => {vec(a);a[3]=number();};
    const planePool = [], shotPool = [], rocketPool = [], flashPool = [], puffPool = [];
    function collect(pool, dest, read) {
        const count = number();
        if (!Number.isSafeInteger(count) || count<0 || count>contents.length-cursor)
            throw new Error('飞行模块数据越界');
        for (let i=0; i<count; ++i) {
            const item = pool[i] ??= {pos:[],quat:[],vel:[],scale:[],rotation:[]};
            read(item);
            dest[i]=item;
        }
        dest.length=count;
    }
    function plane(p) {
        p.id=number(); p.ally=!!number(); p.hp=number(); p.maxHp=number();
        vec(p.pos); rot(p.quat); vec(p.vel);
        p.blocked=!!number();p.radarY=number();p.radarZ=number();
    }
    function shot(p) {vec(p.pos);vec(p.vel);p.ally=!!number();p.tracer=number();p.age=number();p.extent=number();}
    function rocket(p) {vec(p.pos);vec(p.vel);p.age=number();}
    function flash(p) {vec(p.pos);p.age=number();p.radius=number();}
    function puff(p) {
        vec(p.pos);p.age=number();p.life=number();p.r0=number();p.r1=number();
        p.r=number();p.g=number();p.b=number();
    }
    const spritePool=[], debrisPool=[], jetPool=[], oilPool=[], tracerPool=[], blastPool=[];
    function sprite(p){
        vec(p.pos);p.radius=number();p.r=number();p.g=number();p.b=number();p.alpha=number();
    }
    function piece(p){p.id=number();p.part=number();vec(p.pos);rot(p.quat);}
    function pose(p){p.id=number();vec(p.pos);rot(p.quat);vec(p.scale);}
    function blast(p){p.id=number();vec(p.pos);vec(p.rotation);vec(p.scale);}
    function readMesh(m){
        m.count=number();
        if(!Number.isSafeInteger(m.count) || m.count<0 || m.count*6>m.data.length || m.count%3)
            throw new Error('飞行特效顶点越界');
    }
    function syncEffects(){
        wasm.effects();
        contents=effects;
        cursor=0;
        readMesh(fx.wake);readMesh(fx.fire);readMesh(fx.plume);readMesh(fx.fracture);
        fx.drops.visible=!!number();fx.dew=!!number();fx.warningGlow=number();
        collect(spritePool,fx.sprites,sprite);collect(debrisPool,fx.debris,piece);
        collect(jetPool,fx.jets,pose);collect(oilPool,fx.oil,pose);
        collect(tracerPool,fx.tracers,pose);collect(blastPool,fx.blasts,blast);
        dirty=false;
    }
    function sync() {
        contents=values;
        dirty=true;
        cursor=0;
        const s=state;
        vec(s.pos); rot(s.quat); vec(s.camPos); rot(s.camQuat); vec(s.sightPoint);
        s.fov=number(); s.thirdPerson=!!number(); s.speed=number(); s.throttle=number();
        s.boost=number(); s.rpm=number(); s.propAngle=number();
        s.pitch=number(); s.roll=number(); s.yaw=number();
        s.grounded=!!number(); s.crashed=!!number(); s.damage=number(); s.gForce=number();
        s.wave=number(); s.kills=number(); s.phaseIndex=number();s.phase=phases[s.phaseIndex]; s.heat=number();
        s.missiles=number(); s.lock=number(); s.target=number(); s.smoke=!!number();
        s.storm=number(); s.time=number(); s.gunShots=number(); s.hits=number();
        s.enemyShots=number(); s.escortShots=number(); s.escortKills=number();
        s.repairing=!!number(); s.repairWait=number(); s.delay=number();
        s.overheated=!!number(); s.rain=number(); s.verticalSpeed=number();
        s.aileron=number(); s.elevator=number(); s.rudder=number();
        s.showTask=!!number(); s.stunt=number(); s.reloadElapsed=number();
        s.forecast=number(); s.quickRoll=number();
        s.spinUp=number();s.cloudDensity=number();s.lastWarning=number();s.gunWait=number();
        s.echoWait=number();syncSounds(number());vec(s.playerV);
        const c=s.cloud;
        c.coverage=number();c.density=number();c.altitude=number();c.thickness=number();
        vec(c.drift);c.layoutScale=number();c.offset[0]=number();c.offset[1]=number();
        c.physical=!!number();vec(c.tint);
        s.glance=number();s.sortieTime=number();s.lossStart=number();s.missileHits=number();
        s.fired=number();s.liftoff=number();s.loadout=number();s.repairKey=!!number();
        const l=s.lightning;
        l.age=number();l.distance=number();l.yaw=number();l.flash=number();l.index=number();
        l.active=!!number();vec(l.center);
        s.glass=number();s.bankRing=number();s.horizonDrum=number();s.headingCard=number();
        s.washAngle=number();s.exposureAngle=number();s.exposureIndex=number();
        s.washRadius=number();s.water=number();
        for(const d of s.dials){
            d.angle=number();
            for(let i=0;i<d.digits.length;i++)d.digits[i]=number();
        }
        collect(planePool,s.planes,plane); collect(shotPool,s.shots,shot);
        collect(rocketPool,s.rockets,rocket); collect(flashPool,s.flashes,flash);
        collect(puffPool,s.puffs,puff);
        s.simTime=number();
        return state;
    }
    function mask(set) {
        let bits=0;
        if (set) for (const code of set) bits|=codes.get(code)??0;
        return bits;
    }
    function step(dt,held,pressed,dx=0,dy=0) {
        if (!Number.isFinite(dt+dx+dy) || dt<0) throw new RangeError('无效的飞行输入');
        // Native input normalizes pixel deltas and maps upward motion to positive pitch.
        wasm.step(dt,mask(held),mask(pressed),axis(dx),axis(-dy));
        return sync();
    }
    function reset(){wasm.reset();return sync();}
    return {state:sync(),step,reset};
}

// Advance on every refresh. The native solver subdivides flight physics again
// at 1/120 s. Keep the old catch-up budget and tolerate rounded 60 Hz timestamps.
export function advanceFrame(sim,seconds,held,pressed,dx,dy) {
    const span=Math.min(seconds,5/60);
    const steps=Math.max(1,Math.ceil((span-.0005)*60));
    for(let i=0;i<steps;i++){
        sim.step(span/steps,held,pressed,dx/steps,dy/steps);
        pressed.clear();
    }
}
