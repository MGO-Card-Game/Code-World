"""Native pixel layouts shared by the art importer and its PNG checks."""

import json
from functools import cache
from pathlib import Path

from PIL import Image, ImageChops, ImageFilter


INK = (13, 9, 20)
NEAREST = Image.Resampling.NEAREST
ASSETS = Path(__file__).resolve().parents[2] / "godot" / "assets"
REWARD_SIZE = 48
REWARD_COLUMNS = 4
REWARD_ROWS = 5
REWARD_COUNT = 19
SPECS = json.loads(Path(__file__).with_name("enemy_art_specs.json").read_text(encoding="utf-8"))
# Close-ups have their own silhouettes. Keep the side-view enemy specs unchanged.
GIANT_SPRITES = {
    "frostFang": (278, 108), "traveler_back": (42, 48),
    "dragon": (672, 388), "dragon_upper_arm": (220, 174), "dragon_claw": (288, 184),
    "traveler_summit": (68, 52), "traveler_thrust": (90, 56),
}
# Each 4×2 map atlas cell has transparent gutters. Keep a consistent footprint
# for the two chest frames, with a little more height for the gate and altar.
LANDMARKS = {
    "gate": (20, 20), "start": (20, 17), "treasure": (17, 14), "spring": (19, 16),
    "blessing": (16, 19), "shop": (19, 17), "tunnel": (19, 16), "treasure_open": (19, 16),
}
GATES = {
    "gate_foothill": (20, 28), "gate_mountainside": (20, 28), "gate_summit": (20, 28),
    "campfire": (10, 12), "crystals": (13, 12), "basalt": (14, 12),
}
ICON_SHEETS = {
    "status": (16, 3, (
        "affix_agile", "affix_cornered", "affix_frenzied",
        "affix_honed", "affix_ironclad", "affix_venomous",
        "affix_vigorous", "status_frost", "status_disintegrate",
    )),
    # Single additions do not change the grid of the original status sheet.
    "cunning": (16, 1, ("affix_cunning",)),
    "forged": (12, 1, ("forged",)),
    "categories": (24, 4, (
        "eq_weapon", "eq_armor", "eq_shoes", "eq_accessory",
        # Keep the original second row so the first row is still sampled at half height.
        None, None, None, None,
    )),
}


def isolated(mask):
    """Opaque pixels without any of their eight neighbors."""
    pixels = mask.load()
    for y in range(mask.height):
        for x in range(mask.width):
            if pixels[x, y] and not any(
                pixels[nx, ny]
                for ny in range(max(0, y - 1), min(mask.height, y + 2))
                for nx in range(max(0, x - 1), min(mask.width, x + 2))
                if (nx, ny) != (x, y)
            ):
                yield x, y


