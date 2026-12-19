"""Pack the approved V0.15.3 paintings in gate-local pixels (Pillow, NumPy, SciPy).

    python tools/pack_v15_rampart.py --flow <wall-art-20261219/flow> \
        --raw <v15-rampart-raw> [--proof <art-check>]

    python tools/pack_v15_rampart.py --east <v17-juice-raw/gothic_bridge_boulders_sheet_v1.jpg>

No game data or collision mesh is inferred from the paintings. Master JPEGs
stay outside the game. Pixel positions refer to the uncropped originals.
"""
from argparse import ArgumentParser
from io import BytesIO
from pathlib import Path

import numpy as np
from PIL import Image, ImageDraw, ImageFilter, ImageFont, ImageOps
from scipy import ndimage as ndi


ART = Path(__file__).resolve().parents[1] / "game/army/art/rampart"
V3 = "nightwatch_citadel_walls_sheet_v3_1797610911900.jpg"
PINES = "v153_pines_and_shore_v1.jpg"
ORIGIN = (320, 950)
PIER_TOP = 648
PIER_END = 904
PROPS = ((8, 8, 292, 318), (316, 8, 214, 318),
         (546, 8, 212, 130), (546, 156, 212, 126))
CRACKS = [(16 + i * 192, 344, 160, 176) for i in range(4)]


def u8(a):
    return np.clip(np.rint(a), 0, 255).astype(np.uint8)


def ramp(x, lo, hi):
    t = np.clip((x - lo) / (hi - lo), 0., 1.)
    return t * t * (3. - 2. * t)


def alpha(im, strength):
    im.putalpha(Image.fromarray(u8(np.float32(im.getchannel("A")) * strength)))
    return im


def tone(im, gain, lift=(0, 0, 0)):
    values = np.array(im)
    values[:, :, :3] = u8(values[:, :, :3] * np.float32(gain) + np.float32(lift))
    return Image.fromarray(values)


def wash(size, rgb, opacity):
    im = Image.new("RGBA", size, rgb)
    im.putalpha(Image.fromarray(u8(opacity * 255)))
    return im


def place(canvas, im, x, y):
    canvas.alpha_composite(im, (ORIGIN[0] + x, ORIGIN[1] + y))


def cut(src, box, holes=False):
    """Flood from the border through the blue wash, keeping dark ink inside."""
    rgb = np.float32(src.crop(box).convert("RGB"))
    bg = np.median(rgb[:14].reshape(-1, 3), axis=0)
    # Vertical samples of the curtain already contain stone on the first row.
    if bg[0] > 23:
        bg = np.float32((15, 29, 42))
    delta = np.max(np.abs(rgb - bg), axis=2)
    seeds = np.zeros(delta.shape, bool)
    seeds[[0, -1], :] = True
    seeds[:, [0, -1]] = True
    outside = ndi.binary_propagation(seeds & (delta < 10), mask=delta < 12)
    if holes:
        # Separate enclosed negative spaces between leaves and ripples.
        outside |= ndi.binary_propagation(delta < 5, mask=delta < 10)
    edge = ndi.binary_dilation(outside, iterations=3)
    a = np.where(edge, ramp(delta, 6, 28), 1.)
    a[outside & (delta < 10)] = 0
    # Invert the partial matte before downsampling, preserving black contours.
    rgb = bg + (rgb - bg) / np.maximum(.36, a[..., None])
    rgb[a == 0] = 0
    return Image.fromarray(np.dstack((u8(rgb), u8(255 * a))))


def bleed(im, radius=6):
    """Extrude the nearest opaque RGB only, never the alpha footprint."""
    a = np.array(im)
    distance, (iy, ix) = ndi.distance_transform_edt(a[:, :, 3] < 160, return_indices=True)
    edge = (distance > 0) & (distance <= radius)
    a[edge, :3] = a[iy[edge], ix[edge], :3]
    return Image.fromarray(a)


def scale(im, size):
    return im.resize(size, Image.Resampling.LANCZOS)


