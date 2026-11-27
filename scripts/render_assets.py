#!/usr/bin/env python3
"""Draw an original lock-and-display icon and a setup diagram.

The artwork is not copied from macOS. Runtime icons use the SF Symbol lock.display.
"""

from __future__ import annotations

from pathlib import Path

from PIL import Image, ImageDraw, ImageFont

ROOT = Path(__file__).resolve().parents[1]
FONT = "/usr/share/fonts/truetype/wqy/wqy-microhei.ttc"
INK = (242, 242, 247, 255)
GLASS = (46, 54, 72, 255)
BG = (27, 30, 39, 255)
STAND = (226, 228, 234, 255)


def font(size: int) -> ImageFont.FreeTypeFont:
    return ImageFont.truetype(FONT, size)


def draw_glyph(base: Image.Image, inset: float) -> None:
    draw = ImageDraw.Draw(base)
    w, h = base.size
    side = min(w, h)
    left = (w - side) / 2 + side * inset
    top = (h - side) / 2 + side * inset
    box = side * (1 - 2 * inset)

    def px(x: float, y: float) -> tuple[float, float]:
        return (left + box * x, top + box * y)

    screen = [px(0.06, 0.04), px(0.94, 0.56)]
    radius = box * 0.07
    stroke = max(4, int(box * 0.04))
    draw.rounded_rectangle(screen, radius=radius, fill=GLASS, outline=INK, width=stroke)
    neck = [px(0.44, 0.56), px(0.56, 0.66)]
    draw.rectangle(neck, fill=STAND)
    foot = [px(0.28, 0.66), px(0.72, 0.75)]
    draw.rounded_rectangle(foot, radius=box * 0.025, fill=STAND)

    # Padlock in front of the display. The shackle is a rounded outline whose
    # lower half is covered by the lock body, so it reads as a closed lock.
    shackle = [px(0.38, 0.20), px(0.62, 0.46)]
    draw.rounded_rectangle(shackle, radius=box * 0.11, outline=INK, width=max(8, int(box * 0.05)))
    body = [px(0.32, 0.34), px(0.68, 0.62)]
    draw.rounded_rectangle(body, radius=box * 0.07, fill=INK)
    hole_c = px(0.50, 0.45)
    hole_r = box * 0.035
    draw.ellipse(
        (hole_c[0] - hole_r, hole_c[1] - hole_r, hole_c[0] + hole_r, hole_c[1] + hole_r),
        fill=BG,
    )
    stem = [px(0.474, 0.47), px(0.526, 0.57)]
    draw.rounded_rectangle(stem, radius=box * 0.012, fill=BG)


def make_icon(size: int, kind: str) -> Image.Image:
    image = Image.new("RGBA", (size, size), (0, 0, 0, 0))
    if kind == "mac":
        plate = Image.new("RGBA", (size, size), (0, 0, 0, 0))
        ImageDraw.Draw(plate).rounded_rectangle(
            (0, 0, size - 1, size - 1),
            radius=int(size * 0.223),
            fill=BG,
        )
        draw_glyph(plate, 0.16)
        image.alpha_composite(plate)
        return image
    ImageDraw.Draw(image).rectangle((0, 0, size, size), fill=BG)
    draw_glyph(image, 0.20 if kind == "watch" else 0.12)
    return image


def save_icon(image: Image.Image, path: Path) -> None:
    path.parent.mkdir(parents=True, exist_ok=True)
    image.save(path, "PNG")


def write_contents(path: Path, images: list[dict]) -> None:
    import json

    path.write_text(
        json.dumps({"images": images, "info": {"author": "xcode", "version": 1}}, indent=2)
        + "\n",
        encoding="utf-8",
    )


def catalog_root(path: Path) -> None:
    path.mkdir(parents=True, exist_ok=True)
    (path / "Contents.json").write_text(
        '{\n  "info" : {\n    "author" : "xcode",\n    "version" : 1\n  }\n}\n',
        encoding="utf-8",
    )


def mac_icons() -> None:
    root = ROOT / "App/Mac/Assets.xcassets"
    catalog_root(root)
    iconset = root / "AppIcon.appiconset"
    # Draw once at 1024 and downscale so the small sizes stay aligned.
    master = make_icon(1024, "mac")
    images = []
    mapping = [
        (16, "16x16", "1x", "icon_16.png"),
        (32, "16x16", "2x", "icon_16@2x.png"),
        (32, "32x32", "1x", "icon_32.png"),
        (64, "32x32", "2x", "icon_32@2x.png"),
        (128, "128x128", "1x", "icon_128.png"),
        (256, "128x128", "2x", "icon_128@2x.png"),
        (256, "256x256", "1x", "icon_256.png"),
        (512, "256x256", "2x", "icon_256@2x.png"),
        (512, "512x512", "1x", "icon_512.png"),
        (1024, "512x512", "2x", "icon_512@2x.png"),
    ]
    for pixels, size, scale, name in mapping:
        frame = master if pixels == 1024 else master.resize((pixels, pixels), Image.Resampling.LANCZOS)
        save_icon(frame, iconset / name)
        images.append({"filename": name, "idiom": "mac", "scale": scale, "size": size})
    write_contents(iconset / "Contents.json", images)
    save_icon(master, ROOT / "docs" / "icon-mac.png")


