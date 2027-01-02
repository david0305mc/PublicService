"""Pack related PDF clips vertically. Each strip remains an independent WebP.

Keep the original PDF, page and bounds in the build ledger. A new size always
comes from the PDF, never from decoding a previously resized strip.
"""
import io
from PIL import Image
import fitz

from seven_originals import digest

WIDTH = 720
MAX_HEIGHT = 4096
GAP = 8


class Strips:
    def __init__(self, folder, document, checksum):
        self.folder = folder
        self.document = document
        self.checksum = checksum
        self.queue = []
        self.images = []
        self.ledger = []
        self.height = 0

    def add(self, boxes, role):
        ids = []
        for column, box in boxes:
            page = self.document[column//2]
            clip = fitz.Rect(*(v/2 for v in box))
            # Three pixels per point are the reference render, not a claim
            # that a PDF containing a vector diagram has a fixed resolution.
            px = page.get_pixmap(matrix=fitz.Matrix(3, 3), clip=clip, colorspace=fitz.csGRAY)
            source = Image.frombytes('L', (px.width, px.height), px.samples)
            height = round(px.height*WIDTH/px.width)
            if self.height + height > MAX_HEIGHT:
                self.flush()
            if not 0 < height <= MAX_HEIGHT or px.width < WIDTH:
                raise ValueError((self.checksum, box, height))
            resized = source.resize((WIDTH, height), Image.Resampling.LANCZOS)
            # Preserve gray fills in charts. Sparse line art and text compress
            # much better with a small lossless palette than lossy ringing.
            hist = resized.histogram()
            tones = 16 if sum(hist[50:207]) > WIDTH*height*.16 else 6
            step = 255/(tones-1)
            frame = resized.point([round(round(v/step)*step) for v in range(256)])
            if frame.getextrema()[0] > 180:
                raise ValueError(('blank', self.checksum, box))
            ids.append(len(self.images))
            self.images.append([len(self.ledger), self.height, height])
            entry = dict(page=page.number+1, bounds144=box, role=role,
                         sourceWidth=px.width, sourceHeight=px.height,
                         width=WIDTH, height=height, scale=WIDTH/px.width,
                         grayLevels=tones, offset=self.height)
            self.queue.append((entry, frame))
            self.height += height + GAP
        return ids

    def flush(self):
        if not self.queue:
            return
        canvas = Image.new('L', (WIDTH, self.height-GAP), 255)
        for entry, frame in self.queue:
            canvas.paste(frame, (0, entry['offset']))
        buf = io.BytesIO()
        canvas.save(buf, 'WEBP', lossless=True, method=4)
        data = buf.getvalue()
        if len(data) > 500000:
            raise ValueError('WebP strip exceeds image budget')
        name = f'{self.checksum[:16]}-{len(self.ledger)}.webp'
        dest = self.folder / name
        if not dest.exists() or dest.read_bytes() != data:
            dest.write_bytes(data)
        self.ledger.append(dict(file=name, sha256=digest(data), bytes=len(data),
                                width=WIDTH, height=canvas.height,
                                clips=[entry for entry, _ in self.queue]))
        self.queue.clear()
        self.height = 0
