"""Build this map's simulation from a local Aurelis source checkout.
    python build_sim.py <Aurelis> [--zig <zig.exe>]
Requires LLVM 22 (clang++, wasm-ld) and Zig 0.14.1 headers. The generated
translation unit is built locally and never distributed.
"""
from pathlib import Path
import argparse, json, math, shutil, re, subprocess, tempfile

HERE = Path(__file__).resolve().parent
parser = argparse.ArgumentParser()
parser.add_argument("engine", type=Path)
parser.add_argument("--zig", default="zig")
parser.add_argument("--ld", default="wasm-ld")
parser.add_argument("--clang", default="clang++")
args = parser.parse_args()
engine = args.engine.resolve()
aviation = engine/"Source/Runtime/SimulationNodes/Aviation"
blueprints = engine/"Samples/Foundry/Content/Blueprints"

def literal(value):
    if type(value) is bool:
        return "true" if value else "false"
    if type(value) is list:
        return "Vec3{" + ",".join(map(literal, value)) + "}"
    return str(float(value))

class Graph:
    """Lower numeric, vector and flow nodes. Fail on unknown gameplay nodes."""
    def __init__(self, name):
        data = json.loads((blueprints/("BP_"+name+".json")).read_bytes())
        self.values = {k:v["default"] for k,v in data["variables"].items()}
        self.nodes = {n["id"]:n for n in data["nodes"]}
        self.flow, self.edges = {}, {}
        for a,b,c,d in data["links"]:
            if d == "Exec":
                self.flow[a,b] = c
            else:
                self.edges[c,d] = a,b

    def fields(self):
        result = ""
        for name,value in self.values.items():
            assert re.fullmatch(r"[a-zA-Z_]\w*", name)
            typename = "Vec3" if isinstance(value,list) else "double"
            result += f"{typename} {name} = {literal(value)};\n"
        return result

    def read(self, node, port):
        if (node,port) not in self.edges:
            vals = self.nodes[node].get("defaults",{})
            if port == "Z" and port not in vals:
                return "0."
            return literal(vals[port])
        key,out = self.edges[node,port]
        item = self.nodes[key]
        op = item["op"]
        val = lambda p:self.read(key,p)
        ops = dict(Add="+", AddVector="+", Multiply="*", Divide="/", Subtract="-", Less="<",
                   Greater=">", Equal="==", GreaterEqual=">=", And="&&", Or="||")
        if op == "Get": return item["variable"]
        if op in ops: return f"({val('A')} {ops[op]} {val('B')})"
        if op == "Not": return f"(!{val('A')})"
        if op == "SelectNumber": return f"({val('Condition')} ? {val('A')} : {val('B')})"
        if op == "BreakVector": return f"{val('Vector')}.{out.lower()}"
        if op == "MakeVector": return "Vec3{" + ",".join(val(p) for p in "XYZ") + "}"
        if op == "ScaleVector": return f"({val('Vector')} * {val('Scale')})"
        if op == "Clamp": return f"std::clamp({val('Value')},{val('Min')},{val('Max')})"
        if op == "VectorLength": return f"len({val('Vector')})"
        if op == "EnhancedInputAction": return "mouse"
        if op == "Tick": return "sim.dt"
        raise ValueError((key,op,out))

    def run(self, key, output="Then"):
        node = self.flow.get((key,output))
        if node is None: return ""
        item = self.nodes[node]
        op = item["op"]
        val = lambda pin:self.read(node,pin)
        if op == "Sequence":
            return "".join(self.run(node,f"Then{i}") for i in range(item["count"]))
        if op == "Branch":
            return f"if({val('Condition')}) {{\n{self.run(node,'True')}}} else {{\n{self.run(node,'False')}}}\n"
        if op == "Set":
            action = f"{item['variable']}={val('Value')};"
        elif op.startswith("Airframe"):
            suffix = op[8:]
            params = {
                "Sample":"Reset", "BankTap":"Right Window Duration",
                "Integrate":"Pitch Roll Yaw Throttle Boost Stunt Brake Loop",
                "Camera":"LookDegrees ThirdPerson DistanceCm HeightCm",
                "Weather":"Cycle", "Radar":"Cycle Mission",
                "Spawn":"Index Ahead Side Height Health","Wave":"First",
                "Weapons":"Missile Trigger MuzzleSpeed FireInterval HeatPerShot Cooling LockSeconds",
                "Pursuit":"", "Ballistics":"HitDamage RepairDelay", "Recover":"Delay LandingSpeed",
                "Repair":"Held Rate", "Trails":"Smoke", "Effects":""
            }
            if suffix in ("Audio","Windscreen","Instruments"):
                action = ""
            else:
                action = f"sim.bp{suffix}(" + ",".join(map(val,params[suffix].split())) + ");"
        elif op == "PlaySound2D":
            action = ""
        else:
            raise ValueError((node,op))
        return action + "\n" + self.run(node)

