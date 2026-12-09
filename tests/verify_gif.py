"""Independent GIF decoder check. Optional development dependency: Pillow.
Run test_gif.gd first, then python tests/verify_gif.py from the project root.
"""
from pathlib import Path
from math import floor
from PIL import Image

directory = Path(__file__).resolve().parents[1] / '.godot' / 'gif-tests'
checks = 0


def expect(condition, message):
    global checks
    checks += 1
    assert condition, message


animation = Image.open(directory / 'loop.gif')
expect(animation.n_frames == 4, 'All frames retained, including fully transparent frame')
expect(animation.size == (32, 32), 'GIF scales both dimensions')
expect(animation.info.get('loop') == 0, 'Infinite loop extension')
delays = []
for index in range(4):
    animation.seek(index)
    delays.append(animation.info['duration'])
    actual = animation.convert('RGBA')
    source = Image.open(directory / f'frame{index}.png').convert('RGBA')
    exact = True
    for y in range(32):
        for x in range(32):
            expected = source.getpixel((x // 4, y // 4))
            pixel = actual.getpixel((x, y))
            if expected[3] < 128:
                exact &= pixel[3] == 0
            else:
                exact &= pixel == (*expected[:3], 255)
    expect(exact, f'Frame {index} decodes exact pixels with no previous-frame trails')
expect(delays == [130, 120, 130, 120], '8 FPS centisecond timing distributes rounding error')
expect(sum(delays) == 500, 'Total animation duration preserved')

once = Image.open(directory / 'once.gif')
expect('loop' not in once.info and once.n_frames == 4, 'Play once omits infinite loop extension')

noise = Image.open(directory / 'noise.gif').convert('RGBA')
expected_noise = Image.open(directory / 'noise.png').convert('RGBA')
expect(noise.tobytes() == expected_noise.tobytes(), 'LZW dictionary resets decode losslessly')

gradient = Image.open(directory / 'gradient.gif').convert('RGBA')
source_gradient = Image.open(directory / 'gradient.png').convert('RGBA')
exact_quantization = True
for y in range(32):
    for x in range(32):
        source = source_gradient.getpixel((x, y))
        levels = [5, 6, 5]
        expected = tuple(floor(floor(source[c] * levels[c] / 255 + 0.5) * 255 / levels[c] + 0.5) for c in range(3)) + (255,)
        exact_quantization &= gradient.getpixel((x, y)) == expected
expect(exact_quantization, 'High-color GIF decodes deterministic palette reduction')

sheet = Image.open(directory / 'sheet.png').convert('RGBA')
expect(sheet.size == (128, 32), 'Scaled sprite sheet has four horizontal frames')
expect(sheet.getpixel((0, 0)) == (255, 0, 0, 255) and sheet.getpixel((63, 31)) == (0, 0, 255, 255), 'PNG sheet retains frame order and full color')
studio = Image.open(directory / 'studio.gif')
expect(studio.size == (128, 128) and 'loop' not in studio.info and studio.info['duration'] == 80, 'UI exports chosen scale, FPS, and play-once option')
print(f'Independent GIF decode: {checks} checks passed')
