#include <algorithm>
#include <array>
#include <cmath>
#include <cstdint>
#include <cstring>
#include <new>
#include <numeric>
#include "NativeClouds.h"
#include "model.inc"

namespace {
// WebGL draws interleaved vertices directly from fixed WASM memory.
template<unsigned Capacity> struct Surface {
    std::array<float,6*Capacity> data;
    unsigned count{};
    void clear(){ count=0; }
    void push(Vec3 p,double u,double v,double blend) {
        if(count>=Capacity)__builtin_trap();
        float* dst=data.data()+6*count++;
        dst[0]=float(p.x); dst[1]=float(p.y); dst[2]=float(p.z);
        dst[3]=float(u); dst[4]=float(v); dst[5]=float(blend);
    }
};
struct Pose {Vec3 pos; Quat rotation; Vec3 scale;};
struct Sprite {Vec3 pos; double radius,r,g,b,alpha;};
struct Flight;
struct Player {
    #include "variables.inc"
    void simulate(Flight& sim, unsigned pressed, unsigned released, Vec3 mouse);
};

struct Flight {
    Player bp;
    Quat camera{};
    double fov=95., dt{}, clearTime{}, frontTime{}, switchTime{}, cycleTime{}, transitionFrom{},
           transitionTime{}, stormAmount{}, rainAmount{}, frontSeconds{}, engineThrust{},
           boostThrust{}, dragRatio{}, brakeForce{}, sinkLimit{}, zoom{}, magnification{};
    int forecast{};
    bool heldWeather{}, moved{}, brake{}, zoomEnabled=true;
    static constexpr bool fractureLayer=true;
    static constexpr bool plume=true;
    static const char* part(const char* name){return name;}
    double angles[3][4]{},water=1.,lastWarning=-10.,stormTime{},stormArrival{},flash{};
    unsigned spriteCount{};
    std::array<Pose,8> oilPoses;
    struct Pursuit {
        double lead, climb, lateral, minimum, speed, yaw, pitch, aim, turn, pass, duration;
    };
    struct CloudKey {
        double coverage, density, altitude, thickness, speed, angle;
        Vec3 tint;
    };
    aur::play::CloudFieldConfig cloud{};
    Vec3 cloudVelocity{}, cloudTint{};
    double appliedStorm{};
    #include "airframe.inc"