pilot = Graph("FlyBaby")
opponents = [Graph(n) for n in ["Raider","Wingman"]]
field = next(n["defaults"] for n in pilot.nodes.values() if n["op"]=="AirframeField")
coast = json.loads(field["Shoreline"])
config = "static constexpr double coast[][2]={" + ",".join(
    "{"+",".join(map(literal,point))+"}" for point in coast) + "};\n"
for member,key in zip(("coastX","scaleX","scaleY","startX","endX","halfWidth"),
                      ("OriginX","ScaleX","ScaleY","StartX","EndX","HalfWidth")):
    config += f"static constexpr double {member}={literal(field[key])};\n"

# MI_Aerobatics_Clouds uses the default cloud layout and the three actor
# presets for coverage, extinction, tint and horizontal advection.
level=blueprints.parent/"Maps/CloudAerobatics"
env=json.loads((level/"Environment.json").read_bytes())
lights={r["id"]:r["overrides"] for r in json.loads((level/"Lights.json").read_bytes())
        if r["type"]=="VolumetricCloud"}
assert env["skyModel"]=="Daylight" and env.get("daylightProfile")!="Classic"
direction=None
config+="static constexpr CloudKey cloudKeys[]={\n"
for uid in ("volumetric_cloud","cloud_front","cloud_storm"):
    actor=lights[uid]
    assert actor["cloud.material"]=="MI_Aerobatics_Clouds"
    values=[actor["cloud."+key] for key in ("coverage","density","altitude","thickness","windSpeed")]
    angle=actor["cloud.windDirection"]
    direction=angle if direction is None else direction+math.remainder(angle-direction,360.)
    tint=[v/255 for v in bytes.fromhex(actor["cloud.tint"])]
    config+="{"+",".join(map(literal,[*values,direction,tint]))+"},\n"
config+="};\n"
ai = ""
for graph,name in zip(opponents, ("RaiderAI","WingmanAI")):
    ai += f"struct {name} {{\n" + graph.fields()
    for event in ("JoinFormation","Pursuit","FireControl"):
        ai += "void " + event + "() {\n" + graph.run(event) + "}\n"
    ai += "};\n"

inputs = ""
keys = []
for key,item in pilot.nodes.items():
    if item["op"] != "InputAction": continue
    n = item["key"]
    code = {"MouseLeft":"Mouse0","MouseRight":"Mouse2","1":"Digit1"}.get(n,
        "Arrow"+n if n in ("Left","Right","Up","Down") else "Key"+n if len(n)==1 else n)
    mask = str(1<<len(keys))
    keys.append(code)
    inputs += "if (pressed & "+mask+") {\n"+pilot.run(key,"Pressed")+"}\n"
    inputs += "if (released & "+mask+") {\n"+pilot.run(key,"Released")+"}\n"
inputs += "if (mouse.x || mouse.y) {\n" + pilot.run("mouse_motion","Triggered")+"}\n"
inputs += pilot.run("tk")
assert len(keys)<=31
stick = json.loads((blueprints.parent/"InputActions/IA_FlightStick.json").read_bytes())
assert stick["valueType"] == "Axis2D" and 1 <= stick["mouseDeltaRange"] <= 65536
config += f'static constexpr double mouseRange={literal(stick["mouseDeltaRange"])};\n'