# White master crops and packed (x, y, width, height), in OpenField order.
EAST = (
    ((48, 104, 1200, 420), (8, 8, 880, 220)),
    ((48, 510, 342, 740), (8, 244, 206, 148)),
    ((355, 525, 656, 730), (230, 244, 210, 130)),
    ((662, 532, 950, 735), (456, 244, 202, 130)),
    ((951, 550, 1194, 720), (674, 244, 164, 104)),
)


def east_piece(master, box, size, bridge):
    rgb = np.float32(master.crop(box))
    ink = 255 - rgb.min(axis=2)
    # Keep isolated pebbles, discard disconnected JPEG flecks. Flood the
    # spaces inside the grass and between stones from white cores too.
    mask = ink > 22
    labels, count = ndi.label(mask, np.ones((3, 3)))
    keep = np.bincount(labels.ravel(), minlength=count + 1) >= 22
    keep[0] = False
    outside = ndi.binary_propagation(ink < 10, mask=ink < 29)
    shape = keep[labels] & ~outside
    edge = ndi.binary_dilation(~shape, iterations=3)
    # Local pigment around a black outline differs from the pale river wash.
    solid = np.maximum(110, .9 * ndi.maximum_filter(ink, size=5))
    a = np.where(edge, np.minimum(1., ink / solid) * ramp(ink, 19, 52), 1.) * shape
    rgb = 255 - (255 - rgb) / np.maximum(.09, a[..., None])
    piece = Image.fromarray(np.dstack((u8(rgb), u8(a * 255))))
    piece = scale(piece.crop(piece.getbbox()), size)
    if bridge:
        x = np.arange(size[0])
        piece = alpha(piece, ramp(np.minimum(x, x[::-1]), 0, size[0] * .086))
    return piece


def pack_east(src):
    master = Image.open(src).convert("RGB")
    assert master.size == (1248, 832)
    atlas = Image.new("RGBA", (896, 400))
    for i, (box, (x, y, w, h)) in enumerate(EAST):
        atlas.paste(east_piece(master, box, (w, h), i == 0), (x, y))
    # Reserve a full pigment palette for opaque stone, then quantize
    # translucent contours separately to keep the fade and RGB extrusion.
    a = np.array(bleed(atlas))
    indices = np.zeros(a.shape[:2], np.uint8)
    palette = []
    # Never let a palette bucket mix fully transparent pixels with the
    # faintest stroke. Otherwise mipmaps can expose a six-pixel fringe.
    levels = u8(a[:, :, 3].astype(float) * 13 / 255)
    for level in range(14):
        mask = levels == level
        colors = 144 if level == 13 else (16 if level == 0 else 8)
        strip = Image.fromarray(a[mask][None, :, :3])
        quant = strip.quantize(colors, dither=Image.Dither.NONE)
        indices[mask] = np.asarray(quant)[0] + len(palette)
        rgb = np.asarray(quant.getpalette(), np.uint8).reshape(-1, 3)[:colors]
        palette.extend([(*color, round(level * 255 / 13)) for color in rgb])
    atlas = Image.fromarray(indices)
    atlas.putpalette(np.array(palette, np.uint8).tobytes(), rawmode="RGBA")
    out = BytesIO()
    atlas.save(out, "PNG", optimize=True)
    data = out.getvalue()
    assert len(data) <= 300000
    dest = ART / "east_field_wc.png"
    if not dest.exists() or dest.read_bytes() != data:
        dest.write_bytes(data)
    print(f"{dest.name} {atlas.size} {len(data):,} bytes")


def stone(im):
    # Protect the cold mortar and suppress the warm highlights on the walk.
    rgb = np.float32(im.convert("RGB"))
    gain = ramp(rgb[:, :, 0] - rgb[:, :, 2], 8, 53) * ramp(rgb[:, :, 1], 115, 200)
    return tone(im, np.float32([.79, .845, .91]) - gain[..., None] * [.13, .105, .04],
                (2, 3, 7))


