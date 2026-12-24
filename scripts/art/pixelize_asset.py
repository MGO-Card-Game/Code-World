"""Prepare generated art before Godot import. Requires Python 3.10+ and Pillow."""

import argparse
import math
from pathlib import Path

from PIL import Image, ImageChops, ImageColor, ImageDraw, ImageEnhance, ImageFilter, ImageOps


if __package__:
    from . import pixel_specs as pixels
else:
    import pixel_specs as pixels


def sprite(source, args):
    rgba = source.convert("RGBA")
    alpha = rgba.getchannel("A").point(lambda a: 255 if a >= 160 else 0)
    if alpha.getextrema() != (0, 255):
        raise ValueError("sprite source must contain a subject on real transparency")
    rgba.putalpha(alpha)
    rgba = rgba.crop(alpha.getbbox())
    spec = pixels.SPECS[args.enemy] if args.enemy else {}
    width, height = args.canvas or spec.get("canvas", (args.size, args.size))
    baseline = args.baseline if args.baseline is not None else height - spec.get("bottom_margin", 2) - 1
    align_feet = (args.align or spec.get("align", "feet")) == "feet"
    center = pixels.foot_center(rgba.getchannel("A")) if align_feet else rgba.width / 2
    use_baseline = align_feet or args.baseline is not None or bool(spec)
    available_height = baseline if use_baseline else height - 2
    body_height = args.height or spec.get("body_height", available_height)
    body_width = args.body_width or spec.get("body_width", width - 2)
    scale = min((width / 2 - 1) / max(center, rgba.width - center),
                body_width / rgba.width, min(body_height, available_height) / rgba.height)
    if not 0 < baseline < height or scale <= 0:
        raise ValueError("invalid baseline or inner height")
    small = rgba.resize((max(1, round(rgba.width * scale)), max(1, round(rgba.height * scale))), pixels.NEAREST)
    mask = small.getchannel("A")
    for point in list(pixels.isolated(mask)):
        mask.putpixel(point, 0)
    if not mask.getbbox():
        raise ValueError("empty sprite after sampling")
    small.putalpha(mask)
    small = small.crop(mask.getbbox())
    mask = small.getchannel("A")
    rgb = Image.new("RGB", small.size, pixels.INK)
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
    x = round(width / 2 - pixels.foot_center(mask)) if align_feet else (width - small.width) // 2
    # Sampling can shift the center of the lowest row by a pixel.
    x = max(1, min(x, width - small.width - 1))
    y = baseline + 1 - small.height if use_baseline else (height - small.height) // 2
    canvas = Image.new("RGBA", (width, height))
    canvas.paste(rgb, (x, y), mask)
    if args.outline:
        shape = canvas.getchannel("A")
        edge = ImageChops.subtract(shape, shape.filter(ImageFilter.MinFilter(3)))
        canvas.paste((*pixels.INK, 255), mask=edge)
    return canvas


def backdrop(source, args):
    if source.convert("RGBA").getchannel("A").getextrema() != (255, 255):
        raise ValueError("background must be opaque")
    image = ImageOps.fit(source.convert("RGB"), (480, 270), method=pixels.NEAREST)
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
    sky = image.crop((0, 0, 480, boundary)).resize((480, split), pixels.NEAREST)
    ground = image.crop((0, boundary, 480, 270)).resize((480, 270 - split), pixels.NEAREST)
    image.paste(sky)
    image.paste(ground, (0, split))
    image = ImageEnhance.Color(image).enhance(0.94)
    return image.quantize(colors=64, dither=Image.Dither.NONE).convert("RGB")


def outer_ink(art):
    """Outline narrow stems and slivers without painting over their highlights."""
    contour = Image.new("RGBA", art.size, pixels.INK)
    contour.putalpha(art.getchannel("A").filter(ImageFilter.MaxFilter(3)))
    contour.alpha_composite(art)
    return contour