def source(name):
    return (aviation/(name+".h")).read_text(encoding="utf8")
def chunk(text, start, end=None):
    a=text.index(start)
    b=text.index(end,a) if end else len(text)
    return text[a:b]
def method(text, name):
    match = re.search(r"^    (?:static )?[\w:<>]+ "+name+r"\(",text,re.M)
    if not match: raise KeyError(name)
    start = match.start()
    end = text.index("\n    }",start)+6
    return text[start:end]+"\n"

f = source("Flight")
c = source("Combat")
formation = source("Formation")
weather = source("Weather")
view = source("FlightView")
flight = chunk(f,"    // --- Aircraft 6-DOF State","    char jsonBuf")
flight += chunk(f,"    static void advancePuff",'    #include "Weather')
flight += method(f,"wheelHeight") + method(f,"advancePropeller")
flight += chunk(f,"    double glance","    void hidePlume")
flight += method(f,"damped") + method(f,"onRunway") + method(f,"surfaceHeight")
flight += chunk(f,"    double diveScale","    void bankTap")
flight += method(f,"advanceAircraft") + method(f,"trails")
# Preserve the native integrator, including partial ground contact and wreck
# burn emission, while passing registers directly instead of JSON pins.
flight += """
    void bpIntegrate(double pitchIn,double rollIn,double yawIn,double power,double boost,double stunt,bool braking,bool loop) {
        throttle=std::clamp(power,0.,1.); boostTimer=boost; autoStuntType=int(stunt);
""" + chunk(f, "        if(grounded || crashed || damage>=1. || autoStuntType){","    void trails")
flight = flight.replace('brake=p.at("Brake").get<bool>();','brake=braking;')
flight = flight.replace('const bool loop=p.value("Loop",false);','')
assert 'cloudDensity=queryCloudDensity(pos);' in flight
flight += "    void blendCloud(){\n"+chunk(weather,"        constexpr double split=","        char args[192];")
flight += "        applyCloud(late?1:0,std::round(alpha*1.e9)*1.e-9);\n    }\n"
flight = flight.replace('std::lround(nextGroundSmoke/.067)','int(nextGroundSmoke/.067+.5)')
flight += method(weather,"easeWeather") + method(weather,"updateWeather") + method(view,"viewFov")
flight += chunk(c,"    enum class Phase",'    #include "WingTrail')
flight += chunk(c,"    std::array<Raider","    const char* const missileNames")
flight += chunk(c,"    int fired","    const char* const flareNames")
flight += chunk(c,"    Phase phase","    std::array<std::string")
flight += chunk(c,"    double lossStart",'    #include "Breakup')
flight += source("AircraftImpact") + source("AircraftContact") + method(view,"blocked")
flight += chunk(formation,"    int survivors")
flight += chunk(c,"    static Quat along","    void moveHud")
flight += chunk(c,"    static Vec3 gunDirection","    // A camera-facing flame")
flight += chunk(c,"    bool locked()", '    #include "AircraftContact')
flight += chunk(c,"    void resolveShots","    void weapons")
flight += chunk(c,"    void defeatCamera","    void drawFlashes")
# Browser has no native object registry. Aircraft slots carry stable numeric IDs.
flight = flight.replace('throw std::invalid_argument("Wave leader is inactive")','__builtin_trap()')
flight = flight.replace('throw std::invalid_argument("Unbound or disabled aircraft slot")','__builtin_trap()')
flight = re.sub(r'\bsetNumber\("(\w+)",', r'bp.\1=(', flight)
flight = re.sub(r'\bheldInput\("(\w+)"\)',r'bp.\1',flight)
# The browser reads world transforms and effects directly from the state buffer.
flight = flight.replace('    std::array<const char*,targetCount> aircraft{};','')
flight = flight.replace('!aircraft[slot]','slot<0 || slot>=targetCount')

