"""Prepare generated art before Godot import. Requires Python 3.10+ and Pillow."""

import argparse
import json
import math
from pathlib import Path

from PIL import Image, ImageChops, ImageColor, ImageDraw, ImageEnhance, ImageFilter, ImageOps


INK = (13, 9, 20)
NEAREST = Image.Resampling.NEAREST
SPECS = json.loads(Path(__file__).with_name("enemy_art_specs.json").read_text(encoding="utf-8"))
# Close-ups have their own silhouettes. Keep the side-view enemy specs unchanged.
GIANT_SPRITES = {
    "frostFang": (278, 108), "traveler_back": (42, 48),
    "dragon": (598, 374), "dragon_claw": (370, 226),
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
    "categories": (24, 4, (
        "eq_weapon", "eq_armor", "eq_shoes", "eq_accessory",
        "scroll_attack", "scroll_defense", "scroll_utility", "scroll_heal",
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


def sprite(source, args):
    rgba = source.convert("RGBA")
    alpha = rgba.getchannel("A").point(lambda a: 255 if a >= 160 else 0)
    if alpha.getextrema() != (0, 255):
        raise ValueError("sprite source must contain a subject on real transparency")
    rgba.putalpha(alpha)
    rgba = rgba.crop(alpha.getbbox())
    spec = SPECS[args.enemy] if args.enemy else {}
    width, height = args.canvas or spec.get("canvas", (args.size, args.size))
    baseline = args.baseline if args.baseline is not None else height - spec.get("bottom_margin", 2) - 1
    align_feet = (args.align or spec.get("align", "feet")) == "feet"
    center = foot_center(rgba.getchannel("A")) if align_feet else rgba.width / 2
    use_baseline = align_feet or args.baseline is not None or bool(spec)
    available_height = baseline if use_baseline else height - 2
    body_height = args.height or spec.get("body_height", available_height)
    body_width = args.body_width or spec.get("body_width", width - 2)
    scale = min((width / 2 - 1) / max(center, rgba.width - center),
                body_width / rgba.width, min(body_height, available_height) / rgba.height)
    if not 0 < baseline < height or scale <= 0:
        raise ValueError("invalid baseline or inner height")
    small = rgba.resize((max(1, round(rgba.width * scale)), max(1, round(rgba.height * scale))), NEAREST)
    mask = small.getchannel("A")
    for point in list(isolated(mask)):
        mask.putpixel(point, 0)
    if not mask.getbbox():
        raise ValueError("empty sprite after sampling")
    small.putalpha(mask)
    small = small.crop(mask.getbbox())
    mask = small.getchannel("A")
    rgb = Image.new("RGB", small.size, INK)
    rgb.paste(small.convert("RGB"), mask=mask)
    # Maximum coverage keeps rare colors such as an eye or a lantern in a large dark silhouette.
    method = Image.Quantize.MAXCOVERAGE if args.preserve_accents else Image.Quantize.MEDIANCUT
    indexed = rgb.quantize(colors=24, method=method, dither=Image.Dither.NONE)
    if args.accent:
        accent = ImageColor.getrgb(args.accent)
        palette = indexed.getpalette()
        offsets = [index * 3 for _, index in indexed.getcolors()]
        closest = min(offsets, key=lambda i: math.dist(palette[i:i+3], accent))
        palette[closest:closest+3] = accent
        indexed.putpalette(palette)
    rgb = indexed.convert("RGB")
    x = round(width / 2 - foot_center(mask)) if align_feet else (width - small.width) // 2
    # Sampling can shift the center of the lowest row by a pixel.
    x = max(1, min(x, width - small.width - 1))
    y = baseline + 1 - small.height if use_baseline else (height - small.height) // 2
    canvas = Image.new("RGBA", (width, height))
    canvas.paste(rgb, (x, y), mask)
    if args.outline:
        shape = canvas.getchannel("A")
        edge = ImageChops.subtract(shape, shape.filter(ImageFilter.MinFilter(3)))
        canvas.paste((*INK, 255), mask=edge)
    return canvas


def backdrop(source, args):
    if source.convert("RGBA").getchannel("A").getextrema() != (255, 255):
        raise ValueError("background must be opaque")
    image = ImageOps.fit(source.convert("RGB"), (480, 270), method=NEAREST)
    if args.map:
        # Reserve some of the palette for rare hues such as water and lava.
        common = image.quantize(colors=40, dither=Image.Dither.NONE)
        accents = image.quantize(colors=24, method=Image.Quantize.MAXCOVERAGE, dither=Image.Dither.NONE)
        common.putpalette(common.getpalette()[:120] + accents.getpalette()[:72])
        return image.quantize(palette=common, dither=Image.Dither.NONE).convert("RGB")
    # Move the distant edge of the stage to 60% while keeping the full sky and foreground.
    boundary = round(270 * args.horizon)
    if not 0 < boundary < 270:
        raise ValueError("source horizon must lie between 0 and 1")
    split = 162
    sky = image.crop((0, 0, 480, boundary)).resize((480, split), NEAREST)
    ground = image.crop((0, boundary, 480, 270)).resize((480, 270 - split), NEAREST)
    image.paste(sky)
    image.paste(ground, (0, split))
    image = ImageEnhance.Color(image).enhance(0.94)
    return image.quantize(colors=64, dither=Image.Dither.NONE).convert("RGB")


def outer_ink(art):
    """Outline narrow stems and slivers without painting over their highlights."""
    contour = Image.new("RGBA", art.size, INK)
    contour.putalpha(art.getchannel("A").filter(ImageFilter.MaxFilter(3)))
    contour.alpha_composite(art)
    return contour


def landmarks(source, output, gates):
    output.mkdir(parents=True, exist_ok=True)
    specs = GATES if gates else LANDMARKS
    cols = len(specs) // 2
    split = round(source.height * (0.59 if gates else 0.5))
    for i, (name, (width, height)) in enumerate(specs.items()):
        row, col = divmod(i, cols)
        bounds = (source.width * col // cols, split if row else 0,
                  source.width * (col + 1) // cols, source.height if row else split)
        canvas = (24, 32) if height > 20 else (24, 24)
        args = argparse.Namespace(canvas=canvas, body_width=width, height=height,
                                  enemy=None, align="center", baseline=canvas[1] - 3, outline=False,
                                  accent=None, preserve_accents=True)
        # On small landmarks an inset outline would erase the fountain and lantern.
        outer_ink(sprite(source.crop(bounds), args)).save(output / f"{name}.png")


def icons(source, output, group):
    """Split a transparent icon sheet and preserve a one-pixel transparent gutter."""
    size, columns, names = ICON_SHEETS[group]
    rows = len(names) // columns
    output.mkdir(parents=True, exist_ok=True)
    # Insetting ink into 14px of art erases the snowflake's arms and fine blade edges.
    small = size == 16
    side = size - (4 if small else 2)
    args = argparse.Namespace(canvas=(size, size), body_width=side, height=side, enemy=None,
                              align="center", baseline=None, outline=not small, accent=None, preserve_accents=True)
    for i, name in enumerate(names):
        row, col = divmod(i, columns)
        bounds = (round(source.width * col / columns), round(source.height * row / rows),
                  round(source.width * (col + 1) / columns), round(source.height * (row + 1) / rows))
        art = sprite(source.crop(bounds), args)
        (outer_ink(art) if small else art).save(output / f"{name}.png")


def scrolls(source, columns, inset):
    """Pack the two rows of full-bleed art. Never sample across a cell boundary."""
    if source.convert("RGBA").getchannel("A").getextrema() != (255, 255):
        raise ValueError("scroll illustrations must be opaque")
    atlas = Image.new("RGB", (columns * 64, 128))
    for i in range(2 * columns):
        row, col = divmod(i, columns)
        bounds = (round(source.width * col / columns) + inset, source.height * row // 2 + inset,
                  round(source.width * (col + 1) / columns) - inset, source.height * (row + 1) // 2 - inset)
        cell = source.crop(bounds).convert("RGB").resize((32, 32), NEAREST)
        cell = cell.quantize(colors=40, dither=Image.Dither.NONE).convert("RGB")
        atlas.paste(cell.resize((64, 64), NEAREST), (64 * col, 64 * row))
    return atlas


def rewards(source):
    """Prepare a 4×4 transparent atlas of centered 48px reward icons."""
    atlas = Image.new("RGBA", (192, 192))
    args = argparse.Namespace(canvas=(48, 48), body_width=44, height=44, enemy=None, align="center",
                              baseline=None, outline=True, accent=None, preserve_accents=True)
    for i in range(16):
        row, col = divmod(i, 4)
        bounds = (round(source.width * col / 4), round(source.height * row / 4),
                  round(source.width * (col + 1) / 4), round(source.height * (row + 1) / 4))
        atlas.paste(sprite(source.crop(bounds), args), (col * 48, row * 48))
    return atlas


def files(paths):
    result = []
    for path in paths:
        if path.is_dir():
            result.extend(sorted(path.rglob("*.png")))
        else:
            result.append(path)
    if not result:
        raise ValueError("no PNG files to check")
    return result


def check(path):
    with Image.open(path) as image:
        rgba = image.convert("RGBA")
        mask = rgba.getchannel("A")
    width, height = mask.size
    histogram = mask.histogram()
    partial = sum(histogram[1:255])
    bounds = mask.getbbox()
    if not bounds:
        raise ValueError(f"{path}: empty image")
    left, top, right, bottom = bounds
    errors = []
    if partial:
        errors.append("non-binary alpha")
    group = path.parent.name
    if group == "rewards":
        if mask.size != (192, 192):
            errors.append("expected a 4×4 reward atlas")
        seen = set()
        for i in range(16):
            y, x = divmod(i, 4)
            tile = rgba.crop((x*48, y*48, x*48+48, y*48+48))
            alpha = tile.getchannel("A")
            bounds = alpha.getbbox()
            if not bounds or bounds[0] < 2 or bounds[1] < 2 or bounds[2] > 46 or bounds[3] > 46:
                errors.append(f"reward {i} is empty or has no margin")
            if tile.tobytes() in seen or any(isolated(alpha)):
                errors.append(f"duplicate or noisy reward {i}")
            seen.add(tile.tobytes())
    elif group == "scrolls":
        if mask.size not in [(192, 128), (256, 128)] or histogram[255] != width * height:
            errors.append("expected an opaque 3×2 or 4×2 scroll atlas")
        elif rgba.resize((width // 2, height // 2), NEAREST).resize(mask.size, NEAREST).tobytes() != rgba.tobytes():
            errors.append("unequal art pixels")
    elif (group == "backgrounds"
          or (group == "giants" and path.stem in ("cloud_altar", "ice_shelf"))
          or (group != "giants" and mask.size == (480, 270))):
        if mask.size != (480, 270) or histogram[255] != width * height:
            errors.append("expected opaque 480x270 background")
    else:
        spec = SPECS.get(path.stem, {})
        if group == "giants":
            spec = {"canvas": GIANT_SPRITES.get(path.stem, ()), "align": "center"}
            if (left, top, width - right, height - bottom) != (2, 2, 2, 2):
                errors.append("expected two transparent pixels on each edge")
        if group == "enemies" and not spec:
            errors.append("missing enemy specification")
        sizes = [tuple(spec["canvas"])] if spec else [(16, 16), (24, 24), (80, 80)]
        if group == "travelers":
            sizes = [(80, 80)]
        elif group == "icons":
            sizes = [(size, size) for size, _, names in ICON_SHEETS.values() if path.stem in names]
            if not sizes:
                sizes = [(16, 16), (24, 24)]
        elif group == "landmarks":
            sizes = [(24, 32)] if path.stem.startswith("gate_") else [(24, 24)]
            if path.stem not in (LANDMARKS | GATES) or bottom != height - 1:
                errors.append("unknown landmark or misaligned base")
        if mask.size not in sizes or histogram[0] == 0 or min(left, top, width-right, height-bottom) < 1:
            errors.append("invalid sprite size or transparent margin")
        if spec or group == "travelers":
            center = (left + right) / 2 if spec.get("align") == "center" else foot_center(mask)
            if height - bottom != spec.get("bottom_margin", 2) or abs(center - width / 2) > 2:
                errors.append("misaligned sprite")
        if spec or group in ("icons", "landmarks"):
            edge = ImageChops.subtract(mask, mask.filter(ImageFilter.MinFilter(3)))
            diff = ImageChops.difference(rgba.convert("RGB"), Image.new("RGB", mask.size, INK))
            if Image.composite(diff, Image.new("RGB", mask.size), edge).getbbox():
                errors.append("incorrect ink outline")
        if any(isolated(mask)):
            errors.append("isolated opaque pixel")
    print(f"{path}: {width}x{height}, translucent={partial}, "
          f"margins(L,T,R,B)={left},{top},{width-right},{height-bottom}, bottom_row={bottom-1}"
          + (f" -- {', '.join(errors)}" if errors else ""))
    return not errors


def sheet(paths):
    groups = {}
    for path in paths:
        with Image.open(path) as image:
            groups.setdefault(image.size == (480, 270), []).append((path.stem, image.convert("RGBA")))
    sections = []
    for landscape, items in sorted(groups.items()):
        tiny = all(image.width <= 24 and image.height <= 32 for _, image in items)
        columns = min(len(items), 3 if landscape else (4 if tiny else 5))
        cell_w, cell_h = (496, 302) if landscape else ((168, 228) if tiny else (192, 220))
        large_sprites = not landscape and any(image.width > 80 or image.height > 80 for _, image in items)
        if large_sprites:
            cell_w = max(im.width for _, im in items) * 2 + 16
            cell_h = max(im.height for _, im in items) * 2 + 44
        section = Image.new("RGB", (columns * cell_w, math.ceil(len(items) / columns) * cell_h), "#222033")
        draw = ImageDraw.Draw(section)
        for index, (name, image) in enumerate(items):
            zoom = 1 if landscape else (6 if tiny else 2)
            image = image.resize((image.width * zoom, image.height * zoom), NEAREST)
            x = (index % columns) * cell_w + (cell_w - image.width) // 2
            y = (index // columns) * cell_h + 8
            if large_sprites:
                y += cell_h - 44 - image.height
            section.paste(image, (x, y), image)
            draw.text((x, y + image.height + 5), name, fill="#efe5c6")
        sections.append(section)
    result = Image.new("RGB", (max(s.width for s in sections), sum(s.height for s in sections)), "#222033")
    y = 0
    for section in sections:
        result.paste(section, ((result.width - section.width) // 2, y))
        y += section.height
    return result


def lineup(paths):
    """Native texels on one ground line, with an art-pixel height scale."""
    sprites = []
    for path in paths:
        with Image.open(path) as image:
            sprites.append((path.stem, image.convert("RGBA")))
    widths = [max(image.width + 8, len(name) * 6 + 6) for name, image in sprites]
    ground = max(im.height for _, im in sprites) + 8
    result = Image.new("RGB", (30 + sum(widths), ground + 29), "#222033")
    draw = ImageDraw.Draw(result)
    for height in range(0, ground, 20):
        y = ground - height
        draw.line((26, y, result.width - 4, y), fill="#514960")
        draw.text((2, y - 7), str(height), fill="#b4aabf")
    x = 30
    for (name, im), width in zip(sprites, widths):
        result.paste(im, (x + (width - im.width) // 2, ground + 3 - im.height), im)
        draw.text((x + width // 2, ground + 11), name, anchor="mt", fill="#eadfca")
        x += width
    return result


def main():
    cli = argparse.ArgumentParser(description=__doc__)
    commands = cli.add_subparsers(dest="command", required=True)
    for name in ("sprite", "background", "landmarks", "scrolls", "rewards", "icons"):
        cmd = commands.add_parser(name)
        cmd.add_argument("input", type=Path)
        cmd.add_argument("output", type=Path)
        if name == "sprite":
            cmd.add_argument("--size", type=int, choices=[16, 24, 80, 96], default=80)
            cmd.add_argument("--canvas", type=int, nargs=2, metavar=("WIDTH", "HEIGHT"))
            cmd.add_argument("--enemy", choices=SPECS, help="apply the named enemy specification")
            cmd.add_argument("--body-width", type=int, help="maximum subject width")
            cmd.add_argument("--align", choices=["feet", "center"])
            cmd.add_argument("--baseline", type=int, help="zero-based final opaque row")
            cmd.add_argument("--height", type=int, help="maximum inner height")
            cmd.add_argument("--accent", help="exact cloth highlight color, e.g. #55bde8")
            cmd.add_argument("--preserve-accents", action="store_true", help="retain rare hues when selecting the sprite palette")
            cmd.add_argument("--outline", action="store_true")
        elif name == "background":
            cmd.add_argument("--map", action="store_true", help="preserve overhead terrain layout and accent colors")
            cmd.add_argument("--horizon", type=float, default=0.6, help="fraction of cropped source height")
        elif name == "scrolls":
            cmd.add_argument("--columns", type=int, choices=[3, 4], required=True)
            cmd.add_argument("--inset", type=int, default=8, help="exclude a few source pixels around each cell")
        elif name == "landmarks":
            cmd.add_argument("--gates", action="store_true", help="use the 3×2 regional gate and prop atlas")
        elif name == "icons":
            cmd.add_argument("--group", choices=ICON_SHEETS, required=True)
    commands.add_parser("check").add_argument("paths", type=Path, nargs="+")
    for name in ("sheet", "lineup"):
        contact = commands.add_parser(name)
        contact.add_argument("output", type=Path)
        contact.add_argument("paths", type=Path, nargs="+")
    args = cli.parse_args()
    if args.command == "check":
        return int(not all([check(path) for path in files(args.paths)]))
    if args.command in ("landmarks", "icons"):
        with Image.open(args.input) as source:
            if args.command == "landmarks":
                landmarks(source, args.output, args.gates)
            else:
                icons(source, args.output, args.group)
        return 0
    if args.command == "lineup":
        result = lineup(files(args.paths))
    elif args.command == "sheet":
        result = sheet(files(args.paths))
    else:
        with Image.open(args.input) as source:
            if args.command == "scrolls":
                result = scrolls(source, args.columns, args.inset)
            elif args.command == "rewards":
                result = rewards(source)
            else:
                result = sprite(source, args) if args.command == "sprite" else backdrop(source, args)
    args.output.parent.mkdir(parents=True, exist_ok=True)
    result.save(args.output)
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