def straight_wall(src):
    # Three merlons, from one recess to the next. Crossfade only the last
    # few courses into the matching rows immediately BEFORE the first one.
    strip = cut(src, (564, 735, 1234, 1777))
    period = strip.height - 57
    tile = strip.crop((0, 57, strip.width, strip.height))
    overlap = strip.crop((0, 0, strip.width, 57))
    end = tile.crop((0, period - 57, tile.width, period))
    y, x = np.mgrid[:57, :tile.width]
    mask = u8(255 * ramp(y + 6 * np.sin(x * .064), 6, 49))
    tile.paste(Image.composite(overlap, end, Image.fromarray(mask)), (0, period - 57))
    # Wrapped filtering keeps both sides of the join sharp.
    repeat = Image.new("RGBA", (tile.width, period * 3))
    for i in range(3):
        repeat.paste(tile, (0, i * period))
    band = scale(stone(repeat), (154, 3 * 226)).crop((0, 226, 154, 452))
    im = Image.new("RGBA", (448, 1860))
    for y in range(-1017, 674, band.height):
        place(im, band.crop((0, 0, band.width, min(band.height, 674 - y))), -154, y)
    return im


def gatehouse(wall, flow, raw):
    # Only the east arch of g5. The torch-lit sill is y=1380 on the master.
    # Keep every paving stone below the arch on the separate ground layer.
    arch = cut(Image.open(flow / "g5.jpg"), (952, 763, 1204, 1428))
    y, x = np.mgrid[763:1428, 952:1204]
    sill = np.interp(x, [1023, 1048, 1055, 1070, 1120, 1160, 1204],
                     [1428, 1428, 1376, 1373, 1379, 1383, 1370])
    alpha(arch, ramp(sill - y, 0, 3) * ramp(x, 952, 986) * ramp(y, 763, 882))
    # g7 repaints the same arch with a recessed passage. Keep g5's
    # brighter jambs and lamps, feather in the hand-painted depth only.
    interior = Image.open(flow / "g7.jpg").crop((952, 763, 1204, 1428)).convert("RGBA")
    cavity = ramp(x, 1030, 1054) * ramp(x, 1142, 1121) * ramp(y, 1027, 1098)
    interior.putalpha(arch.getchannel("A"))
    arch = Image.composite(interior, arch, Image.fromarray(u8(255 * cavity)))
    torch = np.exp(-((y - 1167) / 80) ** 2) * (
        np.exp(-((x - 1061) / 45) ** 2) + np.exp(-((x - 1180) / 45) ** 2))
    arch = tone(arch, (.96 + .31 * torch)[..., None] * [1.04, 1., 1.04], (1, 2, 5))
    # Let the ground show through under the arch. The last course on the
    # south side has an irregular lip, avoiding a rectangular floor cutout.
    a = np.array(wall.getchannel("A"))
    yy, xx = np.mgrid[-5:38, -64:0]
    lip = np.interp(xx, [-64, -55, -37, -25, -14, 0], [0, 18, 20, 24, 23, 29])
    opening = ramp(xx, -57, -52) * ramp(yy, -3, 0) * ramp(lip - yy, 0, 2)
    a[945:988, 256:320] = u8(a[945:988, 256:320] * (1 - opening))
    wall.putalpha(Image.fromarray(a))
    place(wall, scale(arch, (91, 154)), -91, -143)

    # g8 reprises the g4 moon tower with load-bearing buttresses. Keep the
    # vane and banner legible, shortening only the lower storey and foot.
    tower = cut(Image.open(flow / "g8.jpg"), (288, 122, 1529, 2130))
    north = Image.new("RGBA", (157, 182))
    north.paste(scale(tower.crop((0, 0, 1241, 1288)), (157, 128)))
    north.paste(scale(tower.crop((0, 1288, 1241, 2008)), (157, 54)), (0, 128))
    north = tone(north, (.73, .77, .83), (1, 3, 7))
    south = cut(Image.open(raw / V3), (860, 173, 1150, 680))
    # Use the whole thick footing, lit embrasures and horizontal crown.
    south = scale(south, (159, 150))
    for im, px, py in [(north, -225, -182), (south, -212, 32)]:
        shade = Image.new("L", wall.size)
        shade.paste(im.getchannel("A"), (320 + px + 6, 950 + py + 7))
        k = np.float32(shade.filter(ImageFilter.GaussianBlur(6))) / 255
        wall.paste(tone(wall, [0.5, .57, .65]), mask=Image.fromarray(u8(k * 255)))
        place(wall, tone(im, [.94, .97, 1.03], (0, 1, 3)), px, py)