def remove_block(start, stop):
    global flight
    flight=flight.replace(chunk(flight,start,stop),"")

remove_block("        if(moved){","        Quat eye;")
remove_block("        if(simTime>=nextLensCheck){","    static double damped")
flight=flight.replace("    static double damped","    }\n    static double damped")
remove_block("            if(speaking==wing)","            announce(wing);")
remove_block("            if (b.tracer>=0) {","    void radar")
flight=flight.replace("    void radar","        }\n    }\n    void radar")
remove_block("                waiting=0;","                clearCombatants();")
remove_block("                if(waiting || speaking>=0)wingRadio();","        if (phase==Phase::Scramble && !grounded)")

flight=flight.replace("        if (phase==Phase::Scramble && !grounded) distantFlak(dt);",
    "            }\n        }\n        if (phase==Phase::Scramble && !grounded) distantFlak(dt);")
flight=flight.replace("        if (burstCount || fireCount || fireVisible) drawRaiderFire();",
                      "        fireMesh.clear(); if (burstCount || fireCount) drawRaiderFire();")
flight=flight.replace("        drawWake();","")  # draw once on demand, after the last fixed step

flight=flight.replace("        applyWeather(dt);","        weatherStep(dt);")

# Extract the native effects with bounded, interleaved browser draw streams.
def splice(text,start,stop,replacement=""):
    a=text.index(start)
    return text[:a]+replacement+text[text.index(stop,a):]

fire=source("RaiderFire")
fire=splice(fire,"    std::array<double,fireCorners","    unsigned fireCount",
            "    Surface<fireCorners> fireMesh; Surface<kMaxPuffs*6> smokeMesh;\n")
fire=splice(fire,"    void hideRaiderFire","    void clearRaiderFire")
fire=fire.replace("hideRaiderFire();","fireMesh.clear();",1)
fire=fire.replace("        if (burstCount==bursts.size())", "        event(hit.point,44.);\n        if (burstCount==bursts.size())")
fire=fire.replace("        // A ruptured tank", "        event(p,size*500.);\n        // A ruptured tank")
fire=fire.replace("void atlasQuad(unsigned& n","void atlasQuad(auto& mesh")
fire=splice(fire,"            double* tile=fireFrames","        };",
            "            mesh.push(p,(cell%4+.01+.98*u)*.25,(cell/4+.01+.98*v)*.25,blend);\n")
fire=fire.replace("atlasQuad(n,view","atlasQuad(fireMesh,view")
fire=fire[:fire.index("        if (!n) return hideRaiderFire")]+"    }\n"
flight+=fire

# Detached pieces stay keyed by (aircraft slot, section). Pivots, spin, bounce,
# air drag, ignition and smoke timing come directly from the shared runtime.
parts=source("Breakup")
parts=splice(parts,"            const auto prefix=","            for(int j=0;j<3;++j)")
parts=splice(parts,"                auto it=resources.find","                piece.pivot=", '                piece.id="bound";\n')
parts=splice(parts,"            char args[320];","            piece.loose=false;")
parts=splice(parts,"            char args[128];","            const double side=")
flight+=parts

# Missiles and wingtip vortices share the original swept ribbon generator.
flight+=source("WingTrail") + method(c,"motorJet") + method(c,"emitWake")
wake=chunk(c,"    static constexpr unsigned nearSpans","    bool locked()")
wake=splice(wake,"    std::array<double,","    void drawWake()",
            "    Surface<(loadout*(wakeSize+nearSpans+extraCells)+2*(targetCount+1)*vortexCapacity)*6> wakeMesh;\n")
wake=splice(wake,"            double* row=vapor","        };","            wakeMesh.push(q,u,age,0.);\n")
wake=wake[:wake.index("        if (!n) {")]+ "    }\n"
flight+=wake
flight=flight.replace("setPoseQuat(plumeNames[i],","jets[i]=Pose(")
plume=chunk(f,"    static Vec3 columnCenter","    std::string smokeCommand")
plume=plume.replace("atlasQuad(count,view","atlasQuad(smokeMesh,view")
plume+=method(f,"publishVfx")
plume=splice(plume,"        smokeCommand =","        for (int i = 0; i < kMaxPuffs",
             "        smokeMesh.clear(); spriteCount=0;\n")
