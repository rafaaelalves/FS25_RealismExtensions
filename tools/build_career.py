"""Build the PTO-only FS25 package after texture generation and stamping."""
from pathlib import Path
from xml.etree import ElementTree
from zipfile import ZipFile, ZIP_DEFLATED

OUTPUT = Path("build/FS25_RealismExtensions.zip")
ROOT = {"modDesc.xml", "icon.dds", "scripts/Core.lua", "scripts/Config.lua",
        "scripts/Diagnostics.lua", "scripts/BuildInfo.lua",
        "scripts/api/StateContract.lua", "scripts/api/PTOContract.lua"}
PTO = {"scripts/pto/PTO" + key + ".lua" for key in
       ("Bootstrap", "Control", "HUD", "Inspection", "Model", "Physics", "Profiles", "Resolver", "StateEvent")}
UI = {"scripts/pto/ui/" + name for name in ("pto_dashboardHud.xml", "pto_icon.dds", "pto_icon.svg")}
ALLOWED = ROOT | PTO | UI


def check(zip_path):
    with ZipFile(zip_path) as z:
        if z.testzip() or sorted(z.namelist()) != sorted(ALLOWED):
            raise ValueError("Career archive content mismatch")
        desc = ElementTree.fromstring(z.read("modDesc.xml"))
        files = [item.attrib["filename"] for item in desc.findall("./extraSourceFiles/sourceFile")]
        # PTOControl is loaded by the specialization manager, never twice.
        if sorted(files) != sorted((ROOT | PTO) - {"modDesc.xml", "icon.dds", "scripts/pto/PTOControl.lua"}):
            raise ValueError("Unexpected startup scripts")
        if desc.find("multiplayer").get("supported") != "false":
            raise ValueError("Single player only")
        if desc.findtext("iconFilename") != "icon.dds":
            raise ValueError("Bad mod icon reference")
        for icon in ("icon.dds", "scripts/pto/ui/pto_icon.dds"):
            if z.read(icon)[:4] != b"DDS ":
                raise ValueError(icon)
        for path in ALLOWED:
            if not path.endswith(".lua"):
                continue
            data = z.read(path)
            for token in (b"FSCareerMissionInfo", b"RealismExtensionsTerrain",
                          b"setTerrainHeightAtWorldPos", b"DensityMapModifier", b"scripts/terrain/"):
                if token in data:
                    raise ValueError("Terrain or mission hook in " + path)


if __name__ == "__main__":
    OUTPUT.parent.mkdir(exist_ok=True)
    tmp = OUTPUT.with_suffix(".tmp")
    with ZipFile(tmp, "w", compression=ZIP_DEFLATED, compresslevel=9) as z:
        for name in sorted(ALLOWED):
            z.write(name)
    check(tmp)
    tmp.replace(OUTPUT)
    print("PTO-only package verified:", OUTPUT)