def pier(src):
    # q1 has an 80px open throat after scaling. Centre this on the walk,
    # keeping its entire rear parapet below the last walkable row.
    im = cut(src, (38, 538, 1780, 1857), holes=True)
    im = scale(stone(im), (312, PIER_END - PIER_TOP))
    layer = Image.new("RGBA", (448, 1860))
    place(layer, im, -262, PIER_TOP)
    _, top, _, bottom = layer.getbbox()
    assert top - 950 >= 647.5 and bottom - 950 <= 904
    print(f"Pier y=[{top - 950},{bottom - 950}), clear {top - 950 - 635.44:.2f}px")
    return layer


def apron(src):
    size = (576, 1860)
    y, x = np.mgrid[-950:910, -320:256]
    # Ground shadows on both feet of the wall. The east wash is longer,
    # with light bleeding through the gate and the merlon gaps.
    lane = np.exp(-((x + 141) / 32) ** 2) * .65
    length = 70 + 7 * np.sin(y * .038) + 5 * np.sin(y * .082)
    shadow = ramp(x, -80, -6) * ramp(x, length, -6) * .68
    approach = ramp(abs(y), 22, 97)
    fade = ramp(y, 726, 621)
    im = wash(size, (10, 19, 32), (lane + shadow * approach) * fade)
    for center, width in ((-133, 78), (114, 85)):
        shade = .66 * np.exp(-((y - center) / width) ** 2 - ((x + 146) / 98) ** 2)
        im.alpha_composite(wash(size, (12, 18, 30), shade))

    for i, box in enumerate([(379, 1070, 670, 2010), (1380, 1070, 1695, 2010)]):
        run = scale(cut(src, box, holes=True), (68, 251))
        run = tone(run, (.69, .77, .84), (2, 5, 9))
        for j, top in enumerate(range(-1070 - i * 99, 670, 212)):
            strip = run.copy() if j % 2 else ImageOps.flip(run)
            yy, xx = np.mgrid[:251, :68]
            opacity = ramp(yy, 11, 42) * ramp(yy, 240, 212)
            opacity *= ramp(yy + top, 682, 616) * ramp(abs(yy + top), 42, 88)
            if i == 0:
                # A few loose stones under the interior coping.
                px = -161 + j % 3 * 3
                opacity *= .69 * ramp(xx, 6, 26)
            else:
                px = -38 + j % 4 * 3
                opacity *= .93 * ramp(xx, 68, 43)
            place(im, alpha(strip, opacity), px, top)

    # Turn p1's fan along the north-south street. At the two junctions
    # the feather runs into c1's cobbles, not into a gap of bare ground.
    fan = cut(src, (1053, 213, 2024, 846), holes=True).transpose(Image.Transpose.ROTATE_90)
    fan = scale(fan, (253, 392))
    yy, xx = np.mgrid[:392, :253]
    k = ramp(xx, 17, 56) * ramp(abs(yy - 196), 194, 140)
    place(im, alpha(tone(fan, (.76, .81, .90)), .94 * k), -337, -163)
    debris = cut(src, (1393, 1094, 1675, 1684), holes=True)
    for top, angle in [(-141, 58), (140, -42)]:
        stones = scale(debris, (42, 99)).rotate(angle, Image.Resampling.BICUBIC, expand=True)
        yy, xx = np.mgrid[:stones.height, :stones.width]
        fade = ramp(xx, 8, 27) * ramp(abs(yy - stones.height / 2), stones.height / 2, 20)
        place(im, alpha(tone(stones, (.77, .79, .85)), .82 * fade), -318, top)
    # Cast shadows across the courtyard pavement, immediately under the
    # two tower footings. A few pebbles catch light beyond the contact line.
    for toe, left, right in [(-4, -220, -76), (179, -206, -96)]:
        k = ramp(x, left - 25, left + 9) * ramp(x, right + 44, right - 8)
        depth = y - toe
        shade = (.58 * np.exp(-((depth - 4) / 21) ** 2) +
                 .35 * np.exp(-(depth / 6) ** 2)) * k
        im.alpha_composite(wash(size, (8, 15, 26), shade))
        rubble = cut(src, (1430, 1245, 1634, 1630), holes=True).transpose(Image.Transpose.ROTATE_90)
        pebbles = scale(rubble, (86, 24))
        yy, xx = np.mgrid[:24, :86]
        alpha(pebbles, .68 * ramp(xx, 0, 16) * ramp(xx, 86, 71) * ramp(yy, 24, 14))
        place(im, tone(pebbles, (.62, .68, .77)), left - 16, toe - 10)

    path = scale(cut(src, (31, 314, 1004, 750), holes=True), (305, 134))
    yy, xx = np.mgrid[:134, :305]
    k = ramp(xx, 75, 256)
    gain = np.array([1.05, .94, .83]) + k[..., None] * [-.36, -.145, .01]
    path = tone(path, gain, (1, 4, 8))
    alpha(path, ramp(xx, 303, 165) * ramp(abs(yy - 67), 66, 36))
    place(im, path, -70, -60)
    light = np.exp(-((x + 33) / 65) ** 2 - ((y - 3) / 34) ** 2)
    im.alpha_composite(wash(size, (255, 166, 76), .29 * light))
    return im