    std::array<Sprite,kMaxPuffs> sprites;
    std::array<Pose,loadout> jets;
    std::array<RaiderAI,enemyCapacity> attackers{};
    std::array<WingmanAI,escortCapacity> friends{};
    unsigned heldLast{};
    struct Event {Vec3 pos; double born, radius;};
    std::array<Event,32> events{};
    unsigned eventIndex{};
    enum class RadioCall {Departure,Contact,Pair,Return};
    enum Cue {
        Incoming,RaiderHit,Collision,Wreck,MissileHit,Gear,Thunder,MachineGun,
        HullHit,MissileLaunch,Announce,Radio
    };
    struct SoundEvent { double id,key,a,b,time; };
    static_assert(sizeof(SoundEvent)==5*sizeof(double));
    std::array<SoundEvent,64> sounds;
    unsigned soundCount{};
    // Airframe's world clock survives R. The HUD and audio event queue
    // instead use time relative to the current restart.
    double restartTime{};
    double localTime() const { return simTime-restartTime; }
    void sound(Cue type,double a=0.,double b=0.){
        auto& item=sounds[soundCount%sounds.size()];
        item={double(++soundCount),double(type),a,b,localTime()};
    }
    void incomingSound(double distance){sound(Incoming,distance);}
    void raiderHitSound(double distance){sound(RaiderHit,distance);}
    void collisionSound(double severity,double distance){sound(Collision,severity,distance);}
    void wreckSound(double distance,bool ground){sound(Wreck,distance,ground);}
    void missileHitSound(double distance){sound(MissileHit,distance);}
    void gearSound(bool lifting,double sink){sound(Gear,lifting,sink);}
    void playThunder(double distance){sound(Thunder,distance);}
    void gunBurstSound(){sound(MachineGun,shots,heat);}
    void cockpitHitSound(){sound(HullHit);}
    void missileLaunchSound(){sound(MissileLaunch);}
    void announce(int wing){sound(Announce,wing);}
    void radio(RadioCall cue){sound(Radio,int(cue));}
    Flight() {
        clearTime=bp.CloudClearSec; frontTime=bp.FrontSec; switchTime=bp.WeatherBlendSec;
        cycleTime=clearTime+frontTime*2.+bp.StormSec;
        // Weather.h starts the automatic cycle at the arrival of the storm.
        frontSeconds=stormArrival=clearTime+frontTime;
        stormTime=bp.StormSec; strikeWait=strikeGaps[0];
        rainAmount=stormAmount=transitionFrom=1.;
        transitionTime=switchTime;
        cloud.enabled=cloud.physical=true;
        blendCloud();
        liftoff=bp.LiftoffSpeed; engineThrust=bp.EngineThrust; boostThrust=bp.BoostThrust;
        dragRatio=bp.DragFactor; brakeForce=bp.BrakeForce; sinkLimit=bp.SafeDescent;
        bankYaw=bp.BankYawDegrees*DEG2RAD; diveScale=bp.DiveGravityScale;
        coastHold=bp.CoastHoldSeconds; coastDecay=bp.CoastSpeedDecay;
        magnification=bp.CockpitMagnification; collisionDamage=bp.CollisionDamage;
        wingDamageScale=bp.WingDamageScale;
        enemySlots=enemyLimit=int(bp.MaxEnemies);
        escorts=escortCapacity; escortHealth=int(bp.EscortHealth); formations=true;
        enemiesPerEscort=int(bp.EnemiesPerEscort); reinforcementHealth=int(bp.PairHealth);
        duelSpread=bp.DuelSpreadMrad*.001; overlapSeconds=bp.WaveOverlapSec;
        waveAltitude=bp.WaveAltitudeCm; reloadSeconds=bp.MissileReloadSec;
        pos=previousPos={0.,0.,wheelHeight(restPitch)};
        orient=Quat::fromAxisAngle({0,1,0},-restPitch);
        bindBreakup();
        gauges[1].center=bp.AltimeterCenterY;
        radarCenter={bp.RadarCenterX,bp.RadarCenterY,bp.RadarCenterZ};
        radarRadius=bp.RadarRadiusCm; radarRange=bp.RadarRangeCm; radarSpacing=bp.RadarSpacingCm;
        installScreen(); resetScreen(); updateRadar();
        updateCamera(false);
    }
    template<class F> auto ai(int i,F fn) {
        if (allied(i)) return fn(friends[i-enemyCapacity]);
        return fn(attackers[i]);
    }
    void joinFormation(int i){
        ai(i,[i](auto& unit){
            unit.Formation=allied(i)?(i-enemyCapacity)%2:(i?1+(i-1)%2:0);
            unit.JoinFormation();
        });
    }
    Pursuit pursuit(int i,double step,double distance,double height,double targetSpeed,bool engage) {
        return ai(i,[&](auto& unit){
            unit.StepSeconds=step; unit.RangeCm=distance; unit.AltitudeCm=height;
            unit.PlayerSpeed=targetSpeed; unit.Airborne=engage; unit.Pursuit();
            return Pursuit{unit.LeadTime,unit.Climb,unit.Lateral,unit.MinimumPitch,unit.TargetSpeed,
                unit.YawRate,unit.PitchRate,unit.AimCheck,unit.Turn,unit.PassTime,unit.BreakSeconds};
        });
    }
    bool fireSolution(int i,double alignment){
        return ai(i,[&](auto& unit){
            unit.Alignment=alignment; unit.BurstIndex=raiders[i].burst; unit.FireControl(); return unit.Fire!=0.;
        });
    }
    void clearCombatants(){
        focused=tracking=-1;
        delay=lockTime=combatSeconds=0.;
        for(int i=0;i<targetCount;++i) restoreParts(i);
        clearRaiderFire();
        for(auto& trail:wingTrails)trail.clear();
        for(auto& r:raiders) r={};
        for(auto& m:missiles) m={};
        for(auto& b:rounds) b={};
        publishStrength();
    }
    void setCamQuat(Vec3 p,Quat q,double lens) {camPos=p; camera=q; fov=lens;}
    void event(Vec3 p,double radius) {events[(eventIndex++)%events.size()]={p,simTime,radius};}
    void applyCloud(int index,double alpha){
        const auto &a=cloudKeys[index], &b=cloudKeys[index+1];
        auto mix=[&](double x,double y){return std::lerp(x,y,alpha);};
        cloud.coverage=mix(a.coverage,b.coverage);
        cloud.density=mix(a.density,b.density);
        cloud.altitude=mix(a.altitude,b.altitude);
        cloud.thickness=mix(a.thickness,b.thickness);
        cloudTint=lerp(a.tint,b.tint,alpha);
        const double speed=mix(a.speed,b.speed), angle=mix(a.angle,b.angle)*DEG2RAD;
        cloudVelocity={speed*std::cos(angle),speed*std::sin(angle),0.};
        appliedStorm=stormAmount;
    }
    double queryCloudDensity(Vec3 p) const {
        // Match the two-decimal world coordinates of Airframe's location pins.
        auto cm=[](double v){return std::round(v*100.)*.01;};
        return aur::play::sampleCloudDensityCm(cloud,cm(p.x),cm(p.y),cm(p.z),1.);
    }
    void weatherStep(double elapsed){
        water+=std::clamp(rainAmount-water,-elapsed*.09,elapsed*.36);
        if(stormAmount!=appliedStorm)blendCloud();
        flash=electricLight(elapsed);
    }
    void bpSample(bool reset){
        // NativeEnvironment::density passes the integrated displacement as
        // wind at t=1. Keep it continuous through velocity and sortie changes.
        cloud.windX+=cloudVelocity.x*dt;
        cloud.windY+=cloudVelocity.y*dt;
        cloud.windZ+=cloudVelocity.z*dt;
        if(reset){
            const double elapsed=dt,clock=simTime;
            const auto held=heldLast;
            const Player old=bp;
            const Vec3 drift{cloud.windX,cloud.windY,cloud.windZ};
            new(this) Flight;
            dt=elapsed;
            simTime=restartTime=clock;
            cloud.windX=drift.x;cloud.windY=drift.y;cloud.windZ=drift.z;
            // R resets the sortie, keeping the selected camera and continuous
            // inputs without replaying press-only actions such as Tab or H.
            heldLast=held;
            bp.ThirdPerson=old.ThirdPerson;
            bp.ThrottleUp=old.ThrottleUp; bp.ThrottleDown=old.ThrottleDown;
            bp.BankLeft=old.BankLeft; bp.BankRight=old.BankRight;
            bp.LeftArrow=old.LeftArrow; bp.RightArrow=old.RightArrow;
            bp.PushArrow=old.PushArrow; bp.PullArrow=old.PullArrow; bp.PullSpace=old.PullSpace;
            bp.RudderLeft=old.RudderLeft; bp.RudderRight=old.RudderRight;
            bp.BrakeHeld=old.BrakeHeld; bp.LookLeft=old.LookLeft; bp.LookRight=old.LookRight;
            bp.MouseTrigger=old.MouseTrigger; bp.CycleTarget=old.CycleTarget;
            lastLaunch=bp.Missile=old.Missile; lastTaskKey=bp.MissionPanel=old.MissionPanel;
            waitForRelease=bp.Repair=old.Repair; heldWeather=bp.WeatherHeld=old.WeatherHeld;
        }
        simTime+=dt;
        for(auto& p:puffs)if(p.active)advancePuff(p,dt);
        if(looseParts)advanceDebris();
        stepPos=pos; stepOrient=orient;
        bp.StepSeconds=dt; bp.Grounded=grounded; bp.Damage=damage; bp.AltitudeCm=pos.z;
        bp.Authority=std::clamp(speed/4300.,.24,1.12);
        bp.Throttle=throttle; bp.BoostTime=boostTimer; bp.Stunt=autoStuntType;
    }
    void bpBankTap(bool right,double window,double duration) {
        int sign=right?1:-1;
        if(grounded || crashed || damage>=1 || autoStuntType || quickRoll.direction ||
           phase==Phase::Lost || phase==Phase::Landed) {quickRoll.lastTap=0;return;}
        if(quickRoll.lastTap==sign && simTime<=quickRoll.deadline+1e-8)
            quickRoll={0,sign,0.,0.,duration};
        else {quickRoll.lastTap=sign; quickRoll.deadline=simTime+window;}
    }
    void bpCamera(double look,bool chase,double distance,double height){
        if(phase==Phase::Lost){defeatCamera();return;}
        glance=damped(glance,look*DEG2RAD,12.,dt);
        if(std::abs(glance)<.0001 && look==0.)glance=0.;
        updateCamera(moved,chase?distance:0.,chase?height:0.);
    }
    void bpTrails(bool on){trails(on);}
    void bpWeather(bool held){
        updateWeather(dt,held);
        updateScreen(dt);
        const bool solid=propRpm<(exposure==Exposure::Blades?210.:165.);
        const bool fast=propRpm>(exposure==Exposure::Sweep?670.:745.);
        const Exposure next=solid?Exposure::Blades:fast?Exposure::Sweep:Exposure::Arc;
        if(next!=exposure && exposure==Exposure::Blades)exposureAngle=propAngleDeg;
        exposure=next;
    }
    void bpRadar(bool cycle,bool mission){radar(cycle,mission);}
    void bpSpawn(int slot,double ahead,double side,double height,int health){contact(slot,ahead,side,height,health);}
    void bpWave(int first){beginWave(first);}
    void bpWeapons(bool missile,bool trigger,double muzzle,double interval,double heatRate,double cool,double lock){
        if(!active)return;
        shotVelocity=muzzle; fireInterval=interval; heatPerShot=heatRate; cooling=cool; lockSeconds=lock;
        launchControl(dt,active,missile);
        if(!grounded && !crashed && phase==Phase::Scramble)guns(dt,playerV,trigger);
        else heat=std::max(0.,heat-dt*cooling);
    }
    void bpPursuit(){if(active)pursueFlight();}
    void bpBallistics(double hit,double delay){
        if(active){resolveShots(dt,hit,delay);updateMissiles(dt);previousPos=pos;}
    }
    void bpRecover(double interval,double landing){recover(interval,landing);}
    void bpRepair(bool held,double rate){repair(held,rate);}
    void bpEffects(){
        for(auto& f:flashes)if(f.time>0.)f.time-=dt;
        const int warning=hullWarningLevel();
        updateHullSound(warning);
        updateEngineDamage(warning,dt);
        updateRadar();
    }
};
void Player::simulate(Flight& sim,unsigned pressed,unsigned released,Vec3 mouse){
    #include "step.inc"
}

alignas(Flight) unsigned char storage[sizeof(Flight)];
Flight* game;
// Send a checked stream of scalars; geometry is separately bounded above.
struct Snapshot {
    static constexpr unsigned capacity=16384;
    double scalars[capacity];
    unsigned length{};
    void begin() {length=0;}
    double* reserve(unsigned n){
        if(n>capacity-length)__builtin_trap();
        auto p=scalars+length; length+=n; return p;
    }
    void vec(Vec3 v){add(v.x,v.y,v.z);}
    void rot(Quat q){add(q.x,q.y,q.z,q.w);}
    void add(auto... vals){
        auto p=reserve(sizeof...(vals)); ((*p++=double(vals)),...);
    }
    double* count() {auto p=reserve(1);*p=0.;return p;}
} result,fxResult;
double extent(const Flight::Round& r){
    return std::min(2.75,len(r.v)*std::min(.032,(Flight::roundLife-r.time)*.78)/700.);
}
double* snapshot(){
    const auto& s=*game;
    result.begin();
    auto vec=[](Vec3 v){result.vec(v);};
    auto rot=[](Quat q){result.rot(q);};
    auto add=[](auto... vals){result.add(vals...);};
    vec(s.pos);rot(s.orient);vec(s.camPos);rot(s.camera);vec(s.sightPoint());
    add(s.fov,s.bp.ThirdPerson || s.phase==Flight::Phase::Lost,s.speed,s.throttle,s.boostTimer,s.propRpm,
        s.propAngleDeg,s.bp.Pitch,s.bp.Roll,s.bp.Yaw,s.grounded,s.crashed,s.damage,s.gForce,s.wave,s.kills,
        int(s.phase),s.heat,s.magazine,s.lockSeconds?s.lockTime/s.lockSeconds:0.,s.focused,s.bp.Smoke,
        s.stormAmount,s.localTime(),s.shots,s.hits,s.enemyShots,s.escortShots,s.escortKills,s.repairing,s.repairWait,
        s.delay,s.overheated,s.rainAmount,s.verticalSpeed,s.ailDeflectDeg,s.elevDeflectDeg,s.rudDeflectDeg,
        s.showTask,s.autoStuntType,s.reloadElapsed,s.forecast,s.quickRoll.direction);
    add(s.spinUp,s.cloudDensity,s.lastWarning<0.?s.lastWarning:s.lastWarning-s.restartTime,
        s.gunWait,s.echoWait,s.soundCount);vec(s.playerV);
    const auto& c=s.cloud;
    add(c.coverage,c.density,c.altitude,c.thickness,c.windX,c.windY,c.windZ,
        c.layoutScale,c.offsetX,c.offsetY,c.physical);
    vec(s.cloudTint);
    add(s.glance,s.sortieTime,s.phase==Flight::Phase::Lost?s.lossStart-s.restartTime:0.,
        s.missileHits,s.fired,s.liftoff,s.loadout,s.repairKey);
    add(s.dischargeAge,s.dischargeDistance,s.dischargeYaw,s.flash,s.strikeIndex,s.glowStep>0);
    vec(s.dischargeCenter);
    add(s.occupied,s.bankRing.last,s.horizonDrum.last,s.headingCard.last,s.washAngle,
        s.exposureAngle,int(s.exposure),std::clamp((s.propRpm-550.)/460.,.001,1.),s.water);
    for(int i=0;i<3;++i){
        add(s.gauges[i].angle);
        for(int j=0;j<s.gauges[i].count;++j)add(s.angles[i][j]);
    }
    auto count=result.count();
    for(int i=0;i<Flight::targetCount;++i){
        auto& r=s.raiders[i]; if(!r.live() && r.falling<0.)continue;
        ++*count; add(i,Flight::allied(i),r.health,r.maxHealth);
        vec(r.p);rot(Flight::along(norm(r.v),r.bank));vec(r.v);
        add(r.live() && s.blocked(r.p,i),s.radarMarks[i].y,s.radarMarks[i].z);
    }
    count=result.count();
    for(auto& r:s.rounds)if(r.time>0.){
        ++*count; vec(r.p);vec(r.v);add(r.source!=Flight::Shooter::Enemy,r.tracer,Flight::roundLife-r.time,extent(r));
    }
    count=result.count();
    for(auto& r:s.missiles)if(r.flying){
        ++*count; vec(r.p);vec(r.dir*r.speed);add(r.age);
    }
    count=result.count();
    for(auto& e:s.events)if(e.radius>0. && s.simTime-e.born<.32){
        ++*count; vec(e.pos);add(s.simTime-e.born,e.radius);
    }
    for(auto& e:s.flashes)if(e.time>0.){
        ++*count; vec(e.p);add(.32-e.time,e.scale*100.);
    }
    count=result.count();
    for(auto& p:s.puffs)if(p.active){
        ++*count;vec(p.pos);add(p.age,p.maxAge,p.rad0,p.rad1,p.r,p.g,p.b);
    }
    add(s.simTime);
    return result.scalars;
}
}
extern "C" {
const void* soundEvents(){return game->sounds.data();}
unsigned capacity(){return Snapshot::capacity;}
unsigned* streams(){
    static unsigned info[12];
    unsigned* p=info;
    auto entry=[&](auto& buffer,unsigned size){*p++=uintptr_t(buffer.data());*p++=size;};
    auto mesh=[&](auto& m){entry(m.data,m.data.size());};
    auto& s=*game;
    mesh(s.wakeMesh);mesh(s.fireMesh);mesh(s.smokeMesh);mesh(s.cracks);
    entry(s.dropVertices,s.vertexCount*3);entry(s.indices,s.indexCount);
    return info;
}
double* effects(){
    auto& s=*game;
    // Wake and smoke depend on the current eye. Build at most once per
    // rendered tick, after physics has consumed any catch-up substeps.
    s.wakeMesh.clear();
    s.drawWake();
    s.publishVfx();
    auto& o=fxResult;
    o.begin();
    o.add(s.wakeMesh.count,s.fireMesh.count,s.smokeMesh.count,s.cracks.count,
          s.hasWater,s.condensed,s.warningGlow);
    o.add(s.spriteCount);
    for(unsigned i=0;i<s.spriteCount;i++){
        auto& a=s.sprites[i]; o.vec(a.pos);o.add(a.radius,a.r,a.g,a.b,a.alpha);
    }
    o.add(s.looseParts);
    if(s.looseParts)for(int i=0;i<=Flight::targetCount;i++)for(int j=0;j<3;j++){
        const auto& piece=s.sections[i][j];
        if(!piece.loose)continue;
        o.add(i,j);o.vec(piece.center-piece.attitude.rotate(piece.pivot));o.rot(piece.attitude);
    }
    auto pose=[&](int id,const Pose& p){o.add(id);o.vec(p.pos);o.rot(p.rotation);o.vec(p.scale);};
    auto count=o.count();
    for(int i=0;i<s.loadout;++i)if(s.missiles[i].flying){
        ++*count;pose(i,s.jets[i]);
    }
    count=o.count();
    for(int i=0;i<8;++i)if(s.oil[i].age<1.){
        ++*count;pose(i,s.oilPoses[i]);
    }
    count=o.count();
    for(auto& r:s.rounds)if(r.time>0. && r.tracer>=0){
        ++*count;pose(r.tracer,{r.p,Flight::along(norm(r.v)),{extent(r),1.,1.}});
    }
    count=o.count();
    for(int i=0;i<int(s.flashes.size());++i){
        const auto& e=s.flashes[i];
        if(e.time<=0.)continue;
        const double scale=e.scale*std::sin(PI*std::clamp(e.time/.35,0.,1.));
        ++*count;o.add(i);o.vec(e.p);o.vec({e.time*765.,e.time*558.,0});o.vec({scale,scale,scale});
    }
    return o.scalars;
}
const char* controls(unsigned i){
    static constexpr const char* keys[]={
        #include "controls.inc"
    };
    return i<std::size(keys)?keys[i]:nullptr;
}
double mouseRange(){return Flight::mouseRange;}
double* reset(){game=new(storage) Flight; return snapshot();}
double* step(double seconds,unsigned held,unsigned pressed,double mouseX,double mouseY){
    Flight& s=*game;
    s.dt=std::clamp(seconds,0.,.12);
    const unsigned down=held|pressed;
    const unsigned triggers=pressed|(down&~s.heldLast);
    const unsigned releases=s.heldLast&~down;
    s.heldLast=down;
    s.bp.simulate(s,triggers,releases,{mouseX,mouseY,0.});
    return snapshot();
}
}
