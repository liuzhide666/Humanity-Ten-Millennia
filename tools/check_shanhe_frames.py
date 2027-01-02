"""Regression guard for the fixed 1366x768 X11 campaign capture, Compatibility only."""
import sys
from pathlib import Path
from PIL import Image, ImageChops, ImageStat


def check(directory: Path) -> None:
    crops = []
    for frame in ("12-ford", "13-rotated", "14-stores", "15-low", "16-pass"):
        with Image.open(directory / (frame + ".png")) as image:
            if image.size != (1366, 768):
                raise ValueError("Use the fixed reference viewport")
            crop = image.convert("RGB").crop((629, 282, 738, 367))
        crops.append(crop)
    failures = []
    for frame, crop in enumerate(crops, 12):
        red = crop.getchannel("R")
        peak = sum(red.histogram()[250:]) / (crop.width * crop.height)
        print(f"Frame {frame} near-clipped red {peak:.2%}")
        if peak > 0.10:
            failures.append(f"{frame} loses highlight detail")
    delta = ImageChops.difference(crops[0], crops[1]).convert("L")
    if sum(delta.histogram()[16:]) < 600:
        failures.append("rotation not visible")
    # Compare like for like after construction, not a village against a granary.
    def light(image):
        return ImageStat.Stat(image.convert("L")).mean[0]
    difference = light(crops[2]) - light(crops[3])
    print(f"Store luma difference, live minus baked {difference:+.2f}")
    if abs(difference) > 36:
        failures.append("granary lighting discontinuity")
    if failures:
        raise ValueError(", ".join(failures))


if __name__ == "__main__":
    check(Path(sys.argv[1]))