def river(src):
    size = (1536, 384)
    im = scale(src, size).convert("RGBA")
    y, x = np.mgrid[:384, :1536]
    x = x / .75 - 1024
    y = y * (438 / 384) + 598
    # Wet shadow falls towards the water. Ripple highlights follow the
    # q1 footing, beneath the brush-painted whitecaps on the pier itself.
    r = np.hypot((x + 91) / 171, (y - 832) / 78)
    shadow = np.exp(-r ** 4)
    fringe = np.sin(x * .081) * .035 + np.sin(x * .14) * .018
    waves = np.exp(-((r + fringe - 1.02) / .018) ** 2) * ramp(y, 817, 888)
    waves *= ramp(np.cos(x * .074 + y * .091), -.4, .55)
    gain = .95 - .38 * shadow
    im = tone(im, gain[..., None] * [.92, .995, 1.02], waves[..., None] * [34, 52, 63])
    return alpha(im, ramp(y + 6 * np.sin(x * .047), 605, 704) * ramp(abs(x), 1024, 737))


def street(src):
    im = scale(src, (1024, 160)).convert("RGBA")
    y, x = np.mgrid[:160, :1024]
    edge = 4 * np.sin(x * .066) + 2 * np.cos(x * .12)
    tip = np.sin(y * .086) * 10 + np.sin(y * .161) * 6
    fade = ramp(abs(y - 80 + edge), 78, 44) * ramp(abs(x - 512) + tip, 496, 432)
    return alpha(tone(im, (.76, .81, .90), (1, 3, 6)), .89 * fade)


