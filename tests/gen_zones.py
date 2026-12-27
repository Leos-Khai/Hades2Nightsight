"""Writes src/zones.lua from the installed game: every enemy blast that lands somewhere you can leave or dash through.
Run after a game update: python tests/gen_zones.py  (tests/test_mod.py fails when it is needed)"""
import re
from pathlib import Path

CONTENT = Path(r"C:\Program Files (x86)\Steam\steamapps\common\Hades II\Content")
OUT = Path(__file__).parent.parent / "src" / "zones.lua"
# These have a windup of seconds before the blast exists, so they are tracked from the start of the attack.
WINDUP = {"ChronosCircle", "SirenDrummerCircle"}

def number(text): return float(m[0]) if (m := re.match(r"-?[\d.]+", text or "")) else 0

def generate():
    engine, script = {}, {}
    for f in sorted((CONTENT / "Game/Projectiles").glob("Enemy_*.sjson")):
        for block in re.split(r"\n\t\{", f.read_text(encoding="utf-8-sig"))[1:]:
            fields = dict(re.findall(r'\n\t\t(\w+)\s*=\s*"?([^"\n\r]+)"?', block))
            if "Name" in fields: engine[fields["Name"]] = fields
    for f in sorted((CONTENT / "Scripts").glob("ProjectileData*.lua")):
        for block in re.split(r"\n\t(?=\w+ =)", f.read_text(encoding="utf-8-sig"))[1:]:
            fuse = re.search(r"\n\t\tFuse = ([\d.]+)", block)
            if fuse and re.search(r"\n\t\tReticleAnimation", block): script[block.split()[0]] = float(fuse[1])
    def field(name, key):
        while name in engine:
            if key in engine[name]: return engine[name][key]
            name = engine[name].get("InheritFrom")
    lines = []
    for name in sorted(engine):
        get = lambda key: number(field(name, key))
        radius, band, speed, start = get("DamageRadius"), get("HollowBlastRadiusBand"), get("BlastSpeed"), get("BlastStartRadius")
        fuse, total, warned = get("Fuse"), get("TotalFuse"), script.get(name)
        if radius < 100 or get("Speed") > 1 and not warned or get("Damage") + get("DamagePerConsecutiveHit") <= 0 and not warned: continue
        inward = start > 0 and bool(re.search("In$|Reverse$", name))
        kind = ("wave" if band and speed and radius / speed >= 0.5 and (inward or not start)
                else "windup" if name in WINDUP or band > 1000
                else "pool" if field(name, "MultiDetonate") == "true" and total >= 1
                else "blast" if warned or fuse >= 0.4 and field(name, "Type") == "INSTANT" else None)
        if not kind: continue
        zone = {"radius": radius, "x": get("DamageRadiusScaleX") or 1, "y": get("DamageRadiusScaleY") or 1, "fuse": fuse}
        if warned: zone["warned"] = warned
        if kind == "wave": zone |= {"speed": speed, "acceleration": get("BlastSpeedAcceleration"), "start": start}
        # A thin ring that starts small still covers everything out to its radius, so only wide or fixed ones have a safe middle.
        elif band > 1000 or band and start >= radius: zone["inner"] = radius - band
        if kind == "pool": zone["total"] = total
        lines.append(f'\t{name} = {{ kind = "{kind}", ' + ", ".join(f"{k} = {v:g}" for k, v in zone.items() if v) + (", inward = true" if inward else "") + " },")
    return "-- Generated from the game's files by tests/gen_zones.py. Do not edit.\nreturn {\n" + "\n".join(lines) + "\n}\n"

if __name__ == "__main__": OUT.write_text(generate(), encoding="utf-8", newline="\n")