plume=plume.replace("if(!count){","if(!smokeMesh.count){")
plume=plume[:plume.index("            if (!first)")] + """
            if(spriteCount==sprites.size())__builtin_trap();
            sprites[spriteCount++]={center,rad,pf.r,pf.g,pf.b,alpha*.52};
        }
    }
"""
flight+=plume

# Keep the authored strike cadence and pulse. The browser supplies lighting,
# atmosphere, wet material parameters, and the discharge billboard.
light=chunk(weather,"    static constexpr double strikeGaps","    std::string arcMaterial")
light=light.replace("double stormAmount{}, strikeWait","double strikeWait")
light+=method(weather,"stowDischarge")+method(weather,"startDischarge")+method(weather,"electricLight")
light=splice(light,"        if(arcMaterial.empty()){","    double electricLight","    }\n")
light=splice(light,"        if(step!=glowStep","        glowStep=step;")
light=light.replace("if(echoWait<0.)playThunder(dischargeDistance);",
                    "if(echoWait<0. && rainAmount>=.01 && !crashed)playThunder(dischargeDistance);")
flight+=light

# Lamp and oil volumes follow the same warning clock even when audio is muted.
oil=source("EngineDamage")
oil=splice(oil,"    std::string warningMaterial","    // Optical-depth",
           "    int warningGlow{}; void setWarningGlow(int step){ warningGlow=step; }\n")
oil=splice(oil,"    OilParcel oil[8]","    bool hasOil","    OilParcel oil[8]{};\n")
oil=oil.replace("setPoseQuat(p.id, world,", "oilPoses[&p-oil]=Pose(world,")
flight+=oil
flight+=chunk(source("FlightSound"),"    double hullPulseAge()","    void updateRepairSound").replace(
    'warningVoice=playLiveSound(part("HullKlaxon"),urgent?.28:.23,urgent?1.04:.96,false);','')

# Cockpit gauges and anti-overlap radar from the physical instrument cluster.
dial=source("Instruments")
dial=splice(dial,"    void installInstruments()","    void updateGyros()")
dial=splice(dial,"    void installRadar()","    // Displace overlapping")
dial=dial.replace("const char* child{};",'const char* child{"bound"};')
dial=dial.replace("setRelative(g.digits[i],g.axle(i),{0.,-36.*(number%10+w.offset),0.});",
                  "angles[&g-gauges][i]=-36.*(number%10+w.offset);")
flight+=dial

# Reuse the authored pane mesh, runoff and glass-hit algorithm. Arrays are
# statically bounded by the original 100% density and 8 fracture slots.
screen=source("Windscreen")
screen=splice(screen,"    const char* fractureLayer","    void markGlass",
    "    unsigned occupied{},pattern{}; Surface<8*5*6> cracks; void clearGlass(){occupied=0;cracks.clear();}\n")
screen=splice(screen,"            fractureVertices.insert","        };",
    "            cracks.push(p,((tile&1)+u)*.5,((tile>>1)+v)*.5,0.);\n")
screen=splice(screen,"        if(!updateSolidSurface(fractureLayer","        occupied|=")
screen=screen.replace("std::vector<Drop> drops;","std::array<Drop,96> drops;")
screen=screen.replace("std::vector<float> dropVertices;", """std::array<float,3*96*25> dropVertices;
    std::array<unsigned short,96*8*12> indices;
    unsigned vertexCount{},indexCount{};""")
