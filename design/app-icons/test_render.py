import json
import plistlib
import runpy
import subprocess
import sys
import tempfile
import unittest
from pathlib import Path
from unittest.mock import patch

from PIL import Image, ImageFont

import render


class IconRenderingTests(unittest.TestCase):
    def setUp(self):
        temp = tempfile.TemporaryDirectory()
        self.addCleanup(temp.cleanup)
        self.root = Path(temp.name)
        self.out = self.root / "icons"
        self.out.mkdir()
        for name, value in {"REPO": self.root, "OUT_DIR": self.out, "SHEET": self.root / "sheet.png"}.items():
            self.enterContext(patch.object(render, name, value))

    def check_icon_registration(self, repo):
        # The repository already uses Ruby's YAML parser for its XcodeGen contracts.
        project = json.loads(subprocess.check_output([
            "ruby", "-ryaml", "-rjson", "-e", "puts JSON.generate(YAML.safe_load(File.read(ARGV.fetch(0))))",
            repo / "project.yml",
        ], text=True))
        info = project["targets"]["EksilikApp"]["info"]
        sources = {"project.yml": info["properties"]}
        generated = repo / info["path"]
        if generated.exists():
            with generated.open("rb") as file:
                sources[generated.name] = plistlib.load(file)
        names = {name for name, _, _ in render.ICONS}
        for source, properties in sources.items():
            for device in ("CFBundleIcons", "CFBundleIcons~ipad"):
                registered = properties[device]["CFBundleAlternateIcons"]
                self.assertEqual(set(registered), names, f"{source} {device}")
                for name, declaration in registered.items():
                    self.assertIn(name, declaration["CFBundleIconFiles"], f"{source} {device}")

    def test_registration_from_a_clean_checkout_and_after_generation(self):
        repo = render.HERE.parents[1]
        (self.root / "project.yml").write_bytes((repo / "project.yml").read_bytes())
        self.assertFalse((self.root / "EksilikApp-Info.plist").exists())
        self.check_icon_registration(self.root)
        broken = {key: {"CFBundleAlternateIcons": {}} for key in ("CFBundleIcons", "CFBundleIcons~ipad")}
        with (self.root / "EksilikApp-Info.plist").open("wb") as file:
            plistlib.dump(broken, file)
        with self.assertRaisesRegex(AssertionError, "EksilikApp-Info.plist CFBundleIcons"):
            self.check_icon_registration(self.root)

    def test_registered_assets_are_complete_and_opaque(self):
        repo = render.HERE.parents[1]
        self.check_icon_registration(repo)
        names = {name for name, _, _ in render.ICONS}
        for name in names:
            for suffix, size in render.SIZES.items():
                with Image.open(repo / "Resources" / "AlternateIcons" / f"{name}{suffix}.png") as icon:
                    self.assertEqual((icon.size, icon.mode), ((size, size), "RGB"), icon.filename)

    def test_render_vector_and_pixel_art_through_real_rasterizer(self):
        for name, kind in [("AlternateNeon", "svg"), ("AlternatePixel", "pixel")]:
            render.render_icon(name, kind)
            for suffix, size in render.SIZES.items():
                with Image.open(self.out / f"{name}{suffix}.png") as icon:
                    self.assertEqual((icon.size, icon.mode), ((size, size), "RGB"))
                    self.assertGreater(max(high - low for low, high in icon.getextrema()), 100)
        with Image.open(self.out / "AlternatePixel@1x.png") as icon:
            for y in range(0, 60, 3):
                for x in range(0, 60, 3):
                    self.assertEqual(len(icon.crop((x, y, x + 3, y + 3)).getcolors()), 1)
        render.render_icon("AlternateKlasik", "png")
        self.assertFalse(list(self.out.glob("AlternateKlasik*")))

    def test_alpha_flattening_and_missing_rasterizer(self):
        self.assertEqual(render.flatten(Image.new("RGBA", (1, 1), (200, 30, 0, 128))).getpixel((0, 0)), (100, 15, 0))
        with patch.object(render.shutil, "which", return_value=None), self.assertRaisesRegex(SystemExit, "rsvg-convert"):
            render.rsvg(self.root / "unused.svg", 20)

    def test_contact_sheet_and_copy_show_the_actual_home_screen_rendition(self):
        primary = self.root / "primary.png"
        Image.new("RGB", (180, 180), "white").save(primary)
        Image.new("RGB", (180, 180), "red").save(self.out / "AlternateKlasik@3x.png")
        Image.new("RGB", (120, 120), "blue").save(self.out / "AlternateKlasik@2x.png")
        copy = self.root / "copy.png"
        with patch.object(render, "PRIMARY", primary), patch.object(render, "ICONS", [("AlternateKlasik", "ornament", "png")]):
            for args in [[], ["--sheet-only", "--sheet-copy", str(copy)]]:
                with patch.object(sys, "argv", ["render.py", *args]):
                    render.main()
        self.assertEqual(copy.read_bytes(), render.SHEET.read_bytes())
        with Image.open(copy) as sheet:
            self.assertEqual(sheet.getpixel((362, 216)), (255, 0, 0))
            self.assertEqual(sheet.getpixel((1456, 234)), (0, 0, 255))
            self.assertNotEqual(sheet.getpixel((1396, 174)), (0, 0, 255))

    def test_invalid_target_fails_before_replacing_any_output(self):
        with patch.object(sys, "argv", ["render.py", "AlternatePixel", "typo"]):
            with self.assertRaisesRegex(SystemExit, "unknown icon typo"):
                render.main()
        self.assertEqual(list(self.out.iterdir()), [])
        with patch.object(sys, "argv", ["render.py", "typo"]), self.assertRaisesRegex(SystemExit, "unknown icon"):
            runpy.run_path(str(render.HERE / "render.py"), run_name="__main__")

    def test_font_fallback_renders_a_turkish_picker_label(self):
        fallback = ImageFont.load_default()
        with patch.object(ImageFont, "truetype", side_effect=OSError), patch.object(ImageFont, "load_default", return_value=fallback):
            self.assertIs(render.font(14, bold=True), fallback)
        self.assertGreater(render.font(22, bold=True).getlength("kağıt"), 0)


if __name__ == "__main__":
    unittest.main()