def foot_center(mask):
    _, top, _, bottom = mask.getbbox()
    band = mask.crop((0, bottom - max(1, (bottom - top) // 10), mask.width, bottom))
    left, _, right, _ = band.getbbox()
    return (left + right) / 2


@cache
def asset_specs():
    """Exact path -> (native canvas, purpose). Equal basenames need not share a layout."""
    specs = {}

    def add(folder, names, size, purpose):
        for name in names:
            specs[f"{folder}/{name}.png"] = (size, purpose)

    regions = ("foothill", "mountainside", "summit")
    for folder in ("battle/backgrounds", "map/backgrounds"):
        add(folder, regions, (480, 270), "opaque")
    add("battle/giants", ("cloud_altar", "ice_shelf"), (480, 270), "opaque")
    for name, size in GIANT_SPRITES.items():
        add("battle/giants", [name], size, "giant")
    for name, spec in SPECS.items():
        add("battle/enemies", [name], tuple(spec["canvas"]), "enemy")
    add("battle/travelers", (f"seat_{n}" for n in range(4)), (80, 80), "traveler")
    for side, _, names in ICON_SHEETS.values():
        add("icons", (name for name in names if name is not None), (side, side), "icon")
    # Forge was drawn separately. Adding it to LANDMARKS would shift the 4×2 source grid.
    for name in (*LANDMARKS, *GATES, "forge"):
        add("map/landmarks", [name], (24, 32 if name.startswith("gate_") else 24), "landmark")
    add("rewards", ["items"], (REWARD_COLUMNS * REWARD_SIZE, REWARD_ROWS * REWARD_SIZE), "rewards")
    add("scrolls", ("essentials", "legends"), (192, 128), "scrolls")
    # WO33 uses native 64px illustrations, without the older 32px doubling.
    add("scrolls", ["duel"], (192, 128), "native_scrolls")
    add("scrolls", ("assault", "bulwark", "dice", "journey", "trickery", "utility"), (256, 128), "scrolls")

    catalog = json.loads((ASSETS.parent / "data/content_catalog.json").read_text(encoding="utf-8"))
    add("events", catalog["mapEvents"], (144, 144), "opaque")
    add("fonts", ["invite-code"], (496, 96), "font")
    add("lobby", ["summit-camp"], (480, 270), "opaque")
    add("lobby", ["camp-travelers"], (168, 42), "strip")
    add("lobby", ["campfire"], (112, 28), "strip")
    add("lobby", ["drawer-trim"], (128, 48), "cutout")
    add("ui", ["ui_kit"], (256, 208), "cutout")
    add("shop", ("campsite", "forest", "forge", "observatory", "snow_market"), (480, 270), "opaque")
    add("shop", ("forest_counter", "cloud_counter", "star_counter", "forge_workshop"), (480, 270), "opaque")
    add("shop", ["forge_tools"], (128, 64), "forge_tools")
    add("shop", ("displays", "cloud_displays", "star_displays"), (288, 128), "displays")
    add("shop", ("forest_nav", "cloud_nav", "star_nav"), (78, 72), "market_nav")
    add("shop", (*regions, "snow_trader"), (160, 212), "opaque")
    add("shop", ["camp"], (160, 160), "opaque")
    add("shop", ["items"], (320, 320), "shop")
    add("shop", ("lucky_spear", "soft_armor", "kings_ring"), (32, 32), "gear")
    # The diagonal spear tip reaches the top and right edges of its standalone tile.
    add("shop", ["longinus_spear"], (32, 32), "cutout")
    add("shop", ["smith_hammer"], (20, 20), "cutout")
    add("shop", ["oni_dusk"], (288, 116), "opaque")
    add("shop", ["oni_mask"], (50, 43), "cutout")
    add("shop", ["oni_blade_awakened"], (32, 32), "effect")
    add("sprites", "bag cave chest coin crown d1 d2 d3 d4 d5 d6 drop gate heart key quest scroll shield skull star sword tent".split(),
        (12, 12), "cutout")
    add("sprites", ("bandit", "hero", "rival", "slime"), (16, 16), "cutout")
    add("sprites", ["d20"], (200, 60), "dice")
    add("sprites", ["summit_d6"], (360, 200), "pip_dice")
    add("sprites", ["scroll_back"], (72, 92), "opaque")
    add("sprites", ["scroll_back_small"], (44, 56), "opaque")
    add("sprites", ("scroll_forest", "scroll_frost", "scroll_sunset", "scroll_twilight"), (32, 32), "opaque")
    return specs


def grid_errors(image, cell, count, margin=0, *, clean=False, bottom=False):
    width, height = cell
    seen = set()
    for i in range((image.width // width) * (image.height // height)):
        row, col = divmod(i, image.width // width)
        tile = image.crop((col * width, row * height, (col + 1) * width, (row + 1) * height))
        alpha = tile.getchannel("A")
        bounds = alpha.getbbox()
        if i >= count:
            if bounds:
                yield f"reserved cell {i} must be empty"
            continue
        if not bounds:
            yield f"empty cell {i}"
            continue
        left, top, right, base = bounds
        if min(left, top, width - right, height - base) < margin:
            yield f"cell {i} needs a {margin}px margin"
        if bottom and base != height:
            yield f"misaligned frame {i}"
        if clean and any(isolated(alpha)):
            yield f"isolated pixel in cell {i}"
        # Invisible RGB in transparent gutters must not make a duplicate look unique.
        signature = tile.convert("RGBa").tobytes()
        if signature in seen:
            yield f"duplicate cell {i}"
        seen.add(signature)


def die_pixel_errors(tile, side):
    if side >= 48:
        half = tile.resize((tile.width // 2, side // 2), NEAREST)
        if half.resize(tile.size, NEAREST).tobytes() != tile.tobytes():
            yield f"unequal art pixels in {side}px die"


def dice_errors(image):
    # See roll_face.gd: five native faces and two rows of ten digits.
    mask = image.getchannel("A")
    for x, side in ((0, 60), (60, 48), (108, 36), (144, 32), (176, 24)):
        tile = image.crop((x, 0, x + side, side))
        alpha = tile.getchannel("A")
        if not alpha.getbbox():
            yield f"missing {side}px die"
        else:
            if any(isolated(alpha)):
                yield f"isolated pixel in {side}px die"
            yield from die_pixel_errors(tile, side)
            # The central facet is the shared dark ground for both digit sizes.
            c = side // 2
            core = tile.crop((c - 3, c - 3, c + 3, c + 3))
            if core.getchannel("A").getextrema()[0] != 255 or core.convert("L").getextrema()[1] > 90:
                yield f"invalid numeral ground in {side}px die"
        mask.paste(0, (x, 0, x + side, side))
    for y, w, h in ((36, 7, 9), (46, 9, 12)):
        box = (108, y, 108 + 10 * w, y + h)
        yield from grid_errors(image.crop(box), (w, h), 10)
        mask.paste(0, box)
    if mask.getbbox():
        yield "pixels outside dice and digit regions"


def validation_errors(asset, rgba):
    spec = asset_specs().get(asset)
    if spec is None:
        return ["unclassified asset"]
    size, purpose = spec
    if rgba.size != size:
        return [f"expected {size[0]}x{size[1]} {purpose}"]
    mask = rgba.getchannel("A")
    bounds = mask.getbbox()
    if not bounds:
        return ["empty image"]
    errors = []
    if sum(mask.histogram()[1:255]):
        errors.append("non-binary alpha")
    if purpose in ("opaque", "scrolls", "native_scrolls"):
        if mask.getextrema() != (255, 255):
            errors.append("expected opaque image")
        if purpose == "scrolls":
            half = rgba.resize((rgba.width // 2, rgba.height // 2), NEAREST)
            if half.resize(size, NEAREST).tobytes() != rgba.tobytes():
                errors.append("unequal art pixels")
        if purpose in ("scrolls", "native_scrolls"):
            errors.extend(grid_errors(rgba, (64, 64), rgba.width // 32))
        return errors
    if mask.getextrema()[0] != 0:
        errors.append("expected transparent background")
    if purpose == "rewards":
        errors.extend(grid_errors(rgba, (REWARD_SIZE, REWARD_SIZE), REWARD_COUNT, 2, clean=True))
    elif purpose == "shop":
        errors.extend(grid_errors(rgba, (32, 32), 91, 1))
    elif purpose == "displays":
        errors.extend(grid_errors(rgba, (96, 64), 6, bottom=True))
    elif purpose == "market_nav":
        errors.extend(grid_errors(rgba, (78, 36), 2))
    elif purpose == "forge_tools":
        errors.extend(grid_errors(rgba, (64, 64), 2, 1))
    elif purpose == "font":
        errors.extend(grid_errors(rgba, (31, 32), 36, clean=True))
    elif purpose == "strip":
        errors.extend(grid_errors(rgba, (rgba.height, rgba.height), 4, bottom=True))
    elif purpose == "dice":
        errors.extend(dice_errors(rgba))
    elif purpose == "pip_dice":
        y = 0
        for side in (60, 48, 36, 32, 24):
            row = rgba.crop((0, y, 6 * side, y + side))
            errors.extend(f"{side}px die: {e}" for e in grid_errors(row, (side, side), 6, clean=True))
            errors.extend(die_pixel_errors(row, side))
            if side < 60 and mask.crop((6 * side, y, rgba.width, y + side)).getbbox():
                errors.append(f"stray pixels after {side}px dice")
            y += side
    else:
        left, top, right, bottom = bounds
        margins = (left, top, rgba.width - right, rgba.height - bottom)
        if purpose not in ("cutout", "effect") and min(margins) < 1:
            errors.append("missing transparent margin")
        if purpose == "giant" and margins != (2, 2, 2, 2):
            errors.append("expected two transparent pixels on each edge")
        if purpose == "landmark" and margins[3] != 1:
            errors.append("misaligned landmark base")
        if purpose in ("enemy", "traveler", "giant"):
            body = SPECS[Path(asset).stem] if purpose == "enemy" else {}
            center = (left + right) / 2 if purpose == "giant" or body.get("align") == "center" else foot_center(mask)
            if margins[3] != body.get("bottom_margin", 2) or abs(center - rgba.width / 2) > 2:
                errors.append("misaligned sprite")
        if purpose in ("enemy", "giant", "icon", "landmark"):
            edge = ImageChops.subtract(mask, mask.filter(ImageFilter.MinFilter(3)))
            diff = ImageChops.difference(rgba.convert("RGB"), Image.new("RGB", size, INK))
            if Image.composite(diff, Image.new("RGB", size), edge).getbbox():
                errors.append("incorrect ink outline")
        # The awakened blade includes individual red sparks outside the silhouette.
        if purpose != "effect" and any(isolated(mask)):
            errors.append("isolated opaque pixel")
    return errors