screen=splice(screen,"        if(resources.contains","        frontCount=", """
        const double density=bp.WindscreenDropDensity;
        radiusScale=bp.WindscreenRadiusScale;
        tailRadii=bp.WindscreenTailRadii;
""")
screen=splice(screen,"        drops.resize","        for (unsigned j=0;j<16;++j)", """
        vertexCount=pinCount*pinStride+(dropCount-pinCount)*runStride;
        if(!dropCount || dropCount>drops.size() || vertexCount*3>dropVertices.size())__builtin_trap();
""")
screen=splice(screen,"            if (indices.size()>1)","        };", """
            if(indexCount+3>indices.size() || std::max({a,b,c})>=vertexCount)__builtin_trap();
            indices[indexCount++]=a;indices[indexCount++]=b;indices[indexCount++]=c;
""")
screen=splice(screen,"            for (unsigned j=0;j<1+3*sides","            for (unsigned j=0;j<sides")
screen=splice(screen,"        auto args=std::string","    void resetScreen()","    }\n")
screen=screen[:screen.index('        if (!updatePositions(part("rain")')] + """
        // Undo the native rain-component mount so the renderer can attach
        // the published vertices directly to the fuselage.
        for(unsigned i=0;i<vertexCount;++i) {
            auto* p=dropVertices.data()+3*i;
            const double x=p[0],z=p[2];
            p[0]=float(42.+c15*x-s15*z);
            p[2]=float(80.+s15*x+c15*z);
        }
    }
"""
flight+=screen

# Native calls to Win64-only output devices are replaced by direct state reads.
hooks="""setPoseQuat setPose setRelative showFlightVisuals silence flybySound
    beginPilotRadio chaseReticle updateRepairSound syncPropeller syncAircraftParts"""
for hook in hooks.split():
    flight=re.sub(r"\b"+hook+r"\([^;]*?\);","(void)0;",flight)
path = HERE/"web"
path.mkdir(exist_ok=True)
with tempfile.TemporaryDirectory(prefix="flight-") as tmp:
    stage=Path(tmp)
    def write(name,body): (stage/name).write_text(body,encoding="utf8")
    write("model.inc",chunk(f,"constexpr double PI","struct Airframe")+ai)
    write("variables.inc",pilot.fields())
    write("step.inc",inputs)
    write("airframe.inc",config+flight)
    write("controls.inc",','.join(json.dumps(k) for k in keys))
    target=stage/"flight.wasm"
    zig=Path(shutil.which(args.zig) or args.zig).resolve().parent/"lib"
    inc=[arg for directory in ("libcxx/include","libcxxabi/include","include","libc/include/wasm-wasi-musl",
                               "libc/include/generic-musl") for arg in ["-isystem",str(zig/directory)]]
    command=[args.clang,"--target=wasm32-wasip1","-nostdinc",*inc,"-I",str(engine/"Source/Runtime"),
             "-DNDEBUG","-D_LIBCPP_HAS_MUSL_LIBC","-D_LIBCPP_DISABLE_VISIBILITY_ANNOTATIONS",
             "-D_LIBCPP_HAS_NO_VENDOR_AVAILABILITY_ANNOTATIONS","-D_LIBCPP_HAS_NO_THREADS",
             "-D_LIBCPP_PSTL_BACKEND_SERIAL","-D_LIBCPP_ABI_VERSION=1","-D_LIBCPP_ABI_NAMESPACE=__1",
             "-D_LIBCPP_HARDENING_MODE=_LIBCPP_HARDENING_MODE_NONE","-c","-mbulk-memory","-std=c++20",
             "-O3","-Wno-parentheses-equality","-ferror-limit=100","-fno-exceptions","-fno-rtti","-fvisibility=hidden","-I",str(stage),str(HERE/"sim.cpp"),
             "-o",str(stage/"flight.o")]
    subprocess.run(command,check=True)
    subprocess.run([args.ld,"--strip-all","--no-entry","--allow-undefined","--export=controls",
                    "--export=capacity","--export=soundEvents","--export=effects","--export=streams",
                    "--export=mouseRange","--export=step","--export=reset","--export-memory","-z","stack-size=262144",
                    str(stage/"flight.o"),"-o",str(target)],check=True)
    (path/"flight.wasm").write_bytes(target.read_bytes())
print("Built",path/"flight.wasm",(path/"flight.wasm").stat().st_size,"bytes")
