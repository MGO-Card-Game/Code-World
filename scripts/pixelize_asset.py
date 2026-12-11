"""Prepare generated art before Godot import. Requires Python 3.10+ and Pillow."""

import argparse
import math
from pathlib import Path

from PIL import Image, ImageChops, ImageColor, ImageDraw, ImageEnhance, ImageFilter, ImageOps


INK = (13, 9, 20)
NEAREST = Image.Resampling.NEAREST
FLYING = {"caveBats", "frostWraith", "thunderEagle", "thunderRoc", "watcherWyvern"}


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
    size = args.size
    baseline = args.baseline if args.baseline is not None else size - 3
    align_feet = args.align == "feet"
    center = foot_center(rgba.getchannel("A")) if align_feet else rgba.width / 2
    use_baseline = align_feet or args.baseline is not None
    height = baseline if use_baseline else size - 2
    scale = min((size / 2 - 1) / max(center, rgba.width - center),
                min(args.height or height, height) / rgba.height)
    if not 0 < baseline < size or scale <= 0:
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
    x = round(size / 2 - foot_center(mask)) if align_feet else (size - small.width) // 2
    # Sampling can shift the center of the lowest row by a pixel.
    x = max(1, min(x, size - small.width - 1))
    y = baseline + 1 - small.height if use_baseline else (size - small.height) // 2
    canvas = Image.new("RGBA", (size, size))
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
        mask = image.convert("RGBA").getchannel("A")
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
    if group == "backgrounds" or (group not in {"icons", "enemies", "travelers"} and width != height):
        if mask.size != (480, 270) or histogram[255] != width * height:
            errors.append("expected opaque 480x270 background")
    else:
        valid_sizes = {"icons": {16, 24}, "travelers": {80}, "enemies": {80, 96}}.get(group, {16, 24, 80, 96})
        if width != height or width not in valid_sizes or histogram[0] == 0 or min(left, top, width-right, height-bottom) < 1:
            errors.append("invalid sprite size or transparent margin")
        if width >= 80:
            margin = height - bottom
            flying = path.stem in FLYING
            low, high = (8, 14) if flying else (1, 3)
            offset = abs(foot_center(mask) - width / 2)
            if flying:
                # A gliding silhouette may be centered above the shadow even with swept-back talons.
                offset = min(offset, abs((left + right - width) / 2))
            if not low <= margin <= high or offset > 2:
                errors.append("misaligned sprite")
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
            groups.setdefault(image.width > image.height, []).append((path.stem, image.convert("RGBA")))
    sections = []
    for landscape, items in sorted(groups.items()):
        columns = min(len(items), 3 if landscape else 5)
        cell_w, cell_h = (496, 302) if landscape else (192, 220)
        large_sprites = not landscape and any(image.width == 96 for _, image in items)
        if large_sprites:
            cell_w, cell_h = 208, 236
        section = Image.new("RGB", (columns * cell_w, math.ceil(len(items) / columns) * cell_h), "#222033")
        draw = ImageDraw.Draw(section)
        for index, (name, image) in enumerate(items):
            zoom = 1 if landscape else max(2, 160 // image.width)
            image = image.resize((image.width * zoom, image.height * zoom), NEAREST)
            x = (index % columns) * cell_w + (cell_w - image.width) // 2
            y = (index // columns) * cell_h + 8
            if large_sprites:
                y += 192 - image.height
            section.paste(image, (x, y), image)
            draw.text((x, y + image.height + 5), name, fill="#efe5c6")
        sections.append(section)
    result = Image.new("RGB", (max(s.width for s in sections), sum(s.height for s in sections)), "#222033")
    y = 0
    for section in sections:
        result.paste(section, ((result.width - section.width) // 2, y))
        y += section.height
    return result


def main():
    cli = argparse.ArgumentParser(description=__doc__)
    commands = cli.add_subparsers(dest="command", required=True)
    for name in ("sprite", "background"):
        cmd = commands.add_parser(name)
        cmd.add_argument("input", type=Path)
        cmd.add_argument("output", type=Path)
        if name == "sprite":
            cmd.add_argument("--size", type=int, choices=[16, 24, 80, 96], default=80)
            cmd.add_argument("--align", choices=["feet", "center"], default="feet")
            cmd.add_argument("--baseline", type=int, help="zero-based final opaque row")
            cmd.add_argument("--height", type=int, help="maximum inner height")
            cmd.add_argument("--accent", help="exact cloth highlight color, e.g. #55bde8")
            cmd.add_argument("--preserve-accents", action="store_true", help="retain rare hues when selecting the sprite palette")
            cmd.add_argument("--outline", action="store_true")
        else:
            cmd.add_argument("--horizon", type=float, default=0.6, help="fraction of cropped source height")
    commands.add_parser("check").add_argument("paths", type=Path, nargs="+")
    contact = commands.add_parser("sheet")
    contact.add_argument("output", type=Path)
    contact.add_argument("paths", type=Path, nargs="+")
    args = cli.parse_args()
    if args.command == "check":
        return int(not all([check(path) for path in files(args.paths)]))
    if args.command == "sheet":
        result = sheet(files(args.paths))
    else:
        with Image.open(args.input) as source:
            result = sprite(source, args) if args.command == "sprite" else backdrop(source, args)
    args.output.parent.mkdir(parents=True, exist_ok=True)
    result.save(args.output)
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