def well(src):
    # Trace the wood, winding rope, well and lamp separately. The original
    # arch and long wall would read as a barrier across walkable ground.
    im = src.crop((640, 492, 1166, 810)).convert("RGBA")

    def clipped(outline, box, size):
        mask = Image.new("L", (1052, 636))
        ImageDraw.Draw(mask).polygon(outline, 255)
        item = im.copy()
        item.putalpha(scale(mask, im.size))
        return scale(item.crop(box), size)

    well_cut = clipped([
        (69,454),(170,438),(140,419),(176,420),(170,398),(191,417),(191,261),
        (175,259),(175,235),(191,235),(191,222),(218,222),(218,236),(280,236),
        (289,227),(316,227),(318,237),(383,237),(383,222),(406,222),(408,235),
        (421,235),(421,258),(408,258),(408,445),(427,428),(424,452),(439,447),
        (425,473),(465,483),(425,497),(439,515),(368,526),(325,517),(287,530),
        (218,532),(190,520),(134,518),(100,523),(115,493),(65,480)],
        (23,101,238,272), (125,100))
    windows = ImageDraw.Draw(well_cut)
    for left, right in [(50, 71), (76, 97)]:
        windows.polygon([(left,17),(right,17),(right,46 if left==76 else 41),
                         (left,41 if left==76 else 47)], (0,0,0,0))
    lantern = clipped([
        (797,117),(803,98),(811,100),(812,117),(840,141),(838,151),(833,151),
        (824,194),(815,211),(814,229),(810,230),(810,374),(819,392),(824,429),
        (853,424),(844,438),(880,451),(847,467),(795,474),(743,461),(722,442),
        (750,438),(748,421),(782,429),(787,394),(796,377),(796,229),(790,229),
        (789,215),(780,201),(771,153),(765,143)],
        (356,44,446,241), (54,118))
    yy, xx = np.mgrid[:126, :212]
    shade = np.exp(-((xx - 104) / 77) ** 2 - ((yy - 104) / 12) ** 2)
    result = wash((212, 126), (9, 18, 26), .83 * shade * ramp(abs(xx - 106), 105, 80))
    result.alpha_composite(well_cut, (18,23))
    glow = .5 * np.exp(-((xx - 151) / 24) ** 2 - ((yy - 29) / 25) ** 2)
    result.alpha_composite(wash(result.size, (245, 173, 89), glow * ramp(yy, 0, 14)))
    result.alpha_composite(lantern, (124,0))
    return result


def props(flow, raw):
    src = Image.open(raw / PINES)
    atlas = Image.new("RGBA", (768, 528))
    boxes = [(118, 27, 538, 477), (755, 39, 1058, 459), (145, 538, 521, 774)]
    for box, (x, y, w, h) in zip(boxes, PROPS):
        atlas.paste(bleed(scale(cut(src, box), (w, h))), (x, y))
    atlas.paste(bleed(well(src)), PROPS[3][:2])
    d = Image.open(flow / "d1.jpg")
    for i, (x, y, w, h) in enumerate(CRACKS):
        # Isolate the negative, branching fissure instead of showing an
        # intact pale relief around it. Keep small dark chips at the core.
        cx, cy = [(522, 544), (1492, 551), (519, 1500), (1493, 1492)][i]
        chip = cut(d, (cx - 418, cy - 453, cx + 418, cy + 453))
        shade = np.float32(chip.convert("L"))
        yy, xx = np.mgrid[-453:453, -418:418]
        radial = np.hypot(xx / 334, yy / 382)
        opacity = .18 + .82 * ramp(shade, 106, 37)
        alpha(chip, opacity * ramp(radial, 1, .28))
        chip = tone(chip, (.59, .62, .68), (2, 3, 6))
        atlas.paste(bleed(scale(chip, (w, h))), (x, y))
    a = np.array(atlas)
    # Neutralize JPEG spill around the key colour inside shaded branches.
    rgb = a[:, :, :3].astype(np.int16)
    key = np.max(np.abs(rgb - (14, 29, 43)), axis=2)
    fringe = (key <= 4) & (a[:, :, 3] > 0)
    a[fringe, :3] = [23, 31, 37]
    assert not np.any(np.all(a[:, :, :3] == [14, 29, 43], axis=2))
    return Image.fromarray(a)


