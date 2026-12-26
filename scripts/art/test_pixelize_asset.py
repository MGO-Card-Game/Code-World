"""Run with python -m unittest discover -s scripts/art from the repository root."""

import contextlib
import io
import tempfile
import unittest
from pathlib import Path

from PIL import Image, ImageColor

if __package__:
    from . import pixel_specs as pixels, pixelize_asset as art
else:
    import pixel_specs as pixels
    import pixelize_asset as art


class PixelChecks(unittest.TestCase):
    def load(self, name):
        with Image.open(pixels.ASSETS / name) as image:
            return image.convert("RGBA")

    def rejects(self, name, image, message):
        errors = pixels.validation_errors(name, image)
        self.assertTrue(any(message in error for error in errors), (name, errors))

    def test_complete_asset_tree(self):
        files = {path.relative_to(pixels.ASSETS).as_posix() for path in pixels.ASSETS.rglob("*.png")}
        self.assertEqual(files, set(pixels.asset_specs()))
        for name in sorted(files):
            with self.subTest(name=name):
                self.assertEqual(pixels.validation_errors(name, self.load(name)), [])

    def test_path_sensitive_canvas(self):
        for name, wrong in [
            ("sprites/slime.png", "battle/enemies/slime.png"),
            ("map/landmarks/forge.png", "shop/forge.png"),
            ("icons/forged.png", "icons/eq_weapon.png"),
            ("scrolls/essentials.png", "scrolls/assault.png"),
            ("sprites/scroll_back.png", "sprites/scroll_back_small.png"),
        ]:
            with self.subTest(name=name):
                self.rejects(name, self.load(wrong), "expected")
        self.rejects("map/landmarks/unknown.png", self.load("map/landmarks/shop.png"), "unclassified")
        self.rejects("unknown/camp.png", self.load("shop/forest.png"), "unclassified")

    def test_transparency(self):
        for name in ("shop/soft_armor.png", "shop/lucky_spear.png", "sprites/hero.png",
                     "shop/oni_blade_awakened.png", "icons/affix_cunning.png"):
            with self.subTest(name=name):
                image = self.load(name)
                image.putpixel((5, 5), (255, 255, 255, 128))
                self.rejects(name, image, "non-binary")
        for name in ("events/coinRain.png", "shop/snow_trader.png", "battle/backgrounds/summit.png"):
            image = self.load(name)
            image.putpixel((0, 0), (0, 0, 0, 0))
            self.rejects(name, image, "opaque")

    def test_ink_and_margins(self):
        for name in ("icons/affix_cunning.png", "icons/forged.png", "map/landmarks/forge.png",
                     "battle/enemies/slime.png", "battle/giants/dragon.png"):
            with self.subTest(name=name):
                image = self.load(name)
                mask = image.getchannel("A")
                edge = next((x, y) for y in range(image.height) for x in range(image.width) if mask.getpixel((x, y)))
                image.putpixel(edge, (255, 0, 0, 255))
                self.rejects(name, image, "ink outline")
                image.putpixel((0, 0), (*pixels.INK, 255))
                self.rejects(name, image, "margin")
        name = "shop/lucky_spear.png"
        image = self.load(name)
        image.putpixel((2, 2), (*pixels.INK, 255))
        self.rejects(name, image, "isolated")

    def test_alignment(self):
        for name in ("map/landmarks/forge.png", "battle/travelers/seat_0.png",
                     "battle/enemies/watcherWyvern.png", "lobby/camp-travelers.png"):
            image = self.load(name)
            moved = Image.new("RGBA", image.size)
            moved.paste(image, (0, -1))
            self.rejects(name, moved, "misaligned")

    def test_reward_layout(self):
        name = "rewards/items.png"
        source = self.load(name)
        self.rejects(name, source.crop((0, 0, 192, 192)), "expected 192x240")
        for i in (0, 16, 17, 18):
            x, y = (i % 4) * 48, (i // 4) * 48
            image = source.copy()
            image.paste((0, 0, 0, 0), (x, y, x + 48, y + 48))
            self.rejects(name, image, f"empty cell {i}")
            image.paste(source.crop((48, 0, 96, 48)), (x, y))
            image.putpixel((x, y), (12, 34, 56, 0))
            self.rejects(name, image, "duplicate cell")
            image.putpixel((x + 1, y + 1), (*pixels.INK, 255))
            self.rejects(name, image, "margin")
            self.rejects(name, image, "isolated pixel")
        source.putpixel((150, 200), (*pixels.INK, 255))
        self.rejects(name, source, "reserved cell 19")
        with self.assertRaisesRegex(ValueError, "reserved reward 19"):
            art.rewards(source)

    def test_summit_die_rows(self):
        name = "sprites/summit_d6.png"
        sheet = self.load(name)
        self.assertEqual(pixels.validation_errors(name, sheet), [])
        sheet.paste(sheet.crop((0, 60, 48, 108)), (48, 60))
        sheet.paste((0, 0, 0, 0), (120, 176, 144, 200))
        sheet.putpixel((359, 199), (10, 10, 10, 255))
        errors = pixels.validation_errors(name, sheet)
        self.assertIn("48px die: duplicate cell 1", errors)
        self.assertIn("24px die: empty cell 5", errors)
        self.assertIn("stray pixels after 24px dice", errors)

    def test_dice_share_pixel_density_and_leave_dark_numeral_ground(self):
        for name in ("sprites/d20.png", "sprites/summit_d6.png"):
            sheet = self.load(name)
            sheet.putpixel((30, 30), (255, 255, 255, 255))
            self.rejects(name, sheet, "unequal art pixels in 60px die")
        name = "sprites/d20.png"
        sheet = self.load(name)
        sheet.putpixel((188, 12), (255, 255, 255, 255))
        self.rejects(name, sheet, "invalid numeral ground in 24px die")

    def test_other_atlases(self):
        for name, box, expected in (
            ("shop/items.png", (0, 288, 32, 320), "empty cell 90"),
            ("shop/displays.png", (192, 64, 288, 128), "empty cell 5"),
            ("shop/cloud_displays.png", (0, 0, 96, 64), "empty cell 0"),
            ("shop/star_displays.png", (96, 64, 192, 128), "empty cell 4"),
            ("shop/forest_nav.png", (0, 36, 78, 72), "empty cell 1"),
            ("shop/forge_tools.png", (64, 0, 128, 64), "empty cell 1"),
            ("shop/cloud_nav.png", (0, 0, 78, 36), "empty cell 0"),
            ("shop/star_nav.png", (0, 36, 78, 72), "empty cell 1"),
            ("fonts/invite-code.png", (93, 64, 124, 96), "empty cell 35"),
            ("lobby/campfire.png", (56, 0, 84, 28), "empty cell 2"),
            ("sprites/d20.png", (176, 0, 200, 24), "missing 24px die"),
            ("sprites/d20.png", (108, 36, 115, 45), "empty cell 0"),
        ):
            with self.subTest(name=name, box=box):
                image = self.load(name)
                image.paste((0, 0, 0, 0), box)
                self.rejects(name, image, expected)
        name = "scrolls/utility.png"
        image = self.load(name)
        image.putpixel((0, 0), (255, 0, 0, 255))
        self.rejects(name, image, "unequal art pixels")
        name = "scrolls/duel.png"
        image = self.load(name)
        image.paste(image.crop((0, 0, 64, 64)), (64, 0))
        self.rejects(name, image, "duplicate cell 1")

    def test_generator_preserves_grid(self):
        sheet = art.rewards(self.load("rewards/items.png"))
        self.assertEqual(pixels.validation_errors("rewards/items.png", sheet), [])
        with tempfile.TemporaryDirectory() as folder:
            target = Path(folder)
            for name, group in (("forged", "forged"), ("affix_cunning", "cunning")):
                art.icons(self.load(f"icons/{name}.png"), target, group)
                with Image.open(target / f"{name}.png") as icon:
                    self.assertEqual(pixels.validation_errors(f"icons/{name}.png", icon), [])

    def test_cli_does_not_hide_bad_files(self):
        with tempfile.TemporaryDirectory() as folder:
            bad = Path(folder) / "broken.png"
            bad.write_bytes(b"bad png")
            output = io.StringIO()
            with contextlib.redirect_stdout(output):
                self.assertFalse(art.check_paths([bad, pixels.ASSETS / "icons/forged.png"]))
            self.assertIn("1/2 passed", output.getvalue())

    def test_categories_only_export_original_top_row(self):
        sheet = Image.new("RGBA", (96, 48))
        colors = {"eq_weapon": "red", "eq_armor": "blue", "eq_shoes": "green", "eq_accessory": "yellow"}
        for i, color in enumerate(colors.values()):
            sheet.paste(color, (i * 24 + 4, 4, i * 24 + 20, 20))
            sheet.paste("magenta", (i * 24 + 4, 28, i * 24 + 20, 44))
        with tempfile.TemporaryDirectory() as folder:
            target = Path(folder)
            art.icons(sheet, target, "categories")
            self.assertEqual({file.stem for file in target.iterdir()}, set(colors))
            for name, color in colors.items():
                with Image.open(target / f"{name}.png") as icon:
                    self.assertEqual(pixels.validation_errors(f"icons/{name}.png", icon), [])
                    self.assertEqual(icon.getpixel((12, 12)), ImageColor.getcolor(color, "RGBA"))
                    self.assertNotIn((255, 0, 255, 255), {rgb for _, rgb in icon.getcolors()})


if __name__ == "__main__":
    unittest.main()