def single_icon(platform: str, kind: str, doc_name: str) -> None:
    folder = {"ios": "Phone", "watchos": "Watch"}[platform]
    root = ROOT / "App" / folder / "Assets.xcassets"
    catalog_root(root)
    iconset = root / "AppIcon.appiconset"
    image = make_icon(1024, kind)
    save_icon(image, iconset / "AppIcon.png")
    write_contents(
        iconset / "Contents.json",
        [{
            "filename": "AppIcon.png",
            "idiom": "universal",
            "platform": platform,
            "size": "1024x1024",
        }],
    )
    save_icon(image, ROOT / "docs" / doc_name)


def arrow(draw: ImageDraw.ImageDraw, start: tuple[int, int], end: tuple[int, int]) -> None:
    draw.line([start, end], fill=(60, 60, 67, 255), width=4)
    # Small triangular head.
    ex, ey = end
    draw.polygon([(ex, ey), (ex - 14, ey - 8), (ex - 14, ey + 8)], fill=(60, 60, 67, 255))


def flow() -> None:
    image = Image.new("RGBA", (1400, 760), (245, 245, 247, 255))
    draw = ImageDraw.Draw(image)
    title = font(42)
    body = font(28)
    small = font(22)
    draw.text((70, 36), "手表一键锁屏", font=title, fill=(28, 28, 30, 255))
    draw.text((70, 96), "人在 Mac mini 旁边时才锁。走蓝牙，不走网络。", font=body, fill=(99, 99, 102, 255))

    cards = [
        (70, 180, 390, 530, "Apple Watch", "控制中心里的「锁定」"),
        (530, 180, 850, 530, "Mac mini", "菜单栏里的小工具"),
        (990, 180, 1310, 530, "锁屏", "系统自己的锁屏"),
    ]
    for x0, y0, x1, y1, heading, detail in cards:
        draw.rounded_rectangle((x0, y0, x1, y1), radius=28, fill=(255, 255, 255, 255), outline=(210, 210, 214, 255), width=2)
        draw.text((x0 + 28, y0 + 28), heading, font=body, fill=(28, 28, 30, 255))
        draw.text((x0 + 28, y1 - 64), detail, font=small, fill=(99, 99, 102, 255))

    ink = (28, 28, 30, 255)
    draw.rounded_rectangle((168, 280, 292, 400), radius=60, outline=ink, width=6)
    draw.ellipse((214, 324, 246, 356), outline=ink, width=6)
    arrow(draw, (400, 350), (520, 350))
    draw.text((430, 300), "蓝牙", font=small, fill=(60, 60, 67, 255))

    draw.rounded_rectangle((600, 276, 780, 372), radius=16, outline=ink, width=6)
    draw.rectangle((674, 372, 706, 400), fill=ink)
    draw.rounded_rectangle((640, 400, 740, 418), radius=6, fill=ink)
    arrow(draw, (860, 350), (980, 350))
    draw.text((888, 300), "锁屏", font=small, fill=(60, 60, 67, 255))

    draw.rounded_rectangle((1118, 292, 1182, 372), radius=28, outline=ink, width=8)
    draw.rounded_rectangle((1096, 340, 1204, 430), radius=16, fill=ink)

    notes = [
        "太远、找不到，或 Mac 在睡眠、关机：不锁屏。",
        "不保存密码，也不改文件保险箱和自动锁定时间。",
        "距离是蓝牙估计的，和「用 Apple Watch 解锁」不一定一样。",
    ]
    y = 580
    for note in notes:
        draw.text((70, y), note, font=body, fill=(60, 60, 67, 255))
        y += 48
    path = ROOT / "docs" / "flow.png"
    path.parent.mkdir(parents=True, exist_ok=True)
    image.convert("RGB").save(path, "PNG")


def main() -> None:
    mac_icons()
    single_icon("ios", "ios", "icon-ios.png")
    single_icon("watchos", "watch", "icon-watch.png")
    flow()
    print("assets ok")


if __name__ == "__main__":
    main()