def check_bounds(im):
    a = np.array(im.getchannel("A"))
    assert im.size == (448, 1860)
    y = np.arange(14, 1237)
    rows = np.floor(950 + (y - 625) * 1.04).astype(int)
    full = a[rows[0]:rows[-1] + 1]
    # Stronger than the 2px allowance: even the first exterior pixel is clear.
    assert not full[:, 320:].any(), "east spill"
    assert full[:, 240].min() > 255 * .9, "gap in the walk"
    inner = np.where(abs(y - 625) > 175, -18, -99)
    west = np.floor(320 + (inner - 80) * 1.68).astype(int)
    assert not a[rows, west].any(), "west stop occluded"
    assert not a[rows[(y >= 353) & (y <= 365)], 155].any()
    assert not a[rows, int(320 + (94 - 80) * 1.68)].any()
    assert not a[:768, :156].any() and not a[1132:1598, :156].any()
    print(f"{len(y)} stops per side, {len(full)} rows; east/west alpha=0; "
          f"deck min alpha={full[:, 240].min() / 255:.3f}; north shoulder clear")


def save_proof(dst, image):
    out = BytesIO()
    image.save(out, format="JPEG", quality=80, optimize=True, subsampling=2)
    assert out.tell() <= 210000, (dst, out.tell())
    dst.write_bytes(out.getvalue())
    print(dst, dst.stat().st_size)


def label(draw, pos, text, color="#edf0ee", size=14):
    draw.text(pos, text, fill=color, font=ImageFont.load_default(size=size),
              stroke_width=1, stroke_fill="#25303b")


