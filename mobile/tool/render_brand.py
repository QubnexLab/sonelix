"""Export native icon sizes from the editable master (resvg-py and Pillow)."""
from io import BytesIO
import json
from pathlib import Path
import xml.etree.ElementTree as ET

from PIL import Image
import resvg_py

mobile = Path(__file__).resolve().parents[1]
brand = mobile / "brand"
app = mobile / "app"
res = app / "android/app/src/main/res"
assets = app / "ios/Runner/Assets.xcassets"
svg = (brand / "sonelix.svg").read_text()
ground = '<rect id="ground" width="108" height="108" fill="#10101D"/>'
transparent = svg.replace(ground, "")
(brand / "transparent.svg").write_text(transparent)
(brand / "light.svg").write_text(svg.replace("#10101D", "#F7F7FA"))
path = ET.fromstring(svg).find("{http://www.w3.org/2000/svg}path").attrib["d"]


def export(file, size, clear=False):
    file.parent.mkdir(parents=True, exist_ok=True)
    png = resvg_py.svg_to_bytes(svg_string=transparent if clear else svg, width=size, height=size)
    image = Image.open(BytesIO(png))
    image.convert("RGBA" if clear else "RGB").save(file)


export(brand / "icon-1024.png", 1024)
export(app / "assets/brand/signal.png", 256, True)
for density, size in zip(("mdpi", "hdpi", "xhdpi", "xxhdpi", "xxxhdpi"), (48, 72, 96, 144, 192)):
    export(res / f"mipmap-{density}/ic_launcher.png", size)
    export(res / f"drawable-{density}/launch_signal.png", size * 2, True)
    export(res / f"drawable-{density}/adaptive_signal.png", size * 108 // 48, True)
for entry in json.loads((assets / "AppIcon.appiconset/Contents.json").read_text())["images"]:
    size = float(entry["size"].split("x")[0]) * float(entry["scale"].rstrip("x"))
    export(assets / "AppIcon.appiconset" / entry["filename"], round(size))
for scale, suffix in ((1, ""), (2, "@2x"), (3, "@3x")):
    export(assets / "LaunchImage.imageset" / f"LaunchImage{suffix}.png", 96 * scale, True)
for name, viewport, shift in (("ic_notification", 64, -22), ("ic_themed", 108, 0)):
    (res / f"drawable/{name}.xml").write_text(f'''<vector xmlns:android="http://schemas.android.com/apk/res/android"
    android:width="24dp" android:height="24dp" android:viewportWidth="{viewport}" android:viewportHeight="{viewport}">
    <group android:translateX="{shift}" android:translateY="{shift}">
        <path android:fillColor="#FFFFFFFF" android:pathData="{path}"/>
    </group>
</vector>
''')