def landmarks(source, output, gates):
    output.mkdir(parents=True, exist_ok=True)
    specs = pixels.GATES if gates else pixels.LANDMARKS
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
    size, columns, names = pixels.ICON_SHEETS[group]
    rows = len(names) // columns
    output.mkdir(parents=True, exist_ok=True)
    # Insetting ink into 14px of art erases the snowflake's arms and fine blade edges.
    small = size <= 16
    side = size - (4 if small else 2)
    args = argparse.Namespace(canvas=(size, size), body_width=side, height=side, enemy=None,
                              align="center", baseline=None, outline=not small, accent=None, preserve_accents=True)
    for i, name in enumerate(names):
        if name is None:
            continue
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
        cell = source.crop(bounds).convert("RGB").resize((32, 32), pixels.NEAREST)
        cell = cell.quantize(colors=40, dither=Image.Dither.NONE).convert("RGB")
        atlas.paste(cell.resize((64, 64), pixels.NEAREST), (64 * col, 64 * row))
    return atlas


def rewards(source):
    """Prepare the full 4×5 sheet, preserving the empty last cell."""
    size = pixels.REWARD_SIZE
    columns, rows = pixels.REWARD_COLUMNS, pixels.REWARD_ROWS
    atlas = Image.new("RGBA", (columns * size, rows * size))
    args = argparse.Namespace(canvas=(size, size), body_width=size - 4, height=size - 4, enemy=None, align="center",
                              baseline=None, outline=True, accent=None, preserve_accents=True)
    for i in range(columns * rows):
        row, col = divmod(i, columns)
        bounds = (round(source.width * col / columns), round(source.height * row / rows),
                  round(source.width * (col + 1) / columns), round(source.height * (row + 1) / rows))
        cell = source.crop(bounds).convert("RGBA")
        if i >= pixels.REWARD_COUNT:
            if cell.getchannel("A").getbbox():
                raise ValueError(f"reserved reward {i} must be empty")
            continue
        atlas.paste(sprite(cell, args), (col * size, row * size))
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
    root = next((p for p in path.parents if p.name == "assets"), None)
    asset = path.relative_to(root).as_posix() if root else path.as_posix()
    try:
        with Image.open(path) as image:
            rgba = image.convert("RGBA")
    except OSError as error:
        print(f"{path} -- cannot read image: {error}")
        return False
    errors = pixels.validation_errors(asset, rgba)
    mask = rgba.getchannel("A")
    partial = sum(mask.histogram()[1:255])
    left, top, right, bottom = mask.getbbox() or (0, 0, 0, 0)
    width, height = rgba.size
    print(f"{path}: {width}x{height}, translucent={partial}, "
          f"margins(L,T,R,B)={left},{top},{width-right},{height-bottom}, bottom_row={bottom-1}"
          + (f" -- {', '.join(errors)}" if errors else ""))
    return not errors


def check_paths(paths):
    selected = files(paths)
    passed = sum(check(path) for path in selected)
    missing = set()
    for directory in paths:
        root = directory.resolve()
        if root.is_dir() and root.is_relative_to(pixels.ASSETS):
            missing.update(name for name in pixels.asset_specs() if (pixels.ASSETS / name).is_relative_to(root)
                           and not (pixels.ASSETS / name).is_file())
    for name in sorted(missing):
        print(f"{name} -- missing asset")
    print(f"Pixel checks: {passed}/{len(selected)} passed, {len(missing)} missing")
    return passed == len(selected) and not missing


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
            image = image.resize((image.width * zoom, image.height * zoom), pixels.NEAREST)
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
            cmd.add_argument("--enemy", choices=pixels.SPECS, help="apply the named enemy specification")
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
            cmd.add_argument("--group", choices=pixels.ICON_SHEETS, required=True)
    commands.add_parser("check").add_argument("paths", type=Path, nargs="*", default=[pixels.ASSETS])
    for name in ("sheet", "lineup"):
        contact = commands.add_parser(name)
        contact.add_argument("output", type=Path)
        contact.add_argument("paths", type=Path, nargs="+")
    args = cli.parse_args()
    if args.command == "check":
        return int(not check_paths(args.paths))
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