def proof(folder, wall, apron_im, water, atlas):
    folder.mkdir(parents=True, exist_ok=True)
    gray = "#77797b"
    composite = Image.new("RGBA", (2048, 1986), gray)
    composite.alpha_composite(water.resize((2048, 438)), (0, 1548))
    composite.alpha_composite(apron_im, (704, 0))
    composite.alpha_composite(wall, (704, 0))
    sheet = Image.new("RGB", (1236, 986), "#232b34")
    sheet.paste(scale(composite.crop((684, 0, 1324, 1986)), (302, 936)), (8, 40))
    draw = ImageDraw.Draw(sheet)
    label(draw, (14, 11), "WEST    /    1,223 STOPS PER SIDE")
    for x, text, shift in [(168, "x=80", -48), (179, "x=94", 5)]:
        draw.line((x, 189, x, 787), "#ff786c")
        label(draw, (x + shift, 167), text, "#ffa096")
    for y, text in [(488, "y=625"), (787, "y=1236")]:
        draw.line((14, y, 304, y), "#ff7669")
        label(draw, (230, y - 21), text, "#ffa096")
    for y, box, text in [(40, (747, 757, 1227, 1143), "GATE   /   1:1"),
                         (434, (747, 1240, 1227, 1440), "WALK   /   1:1"),
                         (642, (747, 1570, 1227, 1904), "QUAY   /   1:1")]:
        sheet.paste(composite.crop(box), (318, y))
        label(draw, (325, y + 6), text)
    label(draw, (327, 11), "STONE    /    ROAD    /    WATER")
    label(draw, (813, 11), "ATLAS    /    ALPHA ON GREY")
    draw.rectangle((806, 40, 1226, 975), fill=gray)
    for rect, pt in zip(PROPS, [(815, 58), (1001, 227), (810, 409), (1006, 550)]):
        x, y, w, h = rect
        tile = atlas.crop((x, y, x + w, y + h))
        sheet.paste(tile, pt, tile.getchannel("A"))
    for i, (x, y, w, h) in enumerate(CRACKS):
        pt = (844 + i % 2 * 186, 662 + i // 2 * 144)
        tile = atlas.crop((x, y, x + w, y + h))
        sheet.paste(tile, pt, tile.getchannel("A"))
        label(draw, pt, f"0{i+1}")
    save_proof(folder / "rampart_pack_proof.jpg", sheet)


def live_preview(folder, captures):
    """Contact sheet of unretouched Godot crops. No mixed scene layers."""
    sheet = Image.new("RGB", (1072, 952), "#19212a")
    draw = ImageDraw.Draw(sheet)

    def panel(name, left, top, width, height, x, y, title):
        path = captures / (name + ".png")
        with Image.open(path) as frame:
            assert frame.size == (1280, 720), name
            assert x + width <= 1280 and y + height <= 720
            sheet.paste(frame.crop((x, y, x + width, y + height)), (left, top))
        label(draw, (left + 7, top + 6), title, size=13)

    panel("south-515-1280x720", 8, 8, 333, 643, 365, 68, "0.515x   /   WEST")
    panel("pines-1000", 8, 659, 333, 285, 634, 20, "1.0x   /   NORTH PASS")
    panel("gate-1000", 349, 8, 371, 388, 345, 167, "1.0x   /   GATE")
    panel("yard-1000", 349, 404, 171, 212, 758, 183, "1.0x   /   COURTYARD")
    panel("walk-1000", 528, 404, 192, 212, 470, 139, "1.0x   /   WALK")
    panel("south-1000-1280x720", 349, 624, 371, 320, 286, 367, "1.0x   /   QUAY")
    panel("gate-1850", 728, 8, 336, 332, 416, 105, "1.85x   /   PORTCULLIS")
    panel("bone-guard-hit", 728, 348, 336, 332, 455, 121, "1.85x   /   SIEGE   /   TICK 56")
    panel("waterline-1850-1280x720", 728, 688, 336, 256, 220, 372, "1.85x   /   WATERLINE")
    save_proof(folder / "rampart_live_preview.jpg", sheet)


def main():
    parser = ArgumentParser(description=__doc__)
    parser.add_argument("--east", type=Path, help="pack only the approved white-background east sheet")
    parser.add_argument("--flow", type=Path)
    parser.add_argument("--raw", type=Path)
    parser.add_argument("--proof", type=Path)
    parser.add_argument("--captures", type=Path, help="ARMY_UI_OUT from check_pier and check_pier_scene")
    args = parser.parse_args()
    if args.east:
        if args.flow or args.raw or args.proof or args.captures:
            parser.error("--east is independent of the western plates")
        pack_east(args.east)
        return
    if not args.flow or not args.raw:
        parser.error("supply --flow and --raw, or --east alone")
    if args.captures and not args.proof:
        parser.error("--captures requires --proof")
    flow = args.flow
    wall = straight_wall(Image.open(flow / "s1.jpg"))
    gatehouse(wall, flow, args.raw)
    wall.alpha_composite(pier(Image.open(flow / "q1.jpg")))
    check_bounds(wall)
    wall = bleed(wall)
    ground = apron(Image.open(flow / "p1.jpg"))
    stream = river(Image.open(flow / "w1.jpg"))
    atlas = props(flow, args.raw)
    road = street(Image.open(flow / "c1.jpg"))
    images = {"courtyard_street.webp": (road, 150000),
              "western_curtain.png": (wall, 800000), "wall_apron.webp": (ground, 450000),
              "quay_stream.webp": (stream, 250000), "rampart_props_wc.png": (atlas, 700000)}
    encoded = {}
    for name, (im, limit) in images.items():
        assert max(im.size) <= (1024 if im is atlas else 2048)
        out = BytesIO()
        if name.endswith(".webp"):
            im.save(out, "WEBP", quality=88, method=6)
        else:
            im.save(out, "PNG", optimize=True)
        encoded[name] = out.getvalue()
        print(f"{name:24s} {im.size} {len(encoded[name]):,} bytes")
        assert len(encoded[name]) <= limit, name
    for name, data in encoded.items():
        dest = ART / name
        if not dest.is_file() or dest.read_bytes() != data:
            dest.write_bytes(data)
    total = sum(f.stat().st_size for f in ART.iterdir() if f.suffix in {".png", ".webp"})
    assert total <= 2500000, "remove the superseded PNG ground plates"
    print(f"Total {total:,} bytes")
    if args.proof:
        proof(args.proof, wall, Image.open(ART / "wall_apron.webp"),
              Image.open(ART / "quay_stream.webp"), atlas)
        if args.captures:
            live_preview(args.proof, args.captures)


if __name__ == "__main__":
    main()
