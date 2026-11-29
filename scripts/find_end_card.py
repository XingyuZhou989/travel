"""Find a "To be continued" style end card at the end of a clip.

encode.sh pipes every frame in as raw 8-bit grey, scaled to WIDTH columns but keeping the full
height, and calls:

    python3 -I scripts/find_end_card.py WIDTH HEIGHT

A clip has an end card when it finishes like this: footage, then at least one fully black frame,
then a run of frames that show only a small block of text (nothing near the left or right edge,
not taller than 15% of the frame), optionally followed by more black. If there is one, this prints

    <first card frame> <top row> <bottom row>

in input pixels: the frame from which the ending can be cropped differently (everything from
there on is black apart from the card), and the rows the card's text covers. Otherwise it prints
nothing. Standard library only.
"""
import sys

BLACK = 24        # brightest pixel of a black frame (video black is 16)
BRIGHT = 48       # a pixel this bright is part of the picture or the text
EDGE = 0.10       # footage reaches the outer 10% of the width; a centred card doesn't
MAX_CARD = 0.15   # a card is at most this tall, as a share of the frame height
MIN_FRAMES = 15   # and is on screen for at least half a second


def main():
    width, height = int(sys.argv[1]), int(sys.argv[2])
    size = width * height
    edge = max(1, int(width * EDGE))
    edge_columns = list(range(edge)) + list(range(width - edge, width))
    stream = sys.stdin.buffer

    frames = []  # per frame: (kind, top, bottom); kind is "black", "footage" or "card"
    while True:
        buf = stream.read(size)
        if len(buf) < size:
            break
        if max(buf) <= BLACK:
            frames.append(("black", None, None))
            continue
        if any(max(buf[x::width]) > BRIGHT for x in edge_columns):
            frames.append(("footage", None, None))
            continue
        rows = [y for y in range(height) if max(buf[y * width:(y + 1) * width]) > BRIGHT]
        if not rows:                       # faint: a card fading in or out
            frames.append(("card", None, None))
        elif rows[-1] - rows[0] + 1 > MAX_CARD * height:
            frames.append(("footage", None, None))
        else:
            frames.append(("card", rows[0], rows[-1]))

    i = len(frames) - 1
    while i >= 0 and frames[i][0] == "black":      # black after the card, if it fades out
        i -= 1
    card_end = i
    while i >= 0 and frames[i][0] == "card":
        i -= 1
    card_start = i + 1
    if i < 0 or frames[i][0] != "black":            # the card must follow a black frame
        return
    if card_end - card_start + 1 < MIN_FRAMES:
        return
    tops = [f[1] for f in frames[card_start:card_end + 1] if f[1] is not None]
    bottoms = [f[2] for f in frames[card_start:card_end + 1] if f[2] is not None]
    if not tops:
        return
    top, bottom = min(tops), max(bottoms)
    if bottom - top + 1 > MAX_CARD * height:
        return
    print(card_start, top, bottom)


if __name__ == "__main__":
    main()
